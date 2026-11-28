import Foundation

// MARK: - Local CLI Discovery (Zero-Config: Claude Code / Codex / agy)

struct AvailableCLI: Equatable, Sendable {
    let engine: DelegationEngine
    let executablePath: String
}

enum CLIAvailabilityDetector {
    static func detectAll() -> [AvailableCLI] {
        var found: [AvailableCLI] = []
        if let path = resolveExecutable(for: .antigravity) {
            found.append(AvailableCLI(engine: .antigravity, executablePath: path))
        }
        if let path = resolveExecutable(for: .claude) {
            found.append(AvailableCLI(engine: .claude, executablePath: path))
        }
        if let path = resolveExecutable(for: .codex) {
            found.append(AvailableCLI(engine: .codex, executablePath: path))
        }
        return found
    }

    static func resolveExecutable(for engine: DelegationEngine) -> String? {
        let home = NSHomeDirectory()
        let candidates: [String]
        switch engine {
        case .claude:
            candidates = [
                "\(home)/.local/bin/claude",
                "/opt/homebrew/bin/claude",
                "/usr/local/bin/claude",
                "\(home)/.npm-global/bin/claude",
                "\(home)/.bun/bin/claude",
            ]
        case .codex:
            candidates = [
                "\(home)/.codex/packages/standalone/current/codex",
                "/opt/homebrew/bin/codex",
                "/usr/local/bin/codex",
                "\(home)/.bun/bin/codex",
                "/Applications/Codex.app/Contents/Resources/codex",
            ]
        case .antigravity:
            candidates = [
                "\(home)/.local/bin/agy",
                "/opt/homebrew/bin/agy",
                "/usr/local/bin/agy",
                "\(home)/.gemini/antigravity-cli/bin/agy",
            ]
        case .auto:
            return nil
        }

        let fm = FileManager.default
        for path in candidates where fm.isExecutableFile(atPath: path) {
            return path
        }

        // Also scan PATH entries
        let binaryName: String
        switch engine {
        case .claude: binaryName = "claude"
        case .codex: binaryName = "codex"
        case .antigravity: binaryName = "agy"
        case .auto: return nil
        }

        if let pathEnv = ProcessInfo.processInfo.environment["PATH"] {
            for dir in pathEnv.split(separator: ":") {
                let candidate = String(dir) + "/" + binaryName
                if fm.isExecutableFile(atPath: candidate) {
                    return candidate
                }
            }
        }
        return nil
    }

    static func pickEngine(requested: DelegationEngine) -> AvailableCLI? {
        if requested != .auto, let path = resolveExecutable(for: requested) {
            return AvailableCLI(engine: requested, executablePath: path)
        }
        return detectAll().first
    }

    static func runtimeEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let home = NSHomeDirectory()
        let additions = [
            "\(home)/.local/bin",
            "\(home)/.codex/packages/standalone/current",
            "\(home)/.gemini/antigravity-cli/bin",
            "\(home)/.bun/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin",
            "/usr/sbin",
            "/sbin",
        ]
        let existing = env["PATH"] ?? ""
        env["PATH"] = (additions + [existing]).filter { !$0.isEmpty }.joined(separator: ":")
        return env
    }
}

// MARK: - Isolated Git Worktree Sandbox (Safe by Default)

struct WorktreeAllocation: Equatable, Sendable {
    let repoRoot: String
    let worktreePath: String
    let branchName: String
}

enum GitWorktreeSandbox {
    static let worktreesRoot = NSHomeDirectory() + "/.eacc/worktrees"

    static func createIsolatedWorktree(
        for projectPath: String,
        prompt: String,
        taskId: String,
        baseDir: String = worktreesRoot
    ) -> WorktreeAllocation? {
        guard let repoRoot = GitSummaryHelper.repoRoot(for: projectPath) else {
            return nil
        }

        try? FileManager.default.createDirectory(atPath: baseDir, withIntermediateDirectories: true)

        let repoName = sanitizeSlug((repoRoot as NSString).lastPathComponent, maxLength: 18)
        let promptSlug = sanitizeSlug(prompt, maxLength: 20)
        let shortId = String(taskId.prefix(6)).lowercased()
        let branchName = "tachi/\(promptSlug)-\(shortId)"
        let worktreePath = "\(baseDir)/\(repoName)-\(promptSlug)-\(shortId)"

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["worktree", "add", "-b", branchName, worktreePath, "HEAD"]
        process.currentDirectoryURL = URL(fileURLWithPath: repoRoot)
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }

