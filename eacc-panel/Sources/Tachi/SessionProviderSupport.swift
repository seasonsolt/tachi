import Foundation

// MARK: - Shared File / JSONL / SQLite / Trace Utilities for Session Providers

enum SessionProviderSupport {
    struct FileSnapshot: Equatable, Sendable {
        let modified: Date
        let size: UInt64
    }

    private static let isoLock = NSLock()

    private static let isoFormatterFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let sqlDateFormatters: [DateFormatter] = {
        let formats = [
            "yyyy-MM-dd HH:mm:ss.SSSSSSXXXXX",
            "yyyy-MM-dd HH:mm:ss.SSSXXXXX",
            "yyyy-MM-dd HH:mm:ssXXXXX",
            "yyyy-MM-dd HH:mm:ss",
        ]
        return formats.map { fmt in
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.timeZone = TimeZone(secondsFromGMT: 0)
            df.dateFormat = fmt
            return df
        }
    }()

    static func parseISO(_ string: String) -> Date? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        isoLock.lock()
        defer { isoLock.unlock() }
        if let date = isoFormatterFractional.date(from: trimmed) { return date }
        if let date = isoFormatter.date(from: trimmed) { return date }
        for formatter in sqlDateFormatters {
            if let date = formatter.date(from: trimmed) { return date }
        }
        return nil
    }

    static func fileSnapshot(path: String, fileManager: FileManager = .default) -> FileSnapshot? {
        guard let attrs = try? fileManager.attributesOfItem(atPath: path),
              let modified = attrs[.modificationDate] as? Date,
              let rawSize = attrs[.size]
        else { return nil }

        let size: UInt64
        if let value = rawSize as? UInt64 {
            size = value
        } else if let value = rawSize as? NSNumber {
            size = value.uint64Value
        } else {
            return nil
        }

        return FileSnapshot(modified: modified, size: size)
    }

    static func readTailString(path: String, maxBytes: UInt64) -> String? {
        guard let fh = FileHandle(forReadingAtPath: path) else { return nil }
        defer { fh.closeFile() }

        let fileSize = fh.seekToEndOfFile()
        guard fileSize > 0 else { return "" }

        let readSize = min(fileSize, maxBytes)
        fh.seek(toFileOffset: fileSize - readSize)
        let data = fh.readDataToEndOfFile()
        return String(data: data, encoding: .utf8)
    }

    static func readRecentJsonlEntries(path: String, limit: Int, maxBytes: UInt64 = 131_072) -> [[String: Any]] {
        guard let string = readTailString(path: path, maxBytes: maxBytes) else { return [] }

        var results: [[String: Any]] = []
        for line in string.split(separator: "\n").reversed() {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  let raw = trimmed.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: raw) as? [String: Any]
            else { continue }
            results.append(json)
            if results.count == limit { break }
        }
        return results
    }

    static func readFirstJsonlEntry(path: String, maxBytes: Int = 32_768) -> [String: Any]? {
        guard let fh = FileHandle(forReadingAtPath: path) else { return nil }
        defer { fh.closeFile() }

        var buffer = Data()
        while buffer.count < maxBytes {
            let chunk = fh.readData(ofLength: min(65_536, maxBytes - buffer.count))
            guard !chunk.isEmpty else { break }
            buffer.append(chunk)
            if buffer.firstIndex(of: 0x0A) != nil { break }
        }

        guard let newlineIndex = buffer.firstIndex(of: 0x0A) ?? buffer.indices.last,
              let raw = Data(buffer[...newlineIndex]).split(separator: 0x0A).first,
              let json = try? JSONSerialization.jsonObject(with: raw) as? [String: Any]
        else { return nil }
        return json
    }

    static func extractRawText(from raw: Any?) -> String? {
        if let text = raw as? String {
            return text
        }

        if let dict = raw as? [String: Any] {
            if let text = dict["text"] as? String {
                return text
            }
            if let content = dict["content"] {
                return extractRawText(from: content)
            }
            if let message = dict["message"] {
                return extractRawText(from: message)
            }
        }

        if let array = raw as? [Any] {
            let text = array.compactMap { item -> String? in
                if let string = item as? String {
                    return string
                }
                if let dict = item as? [String: Any] {
                    return extractRawText(from: dict["text"] ?? dict["content"] ?? dict["message"])
                }
                return nil
            }.joined(separator: " ")
            return text
        }

        return nil
    }

    static func extractText(from raw: Any?, maxLength: Int = 120) -> String? {
        sanitizeTaskText(extractRawText(from: raw), maxLength: maxLength)
    }

    static func sanitizeTaskText(_ raw: String?, maxLength: Int = 120) -> String? {
        guard let raw else { return nil }
        let squashed = raw
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !squashed.isEmpty else { return nil }
        guard squashed.count > maxLength else { return squashed }
        return String(squashed.prefix(max(1, maxLength - 3))) + "..."
    }

    static func replySignal(at timestamp: Date, now: Date) -> SessionSignal {
        now.timeIntervalSince(timestamp) < 18 ? .responding : .awaitingUser
    }

    static func trace(for signal: SessionSignal, timestamp: Date, now: Date) -> SessionTrace {
        let age = now.timeIntervalSince(timestamp)
        let status: SessionStatus
        let pulse: SessionPulse

        switch signal {
        case .booting, .reasoning, .tooling:
            status = age < 90 ? .working : (age < 300 ? .idle : .completed)
            if age < 10 {
                pulse = .hot
            } else if age < 45 {
                pulse = .warm
            } else if age < 180 {
                pulse = .listening
            } else if age < 300 {
                pulse = .drowsy
            } else {
                pulse = .sleeping
            }
        case .responding:
            status = age < 20 ? .working : (age < 300 ? .waitingForInput : .completed)
            if age < 10 {
                pulse = .hot
            } else if age < 45 {
                pulse = .warm
            } else if age < 180 {
                pulse = .listening
            } else if age < 300 {
                pulse = .drowsy
            } else {
                pulse = .sleeping
            }
        case .awaitingUser:
            status = age < 600 ? .waitingForInput : .idle
            pulse = age < 180 ? .listening : (age < 600 ? .drowsy : .sleeping)
        case .quiet:
            status = age < 300 ? .idle : .completed
            pulse = age < 180 ? .drowsy : .sleeping
        case .completed:
            status = .completed
            pulse = .sleeping
        }

        return SessionTrace(status: status, signal: signal, pulse: pulse, lastActivity: timestamp)
    }

    static func runSQLiteLines(database: String, sql: String, readOnly: Bool = true) -> [String] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
        var args = ["-separator", "\t"]
        if readOnly {
            args.append("-readonly")
        }
        args.append(contentsOf: [database, sql])
        process.arguments = args

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return []
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0,
              let output = String(data: data, encoding: .utf8)
        else { return [] }

        return output
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map(String.init)
    }

    static func quoteSQLite(_ value: String) -> String {
        "'\(value.replacingOccurrences(of: "'", with: "''"))'"
    }
}

