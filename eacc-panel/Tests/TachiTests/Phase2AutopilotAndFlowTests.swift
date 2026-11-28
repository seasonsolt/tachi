import XCTest
@testable import Tachi

final class Phase2AutopilotAndFlowTests: XCTestCase {
    func testIntentRouterCoversHousekeepingAndCIWatcher() {
        XCTAssertEqual(
            DelegationIntentRouter.route(prompt: "/wrap polish PR and commit", requestedSkill: .auto).skill,
            .housekeeping
        )
        XCTAssertEqual(
            DelegationIntentRouter.route(prompt: "帮我收尾写个 PR 描述和提交信息", requestedSkill: .auto).skill,
            .housekeeping
        )
        XCTAssertEqual(
            DelegationIntentRouter.route(prompt: "draft pr description for today's changes", requestedSkill: .auto).skill,
            .housekeeping
        )
        XCTAssertEqual(
            DelegationIntentRouter.route(prompt: "/watch swift build", requestedSkill: .auto),
            RoutedDelegation(skill: .ciWatcher, cleanedPrompt: "swift build")
        )
        XCTAssertEqual(
            DelegationIntentRouter.route(prompt: "帮我盯一下 GitHub Actions 构建状态", requestedSkill: .auto).skill,
            .ciWatcher
        )
        XCTAssertEqual(
            DelegationIntentRouter.route(prompt: "watch ci for current branch", requestedSkill: .auto).skill,
            .ciWatcher
        )
    }

    func testHousekeepingDraftParserExtractsStructuredSections() {
        let raw = """
        SUMMARY: Added native flow shield and budget autopilot guardrails
        COMMIT_MESSAGE:
        feat(tachi): add native flow shield and budget autopilot
        PR_TITLE: Add Flow Shield, Budget Autopilot, and Daily Digest
        PR_BODY:
        ## Summary
        - Procedural ambient audio + focus timer
        - Proactive budget and quota guardrails
        GAPS: None
        """

        let draft = HousekeepingDraft.parse(from: raw, fallbackDiff: "4 files · +120 -8")
        XCTAssertEqual(draft.summary, "Added native flow shield and budget autopilot guardrails")
        XCTAssertEqual(draft.commitMessage, "feat(tachi): add native flow shield and budget autopilot")
        XCTAssertEqual(draft.prTitle, "Add Flow Shield, Budget Autopilot, and Daily Digest")
        XCTAssertTrue(draft.prBody?.contains("Procedural ambient audio") == true)

        let unstructured = HousekeepingDraft.parse(from: "Looks good", fallbackDiff: "2 files · +10 -2")
        XCTAssertNil(unstructured.commitMessage)
        XCTAssertEqual(unstructured.summary, "2 files · +10 -2")
    }

    func testLocalWatchCommandExtractionAndReadOnlyEnforcement() {
        XCTAssertEqual(
            DelegationCommandBuilder.extractLocalWatchCommand(from: "swift build -c release"),
            "swift build -c release"
        )
        XCTAssertEqual(
            DelegationCommandBuilder.extractLocalWatchCommand(from: "帮我盯一下 `pnpm -F @eacc/client build` 过了没"),
            "pnpm -F @eacc/client build"
        )
        XCTAssertNil(
            DelegationCommandBuilder.extractLocalWatchCommand(from: "watch current GitHub Actions run")
        )

        let claudeSpec = DelegationCommandBuilder.build(
            cli: AvailableCLI(engine: .claude, executablePath: "/usr/local/bin/claude"),
            skill: .housekeeping,
            prompt: "wrap up",
            workingDirectory: "/tmp/repo",
            attachments: []
        )
        XCTAssertTrue(claudeSpec.arguments.contains("--permission-mode"))
        XCTAssertTrue(claudeSpec.arguments.contains("plan"))

        let codexSpec = DelegationCommandBuilder.build(
            cli: AvailableCLI(engine: .codex, executablePath: "/opt/homebrew/bin/codex"),
            skill: .ciWatcher,
            prompt: "diagnose failure",
            workingDirectory: "/tmp/repo",
            attachments: []
        )
        XCTAssertTrue(codexSpec.arguments.contains("read-only"))

        let agySpec = DelegationCommandBuilder.build(
            cli: AvailableCLI(engine: .antigravity, executablePath: "/usr/local/bin/agy"),
            skill: .housekeeping,
            prompt: "wrap up",
            workingDirectory: "/tmp/repo",
            attachments: []
        )
        XCTAssertTrue(agySpec.arguments.contains("--mode"))
        XCTAssertTrue(agySpec.arguments.contains("plan"))
    }