        guard process.terminationStatus == 0 else { return nil }
        return WorktreeAllocation(repoRoot: repoRoot, worktreePath: worktreePath, branchName: branchName)
    }

    static func removeWorktree(worktreePath: String, repoRoot: String?, branchName: String?) {
        if let repoRoot, FileManager.default.fileExists(atPath: repoRoot) {
            _ = GitSummaryHelper.runGit(["worktree", "remove", "--force", worktreePath], in: repoRoot)
            if let branchName, !branchName.isEmpty {
                _ = GitSummaryHelper.runGit(["branch", "-D", branchName], in: repoRoot)
            }
        } else {
            try? FileManager.default.removeItem(atPath: worktreePath)
        }
    }

    static func sanitizeSlug(_ raw: String, maxLength: Int) -> String {
        let allowed = CharacterSet.alphanumerics
        var scalars: [UnicodeScalar] = []
        var lastWasDash = false
        for scalar in raw.lowercased().unicodeScalars {
            if allowed.contains(scalar) && scalar.isASCII {
                scalars.append(scalar)
                lastWasDash = false
            } else if !lastWasDash && !scalars.isEmpty {
                scalars.append("-")
                lastWasDash = true
            }
            if scalars.count >= maxLength { break }
        }
        let result = String(String.UnicodeScalarView(scalars)).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return result.isEmpty ? "task" : result
    }
}

// MARK: - Local CLI Command Builder (Testable Pure Mapping)

struct CLICommandSpec: Equatable, Sendable {
    let executablePath: String
    let arguments: [String]
    let workingDirectory: String
}

enum DelegationCommandBuilder {
    static func build(
        cli: AvailableCLI,
        skill: DelegationSkill,
        prompt: String,
        workingDirectory: String,
        attachments: [String]
    ) -> CLICommandSpec {
        let fullPrompt = composePrompt(skill: skill, prompt: prompt, attachments: attachments)
        let isReadOnly = skill == .sidekickResearch || skill == .housekeeping || skill == .ciWatcher

        switch cli.engine {
        case .claude:
            var args = ["-p", fullPrompt, "--output-format", "text"]
            args.append(contentsOf: ["--permission-mode", isReadOnly ? "plan" : "acceptEdits"])
            return CLICommandSpec(executablePath: cli.executablePath, arguments: args, workingDirectory: workingDirectory)

        case .codex:
            var args = ["exec", "-C", workingDirectory, "-s", isReadOnly ? "read-only" : "workspace-write"]
            args.append(fullPrompt)
            return CLICommandSpec(executablePath: cli.executablePath, arguments: args, workingDirectory: workingDirectory)

        case .antigravity:
            let args = ["-p", fullPrompt, "--output-format", "text", "--mode", isReadOnly ? "plan" : "accept-edits"]
            return CLICommandSpec(executablePath: cli.executablePath, arguments: args, workingDirectory: workingDirectory)

        case .auto:
            return CLICommandSpec(executablePath: cli.executablePath, arguments: ["-p", fullPrompt], workingDirectory: workingDirectory)
        }
    }

    static func composePrompt(skill: DelegationSkill, prompt: String, attachments: [String]) -> String {
        var sections: [String] = []

        switch skill {
        case .sidekickResearch:
            sections.append(
                """
                [Tachi Sidekick Research — Read-Only]
                Answer concisely in the user's language with:
                1) Direct conclusion (1-2 sentences)
                2) Key evidence / root cause
                3) Suggested next action
                Do NOT modify any repository files.
                """
            )
        case .backgroundDispatch:
            sections.append(
                """
                [Tachi Background Dispatch — Isolated Worktree]
                Complete this task cleanly in the current isolated git worktree.
                Do NOT run git commit, git push, or open a PR. Leave changes unstaged/staged for human review.
                Finish with a concise summary of changed files and verification results.
                """
            )
        case .housekeeping:
            sections.append(
                """
                [Tachi Housekeeping — Draft-Only, Safe by Default]
                Inspect the current repository changes (git status / diff). Do NOT run git commit, git push, or modify source files.
                Respond using these exact section headers so Tachi can parse one-click actions:
                SUMMARY: <one concise sentence>
                COMMIT_MESSAGE:
                <conventional commit title>
                PR_TITLE: <concise PR title>
                PR_BODY:
                <concise markdown summary + verification checklist>
                GAPS: <any untested files or risky dirty state, or "None">
                """
            )
        case .ciWatcher:
            sections.append(
                """
                [Tachi Build/CI Failure Diagnosis — Read-Only]
                Analyze the attached build/CI failure log concisely in the user's language:
                1) Root cause (1 sentence)
                2) Exact failing step/file
                3) Concrete fix suggestion
                Do NOT edit files.
                """
            )
        case .captureIdea, .auto:
            break
        }

        if !attachments.isEmpty {
            let list = attachments.map { "- \($0)" }.joined(separator: "\n")
            sections.append("Attached context / files:\n\(list)")
        }

        sections.append("User request:\n\(prompt)")
        return sections.joined(separator: "\n\n")
    }

