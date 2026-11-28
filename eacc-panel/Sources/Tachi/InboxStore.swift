import AppKit
import Foundation

// MARK: - Completed Inbox & Local Daily Memory (~/.eacc/inbox.json + ~/.eacc/memory/daily/)

enum InboxItemKind: String, Codable, Sendable, Equatable {
    case sessionCompleted = "session_completed"
    case delegationResult = "delegation_result"
    case capturedIdea = "captured_idea"
    case alert = "alert"
}

enum InboxItemStatus: String, Codable, Sendable, Equatable {
    case readyForReview = "ready_for_review"
    case needsAction = "needs_action"
    case failed = "failed"
    case idea = "idea"

    var badge: String {
        switch self {
        case .readyForReview: return "REVIEW"
        case .needsAction: return "ACTION"
        case .failed: return "FAILED"
        case .idea: return "IDEA"
        }
    }
}

struct InboxItem: Identifiable, Codable, Sendable, Equatable {
    let id: String
    let kind: InboxItemKind
    let title: String
    let summary: String
    let detail: String?
    let projectPath: String
    let engineLabel: String
    let status: InboxItemStatus
    let worktreePath: String?
    let branchName: String?
    let diffStat: String?
    let logPath: String?
    let draftCommitMessage: String?
    let draftPRTitle: String?
    let draftPRBody: String?
    let externalURL: String?
    let createdAt: Date
    var dismissed: Bool

    var projectName: String {
        let name = (projectPath as NSString).lastPathComponent
        return name.isEmpty ? "General" : name
    }