    func testGitHubRunSnapshotParsesStates() {
        let runningJSON = """
        [{"databaseId": 101, "name": "CI", "status": "in_progress", "conclusion": null, "url": "https://github.com/org/repo/actions/runs/101"}]
        """.data(using: .utf8)!
        let running = GitHubRunSnapshot.parseFirst(from: runningJSON)
        XCTAssertEqual(running?.databaseId, 101)
        XCTAssertEqual(running?.isCompleted, false)
        XCTAssertEqual(running?.isSuccess, false)
        XCTAssertEqual(running?.isFailure, false)

        let successJSON = """
        [{"databaseId": 102, "name": "CI", "status": "completed", "conclusion": "success", "url": "https://github.com/org/repo/actions/runs/102"}]
        """.data(using: .utf8)!
        let success = GitHubRunSnapshot.parseFirst(from: successJSON)
        XCTAssertEqual(success?.isSuccess, true)
        XCTAssertEqual(success?.isFailure, false)

        let failedJSON = """
        [{"databaseId": 103, "name": "Build", "status": "completed", "conclusion": "failure", "url": "https://github.com/org/repo/actions/runs/103"}]
        """.data(using: .utf8)!
        let failed = GitHubRunSnapshot.parseFirst(from: failedJSON)
        XCTAssertEqual(failed?.isFailure, true)
        XCTAssertEqual(failed?.isSuccess, false)
    }