    /// Extracts an explicit local shell command when a CI/Build watch request targets a local command
    /// (e.g., `/watch swift build`, `watch pnpm test`, or backtick-wrapped `` `npm run build` ``).
    static func extractLocalWatchCommand(from prompt: String) -> String? {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if let firstTick = trimmed.firstIndex(of: "`") {
            let afterFirst = trimmed.index(after: firstTick)
            if let secondTick = trimmed[afterFirst...].firstIndex(of: "`") {
                let cmd = String(trimmed[afterFirst..<secondTick]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !cmd.isEmpty { return cmd }
            }
        }
        let knownPrefixes = ["swift ", "pnpm ", "npm ", "yarn ", "bun ", "cargo ", "pytest", "go test", "go build", "make ", "./"]
        let lower = trimmed.lowercased()
        for prefix in knownPrefixes where lower.hasPrefix(prefix) {
            return trimmed
        }
        return nil
    }
}

// MARK: - Background Delegation Manager (Queue + Cancellation + Persistence)

final class DelegationManager: @unchecked Sendable {
    static let shared = DelegationManager()

    private let baseDir: String
    private let historyPath: String
    private let logsDir: String
    private let maxConcurrent: Int
    private let inboxStore: InboxStore
    private let queue = DispatchQueue(label: "tachi.delegation.manager", qos: .utility)
    private let lock = NSLock()

    private var tasks: [DelegationTask] = []
    private var runningProcesses: [String: Process] = [:]
    private var runningCount = 0

    var onTasksChanged: (([DelegationTask]) -> Void)?

    init(
        baseDir: String = NSHomeDirectory() + "/.eacc/delegations",
        maxConcurrent: Int = 2,
        inboxStore: InboxStore = .shared
    ) {
        self.baseDir = baseDir
        self.historyPath = baseDir + "/history.json"
        self.logsDir = baseDir + "/logs"
        self.maxConcurrent = max(1, maxConcurrent)
        self.inboxStore = inboxStore
        self.tasks = Self.loadHistory(path: historyPath).map { task in
            // Any task that was "running" before an unexpected quit should not stay stuck forever.
            var copy = task
            if copy.status == .running || copy.status == .queued {
                copy.status = .cancelled
            }
            return copy
        }
    }

    func allTasks() -> [DelegationTask] {
        lock.lock()
        defer { lock.unlock() }
        return tasks
    }

    func activeTasks() -> [DelegationTask] {
        lock.lock()
        defer { lock.unlock() }
        return tasks.filter { $0.status.isActive }
    }

    @discardableResult
    func submit(
        prompt: String,
        requestedSkill: DelegationSkill = .auto,
        requestedEngine: DelegationEngine = TachiPreferences.shared.defaultDelegationEngine,
        projectPath: String,
        attachments: [String] = []
    ) -> DelegationTask {
        let routed = DelegationIntentRouter.route(
            prompt: prompt,
            requestedSkill: requestedSkill,
            attachments: attachments
        )
        let id = UUID().uuidString
        let logPath = "\(logsDir)/\(id).log"

        // Capture Idea is instant and requires no CLI execution.
        if routed.skill == .captureIdea {
            let now = Date()
            let task = DelegationTask(
                id: id,
                prompt: routed.cleanedPrompt,
                requestedSkill: requestedSkill,
                resolvedSkill: .captureIdea,
                requestedEngine: requestedEngine,
                resolvedEngine: .auto,
                projectPath: projectPath,
                attachments: attachments,
                status: .completed,
                worktreePath: nil,
                branchName: nil,
                diffStat: nil,
                outputSummary: "Saved to Inbox & daily log",
                logPath: nil,
                createdAt: now,
                startedAt: now,
                finishedAt: now
            )
            recordTask(task)
            inboxStore.upsert(
                InboxItem(
                    id: "delegation-\(id)",
                    kind: .capturedIdea,
                    title: SessionProviderSupport.sanitizeTaskText(routed.cleanedPrompt, maxLength: 84) ?? routed.cleanedPrompt,
                    summary: attachments.isEmpty ? "Captured idea" : "Captured with \(attachments.count) attachment(s)",
                    detail: attachments.isEmpty ? routed.cleanedPrompt : "\(routed.cleanedPrompt)\n\nAttachments:\n\(attachments.joined(separator: "\n"))",
                    projectPath: projectPath,
                    engineLabel: "Tachi",
                    status: .idea,
                    createdAt: now
                )
            )
            return task
        }

        let task = DelegationTask(
            id: id,
            prompt: routed.cleanedPrompt,
            requestedSkill: requestedSkill,
            resolvedSkill: routed.skill,
            requestedEngine: requestedEngine,
            resolvedEngine: requestedEngine,
            projectPath: projectPath,
            attachments: attachments,
            status: .queued,
            worktreePath: nil,
            branchName: nil,
            diffStat: nil,
            outputSummary: nil,
            logPath: logPath,
            createdAt: Date(),
            startedAt: nil,
            finishedAt: nil
        )
        recordTask(task)
        pumpQueue()
        return task
    }

