import Foundation

final class ClaudeCodeSessionProvider: CodingSessionProvider {
    private let scanner: ClaudeProjectSessionProvider

    var id: String { scanner.id }
    var displayName: String { scanner.displayName }
    var tool: CodingTool { scanner.tool }

    init(
        projectsPath: String = NSHomeDirectory() + "/.claude/projects",
        sessionsPath: String = NSHomeDirectory() + "/.claude/sessions"
    ) {
        scanner = ClaudeProjectSessionProvider(
            id: "claude-code",
            displayName: "Claude Code",
            tool: .claudeCode,
            projectsPath: projectsPath,
            sessionsPath: sessionsPath,
            designPolicy: .exclude
        )
    }

    func scanSessions(now: Date = Date()) -> SessionProviderResult {
        scanner.scanSessions(now: now)
    }
}

final class ClaudeDesignSessionProvider: CodingSessionProvider {
    private let scanner: ClaudeProjectSessionProvider

    var id: String { scanner.id }
    var displayName: String { scanner.displayName }
    var tool: CodingTool { scanner.tool }

    init(
        projectsPath: String = NSHomeDirectory() + "/.claude/projects",
        sessionsPath: String = NSHomeDirectory() + "/.claude/sessions"
    ) {
        scanner = ClaudeProjectSessionProvider(
            id: "claude-design",
            displayName: "Claude Design",
            tool: .claudeDesign,
            projectsPath: projectsPath,
            sessionsPath: sessionsPath,
            designPolicy: .require
        )
    }

    func scanSessions(now: Date = Date()) -> SessionProviderResult {
        scanner.scanSessions(now: now)
    }
}

private enum ClaudeDesignPolicy {
    case exclude
    case require

    func allows(isDesignSession: Bool) -> Bool {
        switch self {
        case .exclude:
            return !isDesignSession
        case .require:
            return isDesignSession
        }
    }
}

private final class ClaudeProjectSessionProvider: CodingSessionProvider {
    let id: String
    let displayName: String
    let tool: CodingTool

    private let projectsPath: String
    private let sessionsPath: String
    private let designPolicy: ClaudeDesignPolicy

    init(
        id: String,
        displayName: String,
        tool: CodingTool,
        projectsPath: String,
        sessionsPath: String,
        designPolicy: ClaudeDesignPolicy
    ) {
        self.id = id
        self.displayName = displayName
        self.tool = tool
        self.projectsPath = projectsPath
        self.sessionsPath = sessionsPath
        self.designPolicy = designPolicy
    }

    func scanSessions(now: Date = Date()) -> SessionProviderResult {
        let fm = FileManager.default
        guard let dirs = try? fm.contentsOfDirectory(atPath: projectsPath) else {
            return SessionProviderResult(sessions: [])
        }

        let cutoff = now.addingTimeInterval(-3600)
        let registry = readSessionRegistry()
        var sessions: [CodingSession] = []

        for dir in dirs {
            let projectDir = projectsPath + "/" + dir
            guard let files = try? fm.contentsOfDirectory(atPath: projectDir) else { continue }

            for file in files where file.hasSuffix(".jsonl") {
                let filePath = projectDir + "/" + file
                guard let attrs = try? fm.attributesOfItem(atPath: filePath),
                      let modified = attrs[.modificationDate] as? Date,
                      modified > cutoff
                else { continue }

                // 40 entries: during a long agent turn the tail is mostly
                // assistant/tool_result lines; the real prompt sits further back.
                let recentEntries = readRecentJsonlEntries(path: filePath, limit: 40, maxBytes: 262_144)
                let sessionId = String(file.dropLast(6))
                // The Claude Code desktop app also writes entrypoint "claude-desktop",
                // so a desktop-launched trace only counts as Claude Design when no
                // local Claude Code process registered the session in ~/.claude/sessions.
                let isDesignSession = isDesktopLaunched(recentEntries: recentEntries)
                    && !registry.registeredIds.contains(sessionId)
                guard designPolicy.allows(isDesignSession: isDesignSession) else { continue }

                let lastEntry = recentEntries.first
                let cwd = lastEntry?["cwd"] as? String ?? decodeDirName(dir)
                let slug = lastEntry?["slug"] as? String ?? ""
                let projectName = sanitizeTaskText((cwd as NSString).lastPathComponent)
                let trace = claudeTrace(recentEntries: recentEntries, fallbackDate: modified, now: now)
                let processAlive = registry.aliveIds.contains(sessionId)

                var status = trace.status
                var signal = trace.signal
                var pulse = trace.pulse
                if tool == .claudeCode {
                    if processAlive {
                        // A quiet transcript is not "done" while its process is attached.
                        if status == .completed { status = .idle }
                    } else {
                        // Claude Code always registers a pid in ~/.claude/sessions;
                        // no live registration means the window or CLI was closed.
                        status = .completed
                        signal = .completed
                        pulse = .sleeping
                    }
                }

                let insight = SessionAttentionAnalyzer.analyzeClaude(
                    recentEntries: recentEntries,
                    status: status,
                    signal: signal,
                    lastActivity: trace.lastActivity,
                    now: now
                )
                if insight.attention == .approvalNeeded || insight.attention == .questionAsked {
                    status = .waitingForInput
                }

                sessions.append(
                    CodingSession(
                        id: sessionId,
                        tool: tool,
                        projectPath: cwd,
                        slug: slug,
                        taskTitle: sanitizeTaskText(slug) ?? projectName,
                        taskSummary: claudeTaskSummary(
                            recentEntries: recentEntries,
                            fallback: sanitizeTaskText(slug) ?? projectName
                        ),
                        status: status,
                        lastActivity: trace.lastActivity,
                        signal: signal,
                        pulse: pulse,
                        processAlive: processAlive,
                        ownerPid: registry.alivePids[sessionId],
                        attention: insight.attention,
                        liveStatusLine: insight.liveStatusLine
                    ))
            }
        }

        var best: [String: CodingSession] = [:]
        for session in sessions {
            if let existing = best[session.projectPath] {
                if session.lastActivity > existing.lastActivity {
                    best[session.projectPath] = session
                }
            } else {
                best[session.projectPath] = session
            }
        }
        return SessionProviderResult(sessions: Array(best.values))
    }