    var hasCommitDraft: Bool {
        guard let msg = draftCommitMessage else { return false }
        return !msg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hasPRDraft: Bool {
        let hasTitle = !(draftPRTitle?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        let hasBody = !(draftPRBody?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        return hasTitle || hasBody
    }

    init(
        id: String = UUID().uuidString,
        kind: InboxItemKind,
        title: String,
        summary: String,
        detail: String? = nil,
        projectPath: String,
        engineLabel: String,
        status: InboxItemStatus,
        worktreePath: String? = nil,
        branchName: String? = nil,
        diffStat: String? = nil,
        logPath: String? = nil,
        draftCommitMessage: String? = nil,
        draftPRTitle: String? = nil,
        draftPRBody: String? = nil,
        externalURL: String? = nil,
        createdAt: Date = Date(),
        dismissed: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.summary = summary
        self.detail = detail
        self.projectPath = projectPath
        self.engineLabel = engineLabel
        self.status = status
        self.worktreePath = worktreePath
        self.branchName = branchName
        self.diffStat = diffStat
        self.logPath = logPath
        self.draftCommitMessage = draftCommitMessage
        self.draftPRTitle = draftPRTitle
        self.draftPRBody = draftPRBody
        self.externalURL = externalURL
        self.createdAt = createdAt
        self.dismissed = dismissed
    }
}

final class InboxStore: @unchecked Sendable {
    static let shared = InboxStore()

    private let filePath: String
    private let dailyMemoryDir: String
    private let maxItems: Int
    private let lock = NSLock()
    private var items: [InboxItem] = []

    var onChange: (([InboxItem]) -> Void)?

    init(
        baseDir: String = NSHomeDirectory() + "/.eacc",
        maxItems: Int = 100
    ) {
        self.filePath = baseDir + "/inbox.json"
        self.dailyMemoryDir = baseDir + "/memory/daily"
        self.maxItems = maxItems
        self.items = Self.loadFromDisk(path: filePath)
    }

    func allItems() -> [InboxItem] {
        lock.lock()
        defer { lock.unlock() }
        return items
    }

    func activeItems() -> [InboxItem] {
        lock.lock()
        defer { lock.unlock() }
        return items.filter { !$0.dismissed }
    }

    func upsert(_ item: InboxItem, logToDailyMemory: Bool = true) {
        lock.lock()
        if let idx = items.firstIndex(where: { $0.id == item.id }) {
            items[idx] = item
        } else {
            items.insert(item, at: 0)
        }
        items.sort { lhs, rhs in
            if lhs.dismissed != rhs.dismissed { return !lhs.dismissed }
            return lhs.createdAt > rhs.createdAt
        }
        if items.count > maxItems {
            items = Array(items.prefix(maxItems))
        }
        let snapshot = items
        lock.unlock()

        persist(snapshot)
        if logToDailyMemory {
            appendDailyMemoryEntry(item)
        }
        notify(snapshot)
    }

    func dismiss(id: String) {
        lock.lock()
        guard let idx = items.firstIndex(where: { $0.id == id }) else {
            lock.unlock()
            return
        }
        items[idx].dismissed = true
        items.sort { lhs, rhs in
            if lhs.dismissed != rhs.dismissed { return !lhs.dismissed }
            return lhs.createdAt > rhs.createdAt
        }
        let snapshot = items
        lock.unlock()

        persist(snapshot)
        notify(snapshot)
    }

    func dismissAll() {
        lock.lock()
        for idx in items.indices {
            items[idx].dismissed = true
        }
        let snapshot = items
        lock.unlock()

        persist(snapshot)
        notify(snapshot)
    }

    func remove(id: String) {
        lock.lock()
        items.removeAll { $0.id == id }
        let snapshot = items
        lock.unlock()

        persist(snapshot)
        notify(snapshot)
    }

    // MARK: - Persistence (100% local under ~/.eacc/)

    private func persist(_ snapshot: [InboxItem]) {
        let dir = (filePath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: URL(fileURLWithPath: filePath), options: .atomic)
    }

    private static func loadFromDisk(path: String) -> [InboxItem] {
        guard let data = FileManager.default.contents(atPath: path) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([InboxItem].self, from: data)) ?? []
    }

    private func appendDailyMemoryEntry(_ item: InboxItem) {
        try? FileManager.default.createDirectory(atPath: dailyMemoryDir, withIntermediateDirectories: true)
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let dayFile = dailyMemoryDir + "/" + df.string(from: item.createdAt) + ".md"

        let tf = DateFormatter()
        tf.dateFormat = "HH:mm"
        let timeStr = tf.string(from: item.createdAt)

        var line = "- **[\(timeStr)]** `\(item.status.badge)` **\(item.projectName)** (\(item.engineLabel)) — \(item.title)"
        if let diff = item.diffStat, !diff.isEmpty {
            line += " · `\(diff)`"
        }
        if !item.summary.isEmpty && item.summary != item.title {
            line += "\n  - \(item.summary)"
        }
        line += "\n"

        if !FileManager.default.fileExists(atPath: dayFile) {
            let header = "# Tachi Daily Vibe Log — \(df.string(from: item.createdAt))\n\n"
            try? (header + line).write(toFile: dayFile, atomically: true, encoding: .utf8)
        } else if let handle = FileHandle(forWritingAtPath: dayFile), let data = line.data(using: .utf8) {
            defer { handle.closeFile() }
            handle.seekToEndOfFile()
            handle.write(data)
        }
    }

    private func notify(_ snapshot: [InboxItem]) {
        DispatchQueue.main.async { [weak self] in
            self?.onChange?(snapshot)
        }
    }
}

// MARK: - Lightweight Git Summary Helper (Runs off-main)

enum GitSummaryHelper {
    /// Returns a compact diff/status summary for a repo or worktree directory (e.g., "3 files · +42 -8").
    static func quickSummary(at directory: String) -> String? {
        guard !directory.isEmpty, FileManager.default.fileExists(atPath: directory) else { return nil }
        guard let statusOut = runGit(["status", "--porcelain"], in: directory) else { return nil }
        let changedFiles = statusOut
            .split(separator: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !changedFiles.isEmpty else { return nil }

        let diffOut = runGit(["diff", "--shortstat"], in: directory)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !diffOut.isEmpty {
            return compactShortStat(diffOut, fallbackFileCount: changedFiles.count)
        }
        return changedFiles.count == 1 ? "1 file changed" : "\(changedFiles.count) files changed"
    }

    static func repoRoot(for directory: String) -> String? {
        guard !directory.isEmpty, FileManager.default.fileExists(atPath: directory) else { return nil }
        guard let out = runGit(["rev-parse", "--show-toplevel"], in: directory)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !out.isEmpty
        else { return nil }
        return out
    }

    static func runGit(_ args: [String], in directory: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = args
        process.currentDirectoryURL = URL(fileURLWithPath: directory)

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return nil
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func compactShortStat(_ shortStat: String, fallbackFileCount: Int) -> String {
        var files = fallbackFileCount
        var insertions = 0
        var deletions = 0

        for part in shortStat.split(separator: ",") {
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            let number = Int(trimmed.split(separator: " ").first ?? "") ?? 0
            if trimmed.contains("file") { files = max(files, number) }
            else if trimmed.contains("insertion") { insertions = number }
            else if trimmed.contains("deletion") { deletions = number }
        }

        var tokens: [String] = [files == 1 ? "1 file" : "\(files) files"]
        if insertions > 0 || deletions > 0 {
            tokens.append("+\(insertions) -\(deletions)")
        }
        return tokens.joined(separator: " · ")
    }
}
