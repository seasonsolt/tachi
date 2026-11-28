import Foundation

// MARK: - Budget & Quota Autopilot (Proactive Guardrails)

struct AutopilotAlert: Equatable, Sendable {
    let id: String
    let title: String
    let body: String
    let urgent: Bool
}

final class BudgetAutopilot: @unchecked Sendable {
    static let shared = BudgetAutopilot()

    private let lock = NSLock()
    private var costSamples: [(date: Date, todayCostUSD: Double)] = []
    private var firedKeys: Set<String> = []

    /// Evaluates daily budget cap, rapid spend spikes, and Codex quota / expiring reset credits.
    /// Returns only newly triggered alerts (deduped so the user is never spammed).
    func evaluate(
        claudeUsage: ClaudeUsageSnapshot?,
        codexQuota: CodexRateLimitSnapshot?,
        hasErrorLoop: Bool,
        dailyBudgetLimitUSD: Double,
        now: Date = Date()
    ) -> [AutopilotAlert] {
        var candidates: [AutopilotAlert] = []
        let dayKey = Self.dayString(now)

        // 1. Daily soft budget guardrail
        if let usage = claudeUsage, dailyBudgetLimitUSD > 0, usage.today.costUSD >= dailyBudgetLimitUSD {
            candidates.append(
                AutopilotAlert(
                    id: "budget-cap-\(dayKey)-\(Int(dailyBudgetLimitUSD))",
                    title: "Daily budget reached",
                    body: String(format: "Today's Claude spend is $%.2f (soft limit $%.0f).", usage.today.costUSD, dailyBudgetLimitUSD),
                    urgent: false
                )
            )
        }

        // 2. Rapid runaway spend spike detection (e.g., stuck tool loop burning tokens fast)
        if let usage = claudeUsage {
            let delta5m = recordCostAndDelta(todayCostUSD: usage.today.costUSD, now: now, window: 300)
            let spikeThreshold = hasErrorLoop ? 5.0 : 12.0
            if delta5m >= spikeThreshold {
                let bucket = Int(now.timeIntervalSince1970 / 600)
                candidates.append(
                    AutopilotAlert(
                        id: "spend-spike-\(bucket)",
                        title: hasErrorLoop ? "Runaway spend + error loop" : "Rapid spend spike",
                        body: String(format: "+$%.2f consumed in the last 5 minutes. Check active sessions.", delta5m),
                        urgent: true
                    )
                )
            }
        }

        // 3. Codex low-quota window alerts (< 15% left)
        if let codex = codexQuota {
            for window in codex.windows where window.remainingPercent <= 15.0 {
                let resetBucket = Int(window.resetsAt.timeIntervalSince1970 / 3600)
                let isCritical = window.remainingPercent <= 5.0
                candidates.append(
                    AutopilotAlert(
                        id: "codex-low-\(window.kind.rawValue)-\(resetBucket)",
                        title: "Codex \(window.validityLabel) quota low",
                        body: String(format: "%.0f%% left in %@ window. Consider switching engine until reset.", window.remainingPercent, window.validityLabel),
                        urgent: isCritical
                    )
                )
            }

            // 4. Expiring Codex Reset Credit (< 24h left)
            if let soonest = codex.availableResetCredits.first,
               let expiresAt = soonest.expiresAt
            {
                let remaining = expiresAt.timeIntervalSince(now)
                if remaining > 0 && remaining <= 24 * 3600 {
                    let hours = max(1, Int(remaining / 3600))
                    candidates.append(
                        AutopilotAlert(
                            id: "codex-reset-expiring-\(dayKey)",
                            title: "Codex reset credit expiring",
                            body: "An unused Codex reset credit expires in ~\(hours)h.",
                            urgent: false
                        )
                    )
                }
            }
        }

        return lock.withLock {
            var fresh: [AutopilotAlert] = []
            for alert in candidates {
                if !firedKeys.contains(alert.id) {
                    firedKeys.insert(alert.id)
                    fresh.append(alert)
                }
            }
            return fresh
        }
    }

    func resetForTesting() {
        lock.withLock {
            costSamples.removeAll()
            firedKeys.removeAll()
        }
    }