// MARK: - Semantic Attention & Live Status Analyzer (Zero-Cost Local Rules)

struct SessionAttentionInsight: Equatable, Sendable {
    let attention: SessionAttentionReason
    let liveStatusLine: String?

    static let none = SessionAttentionInsight(attention: .none, liveStatusLine: nil)
}

enum SessionAttentionAnalyzer {
    /// Inspect recent Claude Code JSONL entries (newest-first) for pending tool approvals,
    /// clarifying questions, repeated tool errors, or a concise current-action summary.
    static func analyzeClaude(
        recentEntries: [[String: Any]],
        status: SessionStatus,
        signal: SessionSignal,
        lastActivity: Date,
        now: Date
    ) -> SessionAttentionInsight {
        guard status != .completed else { return .none }

        // 1. Check recent consecutive tool errors (error loop)
        var consecutiveErrors = 0
        var latestErrorSnippet: String?
        for entry in recentEntries.prefix(10) {
            if let result = claudeToolErrorSnippet(entry) {
                consecutiveErrors += 1
                if latestErrorSnippet == nil { latestErrorSnippet = result }
            } else if (entry["type"] as? String) == "user",
                      entry["toolUseResult"] == nil,
                      entry["isMeta"] as? Bool != true
            {
                break
            }
        }
        if consecutiveErrors >= 2 {
            let detail = latestErrorSnippet.map { "Repeated errors: \($0)" } ?? "Repeated tool failures (\(consecutiveErrors)x)"
            return SessionAttentionInsight(
                attention: .errorLoop,
                liveStatusLine: SessionProviderSupport.sanitizeTaskText(detail, maxLength: 96)
            )
        }

        // 2. Inspect newest semantic entry
        let age = now.timeIntervalSince(lastActivity)
        if let newest = recentEntries.first(where: {
            let type = $0["type"] as? String ?? ""
            return type == "assistant" || type == "user" || type == "progress"
        }) {
            let type = newest["type"] as? String ?? ""
            if type == "assistant",
               let message = newest["message"] as? [String: Any],
               let blocks = message["content"] as? [[String: Any]]
            {
                // Pending tool_use without a subsequent tool_result -> likely awaiting approval if > 12s
                if let toolUse = blocks.last(where: { ($0["type"] as? String) == "tool_use" }) {
                    let toolName = (toolUse["name"] as? String) ?? "tool"
                    let target = briefToolTarget(toolUse["input"] as? [String: Any])
                    let label = target.map { "\(toolName) (\($0))" } ?? toolName
                    if age >= 12 {
                        return SessionAttentionInsight(
                            attention: .approvalNeeded,
                            liveStatusLine: SessionProviderSupport.sanitizeTaskText("Awaiting approval: \(label)", maxLength: 96)
                        )
                    }
                    return SessionAttentionInsight(
                        attention: .none,
                        liveStatusLine: SessionProviderSupport.sanitizeTaskText("Running \(label)…", maxLength: 96)
                    )
                }

                // Assistant text reply -> check if asking user a clarifying question
                let replyText = blocks
                    .compactMap { ($0["type"] as? String) == "text" ? ($0["text"] as? String) : nil }
                    .joined(separator: " ")
                if let question = extractQuestionSentence(from: replyText),
                   status == .waitingForInput || signal == .awaitingUser || age >= 15
                {
                    return SessionAttentionInsight(
                        attention: .questionAsked,
                        liveStatusLine: SessionProviderSupport.sanitizeTaskText("Needs answer: \(question)", maxLength: 96)
                    )
                }

                if let summary = extractLastMeaningfulSentence(from: replyText), status == .working {
                    return SessionAttentionInsight(
                        attention: .none,
                        liveStatusLine: SessionProviderSupport.sanitizeTaskText(summary, maxLength: 96)
                    )
                }
            }
        }

        return SessionAttentionInsight(attention: .none, liveStatusLine: defaultLiveLine(for: signal))
    }

