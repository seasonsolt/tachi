import Foundation

// MARK: - Session watcher for provider-backed coding sessions
// Single unified scanner feeding both EACCBridge (WebSocket) and ViewModel (native UI).

final class SessionsWatcher: @unchecked Sendable {
    private let queue = DispatchQueue(label: "sessions.watcher", qos: .utility)
    private let sessionMonitor: SessionMonitor
    private var sources: [DispatchSourceFileSystemObject] = []
    private var watchedPaths: Set<String> = []
    private var debounceWork: DispatchWorkItem?
    private var retryWork: DispatchWorkItem?
    private var pollTimer: DispatchSourceTimer?

    var onChange: (([EACCSessionInfo]) -> Void)?
    var onCodingSessionsChange: (([CodingSession]) -> Void)?

    init(sessionMonitor: SessionMonitor = .shared) {
        self.sessionMonitor = sessionMonitor
    }

    // MARK: - Lifecycle

    func start() {
        queue.async { [self] in
            readAndNotify()
            refreshWatchersIfNeeded(force: true)
            startPolling()
        }
    }

    func stop() {
        queue.async { [self] in
            debounceWork?.cancel()
            debounceWork = nil
            retryWork?.cancel()
            retryWork = nil
            pollTimer?.cancel()
            pollTimer = nil

            for source in sources {
                source.cancel()
            }
            sources.removeAll()
            watchedPaths.removeAll()
        }
    }

    func scanNow() {
        queue.async { [weak self] in
            self?.readAndNotify()
            self?.refreshWatchersIfNeeded(force: false)
        }
    }

    // MARK: - Watching

    private func refreshWatchersIfNeeded(force: Bool) {
        let currentPaths = Set(existingWatchPaths())
        if !force && currentPaths == watchedPaths && !sources.isEmpty {
            return
        }

        for source in sources {
            source.cancel()
        }
        sources.removeAll()
        watchedPaths.removeAll()
        retryWork?.cancel()
        retryWork = nil

        guard !currentPaths.isEmpty else {
            scheduleRetry()
            return
        }

        var openedPaths = Set<String>()
        for path in currentPaths {
            let fd = Darwin.open(path, O_EVTONLY)
            guard fd >= 0 else { continue }
            openedPaths.insert(path)

            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd,
                eventMask: [.write, .rename, .delete, .extend],
                queue: queue
            )

            source.setEventHandler { [weak self] in
                let flags = source.data
                let replaced = flags.contains(.delete) || flags.contains(.rename)
                self?.debouncedRead(rebuildWatchers: replaced)
            }

            source.setCancelHandler {
                Darwin.close(fd)
            }

            sources.append(source)
            source.resume()
        }

        watchedPaths = openedPaths
        if openedPaths.isEmpty {
            scheduleRetry()
        }
    }

    private func existingWatchPaths() -> [String] {
        let home = NSHomeDirectory()
        let candidates = [
            home + "/.claude/projects",
            home + "/.claude/sessions",
            home + "/.codex/session_index.jsonl",
            home + "/.codex/sessions",
            home + "/.local/share/opencode",
            home + "/.local/share/opencode/opencode.db",
            home + "/.local/share/opencode/opencode.db-wal",
            home + "/.gemini/antigravity-cli",
            home + "/.gemini/antigravity-cli/conversation_summaries.db",
            home + "/.gemini/antigravity-cli/conversation_summaries.db-wal",
            home + "/.gemini/antigravity-cli/history.jsonl",
            home + "/Library/Application Support/Pencil",
        ]

        return Array(Set(candidates.filter { FileManager.default.fileExists(atPath: $0) }))
    }

    private func scheduleRetry() {
        let work = DispatchWorkItem { [weak self] in
            self?.refreshWatchersIfNeeded(force: true)
        }
        retryWork = work
        queue.asyncAfter(deadline: .now() + 10, execute: work)
    }

    private func startPolling() {
        guard pollTimer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 8, repeating: 8)
        timer.setEventHandler { [weak self] in
            self?.readAndNotify()
            self?.refreshWatchersIfNeeded(force: false)
        }
        pollTimer = timer
        timer.resume()
    }

    private func debouncedRead(rebuildWatchers: Bool) {
        debounceWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.readAndNotify()
            if rebuildWatchers {
                self?.refreshWatchersIfNeeded(force: true)
            }
        }
        debounceWork = work
        queue.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    private func readAndNotify() {
        let codingSessions = sessionMonitor.scanSessions()
        onCodingSessionsChange?(codingSessions)
        onChange?(codingSessions.map(EACCSessionInfo.init(session:)))
    }
}