    private func recordCostAndDelta(todayCostUSD: Double, now: Date, window: TimeInterval) -> Double {
        lock.withLock {
            costSamples.append((date: now, todayCostUSD: todayCostUSD))
            costSamples.removeAll { now.timeIntervalSince($0.date) > window }
            guard let oldest = costSamples.first, let newest = costSamples.last else { return 0 }
            return max(0, newest.todayCostUSD - oldest.todayCostUSD)
        }
    }

    private static func dayString(_ date: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        return df.string(from: date)
    }
}

// MARK: - Daily Vibe Digest Builder (Local End-of-Day & Handoff Summary)

struct DailyVibeDigest: Equatable, Sendable {
    let dateLabel: String
    let deliveredCount: Int
    let ideasCount: Int
    let alertsCount: Int
    let openSessionsCount: Int
    let projectsTouched: [String]
    let todayCostUSD: Double
    let todayTokens: Int
    let highlights: [String]
    let markdownReport: String
}

enum DailyDigestBuilder {
    static func build(
        inboxItems: [InboxItem],
        sessions: [CodingSession],
        claudeUsage: ClaudeUsageSnapshot?,
        codexQuota: CodexRateLimitSnapshot?,
        now: Date = Date()
    ) -> DailyVibeDigest {
        let calendar = Calendar.current
        let todayItems = inboxItems.filter { calendar.isDate($0.createdAt, inSameDayAs: now) }

        let delivered = todayItems.filter { $0.kind == .sessionCompleted || $0.kind == .delegationResult }
        let ideas = todayItems.filter { $0.kind == .capturedIdea }
        let alerts = todayItems.filter { $0.kind == .alert || $0.status == .failed }
        let openSessions = sessions.filter { $0.status != .completed }

        var projectSet = Set<String>()
        var projects: [String] = []
        for name in todayItems.map(\.projectName) + sessions.map(\.projectName) {
            if !name.isEmpty, name != "General", projectSet.insert(name).inserted {
                projects.append(name)
            }
        }

        let todayCost = claudeUsage?.today.costUSD ?? 0
        let todayTokens = claudeUsage?.today.totalTokens ?? 0

        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let dateLabel = df.string(from: now)

        let highlights = delivered.prefix(6).map { item -> String in
            if let diff = item.diffStat, !diff.isEmpty {
                return "[\(item.projectName)] \(item.title) (\(diff))"
            }
            return "[\(item.projectName)] \(item.title)"
        }

        var md: [String] = [
            "# Daily Vibe Digest — \(dateLabel)",
            "",
            "- **Delivered**: \(delivered.count) · **Ideas captured**: \(ideas.count) · **Open threads**: \(openSessions.count)",
            "- **Projects**: \(projects.isEmpty ? "None yet" : projects.joined(separator: ", "))",
            String(format: "- **Claude Code today**: $%.2f (%@ tokens)", todayCost, compactTokens(todayTokens)),
        ]

        if let codex = codexQuota, !codex.windows.isEmpty {
            let winSummary = codex.windows
                .map { String(format: "%@: %.0f%% left", $0.validityLabel, $0.remainingPercent) }
                .joined(separator: " · ")
            md.append("- **Codex quota**: \(winSummary)")
        }

        if !highlights.isEmpty {
            md.append("")
            md.append("## Highlights")
            for h in highlights {
                md.append("- \(h)")
            }
        }

        if !ideas.isEmpty {
            md.append("")
            md.append("## Captured Ideas")
            for idea in ideas.prefix(6) {
                md.append("- [ ] [\(idea.projectName)] \(idea.title)")
            }
        }

        if !openSessions.isEmpty {
            md.append("")
            md.append("## Still Open")
            for s in openSessions.prefix(5) {
                md.append("- [\(s.projectName)] \(s.displayTitle) (\(s.tool.rawValue) · \(s.status.label.lowercased()))")
            }
        }

        return DailyVibeDigest(
            dateLabel: dateLabel,
            deliveredCount: delivered.count,
            ideasCount: ideas.count,
            alertsCount: alerts.count,
            openSessionsCount: openSessions.count,
            projectsTouched: projects,
            todayCostUSD: todayCost,
            todayTokens: todayTokens,
            highlights: highlights,
            markdownReport: md.joined(separator: "\n") + "\n"
        )
    }

    private static func compactTokens(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1_000_000) }
        if n >= 1_000 { return String(format: "%.1fK", Double(n) / 1_000) }
        return "\(n)"
    }
}
