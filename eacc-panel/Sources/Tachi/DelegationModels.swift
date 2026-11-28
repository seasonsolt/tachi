import Foundation

// MARK: - Delegation Skill & Task Models

enum DelegationSkill: String, CaseIterable, Codable, Sendable, Equatable {
    case auto
    case captureIdea = "capture_idea"
    case sidekickResearch = "sidekick_research"
    case backgroundDispatch = "background_dispatch"
    case housekeeping = "housekeeping"
    case ciWatcher = "ci_watcher"

    var label: String {
        switch self {
        case .auto: return "Auto"
        case .captureIdea: return "Capture"
        case .sidekickResearch: return "Research"
        case .backgroundDispatch: return "Dispatch"
        case .housekeeping: return "Wrap"
        case .ciWatcher: return "Watch"
        }
    }

    var badge: String {
        switch self {
        case .auto: return "AUTO"
        case .captureIdea: return "IDEA"
        case .sidekickResearch: return "RESEARCH"
        case .backgroundDispatch: return "DISPATCH"
        case .housekeeping: return "HOUSEKEEP"
        case .ciWatcher: return "WATCH"
        }
    }

    var icon: String {
        switch self {
        case .auto: return "wand.and.stars"
        case .captureIdea: return "bookmark"
        case .sidekickResearch: return "magnifyingglass"
        case .backgroundDispatch: return "bolt.horizontal"
        case .housekeeping: return "checklist"
        case .ciWatcher: return "eye"
        }
    }
}

enum DelegationTaskStatus: String, Codable, Sendable, Equatable {
    case queued
    case running
    case completed
    case failed
    case cancelled

    var isActive: Bool {
        self == .queued || self == .running
    }

    var label: String {
        switch self {
        case .queued: return "queued"
        case .running: return "running"
        case .completed: return "done"
        case .failed: return "failed"
        case .cancelled: return "cancelled"
        }
    }
}

struct DelegationTask: Identifiable, Codable, Sendable, Equatable {
    let id: String
    let prompt: String
    let requestedSkill: DelegationSkill
    let resolvedSkill: DelegationSkill
    let requestedEngine: DelegationEngine
    var resolvedEngine: DelegationEngine
    let projectPath: String
    let attachments: [String]
    var status: DelegationTaskStatus
    var worktreePath: String?
    var branchName: String?
    var diffStat: String?
    var outputSummary: String?
    var logPath: String?
    let createdAt: Date
    var startedAt: Date?
    var finishedAt: Date?

    var projectName: String {
        let name = (projectPath as NSString).lastPathComponent
        return name.isEmpty ? "General" : name
    }

    var compactPrompt: String {
        SessionProviderSupport.sanitizeTaskText(prompt, maxLength: 72) ?? prompt
    }
}

// MARK: - Intent Router (Slash Prefixes + Natural Language Heuristics)

struct RoutedDelegation: Equatable, Sendable {
    let skill: DelegationSkill
    let cleanedPrompt: String
}

