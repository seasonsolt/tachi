import AppKit
import Foundation

@MainActor
enum SessionLauncher {
    static func open(_ session: CodingSession) {
        // Run process discovery (lsof + proc_pidinfo ancestry + tty lookup) off the main thread
        // so clicking a session never stalls UI interaction.
        Task.detached(priority: .userInitiated) {
            let resolvedPid = resolveTargetPid(for: session)
            let tty = resolvedPid.flatMap { ttyDevice(forProcess: $0) }
            let bundleId = await MainActor.run {
                resolvedPid.flatMap { owningApplication(forProcess: $0)?.bundleIdentifier }
            }

            // Try precision tab/window focusing first for scriptable terminals (iTerm2 / Terminal.app).
            if let bundleId,
               let script = buildFocusAppleScript(
                   bundleIdentifier: bundleId,
                   tty: tty,
                   projectName: session.projectName
               ),
               runAppleScript(script)
            {
                return
            }

            await MainActor.run {
                activateTarget(pid: resolvedPid, session: session)
            }
        }
    }

    // MARK: - Precision Terminal Tab Jump (iTerm2 & Terminal.app)

    nonisolated static func ttyDevice(forProcess pid: Int32) -> String? {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-o", "tty=", "-p", "\(pid)"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0,
              let raw = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              raw != "??",
              raw != "?"
        else { return nil }
        return raw.hasPrefix("/dev/") ? raw : "/dev/\(raw)"
    }

    nonisolated static func buildFocusAppleScript(
        bundleIdentifier: String,
        tty: String?,
        projectName: String
    ) -> String? {
        let safeTTY = tty.map(escapeAppleScript) ?? ""
        let safeProject = escapeAppleScript(projectName)

        switch bundleIdentifier {
        case "com.googlecode.iterm2":
            return """
            tell application "iTerm2"
                repeat with w in windows
                    repeat with t in tabs of w
                        repeat with s in sessions of t
                            set matched to false
                            if "\(safeTTY)" is not "" then
                                if (tty of s as text) is "\(safeTTY)" then set matched to true
                            end if
                            if not matched and "\(safeProject)" is not "" then
                                if (name of s as text) contains "\(safeProject)" then set matched to true
                            end if
                            if matched then
                                select s
                                select t
                                select w
                                activate
                                return "matched"
                            end if
                        end repeat
                    end repeat
                end repeat
            end tell
            return "none"
            """

        case "com.apple.Terminal":
            return """
            tell application "Terminal"
                repeat with w in windows
                    repeat with t in tabs of w
                        set matched to false
                        if "\(safeTTY)" is not "" then
                            if (tty of t as text) is "\(safeTTY)" then set matched to true
                        end if
                        if not matched and "\(safeProject)" is not "" then
                            if (name of w as text) contains "\(safeProject)" then set matched to true
                        end if
                        if matched then
                            set selected of t to true
                            set index of w to 1
                            activate
                            return "matched"
                        end if
                    end repeat
                end repeat
            end tell
            return "none"
            """

        default:
            return nil
        }
    }

    nonisolated private static func escapeAppleScript(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")
    }

