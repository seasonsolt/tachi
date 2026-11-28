import Foundation

// MARK: - Antigravity (agy CLI & Antigravity app) Session Provider
// Reads local ~/.gemini/antigravity-cli/conversation_summaries.db (read-only SQLite)
// with file-snapshot caching and history.jsonl fallback.

final class AntigravitySessionProvider: CodingSessionProvider {
    let id = "antigravity"
    let displayName = "Antigravity"
    let tool = CodingTool.antigravity

    private struct CacheKey: Equatable {
        let db: SessionProviderSupport.FileSnapshot
        let wal: SessionProviderSupport.FileSnapshot?
    }

    private struct SessionCache {
        let createdAt: Date
        let key: CacheKey
        let sessions: [CodingSession]
    }

    private let databasePath: String
    private let historyPath: String
    private var cache: SessionCache?

    init(
        databasePath: String = NSHomeDirectory() + "/.gemini/antigravity-cli/conversation_summaries.db",
        historyPath: String = NSHomeDirectory() + "/.gemini/antigravity-cli/history.jsonl"
    ) {
        self.databasePath = databasePath
        self.historyPath = historyPath
    }

    func scanSessions(now: Date = Date()) -> SessionProviderResult {
        let fm = FileManager.default
        if fm.fileExists(atPath: databasePath),
           let key = makeCacheKey()
        {
            if let cache,
               cache.key == key,
               now.timeIntervalSince(cache.createdAt) < 15
            {
                return SessionProviderResult(sessions: cache.sessions, cacheHits: ["antigravity": 1])
            }

            let sessions = scanSQLite(now: now)
            cache = SessionCache(createdAt: now, key: key, sessions: sessions)
            return SessionProviderResult(sessions: sessions)
        }

        cache = nil
        return SessionProviderResult(sessions: scanHistoryFallback(now: now))
    }

    private func makeCacheKey() -> CacheKey? {
        guard let db = SessionProviderSupport.fileSnapshot(path: databasePath) else { return nil }
        let wal = SessionProviderSupport.fileSnapshot(path: databasePath + "-wal")
        return CacheKey(db: db, wal: wal)
    }

    private func scanSQLite(now: Date) -> [CodingSession] {
        let sql = [
            "select conversation_id, title, preview, status, not_fully_idle, killed, last_modified_time, workspace_uris",
            "from conversation_summaries",
            "where coalesce(parent_conversation_id, '') = '' and coalesce(nesting_depth, 0) = 0",
            "order by last_modified_time desc",
            "limit 48;",
        ].joined(separator: " ")

        let cutoff = now.addingTimeInterval(-3600)
        let rows = SessionProviderSupport.runSQLiteLines(database: databasePath, sql: sql, readOnly: true)
        var bestByWorkspace: [String: CodingSession] = [:]

        for row in rows {
            let cols = row.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard cols.count >= 8 else { continue }

            let conversationId = cols[0].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !conversationId.isEmpty else { continue }

            let rawTitle = cols[1]
            let rawPreview = cols[2]
            let rawStatus = cols[3].trimmingCharacters(in: .whitespacesAndNewlines)
            let notFullyIdle = cols[4] == "1" || cols[4].lowercased() == "true"
            let killed = cols[5] == "1" || cols[5].lowercased() == "true"
            let modified = SessionProviderSupport.parseISO(cols[6]) ?? now
            guard modified >= cutoff else { continue }

            let workspace = Self.parseWorkspacePath(from: cols[7])
            guard let workspace, !Self.isEphemeralTempWorkspace(workspace) else { continue }

            let trace = Self.deriveTrace(
                rawStatus: rawStatus,
                notFullyIdle: notFullyIdle,
                killed: killed,
                modified: modified,
                now: now
            )

            let title = SessionProviderSupport.sanitizeTaskText(rawTitle)
            let preview = SessionProviderSupport.sanitizeTaskText(rawPreview)
            let projectName = SessionProviderSupport.sanitizeTaskText((workspace as NSString).lastPathComponent)
            let liveLine = Self.liveLine(
                status: trace.status,
                rawStatus: rawStatus,
                preview: preview
            )

            let session = CodingSession(
                id: conversationId,
                tool: .antigravity,
                projectPath: workspace,
                slug: title ?? "",
                taskTitle: title ?? projectName,
                taskSummary: preview ?? title ?? projectName,
                status: trace.status,
                lastActivity: trace.lastActivity,
                signal: trace.signal,
                pulse: trace.pulse,
                processAlive: trace.status == .working || notFullyIdle,
                attention: .none,
                liveStatusLine: liveLine
            )

            if let existing = bestByWorkspace[workspace] {
                if session.pulse.rawValue > existing.pulse.rawValue
                    || (session.pulse == existing.pulse && session.lastActivity > existing.lastActivity)
                {
                    bestByWorkspace[workspace] = session
                }
            } else {
                bestByWorkspace[workspace] = session
            }
        }

        return Array(bestByWorkspace.values)
    }

