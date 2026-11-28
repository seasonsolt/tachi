import XCTest
@testable import Tachi

final class SentinelAndDelegationTests: XCTestCase {
    // MARK: - Antigravity Provider

    func testAntigravityProviderReadsSQLiteAndCachesSnapshot() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbURL = tempDir.appendingPathComponent("conversation_summaries.db")
        try runSQLite(
            database: dbURL.path,
            sql: """
            create table conversation_summaries (
              conversation_id text primary key,
              title text not null default '',
              preview text not null default '',
              status text not null default '',
              not_fully_idle numeric not null default 0,
              killed numeric not null default 0,
              last_modified_time datetime not null,
              workspace_uris text not null,
              parent_conversation_id text not null default '',
              nesting_depth integer not null default 0
            );
            insert into conversation_summaries values (
              'agy-main',
              'Polish Tachi v2',
              'Implementing delegation runner',
              'CASCADE_RUN_STATUS_RUNNING',
              1,
              0,
              '2026-11-28 01:00:00.000000+00:00',
              '["file:///Users/dev/tachi"]',
              '',
              0
            );
            insert into conversation_summaries values (
              'agy-subagent',
              'Child subagent',
              'Should be filtered out',
              'CASCADE_RUN_STATUS_RUNNING',
              1,
              0,
              '2026-11-28 01:00:00.000000+00:00',
              '["file:///Users/dev/tachi"]',
              'agy-main',
              1
            );
            insert into conversation_summaries values (
              'agy-temp',
              'Temp dir',
              'Should ignore ephemeral folder',
              'CASCADE_RUN_STATUS_IDLE',
              0,
              0,
              '2026-11-28 01:00:00.000000+00:00',
              '["file:///private/var/folders/jc/tmp123"]',
              '',
              0
            );
            """
        )

        let now = try XCTUnwrap(SessionProviderSupport.parseISO("2026-11-28T01:00:10Z"))
        let provider = AntigravitySessionProvider(
            databasePath: dbURL.path,
            historyPath: tempDir.appendingPathComponent("history.jsonl").path
        )

        let first = provider.scanSessions(now: now)
        XCTAssertEqual(first.sessions.count, 1)
        let session = try XCTUnwrap(first.sessions.first)
        XCTAssertEqual(session.id, "agy-main")
        XCTAssertEqual(session.tool, .antigravity)
        XCTAssertEqual(session.projectPath, "/Users/dev/tachi")
        XCTAssertEqual(session.taskTitle, "Polish Tachi v2")
        XCTAssertEqual(session.status, .working)
        XCTAssertEqual(session.pulse, .hot)