    func testFocusTimerStateMachineAndWirePayload() throws {
        var timer = FocusTimerState(durationMinutes: 25)
        XCTAssertEqual(timer.formattedRemaining, "25:00")
        XCTAssertFalse(timer.isRunning)

        timer.start(minutes: 5)
        XCTAssertTrue(timer.isRunning)
        XCTAssertEqual(timer.remainingSeconds, 300)

        timer.recordBatchedDelivery()
        timer.recordBatchedDelivery()
        XCTAssertEqual(timer.batchedInboxCount, 2)

        timer.remainingSeconds = 2
        XCTAssertFalse(timer.tick())
        XCTAssertEqual(timer.remainingSeconds, 1)
        XCTAssertTrue(timer.tick())
        XCTAssertEqual(timer.remainingSeconds, 0)
        XCTAssertFalse(timer.isRunning)

        timer.reset(minutes: 50)
        XCTAssertEqual(timer.formattedRemaining, "50:00")
        XCTAssertEqual(timer.batchedInboxCount, 0)

        let wireData = EACCWSMessage.focusState(
            EACCFocusState(active: true, running: true, durationMinutes: 25, remainingSeconds: 1200)
        ).jsonData()
        let json = try XCTUnwrap(wireData.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        XCTAssertEqual(json["type"] as? String, "focus_state")
        let focus = try XCTUnwrap(json["focus"] as? [String: Any])
        XCTAssertEqual(focus["running"] as? Bool, true)
        XCTAssertEqual(focus["durationMinutes"] as? Int, 25)
        XCTAssertEqual(focus["remainingSeconds"] as? Int, 1200)
    }

    func testBudgetAutopilotDetectsCapSpikeQuotaAndExpiringResetCredit() {
        let autopilot = BudgetAutopilot()
        let t0 = Date(timeIntervalSince1970: 1_760_000_000)

        // Seed baseline spend ($10)
        let baselineUsage = ClaudeUsageSnapshot(today: ClaudeUsageWindow(costUSD: 10.0, totalTokens: 100_000))
        let initial = autopilot.evaluate(
            claudeUsage: baselineUsage,
            codexQuota: nil,
            hasErrorLoop: false,
            dailyBudgetLimitUSD: 25.0,
            now: t0
        )
        XCTAssertTrue(initial.isEmpty)

        // 2 minutes later: +$6 spend alongside error loop (> $5 threshold) + crosses $15 cap + low Codex quota + expiring credit
        let spikeUsage = ClaudeUsageSnapshot(today: ClaudeUsageWindow(costUSD: 16.0, totalTokens: 250_000))
        let codex = CodexRateLimitSnapshot(
            limitName: "Codex",
            windows: [
                CodexRateLimitWindow(kind: .primary, usedPercent: 96.0, windowMinutes: 300, resetsAt: t0.addingTimeInterval(3600)),
            ],
            resetCreditCount: 1,
            resetCredits: [
                CodexResetCredit(status: "available", expiresAt: t0.addingTimeInterval(6 * 3600)),
            ]
        )

        let alerts = autopilot.evaluate(
            claudeUsage: spikeUsage,
            codexQuota: codex,
            hasErrorLoop: true,
            dailyBudgetLimitUSD: 15.0,
            now: t0.addingTimeInterval(120)
        )

        XCTAssertTrue(alerts.contains(where: { $0.id.hasPrefix("budget-cap-") }))
        XCTAssertTrue(alerts.contains(where: { $0.id.hasPrefix("spend-spike-") && $0.urgent }))
        XCTAssertTrue(alerts.contains(where: { $0.id.hasPrefix("codex-low-") && $0.urgent }))
        XCTAssertTrue(alerts.contains(where: { $0.id.hasPrefix("codex-reset-expiring-") }))

        // Second evaluation at the same moment should dedup and emit nothing new
        let duplicate = autopilot.evaluate(
            claudeUsage: spikeUsage,
            codexQuota: codex,
            hasErrorLoop: true,
            dailyBudgetLimitUSD: 15.0,
            now: t0.addingTimeInterval(125)
        )
        XCTAssertTrue(duplicate.isEmpty)
    }

    func testDailyDigestBuilderProducesStructuredMarkdown() {
        let now = Date()
        let items = [
            InboxItem(
                id: "1",
                kind: .delegationResult,
                title: "Add Focus Timer",
                summary: "Implemented timer",
                projectPath: "/Users/dev/tachi",
                engineLabel: "Claude Code",
                status: .readyForReview,
                diffStat: "2 files · +45 -3",
                createdAt: now
            ),
            InboxItem(
                id: "2",
                kind: .capturedIdea,
                title: "Add keyboard cheat sheet",
                summary: "Captured idea",
                projectPath: "/Users/dev/tachi",
                engineLabel: "Tachi",
                status: .idea,
                createdAt: now
            ),
        ]
        let usage = ClaudeUsageSnapshot(today: ClaudeUsageWindow(costUSD: 4.25, totalTokens: 120_000))
        let digest = DailyDigestBuilder.build(
            inboxItems: items,
            sessions: [],
            claudeUsage: usage,
            codexQuota: nil,
            now: now
        )

        XCTAssertEqual(digest.deliveredCount, 1)
        XCTAssertEqual(digest.ideasCount, 1)
        XCTAssertEqual(digest.projectsTouched, ["tachi"])
        XCTAssertTrue(digest.markdownReport.contains("# Daily Vibe Digest"))
        XCTAssertTrue(digest.markdownReport.contains("Add Focus Timer"))
        XCTAssertTrue(digest.markdownReport.contains("Add keyboard cheat sheet"))
    }

    func testConfirmCommitCommitsDraftAndDismissesInboxItem() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let repoDir = tempDir.appendingPathComponent("repo", isDirectory: true)
        try FileManager.default.createDirectory(at: repoDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        _ = GitSummaryHelper.runGit(["init"], in: repoDir.path)
        _ = GitSummaryHelper.runGit(["config", "user.email", "tachi@local"], in: repoDir.path)
        _ = GitSummaryHelper.runGit(["config", "user.name", "Tachi"], in: repoDir.path)
        try "v1\n".write(to: repoDir.appendingPathComponent("note.txt"), atomically: true, encoding: .utf8)
        _ = GitSummaryHelper.runGit(["add", "."], in: repoDir.path)
        _ = GitSummaryHelper.runGit(["commit", "-m", "initial"], in: repoDir.path)

        try "v1\nv2\n".write(to: repoDir.appendingPathComponent("note.txt"), atomically: true, encoding: .utf8)

        let store = InboxStore(baseDir: tempDir.appendingPathComponent("inbox").path)
        let manager = DelegationManager(
            baseDir: tempDir.appendingPathComponent("delegations").path,
            maxConcurrent: 1,
            inboxStore: store
        )
        let item = InboxItem(
            id: "hk-1",
            kind: .delegationResult,
            title: "Wrap up note update",
            summary: "1 file · +1 -0",
            projectPath: repoDir.path,
            engineLabel: "Claude Code",
            status: .needsAction,
            draftCommitMessage: "chore: update note to v2"
        )
        store.upsert(item)

        let exp = expectation(description: "confirmCommit completes")
        let resultBox = SendableResultBox<Result<String, Error>>()
        manager.confirmCommit(for: item) { result in
            resultBox.set(result)
            exp.fulfill()
        }
        wait(for: [exp], timeout: 5.0)

        let commitResult = resultBox.get()
        if case .success = commitResult {
            let headSubject = GitSummaryHelper.runGit(["log", "-1", "--pretty=%s"], in: repoDir.path)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            XCTAssertEqual(headSubject, "chore: update note to v2")
            XCTAssertTrue(store.activeItems().isEmpty)
        } else {
            XCTFail("Expected confirmCommit to succeed, got \(String(describing: commitResult))")
        }
    }

    func testPhase3FocusSlashHotkeySmartJumpAndWorktreeMerge() throws {
        // 1. /focus slash command parser
        XCTAssertEqual(FocusSlashCommand.parse("/focus"), .start(minutes: nil))
        XCTAssertEqual(FocusSlashCommand.parse("/focus 50m"), .start(minutes: 50))
        XCTAssertEqual(FocusSlashCommand.parse("/focus pause"), .pause)
        XCTAssertEqual(FocusSlashCommand.parse("/focus stop"), .stop)
        XCTAssertNil(FocusSlashCommand.parse("/todo focus on tests"))

        // 2. GlobalHotkeyPreset bindings
        XCTAssertNotNil(GlobalHotkeyManager.carbonBinding(for: .optionSpace))
        XCTAssertNotNil(GlobalHotkeyManager.carbonBinding(for: .shiftCommandD))
        XCTAssertNil(GlobalHotkeyManager.carbonBinding(for: .disabled))

        // 3. Smart Jump AppleScript builders
        let itermScript = SessionLauncher.buildFocusAppleScript(
            bundleIdentifier: "com.googlecode.iterm2",
            tty: "/dev/ttys004",
            projectName: "loach"
        )
        XCTAssertTrue(itermScript?.contains("/dev/ttys004") == true)
        XCTAssertTrue(itermScript?.contains("loach") == true)

        let terminalScript = SessionLauncher.buildFocusAppleScript(
            bundleIdentifier: "com.apple.Terminal",
            tty: "/dev/ttys009",
            projectName: "tachi"
        )
        XCTAssertTrue(terminalScript?.contains("Terminal") == true)
        XCTAssertNil(SessionLauncher.buildFocusAppleScript(bundleIdentifier: "com.mitchellh.ghostty", tty: nil, projectName: "tachi"))

        // 4. Tier-2 worktree merge in a real temp git repo
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let repoDir = tempDir.appendingPathComponent("repo", isDirectory: true)
        let wtDir = tempDir.appendingPathComponent("wt", isDirectory: true)
        try FileManager.default.createDirectory(at: repoDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        _ = GitSummaryHelper.runGit(["init"], in: repoDir.path)
        _ = GitSummaryHelper.runGit(["config", "user.email", "tachi@local"], in: repoDir.path)
        _ = GitSummaryHelper.runGit(["config", "user.name", "Tachi"], in: repoDir.path)
        try "base\n".write(to: repoDir.appendingPathComponent("app.txt"), atomically: true, encoding: .utf8)
        _ = GitSummaryHelper.runGit(["add", "."], in: repoDir.path)
        _ = GitSummaryHelper.runGit(["commit", "-m", "base"], in: repoDir.path)

        let alloc = try XCTUnwrap(
            GitWorktreeSandbox.createIsolatedWorktree(for: repoDir.path, prompt: "Add feature", taskId: "abcdef12", baseDir: wtDir.path)
        )
        try "base\nfeature\n".write(to: URL(fileURLWithPath: alloc.worktreePath).appendingPathComponent("app.txt"), atomically: true, encoding: .utf8)

        let store = InboxStore(baseDir: tempDir.appendingPathComponent("inbox").path)
        let manager = DelegationManager(baseDir: tempDir.appendingPathComponent("delegations").path, maxConcurrent: 1, inboxStore: store)
        let item = InboxItem(
            id: "wt-merge",
            kind: .delegationResult,
            title: "Add feature",
            summary: "1 file · +1 -0",
            projectPath: repoDir.path,
            engineLabel: "Codex CLI",
            status: .readyForReview,
            worktreePath: alloc.worktreePath,
            branchName: alloc.branchName
        )
        store.upsert(item)

        let exp = expectation(description: "mergeWorktree completes")
        let mergeBox = SendableResultBox<Result<String, Error>>()
        manager.mergeWorktree(for: item) { result in
            mergeBox.set(result)
            exp.fulfill()
        }
        wait(for: [exp], timeout: 5.0)

        if case .success = mergeBox.get() {
            let mergedContent = try String(contentsOf: repoDir.appendingPathComponent("app.txt"), encoding: .utf8)
            XCTAssertTrue(mergedContent.contains("feature"))
            XCTAssertFalse(FileManager.default.fileExists(atPath: alloc.worktreePath))
            XCTAssertTrue(store.activeItems().isEmpty)
        } else {
            XCTFail("Expected mergeWorktree to succeed, got \(String(describing: mergeBox.get()))")
        }
    }
}

private final class SendableResultBox<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: T?

    func set(_ newValue: T) {
        lock.withLock { value = newValue }
    }

    func get() -> T? {
        lock.withLock { value }
    }
}
