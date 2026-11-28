import AppKit
import Foundation
import UserNotifications

final class NotificationManager: @unchecked Sendable {
    static let shared = NotificationManager()

    private let lock = NSLock()
    private var notifiedAttentionKeys: Set<String> = []

    func requestAuthorization() {
        guard canUseUserNotifications else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    // MARK: - Calm Sentinel Tiered Alerts

    /// L2 Normal delivery cue — completely silent when muted or in Focus mode.
    @MainActor
    func playTaskCompletionCue(isFocusMode: Bool = false, soundEnabled: Bool = true) {
        guard soundEnabled, !isFocusMode else { return }
        playSound(preferredNames: ["Glass", "Hero", "Ping"])
    }

    /// L0 / L1 Blocker & error-loop alert — deduped per (session.id, attention reason).
    func evaluateSessionAttention(
        sessions: [CodingSession],
        isFocusMode: Bool,
        soundEnabled: Bool
    ) {
        let activeKeys = Set(
            sessions
                .filter(\.needsAttention)
                .map { attentionKey(for: $0) }
        )

        var newlyBlocked: [CodingSession] = []
        lock.lock()
        notifiedAttentionKeys = notifiedAttentionKeys.intersection(activeKeys)
        for session in sessions where session.needsAttention {
            let key = attentionKey(for: session)
            if !notifiedAttentionKeys.contains(key) {
                notifiedAttentionKeys.insert(key)
                newlyBlocked.append(session)
            }
        }
        lock.unlock()

        for session in newlyBlocked {
            let isUrgent = session.attention == .errorLoop
            let subtitle = session.liveStatusLine ?? "\(session.tool.rawValue) needs attention"
            let title = "\(session.attention.badge) · \(session.projectName)"

            // In Focus mode, L1 stays visual-only on the pet; L0 (error loop) may post silent notification.
            if !isFocusMode || isUrgent {
                sendNotification(
                    identifier: "attention-\(session.id)-\(session.attention.rawValue)",
                    title: title,
                    body: subtitle,
                    withSound: soundEnabled && !isFocusMode
                )
            }
            if soundEnabled && !isFocusMode {
                Task { @MainActor in
                    self.playSound(preferredNames: isUrgent ? ["Basso", "Sosumi"] : ["Tink", "Pop"])
                }
            }
        }
    }

    /// Delegation completion / failure alert respecting Calm Sentinel focus rules.
    func notifyDelegationResult(
        id: String,
        title: String,
        body: String,
        failed: Bool,
        isFocusMode: Bool,
        soundEnabled: Bool
    ) {
        if !failed && isFocusMode {
            // Focus mode: normal delegation completions land silently in the Inbox.
            return
        }
        sendNotification(
            identifier: "delegation-\(id)",
            title: title,
            body: body,
            withSound: soundEnabled && !isFocusMode
        )
        if soundEnabled && !isFocusMode {
            Task { @MainActor in
                self.playSound(preferredNames: failed ? ["Basso", "Sosumi"] : ["Glass", "Ping"])
            }
        }
    }

    /// Budget / quota / runaway spend autopilot alert.
    func notifyAutopilotAlert(_ alert: AutopilotAlert, isFocusMode: Bool, soundEnabled: Bool) {
        if !alert.urgent && isFocusMode {
            return
        }
        sendNotification(
            identifier: "autopilot-\(alert.id)",
            title: alert.title,
            body: alert.body,
            withSound: soundEnabled && (!isFocusMode || alert.urgent)
        )
        if soundEnabled && (!isFocusMode || alert.urgent) {
            Task { @MainActor in
                self.playSound(preferredNames: alert.urgent ? ["Basso", "Sosumi"] : ["Tink", "Pop"])
            }
        }
    }

    /// Single gentle chime + batch summary when a desktop Focus block completes.
    func notifyFocusBlockComplete(minutes: Int, batchedCount: Int, soundEnabled: Bool) {
        let body = batchedCount > 0
            ? "\(minutes)m focus complete · \(batchedCount) item(s) batched in Inbox."
            : "\(minutes)m focus block complete."
        sendNotification(
            identifier: "focus-complete-\(Int(Date().timeIntervalSince1970))",
            title: "Flow Shield complete",
            body: body,
            withSound: soundEnabled
        )
        if soundEnabled {
            Task { @MainActor in
                self.playSound(preferredNames: ["Glass", "Ping"])
            }
        }
    }

    @MainActor
    private func playSound(preferredNames: [String]) {
        for name in preferredNames {
            if let sound = NSSound(named: NSSound.Name(name)) {
                sound.play()
                return
            }
        }
        NSSound.beep()
    }

    private func sendNotification(identifier: String, title: String, body: String, withSound: Bool) {
        guard canUseUserNotifications else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if withSound {
            content.sound = .default
        }

        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    private func attentionKey(for session: CodingSession) -> String {
        "\(session.tool.wireName):\(session.id):\(session.attention.rawValue)"
    }

    private var canUseUserNotifications: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }
}