    func cancel(taskId: String) {
        lock.lock()
        let process = runningProcesses.removeValue(forKey: taskId)
        if let idx = tasks.firstIndex(where: { $0.id == taskId }), tasks[idx].status.isActive {
            tasks[idx].status = .cancelled
            tasks[idx].finishedAt = Date()
            tasks[idx].outputSummary = "Cancelled by user"
        }
        let snapshot = tasks
        lock.unlock()

        if let process, process.isRunning {
            process.terminate()
        }
        persistHistory(snapshot)
        notify(snapshot)
        pumpQueue()
    }

    // MARK: - Execution Pipeline

    private func pumpQueue() {
        queue.async { [weak self] in
            guard let self else { return }
            while true {
                self.lock.lock()
                guard self.runningCount < self.maxConcurrent,
                      let idx = self.tasks.lastIndex(where: { $0.status == .queued })
                else {
                    self.lock.unlock()
                    return
                }
                self.runningCount += 1
                self.tasks[idx].status = .running
                self.tasks[idx].startedAt = Date()
                let task = self.tasks[idx]
                let snapshot = self.tasks
                self.lock.unlock()

                self.persistHistory(snapshot)
                self.notify(snapshot)

                DispatchQueue.global(qos: .userInitiated).async {
                    self.execute(task: task)
                }
            }
        }
    }

    private func execute(task: DelegationTask) {
        defer {
            lock.lock()
            runningCount = max(0, runningCount - 1)
            runningProcesses.removeValue(forKey: task.id)
            lock.unlock()
            pumpQueue()
        }

        try? FileManager.default.createDirectory(atPath: logsDir, withIntermediateDirectories: true)

        if task.resolvedSkill == .ciWatcher {
            executeCIOrBuildWatcher(task: task)
            return
        }

        guard let cli = CLIAvailabilityDetector.pickEngine(requested: task.requestedEngine) else {
            finishTask(
                id: task.id,
                resolvedEngine: task.requestedEngine,
                status: .failed,
                worktree: nil,
                diffStat: nil,
                summary: "No local CLI found (claude / codex / agy). Install or log in to one first.",
                fullOutput: nil
            )
            return
        }

        // Prepare working directory: isolated git worktree for backgroundDispatch, original path for research/housekeeping.
        var worktree: WorktreeAllocation? = nil
        var workingDir = FileManager.default.fileExists(atPath: task.projectPath)
            ? task.projectPath
            : NSHomeDirectory()

        if task.resolvedSkill == .backgroundDispatch {
            if let allocated = GitWorktreeSandbox.createIsolatedWorktree(
                for: workingDir,
                prompt: task.prompt,
                taskId: task.id
            ) {
                worktree = allocated
                workingDir = allocated.worktreePath
                updateWorktreeInfo(id: task.id, resolvedEngine: cli.engine, allocation: allocated)
            } else {
                finishTask(
                    id: task.id,
                    resolvedEngine: cli.engine,
                    status: .failed,
                    worktree: nil,
                    diffStat: nil,
                    summary: "Target directory is not a git repo — skipped direct edit to keep workspace safe.",
                    fullOutput: nil
                )
                return
            }
        } else {
            updateResolvedEngine(id: task.id, engine: cli.engine)
        }

        var extraAttachments = task.attachments
        var precomputedDiffStat: String? = nil
        if task.resolvedSkill == .housekeeping {
            precomputedDiffStat = GitSummaryHelper.quickSummary(at: workingDir)
            if let statusText = GitSummaryHelper.runGit(["status", "--short"], in: workingDir),
               !statusText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            {
                extraAttachments.append("git status --short:\n\(String(statusText.prefix(1500)))")
            }
            if let diffText = GitSummaryHelper.runGit(["diff", "--stat"], in: workingDir),
               !diffText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            {
                extraAttachments.append("git diff --stat:\n\(String(diffText.prefix(1500)))")
            }
        }

        let spec = DelegationCommandBuilder.build(
            cli: cli,
            skill: task.resolvedSkill,
            prompt: task.prompt,
            workingDirectory: workingDir,
            attachments: extraAttachments
        )

        let (succeeded, exitCode, stdout, stderr) = runProcess(taskId: task.id, spec: spec)
        if isCancelled(taskId: task.id) { return }

        let combined = [stdout, stderr]
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: "\n---\n")