    /// Inspect recent Codex JSONL entries (newest-first).
    static func analyzeCodex(
        recentEntries: [[String: Any]],
        status: SessionStatus,
        signal: SessionSignal,
        lastActivity: Date,
        now: Date
    ) -> SessionAttentionInsight {
        guard status != .completed else { return .none }

        var consecutiveErrors = 0
        var latestError: String?
        for entry in recentEntries.prefix(12) {
            let payload = entry["payload"] as? [String: Any]
            let payloadType = payload?["type"] as? String ?? ""
            if payloadType.hasSuffix("_call_output") {
                let output = SessionProviderSupport.extractRawText(from: payload?["output"]) ?? ""
                if looksLikeCommandFailure(output) {
                    consecutiveErrors += 1
                    if latestError == nil {
                        latestError = firstNonEmptyLine(output)
                    }
                } else {
                    break
                }
            }
        }
        if consecutiveErrors >= 2 {
            let detail = latestError.map { "Repeated errors: \($0)" } ?? "Repeated command failures (\(consecutiveErrors)x)"
            return SessionAttentionInsight(
                attention: .errorLoop,
                liveStatusLine: SessionProviderSupport.sanitizeTaskText(detail, maxLength: 96)
            )
        }

        let age = now.timeIntervalSince(lastActivity)
        for entry in recentEntries {
            let topType = entry["type"] as? String ?? ""
            let payload = entry["payload"] as? [String: Any]
            let payloadType = payload?["type"] as? String ?? ""

            if topType == "response_item", payloadType.hasSuffix("_call") {
                let name = (payload?["name"] as? String) ?? "command"
                if age >= 15 {
                    return SessionAttentionInsight(
                        attention: .approvalNeeded,
                        liveStatusLine: SessionProviderSupport.sanitizeTaskText("Awaiting approval: \(name)", maxLength: 96)
                    )
                }
                return SessionAttentionInsight(
                    attention: .none,
                    liveStatusLine: SessionProviderSupport.sanitizeTaskText("Running \(name)…", maxLength: 96)
                )
            }

            if (topType == "event_msg" && payloadType == "agent_message")
                || (topType == "response_item" && payloadType == "message" && (payload?["role"] as? String) == "assistant")
            {
                let text = SessionProviderSupport.extractRawText(from: payload?["message"] ?? payload?["content"]) ?? ""
                if let question = extractQuestionSentence(from: text),
                   status == .waitingForInput || signal == .awaitingUser || age >= 15
                {
                    return SessionAttentionInsight(
                        attention: .questionAsked,
                        liveStatusLine: SessionProviderSupport.sanitizeTaskText("Needs answer: \(question)", maxLength: 96)
                    )
                }
                break
            }
        }

        return SessionAttentionInsight(attention: .none, liveStatusLine: defaultLiveLine(for: signal))
    }