enum DelegationIntentRouter {
    static func route(
        prompt rawPrompt: String,
        requestedSkill: DelegationSkill,
        attachments: [String] = []
    ) -> RoutedDelegation {
        let trimmed = rawPrompt.trimmingCharacters(in: .whitespacesAndNewlines)

        // 1. Explicit slash commands always win
        let prefixMap: [(prefix: String, skill: DelegationSkill)] = [
            ("/todo ", .captureIdea),
            ("/idea ", .captureIdea),
            ("/note ", .captureIdea),
            ("/research ", .sidekickResearch),
            ("/ask ", .sidekickResearch),
            ("/triage ", .sidekickResearch),
            ("/dispatch ", .backgroundDispatch),
            ("/fix ", .backgroundDispatch),
            ("/code ", .backgroundDispatch),
            ("/housekeep ", .housekeeping),
            ("/wrap ", .housekeeping),
            ("/pr ", .housekeeping),
            ("/commit ", .housekeeping),
            ("/watch ", .ciWatcher),
            ("/ci ", .ciWatcher),
            ("/build ", .ciWatcher),
        ]

        let lower = trimmed.lowercased()
        for entry in prefixMap {
            if lower.hasPrefix(entry.prefix) {
                let body = String(trimmed.dropFirst(entry.prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                return RoutedDelegation(skill: entry.skill, cleanedPrompt: body.isEmpty ? trimmed : body)
            }
            if lower == entry.prefix.trimmingCharacters(in: .whitespaces) {
                return RoutedDelegation(skill: entry.skill, cleanedPrompt: trimmed)
            }
        }

        // 2. Explicit skill pill chosen in the command bar
        if requestedSkill != .auto {
            return RoutedDelegation(skill: requestedSkill, cleanedPrompt: trimmed)
        }

        // 3. Natural language heuristics (CN + EN)
        let ciWatchSignals = [
            "盯一下", "盯住", "盯着", "监控", "看下 ci", "盯 ci", "github actions", "pr 状态", "构建状态",
            "watch ci", "watch pr", "watch build", "monitor ci", "monitor build",
        ]
        if ciWatchSignals.contains(where: { lower.contains($0) }) {
            return RoutedDelegation(skill: .ciWatcher, cleanedPrompt: trimmed)
        }

        let housekeepingSignals = [
            "收尾", "pr 描述", "pr描述", "写个 pr", "生成 pr", "commit message", "提交信息", "跑一遍测试",
            "跑测试并", "housekeep", "draft pr", "pr description", "commit draft", "wrap up",
        ]
        if housekeepingSignals.contains(where: { lower.contains($0) }) {
            return RoutedDelegation(skill: .housekeeping, cleanedPrompt: trimmed)
        }

        let captureSignals = [
            "记一下", "记下来", "备忘", "稍后", "以后再", "顺便记", "待办",
            "todo:", "remember to", "note:", "later:", "jot down",
        ]
        if captureSignals.contains(where: { lower.contains($0) }) {
            return RoutedDelegation(skill: .captureIdea, cleanedPrompt: trimmed)
        }

        let dispatchSignals = [
            "后台修", "后台改", "开个 worktree", "帮我修", "帮我改", "帮我加", "帮我写",
            "重构", "修复", "实现", "fix ", "refactor ", "implement ", "add ", "update ", "write a test",
        ]
        if dispatchSignals.contains(where: { lower.contains($0) }) {
            return RoutedDelegation(skill: .backgroundDispatch, cleanedPrompt: trimmed)
        }

        let researchSignals = [
            "查一下", "查下", "调研", "为什么", "怎么", "报错", "原因", "解释", "对比", "看看这个",
            "why ", "how ", "what ", "research ", "investigate ", "explain ", "error", "stack trace", "http://", "https://",
        ]
        if researchSignals.contains(where: { lower.contains($0) }) || trimmed.hasSuffix("?") || trimmed.hasSuffix("？") {
            return RoutedDelegation(skill: .sidekickResearch, cleanedPrompt: trimmed)
        }

        if !attachments.isEmpty {
            return RoutedDelegation(skill: .sidekickResearch, cleanedPrompt: trimmed)
        }

        return RoutedDelegation(skill: .sidekickResearch, cleanedPrompt: trimmed)
    }
}

// MARK: - Structured Draft & GitHub Actions Parsers (Pure & Unit-Testable)

struct HousekeepingDraft: Equatable, Sendable {
    let commitMessage: String?
    let prTitle: String?
    let prBody: String?
    let summary: String

    static func parse(from rawOutput: String, fallbackDiff: String?) -> HousekeepingDraft {
        var commitLines: [String] = []
        var prTitle: String?
        var prBodyLines: [String] = []
        var summaryLine: String?

        enum Section { case none, commit, prBody }
        var current: Section = .none

        for rawLine in rawOutput.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let upper = trimmed.uppercased()

            if upper.hasPrefix("COMMIT_MESSAGE:") {
                current = .commit
                let inline = String(trimmed.dropFirst("COMMIT_MESSAGE:".count)).trimmingCharacters(in: .whitespaces)
                if !inline.isEmpty { commitLines.append(inline) }
                continue
            }
            if upper.hasPrefix("PR_TITLE:") {
                current = .none
                let inline = String(trimmed.dropFirst("PR_TITLE:".count)).trimmingCharacters(in: .whitespaces)
                if !inline.isEmpty { prTitle = inline }
                continue
            }
            if upper.hasPrefix("PR_BODY:") {
                current = .prBody
                let inline = String(trimmed.dropFirst("PR_BODY:".count)).trimmingCharacters(in: .whitespaces)
                if !inline.isEmpty { prBodyLines.append(inline) }
                continue
            }
            if upper.hasPrefix("SUMMARY:") {
                current = .none
                let inline = String(trimmed.dropFirst("SUMMARY:".count)).trimmingCharacters(in: .whitespaces)
                if !inline.isEmpty { summaryLine = inline }
                continue
            }
            if upper.hasPrefix("GAPS:") {
                current = .none
                continue
            }

            switch current {
            case .commit:
                if !trimmed.isEmpty { commitLines.append(trimmed) }
            case .prBody:
                prBodyLines.append(line)
            case .none:
                break
            }
        }

        let commit = commitLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        let prBody = prBodyLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        let summary = summaryLine
            ?? (!commit.isEmpty ? commit.components(separatedBy: "\n").first! : nil)
            ?? fallbackDiff
            ?? "Housekeeping draft ready"

        return HousekeepingDraft(
            commitMessage: commit.isEmpty ? nil : commit,
            prTitle: prTitle,
            prBody: prBody.isEmpty ? nil : prBody,
            summary: SessionProviderSupport.sanitizeTaskText(summary, maxLength: 140) ?? summary
        )
    }
}

struct GitHubRunSnapshot: Equatable, Sendable {
    let databaseId: Int
    let name: String
    let status: String      // queued | in_progress | completed
    let conclusion: String? // success | failure | cancelled | skipped
    let url: String?

    var isCompleted: Bool { status.lowercased() == "completed" }
    var isSuccess: Bool { isCompleted && (conclusion?.lowercased() == "success" || conclusion?.lowercased() == "neutral" || conclusion?.lowercased() == "skipped") }
    var isFailure: Bool { isCompleted && !isSuccess }

    static func parseFirst(from data: Data) -> GitHubRunSnapshot? {
        guard let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let first = array.first,
              let id = (first["databaseId"] as? Int) ?? (first["databaseId"] as? NSNumber)?.intValue
        else { return nil }

        let name = (first["name"] as? String) ?? "GitHub Actions"
        let status = (first["status"] as? String) ?? "unknown"
        let conclusion = first["conclusion"] as? String
        let url = first["url"] as? String
        return GitHubRunSnapshot(databaseId: id, name: name, status: status, conclusion: conclusion, url: url)
    }
}