    nonisolated private static func runAppleScript(_ source: String) -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        task.arguments = ["-e", source]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
        } catch {
            return false
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0,
              let out = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
        else { return false }
        return out == "matched"
    }

    private static func activateTarget(pid: Int32?, session: CodingSession) {
        if let pid, let app = owningApplication(forProcess: pid) {
            app.activate()
            return
        }

        if let appURL = preferredApplicationURL(for: session.tool) {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: appURL, configuration: configuration) { _, _ in }
            return
        }

        let projectURL = URL(fileURLWithPath: session.projectPath)
        if FileManager.default.fileExists(atPath: projectURL.path) {
            NSWorkspace.shared.open(projectURL)
        }
    }

    nonisolated private static func resolveTargetPid(for session: CodingSession) -> Int32? {
        if let pid = session.ownerPid, pid > 0 {
            return pid
        }
        if let pid = liveCLIPid(for: session) {
            return Int32(pid)
        }
        return nil
    }

    // Walk the process ancestry until we hit something the workspace knows as
    // an activatable application.
    static func owningApplication(forProcess pid: Int32) -> NSRunningApplication? {
        var current = pid_t(pid)
        var hops = 0
        while current > 1, hops < 20 {
            if let app = NSRunningApplication(processIdentifier: current),
               app.activationPolicy != .prohibited,
               app.bundleURL != nil
            {
                return app
            }
            guard let parent = parentPid(of: current), parent != current else { return nil }
            current = parent
            hops += 1
        }
        return nil
    }

    nonisolated private static func parentPid(of pid: pid_t) -> pid_t? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        let result = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size)
        guard result == size else { return nil }
        return pid_t(info.pbi_ppid)
    }

    nonisolated private static func cliCommandHint(for tool: CodingTool) -> String? {
        switch tool {
        case .codex: return "codex"
        case .openCode: return "opencode"
        case .claudeCode: return "claude"
        case .antigravity: return "agy"
        case .claudeDesign, .pencil: return nil
        }
    }

    nonisolated private static func liveCLIPid(for session: CodingSession) -> pid_t? {
        guard let hint = cliCommandHint(for: session.tool) else { return nil }

        let processes = listProcesses(commandHint: hint)
        guard !processes.isEmpty else { return nil }

        let target = normalizePath(session.projectPath)
        if let match = processes.first(where: { normalizePath($0.cwd) == target }) {
            return match.pid
        }
        // A single live instance is unambiguous even if cwd drifted.
        return processes.count == 1 ? processes[0].pid : nil
    }

    nonisolated private static func normalizePath(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
    }

    nonisolated private static func listProcesses(commandHint: String) -> [(pid: pid_t, cwd: String)] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        task.arguments = ["-a", "-c", commandHint, "-d", "cwd", "-Fn"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice

        do {
            try task.run()
        } catch {
            return []
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()

        guard let output = String(data: data, encoding: .utf8) else { return [] }
        return parseLsofPidCwdOutput(output)
    }

    // lsof -Fn emits "p<pid>" then "n<cwd>" line pairs per process.
    nonisolated static func parseLsofPidCwdOutput(_ output: String) -> [(pid: pid_t, cwd: String)] {
        var results: [(pid: pid_t, cwd: String)] = []
        var currentPid: pid_t?
        for line in output.split(separator: "\n") {
            if line.hasPrefix("p") {
                currentPid = pid_t(line.dropFirst())
            } else if line.hasPrefix("n"), let pid = currentPid {
                let cwd = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
                if !cwd.isEmpty {
                    results.append((pid: pid, cwd: cwd))
                }
                currentPid = nil
            }
        }
        return results
    }

    private static func preferredApplicationURL(for tool: CodingTool) -> URL? {
        candidateApplicationPaths(for: tool)
            .map(URL.init(fileURLWithPath:))
            .first(where: { FileManager.default.fileExists(atPath: $0.path) })
    }

    private static func candidateApplicationPaths(for tool: CodingTool) -> [String] {
        switch tool {
        case .codex:
            return [
                "/Applications/Codex.app",
                "/Applications/ChatGPT.app",
            ]
        case .openCode:
            return [
                "/Applications/OpenCode.app",
                "/Applications/OpenCode Desktop.app",
            ]
        case .antigravity:
            return [
                "/Applications/Antigravity.app",
                "/Applications/Ghostty.app",
                "/Applications/iTerm.app",
                "/Applications/Warp.app",
                "/System/Applications/Utilities/Terminal.app",
            ]
        case .pencil:
            return [
                "/Applications/Pencil.app",
            ]
        case .claudeDesign:
            return [
                "/Applications/Claude.app",
            ]
        case .claudeCode:
            return [
                "/Applications/Ghostty.app",
                "/Applications/iTerm.app",
                "/Applications/Warp.app",
                "/System/Applications/Utilities/Terminal.app",
                "/Applications/Claude.app",
            ]
        }
    }
}