    /// Inspect latest OpenCode message.
    static func analyzeOpenCode(
        latestMessage: [String: Any]?,
        status: SessionStatus,
        signal: SessionSignal,
        lastActivity: Date,
        now: Date
    ) -> SessionAttentionInsight {
        guard status != .completed, let latestMessage else { return .none }
        let age = now.timeIntervalSince(lastActivity)
        let role = latestMessage["role"] as? String ?? ""
        let finish = latestMessage["finish"] as? String ?? ""

        if role == "assistant", finish == "tool-calls", age >= 15 {
            return SessionAttentionInsight(
                attention: .approvalNeeded,
                liveStatusLine: "Waiting on tool execution / approval"
            )
        }
        if role == "assistant",
           let text = SessionProviderSupport.extractRawText(from: latestMessage["summary"] ?? latestMessage["content"]),
           let question = extractQuestionSentence(from: text),
           status == .waitingForInput || signal == .awaitingUser
        {
            return SessionAttentionInsight(
                attention: .questionAsked,
                liveStatusLine: SessionProviderSupport.sanitizeTaskText("Needs answer: \(question)", maxLength: 96)
            )
        }
        return SessionAttentionInsight(attention: .none, liveStatusLine: defaultLiveLine(for: signal))
    }

    // MARK: - Helpers

    private static func claudeToolErrorSnippet(_ entry: [String: Any]) -> String? {
        if let message = entry["message"] as? [String: Any],
           let blocks = message["content"] as? [[String: Any]]
        {
            for block in blocks where (block["type"] as? String) == "tool_result" {
                if (block["is_error"] as? Bool) == true {
                    let text = SessionProviderSupport.extractRawText(from: block["content"]) ?? "tool error"
                    return firstNonEmptyLine(text)
                }
            }
        }
        if let toolResult = entry["toolUseResult"] as? [String: Any],
           let stderr = toolResult["stderr"] as? String,
           !stderr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           looksLikeCommandFailure(stderr)
        {
            return firstNonEmptyLine(stderr)
        }
        return nil
    }

    private static func briefToolTarget(_ input: [String: Any]?) -> String? {
        guard let input else { return nil }
        for key in ["file_path", "path", "command", "pattern", "url"] {
            if let value = input[key] as? String {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                if key == "file_path" || key == "path" {
                    return (trimmed as NSString).lastPathComponent
                }
                return SessionProviderSupport.sanitizeTaskText(trimmed, maxLength: 36)
            }
        }
        return nil
    }

    private static func looksLikeCommandFailure(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.contains("exit code 1")
            || lower.contains("exit status 1")
            || lower.contains("command failed")
            || lower.contains("error:")
            || lower.contains("build failed")
            || lower.contains("failed with")
    }

    private static func firstNonEmptyLine(_ text: String) -> String? {
        for line in text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return SessionProviderSupport.sanitizeTaskText(trimmed, maxLength: 60)
            }
        }
        return nil
    }

    static func extractQuestionSentence(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lines = trimmed
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard let tail = lines.last else { return nil }
        if tail.hasSuffix("?") || tail.hasSuffix("？") {
            return tail
        }
        if let lastLine = lines.suffix(3).reversed().first(where: { $0.hasSuffix("?") || $0.hasSuffix("？") }) {
            return lastLine
        }
        return nil
    }

    private static func extractLastMeaningfulSentence(from text: String) -> String? {
        let lines = text
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("```") }
        return lines.last
    }

    private static func defaultLiveLine(for signal: SessionSignal) -> String? {
        switch signal {
        case .booting: return "Starting turn…"
        case .reasoning: return "Thinking…"
        case .tooling: return "Running tools…"
        case .responding: return "Streaming reply…"
        case .awaitingUser: return "Waiting for your reply"
        case .quiet, .completed: return nil
        }
    }
}