        let second = provider.scanSessions(now: now.addingTimeInterval(5))
        XCTAssertEqual(second.cacheHits["antigravity"], 1)
        XCTAssertEqual(second.sessions.map(\.id), ["agy-main"])
    }

    // MARK: - Semantic Attention Detection

    func testClaudeAttentionDetectsPendingToolApprovalAndErrorLoop() {
        let now = Date(timeIntervalSince1970: 1_000)

        let approvalEntries: [[String: Any]] = [
            [
                "type": "assistant",
                "timestamp": "1970-01-01T00:16:10Z",
                "message": [
                    "role": "assistant",
                    "content": [
                        ["type": "tool_use", "name": "Bash", "input": ["command": "rm -rf build"]]
                    ]
                ]
            ]
        ]
        let approval = SessionAttentionAnalyzer.analyzeClaude(
            recentEntries: approvalEntries,
            status: .working,
            signal: .tooling,
            lastActivity: now.addingTimeInterval(-30),
            now: now
        )
        XCTAssertEqual(approval.attention, .approvalNeeded)
        XCTAssertTrue(approval.liveStatusLine?.contains("Awaiting approval") == true)

        let errorLoopEntries: [[String: Any]] = [
            [
                "type": "user",
                "message": ["content": [["type": "tool_result", "is_error": true, "content": "swift build failed"]]]
            ],
            [
                "type": "user",
                "message": ["content": [["type": "tool_result", "is_error": true, "content": "error: missing symbol"]]]
            ]
        ]
        let loop = SessionAttentionAnalyzer.analyzeClaude(
            recentEntries: errorLoopEntries,
            status: .working,
            signal: .tooling,
            lastActivity: now.addingTimeInterval(-5),
            now: now
        )
        XCTAssertEqual(loop.attention, .errorLoop)
        XCTAssertTrue(loop.liveStatusLine?.contains("Repeated errors") == true)
    }

    func testClaudeAttentionDetectsClarifyingQuestion() {
        let now = Date(timeIntervalSince1970: 1_000)
        let entries: [[String: Any]] = [
            [
                "type": "assistant",
                "message": [
                    "role": "assistant",
                    "content": [
                        ["type": "text", "text": "I can migrate either SQLite or JSON.\nWhich storage backend do you prefer?"]
                    ]
                ]
            ]
        ]

        let insight = SessionAttentionAnalyzer.analyzeClaude(
            recentEntries: entries,
            status: .waitingForInput,
            signal: .awaitingUser,
            lastActivity: now.addingTimeInterval(-25),
            now: now
        )
        XCTAssertEqual(insight.attention, .questionAsked)
        XCTAssertTrue(insight.liveStatusLine?.contains("Which storage backend do you prefer?") == true)
    }

    // MARK: - Incremental Claude Usage File Cache

    func testClaudeUsageFileCacheReusesUnchangedTranscriptFiles() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let now = Date()
        let iso = ISO8601DateFormatter().string(from: now)
        let line = """
        {"type":"assistant","timestamp":"\(iso)","message":{"id":"msg_cache_1","model":"claude-sonnet-4-6","usage":{"input_tokens":1000,"output_tokens":500,"cache_creation_input_tokens":0,"cache_read_input_tokens":0}}}
        """
        let fileURL = tempDir.appendingPathComponent("session.jsonl")
        try line.write(to: fileURL, atomically: true, encoding: .utf8)

        let cache = ClaudeUsageFileCache()
        let first = ClaudeUsageAggregator.snapshot(projectsDir: tempDir.path, now: now, cache: cache)
        XCTAssertEqual(first.today.totalTokens, 1500)
        XCTAssertEqual(cache.lastScanCacheMisses, 1)
        XCTAssertEqual(cache.lastScanCacheHits, 0)

        let second = ClaudeUsageAggregator.snapshot(projectsDir: tempDir.path, now: now, cache: cache)
        XCTAssertEqual(second.today.totalTokens, 1500)
        XCTAssertEqual(cache.lastScanCacheHits, 1)
        XCTAssertEqual(cache.lastScanCacheMisses, 0)
    }

    // MARK: - Persistent Inbox & Local Daily Memory

    func testInboxStorePersistsUpsertsDismissesAndLogsDailyMemory() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = InboxStore(baseDir: tempDir.path)
        let item = InboxItem(
            id: "inbox-1",
            kind: .delegationResult,
            title: "Investigate notarization code 3",
            summary: "Developer ID cert missing hardened runtime",
            projectPath: "/tmp/tachi",
            engineLabel: "Antigravity (agy)",
            status: .readyForReview,
            diffStat: "2 files · +14 -3"
        )
        store.upsert(item)

        XCTAssertEqual(store.activeItems().count, 1)

        // Reload from disk to confirm persistence
        let reloaded = InboxStore(baseDir: tempDir.path)
        XCTAssertEqual(reloaded.activeItems().first?.id, "inbox-1")
        XCTAssertEqual(reloaded.activeItems().first?.diffStat, "2 files · +14 -3")

        reloaded.dismiss(id: "inbox-1")
        XCTAssertTrue(reloaded.activeItems().isEmpty)

        // Verify local daily markdown memory file exists
        let dailyDir = tempDir.appendingPathComponent("memory/daily").path
        let files = try FileManager.default.contentsOfDirectory(atPath: dailyDir)
        XCTAssertTrue(files.contains(where: { $0.hasSuffix(".md") }))
    }

    // MARK: - Delegation Router & CLI Command Builder

    func testDelegationIntentRouterHandlesSlashAndNaturalLanguage() {
        let todo = DelegationIntentRouter.route(prompt: "/todo fix footer alignment", requestedSkill: .auto)
        XCTAssertEqual(todo.skill, .captureIdea)
        XCTAssertEqual(todo.cleanedPrompt, "fix footer alignment")

        let cnCapture = DelegationIntentRouter.route(prompt: "记一下明天把暗色边框调淡", requestedSkill: .auto)
        XCTAssertEqual(cnCapture.skill, .captureIdea)

        let cnResearch = DelegationIntentRouter.route(prompt: "查一下 macOS 15 公证报错原因", requestedSkill: .auto)
        XCTAssertEqual(cnResearch.skill, .sidekickResearch)

        let cnDispatch = DelegationIntentRouter.route(prompt: "后台修一下宠物拖拽边界问题", requestedSkill: .auto)
        XCTAssertEqual(cnDispatch.skill, .backgroundDispatch)

        let attachmentDefault = DelegationIntentRouter.route(
            prompt: "看看这个",
            requestedSkill: .auto,
            attachments: ["/tmp/crash.log"]
        )
        XCTAssertEqual(attachmentDefault.skill, .sidekickResearch)
    }

    func testDelegationCommandBuilderEnforcesReadOnlyForResearchAndWorktreeForDispatch() {
        let claude = AvailableCLI(engine: .claude, executablePath: "/usr/local/bin/claude")
        let researchCmd = DelegationCommandBuilder.build(
            cli: claude,
            skill: .sidekickResearch,
            prompt: "Why does build fail?",
            workingDirectory: "/tmp/repo",
            attachments: []
        )
        XCTAssertTrue(researchCmd.arguments.contains("plan"))

        let codex = AvailableCLI(engine: .codex, executablePath: "/opt/homebrew/bin/codex")
        let dispatchCmd = DelegationCommandBuilder.build(
            cli: codex,
            skill: .backgroundDispatch,
            prompt: "Fix typo",
            workingDirectory: "/tmp/worktree",
            attachments: []
        )
        XCTAssertTrue(dispatchCmd.arguments.contains("workspace-write"))

        let agy = AvailableCLI(engine: .antigravity, executablePath: "/Users/dev/.local/bin/agy")
        let agyReadOnly = DelegationCommandBuilder.build(
            cli: agy,
            skill: .sidekickResearch,
            prompt: "Explain error",
            workingDirectory: "/tmp/repo",
            attachments: []
        )
        XCTAssertTrue(agyReadOnly.arguments.contains("--mode"))
        XCTAssertTrue(agyReadOnly.arguments.contains("plan"))
    }

    // MARK: - Isolated Git Worktree Sandbox

    func testGitWorktreeSandboxCreatesAndCleansIsolatedWorktree() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let repoDir = tempDir.appendingPathComponent("repo", isDirectory: true)
        let worktreesDir = tempDir.appendingPathComponent("worktrees", isDirectory: true)
        try FileManager.default.createDirectory(at: repoDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        XCTAssertNotNil(GitSummaryHelper.runGit(["init"], in: repoDir.path))
        XCTAssertNotNil(GitSummaryHelper.runGit(["config", "user.email", "test@tachi.local"], in: repoDir.path))
        XCTAssertNotNil(GitSummaryHelper.runGit(["config", "user.name", "Tachi Test"], in: repoDir.path))
        try "hello\n".write(to: repoDir.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
        XCTAssertNotNil(GitSummaryHelper.runGit(["add", "."], in: repoDir.path))
        XCTAssertNotNil(GitSummaryHelper.runGit(["commit", "-m", "init"], in: repoDir.path))

        let allocation = try XCTUnwrap(
            GitWorktreeSandbox.createIsolatedWorktree(
                for: repoDir.path,
                prompt: "Fix pet placement",
                taskId: "abcdef123456",
                baseDir: worktreesDir.path
            )
        )

        XCTAssertTrue(FileManager.default.fileExists(atPath: allocation.worktreePath))
        XCTAssertTrue(allocation.branchName.hasPrefix("tachi/"))

        try "hello\nworld\n".write(
            to: URL(fileURLWithPath: allocation.worktreePath).appendingPathComponent("README.md"),
            atomically: true,
            encoding: .utf8
        )
        let summary = GitSummaryHelper.quickSummary(at: allocation.worktreePath)
        XCTAssertEqual(summary, "1 file · +1 -0")

        // Main repo stays 100% clean
        XCTAssertNil(GitSummaryHelper.quickSummary(at: repoDir.path))

        GitWorktreeSandbox.removeWorktree(
            worktreePath: allocation.worktreePath,
            repoRoot: allocation.repoRoot,
            branchName: allocation.branchName
        )
        XCTAssertFalse(FileManager.default.fileExists(atPath: allocation.worktreePath))
    }

    func testFloatingPetRestoredFrameClampsToVisibleScreen() {
        let visible = CGRect(x: 0, y: 38, width: 1440, height: 862)
        let restored = FloatingPetWindowPlacement.restoredFrame(
            savedOrigin: CGPoint(x: 3000, y: -50),
            size: CGSize(width: 168, height: 172),
            visibleFrame: visible
        )
        XCTAssertEqual(restored.origin.x, 1272)
        XCTAssertEqual(restored.origin.y, 38)
    }
}

private func runSQLite(database: String, sql: String) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
    process.arguments = [database, sql]
    let errPipe = Pipe()
    process.standardError = errPipe
    try process.run()
    process.waitUntilExit()
    if process.terminationStatus != 0 {
        let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        XCTFail("sqlite3 failed: \(err)")
    }
}