        if let logPath = task.logPath {
            try? combined.write(toFile: logPath, atomically: true, encoding: .utf8)
        }

        let diffStat = worktree.flatMap { GitSummaryHelper.quickSummary(at: $0.worktreePath) } ?? precomputedDiffStat
        let summarySource = succeeded ? stdout : (stderr.isEmpty ? stdout : stderr)

        if task.resolvedSkill == .housekeeping && succeeded {
            let draft = HousekeepingDraft.parse(from: stdout, fallbackDiff: diffStat)
            finishTask(
                id: task.id,
                resolvedEngine: cli.engine,
                status: .completed,
                worktree: nil,
                diffStat: diffStat,
                summary: draft.summary,
                fullOutput: combined,
                draft: draft,
                externalURL: nil,
                silentOnSuccess: false
            )
            return
        }

        let summary = Self.extractBriefSummary(
            from: summarySource,
            fallback: succeeded ? "Completed" : "Exited with code \(exitCode)"
        )

        finishTask(
            id: task.id,
            resolvedEngine: cli.engine,
            status: succeeded ? .completed : .failed,
            worktree: worktree,
            diffStat: diffStat,
            summary: summary,
            fullOutput: combined
        )
    }

    // MARK: - Build / CI Watcher Execution

    private func executeCIOrBuildWatcher(task: DelegationTask) {
        let workingDir = FileManager.default.fileExists(atPath: task.projectPath)
            ? task.projectPath
            : NSHomeDirectory()

        if let localCmd = DelegationCommandBuilder.extractLocalWatchCommand(from: task.prompt) {
            updateProgressSummary(id: task.id, summary: "Running: \(localCmd)")
            let spec = CLICommandSpec(
                executablePath: "/bin/zsh",
                arguments: ["-lc", localCmd],
                workingDirectory: workingDir
            )
            let (ok, code, stdout, stderr) = runProcess(taskId: task.id, spec: spec)
            if isCancelled(taskId: task.id) { return }

            let combined = [stdout, stderr]
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .joined(separator: "\n---\n")
            if let logPath = task.logPath {
                try? combined.write(toFile: logPath, atomically: true, encoding: .utf8)
            }

            if ok {
                finishTask(
                    id: task.id,
                    resolvedEngine: .auto,
                    status: .completed,
                    worktree: nil,
                    diffStat: nil,
                    summary: "Build green · \(localCmd)",
                    fullOutput: combined,
                    silentOnSuccess: true
                )
            } else {
                let tailLog = String(combined.suffix(3000))
                let diagnosis = diagnoseFailureIfPossible(
                    task: task,
                    workingDir: workingDir,
                    failureContext: "Command `\(localCmd)` exited with code \(code):\n\(tailLog)"
                )
                finishTask(
                    id: task.id,
                    resolvedEngine: diagnosis.engine,
                    status: .failed,
                    worktree: nil,
                    diffStat: nil,
                    summary: diagnosis.summary,
                    fullOutput: "\(diagnosis.fullText)\n\n--- RAW LOG ---\n\(tailLog)"
                )
            }
            return
        }

        // GitHub Actions Watcher via local `gh` CLI
        guard let ghPath = resolveGHExecutable() else {
            finishTask(
                id: task.id,
                resolvedEngine: .auto,
                status: .failed,
                worktree: nil,
                diffStat: nil,
                summary: "GitHub CLI (`gh`) not found. Install `gh` or pass a local command like `/watch swift build`.",
                fullOutput: nil
            )
            return
        }

        let branch = GitSummaryHelper.runGit(["branch", "--show-current"], in: workingDir)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let maxPolls = 60 // up to 20 minutes @ 20s interval
        for attempt in 0..<maxPolls {
            if isCancelled(taskId: task.id) { return }

            var args = ["run", "list", "--limit", "1", "--json", "databaseId,name,status,conclusion,url"]
            if !branch.isEmpty {
                args.append(contentsOf: ["--branch", branch])
            }
            let spec = CLICommandSpec(executablePath: ghPath, arguments: args, workingDirectory: workingDir)
            let (ok, _, stdout, stderr) = runProcess(taskId: task.id, spec: spec)
            if isCancelled(taskId: task.id) { return }

            guard ok, let data = stdout.data(using: .utf8), let run = GitHubRunSnapshot.parseFirst(from: data) else {
                let reason = Self.extractBriefSummary(from: stderr.isEmpty ? stdout : stderr, fallback: "No GitHub Actions run found for this branch.")
                finishTask(
                    id: task.id,
                    resolvedEngine: .auto,
                    status: .failed,
                    worktree: nil,
                    diffStat: nil,
                    summary: reason,
                    fullOutput: stderr.isEmpty ? stdout : stderr
                )
                return
            }

            if run.isSuccess {
                finishTask(
                    id: task.id,
                    resolvedEngine: .auto,
                    status: .completed,
                    worktree: nil,
                    diffStat: nil,
                    summary: "CI green · \(run.name)",
                    fullOutput: "Workflow: \(run.name)\nStatus: \(run.conclusion ?? "success")\nURL: \(run.url ?? "-")",
                    externalURL: run.url,
                    silentOnSuccess: true
                )
                return
            }

            if run.isFailure {
                let logSpec = CLICommandSpec(
                    executablePath: ghPath,
                    arguments: ["run", "view", "\(run.databaseId)", "--log-failed"],
                    workingDirectory: workingDir
                )
                let (_, _, failOut, failErr) = runProcess(taskId: task.id, spec: logSpec)
                let rawLog = String((failOut.isEmpty ? failErr : failOut).suffix(3500))
                if let logPath = task.logPath {
                    try? rawLog.write(toFile: logPath, atomically: true, encoding: .utf8)
                }
                let diagnosis = diagnoseFailureIfPossible(
                    task: task,
                    workingDir: workingDir,
                    failureContext: "GitHub Actions workflow `\(run.name)` failed (\(run.conclusion ?? "failure")):\n\(rawLog)"
                )
                finishTask(
                    id: task.id,
                    resolvedEngine: diagnosis.engine,
                    status: .failed,
                    worktree: nil,
                    diffStat: nil,
                    summary: "CI failed (\(run.name)) · \(diagnosis.summary)",
                    fullOutput: "\(diagnosis.fullText)\n\n--- FAILED LOG ---\n\(rawLog)",
                    externalURL: run.url
                )
                return
            }

            updateProgressSummary(id: task.id, summary: "Watching CI: \(run.name) (\(run.status)) · poll \(attempt + 1)")
            Thread.sleep(forTimeInterval: 20)
        }

        finishTask(
            id: task.id,
            resolvedEngine: .auto,
            status: .failed,
            worktree: nil,
            diffStat: nil,
            summary: "CI watch timed out after 20 minutes.",
            fullOutput: nil
        )
    }