    private struct SessionRegistry {
        var registeredIds: Set<String> = []
        var alivePids: [String: Int32] = [:]

        var aliveIds: Set<String> { Set(alivePids.keys) }
    }

    private func readSessionRegistry() -> SessionRegistry {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(atPath: sessionsPath) else { return SessionRegistry() }

        var registry = SessionRegistry()
        for file in files where file.hasSuffix(".json") {
            guard let data = fm.contents(atPath: sessionsPath + "/" + file),
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let sessionId = json["sessionId"] as? String
            else { continue }
            registry.registeredIds.insert(sessionId)
            if let pid = json["pid"] as? Int, pid > 0,
               kill(pid_t(pid), 0) == 0 || errno == EPERM
            {
                registry.alivePids[sessionId] = Int32(pid)
            }
        }
        return registry
    }

    private func isDesktopLaunched(recentEntries: [[String: Any]]) -> Bool {
        recentEntries.contains { entry in
            (entry["entrypoint"] as? String) == "claude-desktop"
        }
    }

    private func claudeTrace(recentEntries: [[String: Any]], fallbackDate: Date, now: Date) -> SessionTrace {
        for entry in recentEntries {
            let timestamp = parseISO(entry["timestamp"] as? String ?? "") ?? fallbackDate
            switch entry["type"] as? String ?? "" {
            case "assistant":
                return trace(for: replySignal(at: timestamp, now: now), timestamp: timestamp, now: now)
            case "user":
                return trace(for: .booting, timestamp: timestamp, now: now)
            case "progress":
                if let data = entry["data"] as? [String: Any],
                   data["type"] as? String == "hook_progress"
                {
                    return trace(for: .tooling, timestamp: timestamp, now: now)
                }
                return trace(for: .reasoning, timestamp: timestamp, now: now)
            default:
                continue
            }
        }
        return trace(for: .quiet, timestamp: fallbackDate, now: now)
    }

    private func claudeTaskSummary(recentEntries: [[String: Any]], fallback: String?) -> String? {
        for entry in recentEntries {
            guard entry["type"] as? String == "user", isGenuineUserPrompt(entry) else { continue }
            if let summary = extractText(from: entry["message"] ?? entry["content"]),
               !summary.hasPrefix("<")
            {
                return summary
            }
        }
        return sanitizeTaskText(fallback)
    }

    // Transcript tool results and meta lines also carry type "user"; only a
    // typed prompt should become the task summary.
    private func isGenuineUserPrompt(_ entry: [String: Any]) -> Bool {
        if entry["toolUseResult"] != nil { return false }
        if entry["isMeta"] as? Bool == true { return false }
        if let message = entry["message"] as? [String: Any],
           let blocks = message["content"] as? [[String: Any]],
           blocks.contains(where: { ($0["type"] as? String) == "tool_result" })
        {
            return false
        }
        return true
    }

    private func replySignal(at timestamp: Date, now: Date) -> SessionSignal {
        SessionProviderSupport.replySignal(at: timestamp, now: now)
    }

    private func trace(for signal: SessionSignal, timestamp: Date, now: Date) -> SessionTrace {
        SessionProviderSupport.trace(for: signal, timestamp: timestamp, now: now)
    }

    private func readRecentJsonlEntries(path: String, limit: Int, maxBytes: UInt64 = 131_072) -> [[String: Any]] {
        SessionProviderSupport.readRecentJsonlEntries(path: path, limit: limit, maxBytes: maxBytes)
    }

    private func decodeDirName(_ encoded: String) -> String {
        var path = encoded
        if path.hasPrefix("-") { path = String(path.dropFirst()) }
        return "/" + path.replacingOccurrences(of: "-", with: "/")
    }

    private func extractText(from raw: Any?) -> String? {
        SessionProviderSupport.extractText(from: raw)
    }

    private func sanitizeTaskText(_ raw: String?) -> String? {
        SessionProviderSupport.sanitizeTaskText(raw)
    }

    private func parseISO(_ string: String) -> Date? {
        SessionProviderSupport.parseISO(string)
    }
}