    private func scanHistoryFallback(now: Date) -> [CodingSession] {
        let entries = SessionProviderSupport.readRecentJsonlEntries(path: historyPath, limit: 30, maxBytes: 65_536)
        guard !entries.isEmpty else { return [] }

        let cutoff = now.addingTimeInterval(-3600)
        var bestByWorkspace: [String: CodingSession] = [:]

        for entry in entries {
            guard let convId = entry["conversationId"] as? String, !convId.isEmpty,
                  let workspace = entry["workspace"] as? String, !workspace.isEmpty,
                  !Self.isEphemeralTempWorkspace(workspace)
            else { continue }

            let timestampMs = (entry["timestamp"] as? Double)
                ?? (entry["timestamp"] as? Int).map(Double.init)
                ?? 0
            let modified = timestampMs > 0
                ? Date(timeIntervalSince1970: timestampMs / 1000.0)
                : now
            guard modified >= cutoff else { continue }

            let display = SessionProviderSupport.sanitizeTaskText(entry["display"] as? String)
            let projectName = SessionProviderSupport.sanitizeTaskText((workspace as NSString).lastPathComponent)
            let trace = SessionProviderSupport.trace(for: .booting, timestamp: modified, now: now)

            let session = CodingSession(
                id: convId,
                tool: .antigravity,
                projectPath: workspace,
                slug: "",
                taskTitle: display ?? projectName,
                taskSummary: display ?? projectName,
                status: trace.status,
                lastActivity: trace.lastActivity,
                signal: trace.signal,
                pulse: trace.pulse
            )

            if let existing = bestByWorkspace[workspace] {
                if session.lastActivity > existing.lastActivity {
                    bestByWorkspace[workspace] = session
                }
            } else {
                bestByWorkspace[workspace] = session
            }
        }

        return Array(bestByWorkspace.values)
    }

    // MARK: - Pure Parsing Helpers (tested directly)

    static func parseWorkspacePath(from rawWorkspaceURIs: String) -> String? {
        let trimmed = rawWorkspaceURIs.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        var candidates: [String] = []
        if let data = trimmed.data(using: .utf8),
           let array = try? JSONSerialization.jsonObject(with: data) as? [String]
        {
            candidates = array
        } else {
            candidates = [trimmed]
        }

        for candidate in candidates {
            if candidate.hasPrefix("file://"), let url = URL(string: candidate) {
                return url.path
            }
            if candidate.hasPrefix("/") {
                return candidate
            }
        }
        return nil
    }

    static func isEphemeralTempWorkspace(_ path: String) -> Bool {
        path.hasPrefix("/private/var/folders/")
            || path.hasPrefix("/var/folders/")
            || path.hasPrefix("/tmp/")
            || path.hasPrefix("/private/tmp/")
    }

    static func deriveTrace(
        rawStatus: String,
        notFullyIdle: Bool,
        killed: Bool,
        modified: Date,
        now: Date
    ) -> SessionTrace {
        if killed {
            return SessionTrace(status: .completed, signal: .completed, pulse: .sleeping, lastActivity: modified)
        }

        let upper = rawStatus.uppercased()
        let age = max(0, now.timeIntervalSince(modified))

        if upper.contains("RUNNING") {
            let pulse: SessionPulse = age < 15 ? .hot : (age < 60 ? .warm : .listening)
            return SessionTrace(status: .working, signal: .reasoning, pulse: pulse, lastActivity: modified)
        }

        if notFullyIdle {
            return SessionTrace(
                status: age < 600 ? .waitingForInput : .idle,
                signal: .awaitingUser,
                pulse: age < 180 ? .listening : .drowsy,
                lastActivity: modified
            )
        }

        // Idle / finished turn
        if age < 300 {
            return SessionTrace(status: .waitingForInput, signal: .awaitingUser, pulse: .listening, lastActivity: modified)
        }
        if age < 900 {
            return SessionTrace(status: .idle, signal: .quiet, pulse: .drowsy, lastActivity: modified)
        }
        return SessionTrace(status: .completed, signal: .completed, pulse: .sleeping, lastActivity: modified)
    }

    private static func liveLine(status: SessionStatus, rawStatus: String, preview: String?) -> String? {
        if status == .working {
            return preview ?? "Running in Antigravity…"
        }
        if status == .waitingForInput {
            return preview ?? "Waiting for your reply"
        }
        return nil
    }
}