    private func diagnoseFailureIfPossible(
        task: DelegationTask,
        workingDir: String,
        failureContext: String
    ) -> (engine: DelegationEngine, summary: String, fullText: String) {
        if let cli = CLIAvailabilityDetector.pickEngine(requested: task.requestedEngine) {
            let spec = DelegationCommandBuilder.build(
                cli: cli,
                skill: .ciWatcher,
                prompt: failureContext,
                workingDirectory: workingDir,
                attachments: []
            )
            let (ok, _, stdout, _) = runProcess(taskId: task.id, spec: spec)
            if ok && !stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let brief = Self.extractBriefSummary(from: stdout, fallback: "Build/CI failed")
                return (cli.engine, brief, stdout)
            }
        }
        let fallback = Self.extractBriefSummary(from: failureContext, fallback: "Build/CI failed")
        return (.auto, fallback, failureContext)
    }

    private func runProcess(taskId: String, spec: CLICommandSpec) -> (succeeded: Bool, exitCode: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: spec.executablePath)
        process.arguments = spec.arguments
        process.currentDirectoryURL = URL(fileURLWithPath: spec.workingDirectory)
        process.environment = CLIAvailabilityDetector.runtimeEnvironment()

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice

        let cancelledBeforeStart = lock.withLock { () -> Bool in
            if tasks.first(where: { $0.id == taskId })?.status == .cancelled {
                return true
            }
            runningProcesses[taskId] = process
            return false
        }
        if cancelledBeforeStart {
            return (false, -1, "", "")
        }

        do {
            try process.run()
        } catch {
            return (false, -1, "", error.localizedDescription)
        }

        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        let stdout = String(data: outData, encoding: .utf8) ?? ""
        let stderr = String(data: errData, encoding: .utf8) ?? ""
        return (process.terminationStatus == 0, process.terminationStatus, stdout, stderr)
    }

    private func isCancelled(taskId: String) -> Bool {
        lock.withLock {
            tasks.first(where: { $0.id == taskId })?.status == .cancelled
        }
    }

    private func resolveGHExecutable() -> String? {
        let candidates = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/usr/bin/gh"]
        return candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) })
    }

    /// Tier 2 explicit human confirmation: commits staged/unstaged changes using a drafted message.
    func confirmCommit(for item: InboxItem, completion: @escaping @Sendable (Result<String, Error>) -> Void) {
        guard let message = item.draftCommitMessage?.trimmingCharacters(in: .whitespacesAndNewlines),
              !message.isEmpty
        else {
            completion(.failure(NSError(domain: "Tachi", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing commit message draft"])))
            return
        }
        let targetDir = item.worktreePath ?? item.projectPath
        DispatchQueue.global(qos: .userInitiated).async {
            guard GitSummaryHelper.runGit(["add", "-A"], in: targetDir) != nil,
                  let commitOut = GitSummaryHelper.runGit(["commit", "-m", message], in: targetDir)
            else {
                completion(.failure(NSError(domain: "Tachi", code: 2, userInfo: [NSLocalizedDescriptionKey: "git commit failed (check if working tree has changes)"])))
                return
            }
            let brief = Self.extractBriefSummary(from: commitOut, fallback: "Committed cleanly")
            self.inboxStore.dismiss(id: item.id)
            completion(.success(brief))
        }
    }

    /// Re-queues a prior delegation task (e.g., after fixing an environment issue or timeout).
    @discardableResult
    func retry(taskId rawId: String) -> DelegationTask? {
        let normalizedId = rawId.hasPrefix("delegation-")
            ? String(rawId.dropFirst("delegation-".count))
            : rawId
        let original = lock.withLock {
            tasks.first(where: { $0.id == normalizedId || $0.id == rawId })
        }
        guard let original else { return nil }
        return submit(
            prompt: original.prompt,
            requestedSkill: original.resolvedSkill,
            requestedEngine: original.requestedEngine,
            projectPath: original.projectPath,
            attachments: original.attachments
        )
    }

    /// Tier 2 explicit human confirmation: merges an isolated worktree branch back into the main repo's current branch
    /// only if the main working tree is clean, then removes the temporary worktree.
    func mergeWorktree(for item: InboxItem, completion: @escaping @Sendable (Result<String, Error>) -> Void) {
        guard let worktreePath = item.worktreePath,
              let branchName = item.branchName,
              !branchName.isEmpty
        else {
            completion(.failure(NSError(domain: "Tachi", code: 10, userInfo: [NSLocalizedDescriptionKey: "No isolated worktree branch attached"])))
            return
        }
        guard let repoRoot = GitSummaryHelper.repoRoot(for: item.projectPath) else {
            completion(.failure(NSError(domain: "Tachi", code: 11, userInfo: [NSLocalizedDescriptionKey: "Target git repository not found"])))
            return
        }

        DispatchQueue.global(qos: .userInitiated).async {
            // Never merge onto a dirty main working tree.
            let mainStatus = GitSummaryHelper.runGit(["status", "--porcelain"], in: repoRoot)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !mainStatus.isEmpty {
                completion(.failure(NSError(domain: "Tachi", code: 12, userInfo: [NSLocalizedDescriptionKey: "Main repo has uncommitted changes — commit or stash first"])))
                return
            }

            // Snapshot any uncommitted edits inside the isolated worktree onto its branch before merging.
            if FileManager.default.fileExists(atPath: worktreePath) {
                let wtStatus = GitSummaryHelper.runGit(["status", "--porcelain"], in: worktreePath)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !wtStatus.isEmpty {
                    let msg = "tachi: \(item.title)"
                    guard GitSummaryHelper.runGit(["add", "-A"], in: worktreePath) != nil,
                          GitSummaryHelper.runGit(["commit", "-m", msg], in: worktreePath) != nil
                    else {
                        completion(.failure(NSError(domain: "Tachi", code: 13, userInfo: [NSLocalizedDescriptionKey: "Could not commit worktree changes before merge"])))
                        return
                    }
                }
            }

            guard GitSummaryHelper.runGit(["merge", "--no-ff", branchName, "-m", "Merge \(branchName)"], in: repoRoot) != nil else {
                _ = GitSummaryHelper.runGit(["merge", "--abort"], in: repoRoot)
                completion(.failure(NSError(domain: "Tachi", code: 14, userInfo: [NSLocalizedDescriptionKey: "Merge conflict — aborted cleanly; open worktree to resolve"])))
                return
            }

            GitWorktreeSandbox.removeWorktree(
                worktreePath: worktreePath,
                repoRoot: repoRoot,
                branchName: branchName
            )
            self.inboxStore.dismiss(id: item.id)
            completion(.success("Merged \(branchName)"))
        }
    }

    private func finishTask(
        id: String,
        resolvedEngine: DelegationEngine,
        status: DelegationTaskStatus,
        worktree: WorktreeAllocation?,
        diffStat: String?,
        summary: String,
        fullOutput: String?,
        draft: HousekeepingDraft? = nil,
        externalURL: String? = nil,
        silentOnSuccess: Bool = false
    ) {
        lock.lock()
        guard let idx = tasks.firstIndex(where: { $0.id == id }) else {
            lock.unlock()
            return
        }
        tasks[idx].resolvedEngine = resolvedEngine
        tasks[idx].status = status
        tasks[idx].worktreePath = worktree?.worktreePath
        tasks[idx].branchName = worktree?.branchName
        tasks[idx].diffStat = diffStat
        tasks[idx].outputSummary = summary
        tasks[idx].finishedAt = Date()
        let completedTask = tasks[idx]
        let snapshot = tasks
        lock.unlock()

        persistHistory(snapshot)
        notify(snapshot)

        let inboxStatus: InboxItemStatus
        if status == .failed {
            inboxStatus = .failed
        } else if draft?.commitMessage != nil || draft?.prBody != nil {
            inboxStatus = .needsAction
        } else {
            inboxStatus = .readyForReview
        }

        let engineLabel = resolvedEngine == .auto ? "Tachi" : resolvedEngine.displayName
        inboxStore.upsert(
            InboxItem(
                id: "delegation-\(completedTask.id)",
                kind: .delegationResult,
                title: completedTask.compactPrompt,
                summary: summary,
                detail: fullOutput.map { String($0.prefix(6000)) },
                projectPath: completedTask.projectPath,
                engineLabel: engineLabel,
                status: inboxStatus,
                worktreePath: worktree?.worktreePath,
                branchName: worktree?.branchName,
                diffStat: diffStat,
                logPath: completedTask.logPath,
                draftCommitMessage: draft?.commitMessage,
                draftPRTitle: draft?.prTitle,
                draftPRBody: draft?.prBody,
                externalURL: externalURL,
                createdAt: completedTask.finishedAt ?? Date()
            )
        )

        if silentOnSuccess && status == .completed {
            // Calm Sentinel: green CI / build watch archives silently without interrupting flow.
            return
        }

        let prefs = TachiPreferences.shared
        NotificationManager.shared.notifyDelegationResult(
            id: completedTask.id,
            title: status == .completed
                ? "\(completedTask.resolvedSkill.label) ready · \(completedTask.projectName)"
                : "\(completedTask.resolvedSkill.label) failed · \(completedTask.projectName)",
            body: summary,
            failed: status == .failed,
            isFocusMode: prefs.focusModeEnabled,
            soundEnabled: prefs.soundEffectsEnabled
        )
    }

    private func updateProgressSummary(id: String, summary: String) {
        lock.lock()
        if let idx = tasks.firstIndex(where: { $0.id == id }) {
            tasks[idx].outputSummary = summary
        }
        let snapshot = tasks
        lock.unlock()
        notify(snapshot)
    }

    private func updateWorktreeInfo(id: String, resolvedEngine: DelegationEngine, allocation: WorktreeAllocation) {
        lock.lock()
        if let idx = tasks.firstIndex(where: { $0.id == id }) {
            tasks[idx].resolvedEngine = resolvedEngine
            tasks[idx].worktreePath = allocation.worktreePath
            tasks[idx].branchName = allocation.branchName
        }
        let snapshot = tasks
        lock.unlock()
        notify(snapshot)
    }

    private func updateResolvedEngine(id: String, engine: DelegationEngine) {
        lock.lock()
        if let idx = tasks.firstIndex(where: { $0.id == id }) {
            tasks[idx].resolvedEngine = engine
        }
        let snapshot = tasks
        lock.unlock()
        notify(snapshot)
    }

    private func recordTask(_ task: DelegationTask) {
        lock.lock()
        tasks.insert(task, at: 0)
        if tasks.count > 60 {
            tasks = Array(tasks.prefix(60))
        }
        let snapshot = tasks
        lock.unlock()
        persistHistory(snapshot)
        notify(snapshot)
    }

    private func persistHistory(_ snapshot: [DelegationTask]) {
        try? FileManager.default.createDirectory(atPath: baseDir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: URL(fileURLWithPath: historyPath), options: .atomic)
    }

    private static func loadHistory(path: String) -> [DelegationTask] {
        guard let data = FileManager.default.contents(atPath: path) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([DelegationTask].self, from: data)) ?? []
    }

    private func notify(_ snapshot: [DelegationTask]) {
        DispatchQueue.main.async { [weak self] in
            self?.onTasksChanged?(snapshot)
        }
    }

    static func extractBriefSummary(from output: String, fallback: String) -> String {
        let lines = output
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("```") }
        guard let first = lines.first else { return fallback }
        return SessionProviderSupport.sanitizeTaskText(first, maxLength: 140) ?? fallback
    }
}
