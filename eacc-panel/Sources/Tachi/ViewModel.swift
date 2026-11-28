import AppKit
import Foundation
import SwiftUI

enum CompanionPersona: Equatable {
    case defaultOrb
    case cyberSignal
    case matrixAgent
    case amberEye
    case voidMonolith

    var petAccent: Color? {
        switch self {
        case .defaultOrb:
            return nil
        case .cyberSignal:
            return Color(red: 0.0, green: 0.84, blue: 1.0)
        case .matrixAgent:
            return Color(red: 0, green: 1.0, blue: 0.25)
        case .amberEye:
            return Color(red: 0.91, green: 0.57, blue: 0.16)
        case .voidMonolith:
            return Color(red: 0.24, green: 0.24, blue: 0.26)
        }
    }

    // The menu bar face is the pet's second face. Frames may animate, but
    // every frame of a persona must render at the same width — width jitter,
    // not motion, is what steals attention. Braille and ASCII frames satisfy
    // this by construction; anything needing font fallback (kana) does not.
    func menuFace(mood: CompanionMood, frame: Int) -> String {
        switch self {
        case .matrixAgent:
            let table = Self.rainFrames(for: mood)
            return table[frame % table.count]
        case .voidMonolith:
            return Self.monolithFace(for: mood)
        case .defaultOrb, .cyberSignal, .amberEye:
            return mood.menuFace(frame: frame)
        }
    }

    /// Widest face this persona can show — used to reserve menu bar width.
    var menuFaceWidthSample: String {
        switch self {
        case .matrixAgent: return "⣿⣿"
        case .voidMonolith: return "▮"
        case .defaultOrb, .cyberSignal, .amberEye: return "O_O"
        }
    }

    // Braille rain: dots fall one row per tick, the two cells phase-offset.
    // Density follows mood; asleep, the rain settles on the ground.
    private static func rainFrames(for mood: CompanionMood) -> [String] {
        switch mood {
        case .feasting:
            return ["⠡⢂", "⢂⠌", "⠌⡐", "⡐⠡"]
        case .alert:
            return ["⠁⠄", "⠂⡀", "⠄⠁", "⡀⠂"]
        case .expecting:
            return ["⠐⠂", "⠂⠐"]
        case .dozing:
            return ["⡀⢀", "⢀⡀"]
        case .sleeping:
            return ["⢀⡀"]
        }
    }

    // Awake the monolith is solid stone; drowsy and asleep it hollows out.
    private static func monolithFace(for mood: CompanionMood) -> String {
        switch mood {
        case .feasting, .alert, .expecting: return "▮"
        case .dozing, .sleeping: return "▯"
        }
    }
}

enum CompanionPersonaMode: String, CaseIterable, Equatable {
    case automatic
    case defaultOrb
    case cyberSignal
    case matrixAgent
    case amberEye
    case voidMonolith

    static var allCases: [CompanionPersonaMode] {
        [
            .cyberSignal,
            .matrixAgent,
            .amberEye,
            .voidMonolith,
        ]
    }

    var label: String {
        switch self {
        case .automatic: return "自动 Auto (follows theme)"
        case .defaultOrb: return "光球 Orb"
        // Source homages keep their original names, unstyled.
        case .cyberSignal: return "Laughing Man"
        case .matrixAgent: return "Digital Rain"
        case .amberEye: return "Folded Signal"
        case .voidMonolith: return "Monolith"
        }
    }

    var badge: String {
        switch self {
        case .automatic: return "PET AUTO"
        case .defaultOrb: return "PET ORB"
        case .cyberSignal: return "LAUGHING MAN"
        case .matrixAgent: return "DIGITAL RAIN"
        case .amberEye: return "FOLDED SIGNAL"
        case .voidMonolith: return "MONOLITH"
        }
    }

    var personaOverride: CompanionPersona? {
        switch self {
        case .automatic: return nil
        case .defaultOrb: return .defaultOrb
        case .cyberSignal: return .cyberSignal
        case .matrixAgent: return .matrixAgent
        case .amberEye: return .amberEye
        case .voidMonolith: return .voidMonolith
        }
    }

    var linkedTheme: EACCThemeName {
        switch self {
        case .matrixAgent:
            return .matrix
        case .amberEye:
            return .amber
        case .voidMonolith:
            return .voidTheme
        case .automatic, .defaultOrb, .cyberSignal:
            return .cyber
        }
    }
}

enum CompanionMood: Equatable {
    case feasting
    case alert
    case expecting
    case dozing
    case sleeping

    func menuFace(frame: Int) -> String {
        let frames: [String]
        switch self {
        case .feasting:
            frames = ["^_^", "^o^", "^_^", ">_<"]
        case .alert:
            frames = ["o_o", "O_O", "o_o", "o.o"]
        case .expecting:
            frames = ["._.", "o_o", "._.", "o.o"]
        case .dozing:
            frames = ["-_-", "-.-", "-_-", "u_u"]
        case .sleeping:
            frames = ["z_z", "-_-", "z_z", "-.-"]
        }
        return frames[frame % frames.count]
    }

    func accent(for theme: EACCThemeColors) -> Color {
        switch self {
        case .feasting: return theme.accent
        case .alert: return theme.accent.opacity(0.8)
        case .expecting: return theme.accent.opacity(0.7)
        case .dozing: return purpleAccent
        case .sleeping: return theme.textMuted
        }
    }

    var badge: String {
        switch self {
        case .feasting: return "LIVE FEED"
        case .alert: return "SNIFFING"
        case .expecting: return "AWAITING HOST"
        case .dozing: return "LIGHT DOZE"
        case .sleeping: return "HIBERNATING"
        }
    }
}

@Observable
final class ViewModel {
    var sessions: [CodingSession] = []
    var codexRateLimits: CodexRateLimitSnapshot?
    var claudeUsage: ClaudeUsageSnapshot?
    var isLoading = true
    var lastUpdated: Date?
    var menuAnimationFrame = 0
    var companionPersonaMode: CompanionPersonaMode = ViewModel.loadCompanionPersonaMode()
    var selectedTheme: EACCThemeName = ViewModel.loadTheme()
    var companionCelebrationSequence = 0
    var companionCelebrationTitle = ""

    // Phase 0 + Phase 1: Preferences, Inbox & Delegation state
    var floatingPetVisible: Bool = TachiPreferences.shared.floatingPetVisible
    var soundEffectsEnabled: Bool = TachiPreferences.shared.soundEffectsEnabled
    var focusModeEnabled: Bool = TachiPreferences.shared.focusModeEnabled
    var allowCodexRemoteCredits: Bool = TachiPreferences.shared.allowCodexRemoteCredits
    var launchAtLoginEnabled: Bool = TachiPreferences.shared.launchAtLoginEnabled
    var availableCLIs: [AvailableCLI] = []

    // Phase 2 + Phase 3: Native Flow Shield, Budget Autopilot, Digest, Hotkey & Voice
    var focusTimer = FocusTimerState(durationMinutes: TachiPreferences.shared.focusDurationMinutes)
    var ambientSoundscape: AmbientSoundscape = AmbientSoundscape(rawValue: TachiPreferences.shared.ambientSoundscapeRaw) ?? .warmRain
    var ambientVolume: Double = TachiPreferences.shared.ambientVolume
    var ambientPlaying: Bool = false
    var dailyBudgetLimitUSD: Double = TachiPreferences.shared.dailyBudgetLimitUSD
    var globalHotkeyPreset: GlobalHotkeyPreset = TachiPreferences.shared.globalHotkeyPreset
    var syncMacOSFocusShortcut: Bool = TachiPreferences.shared.syncMacOSFocusShortcut
    var showDailyDigest: Bool = false
    var showFlowControls: Bool = false
    var expandedInboxIds: Set<String> = []
    var isVoiceDictating: Bool = false
    var voiceDictationError: String? = nil
    var lastActionBanner: String? = nil

    private let ambientEngine = AmbientAudioEngine()

    var inboxItems: [InboxItem] = InboxStore.shared.allItems()
    var delegationTasks: [DelegationTask] = DelegationManager.shared.allTasks()

    // Quick Delegate Command Bar state
    var delegatePrompt: String = ""
    var delegateProjectPath: String = ""
    var delegateSkill: DelegationSkill = .auto
    var delegateEngine: DelegationEngine = TachiPreferences.shared.defaultDelegationEngine
    var delegateAttachments: [String] = []

    // Hooks wired by TachiApp
    var bridge: EACCBridge?
    var onManualUsageRefresh: (() -> Void)?
    var onManualSessionScan: (() -> Void)?
    var onFloatingPetVisibilityChanged: ((Bool) -> Void)?
    var onHotkeyPresetChanged: ((GlobalHotkeyPreset) -> Void)?

    var recipeRuntime: RecipeRuntime? {
        didSet { wireRecipeUpdates() }
    }

    var recipeSources: [RecipeSourceInfo] = []

    struct RecipeSourceInfo: Identifiable {
        let id: String
        let name: String
        var data: EACCSourceData
    }

    init() {
        InboxStore.shared.onChange = { [weak self] updated in
            guard let self else { return }
            let grew = updated.count > self.inboxItems.count
            self.inboxItems = updated
            if grew && self.focusTimer.isRunning {
                self.focusTimer.recordBatchedDelivery()
            }
        }
        DelegationManager.shared.onTasksChanged = { [weak self] updated in
            self?.delegationTasks = updated
        }
        Task { @MainActor [weak self] in
            let detected = await Task.detached(priority: .utility) {
                CLIAvailabilityDetector.detectAll()
            }.value
            self?.availableCLIs = detected
        }
    }

    private func wireRecipeUpdates() {
        recipeRuntime?.addSourceUpdateHandler { [weak self] id, data in
            DispatchQueue.main.async {
                guard let self else { return }
                let recipes = RecipeStore.loadAll()
                let name = recipes.first(where: { $0.id == id })?.name ?? id
                self.upsertSource(id: id, name: name, data: data)
            }
        }
    }

    @MainActor
    func upsertSource(id: String, name: String, data: EACCSourceData) {
        if let idx = recipeSources.firstIndex(where: { $0.id == id }) {
            recipeSources[idx].data = data
            return
        }
        recipeSources.append(RecipeSourceInfo(id: id, name: name, data: data))
    }

    var themeColors: EACCThemeColors {
        EACCThemeColors.forTheme(selectedTheme)
    }

    var panelThemeColors: EACCThemeColors {
        switch companionPersona {
        case .defaultOrb:
            return themeColors
        case .cyberSignal:
            return EACCThemeColors(
                bg: Color(red: 8.0 / 255.0, green: 13.0 / 255.0, blue: 20.0 / 255.0),
                cardBg: Color(red: 11.0 / 255.0, green: 19.0 / 255.0, blue: 28.0 / 255.0),
                cardBorder: Color(red: 56.0 / 255.0, green: 189.0 / 255.0, blue: 248.0 / 255.0).opacity(0.15),
                accent: Color(red: 56.0 / 255.0, green: 189.0 / 255.0, blue: 248.0 / 255.0),
                accentEdge: Color(red: 45.0 / 255.0, green: 212.0 / 255.0, blue: 191.0 / 255.0),
                textPrimary: Color(red: 241.0 / 255.0, green: 245.0 / 255.0, blue: 249.0 / 255.0),
                textSecondary: Color(red: 148.0 / 255.0, green: 163.0 / 255.0, blue: 184.0 / 255.0),
                textMuted: Color(red: 90.0 / 255.0, green: 107.0 / 255.0, blue: 126.0 / 255.0)
            )
        case .matrixAgent:
            return EACCThemeColors.forTheme(.matrix)
        case .amberEye:
            return EACCThemeColors.forTheme(.amber)
        case .voidMonolith:
            return EACCThemeColors.forTheme(.voidTheme)
        }
    }

    var refreshInterval: TimeInterval {
        get {
            let stored = UserDefaults.standard.double(forKey: "refreshInterval")
            return stored > 0 ? stored : 30
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "refreshInterval")
        }
    }

    var sessionRefreshInterval: TimeInterval { 15 }

    // MARK: - Sessions, Attention & Inbox Aggregates

    var activeSessions: [CodingSession] {
        sessions.filter {
            $0.status == .working
                || $0.status == .waitingForInput
                || ($0.processAlive && $0.status != .completed)
        }
    }

    var blockedSessions: [CodingSession] {
        sessions.filter(\.needsAttention)
    }

    var blockedSessionCount: Int {
        blockedSessions.count
    }

    var workingSessionCount: Int {
        sessions.filter { $0.status == .working }.count
    }

    var waitingSessionCount: Int {
        sessions.filter { $0.status == .waitingForInput }.count
    }

    var activeDelegationTasks: [DelegationTask] {
        delegationTasks.filter { $0.status.isActive }
    }

    var unreadInboxItems: [InboxItem] {
        inboxItems.filter { !$0.dismissed }
    }

    var inboxUnreadCount: Int {
        unreadInboxItems.count
    }

    var dominantSession: CodingSession? {
        sessions.sorted { lhs, rhs in
            if lhs.needsAttention != rhs.needsAttention { return lhs.needsAttention }
            if lhs.pulse != rhs.pulse { return lhs.pulse.rawValue > rhs.pulse.rawValue }
            return lhs.lastActivity > rhs.lastActivity
        }.first
    }

    var knownProjectPaths: [String] {
        var seen = Set<String>()
        var paths: [String] = []
        for session in sessions where !session.projectPath.isEmpty && session.projectPath.hasPrefix("/") {
            if seen.insert(session.projectPath).inserted {
                paths.append(session.projectPath)
            }
        }
        for item in inboxItems where !item.projectPath.isEmpty && item.projectPath.hasPrefix("/") {
            if seen.insert(item.projectPath).inserted {
                paths.append(item.projectPath)
            }
        }
        return paths
    }

    var companionTaskPreviewSessions: [CodingSession] {
        recentCompanionSessions(now: Date())
    }

    func recentCompanionSessions(now: Date) -> [CodingSession] {
        sessions.filter { session in
            guard session.status == .completed else { return true }
            let completedAt = completedSessionObservedAt[completionTrackingKey(for: session)]
                ?? inferredCompletionDate(for: session)
            return now.timeIntervalSince(completedAt) <= Self.completedSessionRetention
        }.sorted { lhs, rhs in
            if lhs.needsAttention != rhs.needsAttention { return lhs.needsAttention }
            if lhs.status != rhs.status {
                return sessionPriority(lhs.status) < sessionPriority(rhs.status)
            }
            if lhs.pulse != rhs.pulse { return lhs.pulse.rawValue > rhs.pulse.rawValue }
            return lhs.lastActivity > rhs.lastActivity
        }
    }

    var companionTaskSession: CodingSession? {
        companionTaskPreviewSessions.first
    }

    var companionTaskVisibleSessions: [CodingSession] {
        companionTaskPreviewSessions
    }

    static let companionTaskVisibleRowCap = 3
    static let completedSessionRetention: TimeInterval = 5 * 60
    static let completedSessionInferenceDelay: TimeInterval = 5 * 60

    var companionTaskOverflowCount: Int {
        let totalRows = companionTaskPreviewSessions.count + activeDelegationTasks.count + unreadInboxItems.count
        return max(0, totalRows - Self.companionTaskVisibleRowCap)
    }

    var shouldShowCompanionTaskPreview: Bool {
        companionTaskSession != nil || !activeDelegationTasks.isEmpty || !unreadInboxItems.isEmpty
    }

    var companionTaskHeader: String {
        let blocked = blockedSessionCount
        let openCount = companionTaskPreviewSessions.filter { $0.status != .completed }.count + activeDelegationTasks.count
        let inboxCount = inboxUnreadCount

        if blocked > 0 {
            return "\(blocked) needs attention · \(openCount) open"
        }
        if openCount > 0 && inboxCount > 0 {
            return "\(openCount) live · \(inboxCount) inbox"
        }
        if openCount > 1 {
            return "\(openCount) open sessions"
        }
        if openCount == 1 {
            return "Current task"
        }
        if inboxCount > 0 {
            return inboxCount == 1 ? "1 ready to review" : "\(inboxCount) ready to review"
        }
        let completedCount = companionTaskPreviewSessions.filter { $0.status == .completed }.count
        if completedCount > 0 {
            return completedCount == 1 ? "1 completed session" : "\(completedCount) completed sessions"
        }
        return "No active task"
    }

    var companionTaskSummary: String {
        if let session = companionTaskSession {
            if let live = session.liveStatusLine, !live.isEmpty {
                return live
            }
            if let summary = session.primaryTaskText {
                return summary
            }
            return session.projectName
        }
        return "Click pet or press ⌥Space to delegate."
    }

    var companionTaskContext: String {
        companionTaskOverflowCount > 0 ? "↓ \(companionTaskOverflowCount) more — scroll" : ""
    }

    var companionTaskFooter: String? {
        let footer = companionTaskContext.trimmingCharacters(in: .whitespacesAndNewlines)
        return footer.isEmpty ? nil : footer
    }

    @MainActor
    func openCompanionTask(_ session: CodingSession) {
        SessionLauncher.open(session)
    }

    // MARK: - Inbox & Delegation Actions

    @MainActor
    func prepareQuickDelegate(projectPath: String? = nil, attachments: [String] = []) {
        if let projectPath, !projectPath.isEmpty {
            delegateProjectPath = projectPath
        } else if delegateProjectPath.isEmpty {
            delegateProjectPath = dominantSession?.projectPath ?? knownProjectPaths.first ?? ""
        }
        if !attachments.isEmpty {
            for item in attachments where !delegateAttachments.contains(item) {
                delegateAttachments.append(item)
            }
        }
        delegateEngine = TachiPreferences.shared.defaultDelegationEngine
    }

    @MainActor
    func submitQuickDelegate() {
        let prompt = delegatePrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty || !delegateAttachments.isEmpty else { return }

        // Instant /focus command handled locally by Native Flow Shield without invoking any CLI
        if let focusCmd = FocusSlashCommand.parse(prompt) {
            switch focusCmd {
            case .start(let mins):
                startFocusTimer(minutes: mins)
                flashActionBanner("Focus shield started (\(focusTimer.durationMinutes)m)")
            case .pause:
                pauseFocusTimer()
                flashActionBanner("Focus shield paused")
            case .stop:
                resetFocusTimer()
                setFocusModeEnabled(false)
                flashActionBanner("Focus shield stopped")
            }
            delegatePrompt = ""
            delegateSkill = .auto
            delegateAttachments = []
            return
        }

        let effectivePrompt = prompt.isEmpty ? "Inspect and summarize the attached context." : prompt
        let targetProject = delegateProjectPath.isEmpty
            ? (dominantSession?.projectPath ?? "")
            : delegateProjectPath

        DelegationManager.shared.submit(
            prompt: effectivePrompt,
            requestedSkill: delegateSkill,
            requestedEngine: delegateEngine,
            projectPath: targetProject,
            attachments: delegateAttachments
        )

        delegatePrompt = ""
        delegateSkill = .auto
        delegateAttachments = []
    }

    @MainActor
    func toggleVoiceDictation() {
        voiceDictationError = nil
        VoiceDictationController.shared.start(
            onTranscript: { [weak self] transcript in
                self?.delegatePrompt = transcript
            },
            onStateChange: { [weak self] listening, errorMessage in
                self?.isVoiceDictating = listening
                self?.voiceDictationError = errorMessage
            }
        )
    }

    @MainActor
    func toggleInboxExpanded(id: String) {
        if expandedInboxIds.contains(id) {
            expandedInboxIds.remove(id)
        } else {
            expandedInboxIds.insert(id)
        }
    }

    @MainActor
    func wrapInboxProject(_ item: InboxItem) {
        guard !item.projectPath.isEmpty else { return }
        DelegationManager.shared.submit(
            prompt: "Review recent changes in \(item.projectName), check for obvious gaps, and draft a concise commit message and PR description.",
            requestedSkill: .housekeeping,
            requestedEngine: delegateEngine,
            projectPath: item.projectPath
        )
        flashActionBanner("Housekeeping started · \(item.projectName)")
    }

    @MainActor
    func retryInboxItem(_ item: InboxItem) {
        if DelegationManager.shared.retry(taskId: item.id) != nil {
            InboxStore.shared.dismiss(id: item.id)
            flashActionBanner("Retrying · \(item.projectName)")
        } else {
            flashActionBanner("Original task not in history")
        }
    }

    @MainActor
    func mergeInboxWorktree(_ item: InboxItem) {
        flashActionBanner("Merging worktree…")
        DelegationManager.shared.mergeWorktree(for: item) { [weak self] result in
            Task { @MainActor in
                switch result {
                case .success(let msg):
                    self?.flashActionBanner(msg)
                case .failure(let error):
                    self?.flashActionBanner(error.localizedDescription)
                }
            }
        }
    }

    @MainActor
    func cancelDelegation(id: String) {
        DelegationManager.shared.cancel(taskId: id)
    }

    @MainActor
    func dismissInboxItem(id: String) {
        InboxStore.shared.dismiss(id: id)
    }

    @MainActor
    func dismissAllInboxItems() {
        InboxStore.shared.dismissAll()
    }

    @MainActor
    func openInboxItemLocation(_ item: InboxItem) {
        let path = item.worktreePath ?? item.logPath ?? item.projectPath
        guard !path.isEmpty, FileManager.default.fileExists(atPath: path) else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    @MainActor
    func copyInboxItem(_ item: InboxItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        let content = item.detail ?? item.summary
        pb.setString(content, forType: .string)
        flashActionBanner("Copied to clipboard")
    }

    @MainActor
    func copyInboxCommit(_ item: InboxItem) {
        guard let msg = item.draftCommitMessage else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(msg, forType: .string)
        flashActionBanner("Commit message copied")
    }

    @MainActor
    func copyInboxPR(_ item: InboxItem) {
        var parts: [String] = []
        if let title = item.draftPRTitle, !title.isEmpty {
            parts.append("# \(title)")
        }
        if let body = item.draftPRBody, !body.isEmpty {
            parts.append(body)
        }
        guard !parts.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(parts.joined(separator: "\n\n"), forType: .string)
        flashActionBanner("PR draft copied")
    }

    @MainActor
    func confirmInboxCommit(_ item: InboxItem) {
        flashActionBanner("Committing…")
        DelegationManager.shared.confirmCommit(for: item) { [weak self] result in
            Task { @MainActor in
                switch result {
                case .success(let msg):
                    self?.flashActionBanner("Committed · \(msg)")
                case .failure(let error):
                    self?.flashActionBanner("Commit failed: \(error.localizedDescription)")
                }
            }
        }
    }

    @MainActor
    func openInboxExternalURL(_ item: InboxItem) {
        guard let raw = item.externalURL, let url = URL(string: raw) else { return }
        NSWorkspace.shared.open(url)
    }

    @MainActor
    func flashActionBanner(_ text: String) {
        lastActionBanner = text
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(4))
            if self?.lastActionBanner == text {
                self?.lastActionBanner = nil
            }
        }
    }

    // MARK: - Native Flow Shield (Focus Timer + Procedural Ambient Audio)

    @MainActor
    func startFocusTimer(minutes: Int? = nil) {
        if let minutes {
            TachiPreferences.shared.focusDurationMinutes = minutes
        }
        focusTimer.start(minutes: minutes)
        setFocusModeEnabled(true)
        if ambientSoundscape != .silence {
            ambientEngine.start(soundscape: ambientSoundscape, volume: ambientVolume)
            ambientPlaying = true
        }
        MacOSFocusShortcutBridge.sync(active: true)
        broadcastCurrentFocusState()
    }

    @MainActor
    func pauseFocusTimer() {
        focusTimer.pause()
        ambientEngine.stop()
        ambientPlaying = false
        MacOSFocusShortcutBridge.sync(active: false)
        broadcastCurrentFocusState()
    }

    @MainActor
    func resetFocusTimer(minutes: Int? = nil) {
        if let minutes {
            TachiPreferences.shared.focusDurationMinutes = minutes
        }
        focusTimer.reset(minutes: minutes)
        ambientEngine.stop()
        ambientPlaying = false
        MacOSFocusShortcutBridge.sync(active: false)
        broadcastCurrentFocusState()
    }

    @MainActor
    func tickFocusTimer() {
        guard focusTimer.isRunning else { return }
        let finished = focusTimer.tick()
        if finished {
            let batched = focusTimer.batchedInboxCount
            let mins = focusTimer.durationMinutes
            ambientEngine.stop()
            ambientPlaying = false
            setFocusModeEnabled(false)
            MacOSFocusShortcutBridge.sync(active: false)
            NotificationManager.shared.notifyFocusBlockComplete(
                minutes: mins,
                batchedCount: batched,
                soundEnabled: soundEffectsEnabled
            )
            flashActionBanner(
                batched > 0
                    ? "\(mins)m focus done · \(batched) batched in Inbox"
                    : "\(mins)m focus complete"
            )
            broadcastCurrentFocusState()
        } else if focusTimer.remainingSeconds % 5 == 0 {
            broadcastCurrentFocusState()
        }
    }

    @MainActor
    func setAmbientSoundscape(_ soundscape: AmbientSoundscape) {
        ambientSoundscape = soundscape
        TachiPreferences.shared.ambientSoundscapeRaw = soundscape.rawValue
        if soundscape == .silence {
            ambientEngine.stop()
            ambientPlaying = false
        } else if ambientPlaying || focusTimer.isRunning {
            ambientEngine.start(soundscape: soundscape, volume: ambientVolume)
            ambientPlaying = true
        } else {
            ambientEngine.update(soundscape: soundscape, volume: ambientVolume)
        }
    }

    @MainActor
    func setAmbientVolume(_ volume: Double) {
        ambientVolume = min(1.0, max(0.0, volume))
        TachiPreferences.shared.ambientVolume = ambientVolume
        ambientEngine.update(soundscape: ambientSoundscape, volume: ambientVolume)
    }

    @MainActor
    func toggleAmbientAudio() {
        if ambientPlaying {
            ambientEngine.stop()
            ambientPlaying = false
        } else {
            if ambientSoundscape == .silence {
                ambientSoundscape = .warmRain
                TachiPreferences.shared.ambientSoundscapeRaw = ambientSoundscape.rawValue
            }
            ambientEngine.start(soundscape: ambientSoundscape, volume: ambientVolume)
            ambientPlaying = true
        }
    }

    private func broadcastCurrentFocusState() {
        bridge?.broadcastFocusState(
            EACCFocusState(
                active: focusModeEnabled || focusTimer.isRunning,
                running: focusTimer.isRunning,
                durationMinutes: focusTimer.durationMinutes,
                remainingSeconds: focusTimer.remainingSeconds
            )
        )
    }

    // MARK: - Budget Autopilot & Daily Vibe Digest

    @MainActor
    func setDailyBudgetLimitUSD(_ limit: Double) {
        dailyBudgetLimitUSD = max(0, limit)
        TachiPreferences.shared.dailyBudgetLimitUSD = dailyBudgetLimitUSD
        evaluateBudgetAutopilot()
    }

    @MainActor
    func evaluateBudgetAutopilot() {
        let hasErrorLoop = sessions.contains { $0.attention == .errorLoop }
        let alerts = BudgetAutopilot.shared.evaluate(
            claudeUsage: claudeUsage,
            codexQuota: codexRateLimits,
            hasErrorLoop: hasErrorLoop,
            dailyBudgetLimitUSD: dailyBudgetLimitUSD
        )
        for alert in alerts {
            InboxStore.shared.upsert(
                InboxItem(
                    id: "autopilot-\(alert.id)",
                    kind: .alert,
                    title: alert.title,
                    summary: alert.body,
                    projectPath: dominantSession?.projectPath ?? "",
                    engineLabel: "Autopilot",
                    status: alert.urgent ? .failed : .needsAction,
                    createdAt: Date()
                )
            )
            NotificationManager.shared.notifyAutopilotAlert(
                alert,
                isFocusMode: focusModeEnabled,
                soundEnabled: soundEffectsEnabled
            )
        }
    }

    var dailyVibeDigest: DailyVibeDigest {
        DailyDigestBuilder.build(
            inboxItems: inboxItems,
            sessions: sessions,
            claudeUsage: claudeUsage,
            codexQuota: codexRateLimits
        )
    }

    @MainActor
    func copyDailyDigestMarkdown() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(dailyVibeDigest.markdownReport, forType: .string)
        flashActionBanner("Daily Vibe Digest copied")
    }

    @MainActor
    func openTodayDailyMemoryFile() {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let dir = NSHomeDirectory() + "/.eacc/memory/daily"
        let path = dir + "/" + df.string(from: Date()) + ".md"
        if FileManager.default.fileExists(atPath: path) {
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        } else {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? dailyVibeDigest.markdownReport.write(toFile: path, atomically: true, encoding: .utf8)
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        }
    }

    @MainActor
    func cleanupInboxWorktree(_ item: InboxItem) {
        guard let wt = item.worktreePath else { return }
        let repoRoot = GitSummaryHelper.repoRoot(for: item.projectPath)
        Task.detached(priority: .utility) {
            GitWorktreeSandbox.removeWorktree(
                worktreePath: wt,
                repoRoot: repoRoot,
                branchName: item.branchName
            )
            await MainActor.run {
                InboxStore.shared.dismiss(id: item.id)
            }
        }
    }

    // MARK: - Preference Toggles

    @MainActor
    func setFloatingPetVisible(_ visible: Bool) {
        floatingPetVisible = visible
        TachiPreferences.shared.floatingPetVisible = visible
        onFloatingPetVisibilityChanged?(visible)
    }

    @MainActor
    func setSoundEffectsEnabled(_ enabled: Bool) {
        soundEffectsEnabled = enabled
        TachiPreferences.shared.soundEffectsEnabled = enabled
    }

    @MainActor
    func setFocusModeEnabled(_ enabled: Bool) {
        focusModeEnabled = enabled
        TachiPreferences.shared.focusModeEnabled = enabled
        broadcastCurrentFocusState()
    }

    @MainActor
    func setAllowCodexRemoteCredits(_ enabled: Bool) {
        allowCodexRemoteCredits = enabled
        TachiPreferences.shared.allowCodexRemoteCredits = enabled
        Task { await refreshCodexQuota(force: true) }
    }

    @MainActor
    func setDefaultDelegationEngine(_ engine: DelegationEngine) {
        delegateEngine = engine
        TachiPreferences.shared.defaultDelegationEngine = engine
    }

    @MainActor
    func setGlobalHotkeyPreset(_ preset: GlobalHotkeyPreset) {
        globalHotkeyPreset = preset
        TachiPreferences.shared.globalHotkeyPreset = preset
        onHotkeyPresetChanged?(preset)
        flashActionBanner("Delegate hotkey: \(preset.shortLabel)")
    }

    @MainActor
    func setSyncMacOSFocusShortcut(_ enabled: Bool) {
        syncMacOSFocusShortcut = enabled
        TachiPreferences.shared.syncMacOSFocusShortcut = enabled
    }

    @MainActor
    func setLaunchAtLogin(_ enabled: Bool) {
        if TachiPreferences.shared.setLaunchAtLogin(enabled) {
            launchAtLoginEnabled = TachiPreferences.shared.launchAtLoginEnabled
        }
    }

    // MARK: - Task Text Helpers

    func companionTaskLine(for session: CodingSession) -> String {
        let candidates = [
            compactTaskPreviewText(session.taskTitle),
            compactTaskPreviewText(session.taskSummary),
            compactTaskPreviewText(session.slug),
        ].compactMap { $0 }

        if let candidate = candidates.first(where: {
            isMeaningfulTaskPreview($0, projectName: session.projectName)
        }) {
            return candidate
        }
        return session.projectName
    }

    func companionTaskProject(for session: CodingSession) -> String {
        session.projectName
    }

    func companionTaskShowsProjectBadge(for session: CodingSession) -> Bool {
        companionTaskLine(for: session).caseInsensitiveCompare(session.projectName) != .orderedSame
    }

    func companionTaskMeta(for session: CodingSession) -> String {
        session.statusMeta
    }

    private func compactTaskPreviewText(_ raw: String?) -> String? {
        guard var text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }

        if looksLikeAttachmentPrelude(text) {
            return nil
        }

        text = text.replacingOccurrences(
            of: #"^\s*[=\-:#>\[\]\(\)]+\s*"#,
            with: "",
            options: .regularExpression
        )
        text = text.replacingOccurrences(
            of: #"\s*[=\-:#>\[\]\(\)]+\s*$"#,
            with: "",
            options: .regularExpression
        )

        for delimiter in ["。", "！", "？", ". ", "! ", "? ", "\n"] {
            if let range = text.range(of: delimiter) {
                let head = String(text[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if head.count >= 10 {
                    text = head
                    break
                }
            }
        }

        if let range = text.range(of: ": "),
            text.distance(from: text.startIndex, to: range.lowerBound) < 18
        {
            let tail = String(text[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if tail.count >= 10 {
                text = tail
            }
        }

        guard !looksLikeOnlyAPath(text) else { return nil }

        if text.count > 84 {
            return String(text.prefix(81)) + "..."
        }
        return text
    }

    private func isMeaningfulTaskPreview(_ text: String, projectName: String) -> Bool {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalized.isEmpty { return false }
        if normalized == projectName.lowercased() { return false }
        if normalized == "codex"
            || normalized == "claude code"
            || normalized == "claude design"
            || normalized == "opencode"
            || normalized == "antigravity"
        {
            return false
        }
        if looksLikeAttachmentPrelude(text) {
            return false
        }
        return !looksLikeOnlyAPath(text)
    }

    private func looksLikeAttachmentPrelude(_ text: String) -> Bool {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return normalized.hasPrefix("# files mentioned by the user")
            || normalized.hasPrefix("files mentioned by the user")
    }

    private func looksLikeOnlyAPath(_ text: String) -> Bool {
        let slashCount = text.filter { $0 == "/" }.count
        if text.hasPrefix("/") && slashCount >= 2 {
            return true
        }
        if text.contains("/Users/") || text.contains("/src/") || text.contains("/main/") {
            return true
        }
        return false
    }

    // MARK: - Mood, Motion & Menu Bar Readout

    var companionMood: CompanionMood {
        if sessions.contains(where: { $0.pulse == .hot }) || !activeDelegationTasks.isEmpty { return .feasting }
        if sessions.contains(where: { $0.status == .working }) { return .alert }
        if waitingSessionCount > 0 || blockedSessionCount > 0 { return .expecting }
        if !sessions.isEmpty { return .dozing }
        return .sleeping
    }

    var companionPersona: CompanionPersona {
        companionPersonaMode.personaOverride ?? selectedTheme.defaultPersona
    }

    var companionHasMotion: Bool {
        sessions.contains(where: { $0.status == .working }) || !activeDelegationTasks.isEmpty
    }

    var companionMotionTempo: Double {
        let count = workingSessionCount + activeDelegationTasks.count
        guard count > 0 else { return 1.0 }
        return min(1.0 + 0.55 * Double(count), 4.0)
    }

    var companionHeadline: String {
        if blockedSessionCount > 0 {
            let count = blockedSessionCount
            return count == 1 ? "1 session needs your decision" : "\(count) sessions need your decision"
        }
        switch companionMood {
        case .feasting:
            let count = max(1, workingSessionCount + activeDelegationTasks.count)
            return count == 1 ? "Watching 1 live session" : "Watching \(count) live sessions"
        case .alert:
            return "Fresh session motion detected"
        case .expecting:
            return "Waiting for your next poke"
        case .dozing:
            return "Keeping one eye on warm threads"
        case .sleeping:
            return focusModeEnabled ? "Calm focus shield active" : "All agents quiet · ⌥Space"
        }
    }

    var companionSubtitle: String {
        if let blocked = blockedSessions.first, let line = blocked.liveStatusLine {
            return "\(blocked.projectName) · \(line)"
        }
        if let delegation = activeDelegationTasks.first {
            return "delegated: \(delegation.compactPrompt)"
        }
        if let session = dominantSession {
            return "watching in \(session.projectName)"
        }
        return "local sentinel · zero-key"
    }

    var companionAccent: Color {
        companionMood.accent(for: themeColors)
    }

    var companionPetAccent: Color {
        companionPersona.petAccent ?? companionAccent
    }

    var menuBarFace: String {
        let faceFrame = companionHasMotion ? menuAnimationFrame : 0
        return companionPersona.menuFace(mood: companionMood, frame: faceFrame)
    }

    var menuBarSuffix: String {
        var parts: [String] = []
        if focusTimer.isRunning {
            parts.append(focusTimer.formattedRemaining)
        }
        let blocked = blockedSessionCount
        if blocked > 0 {
            parts.append("!\(blocked)")
        }
        let activeCount = activeSessions.count + activeDelegationTasks.count
        if activeCount > 0 {
            parts.append("·\(activeCount)")
        }
        return parts.joined(separator: " ")
    }

    var menuBarText: String {
        let suffix = menuBarSuffix
        return suffix.isEmpty ? menuBarFace : "\(menuBarFace) \(suffix)"
    }

    var menuBarWidthTemplate: String {
        focusTimer.isRunning
            ? "\(companionPersona.menuFaceWidthSample) 88:88 !8 ·88"
            : "\(companionPersona.menuFaceWidthSample) !8 ·88"
    }

    // MARK: - Refresh Pipeline (Real End-to-End Refresh)

    @MainActor
    func refresh(force: Bool = false) async {
        onManualUsageRefresh?()
        if let onManualSessionScan {
            onManualSessionScan()
        } else {
            await refreshSessionPulse()
        }
        await refreshCodexQuota(force: force)
        lastUpdated = Date()
        isLoading = false
    }

    @MainActor
    func refreshSessionPulse() async {
        let updatedSessions = await Task.detached(priority: .utility) {
            SessionMonitor.shared.scanSessions()
        }.value
        applyScannedSessions(updatedSessions)
        await refreshCodexQuota(force: false)
    }

    @MainActor
    func applyScannedSessions(_ updatedSessions: [CodingSession]) {
        let previousSessions = sessions
        sessions = updatedSessions
        lastUpdated = Date()
        isLoading = false

        NotificationManager.shared.evaluateSessionAttention(
            sessions: updatedSessions,
            isFocusMode: focusModeEnabled,
            soundEnabled: soundEffectsEnabled
        )
        handleCompletedTasks(previous: previousSessions, current: updatedSessions)
        evaluateBudgetAutopilot()
    }

    @MainActor
    func refreshCodexQuota(force: Bool = false) async {
        async let rateLimitsTask = Task.detached(priority: .utility) {
            CodexAppServerRateLimitClient.shared.fetchCached(force: force)
        }.value
        async let resetCreditsTask = CodexResetCreditsClient.shared.fetch(force: force)

        let updatedRateLimits = await rateLimitsTask
        let resetCredits = await resetCreditsTask
        codexRateLimits = updatedRateLimits?.withResetCredits(resetCredits)
            ?? resetCredits.map(CodexRateLimitSnapshot.fromResetCredits)
        evaluateBudgetAutopilot()
    }

    @MainActor
    func advanceMenuAnimation() {
        menuAnimationFrame = (menuAnimationFrame + 1) % 240
    }

    @MainActor
    func setCompanionPersonaMode(_ mode: CompanionPersonaMode) {
        companionPersonaMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: Self.companionPersonaModeKey)
        setTheme(mode.linkedTheme)
    }

    @MainActor
    func setTheme(_ theme: EACCThemeName) {
        selectedTheme = theme
        UserDefaults.standard.set(theme.rawValue, forKey: Self.themeKey)
        bridge?.setTheme(theme.rawValue)
    }

    @MainActor
    func handleExternalThemeChange(_ themeName: String) {
        guard let theme = EACCThemeName(rawValue: themeName),
              theme != selectedTheme
        else { return }
        selectedTheme = theme
        UserDefaults.standard.set(theme.rawValue, forKey: Self.themeKey)
        let linkedMode = Self.defaultCompanionPersonaMode(for: theme)
        if companionPersonaMode != linkedMode {
            companionPersonaMode = linkedMode
            UserDefaults.standard.set(linkedMode.rawValue, forKey: Self.companionPersonaModeKey)
        }
    }

    // MARK: - Completed Task Tracking & Auto-Inbox Delivery

    private func sessionPriority(_ status: SessionStatus) -> Int {
        switch status {
        case .working: return 0
        case .waitingForInput: return 1
        case .idle: return 2
        case .completed: return 3
        }
    }

    private var seenCompletedSessionKeys: Set<String> = []
    private var completedSessionObservedAt: [String: Date] = [:]

    @MainActor
    private func handleCompletedTasks(previous: [CodingSession], current: [CodingSession]) {
        recordCompletedSessionObservations(current: current, now: Date())
        let currentCompletedKeys = Set(
            current
                .filter { $0.status == .completed }
                .map(completionKey(for:))
        )

        if previous.isEmpty && seenCompletedSessionKeys.isEmpty {
            seenCompletedSessionKeys = currentCompletedKeys
            return
        }

        let previousByID = Dictionary(uniqueKeysWithValues: previous.map { ($0.id, $0) })
        let newlyCompleted = current.filter { session in
            guard session.status == .completed else { return false }
            let key = completionKey(for: session)
            guard !seenCompletedSessionKeys.contains(key) else { return false }
            guard let old = previousByID[session.id] else { return false }
            return old.status != .completed
        }

        seenCompletedSessionKeys.formUnion(currentCompletedKeys)
        if seenCompletedSessionKeys.count > 256 {
            seenCompletedSessionKeys = Set(seenCompletedSessionKeys.suffix(128))
        }

        guard !newlyCompleted.isEmpty else { return }

        // Deliver newly completed sessions to the persistent Completed Inbox (with off-main git diff summary).
        for session in newlyCompleted {
            let title = companionTaskLine(for: session)
            let projectPath = session.projectPath
            let engineLabel = session.tool.rawValue
            let itemId = "session-\(session.tool.wireName)-\(session.id)"
            let fallbackSummary = session.primaryTaskText ?? "\(engineLabel) session finished"

            Task.detached(priority: .utility) {
                let diffStat = GitSummaryHelper.quickSummary(at: projectPath)
                InboxStore.shared.upsert(
                    InboxItem(
                        id: itemId,
                        kind: .sessionCompleted,
                        title: title,
                        summary: diffStat ?? fallbackSummary,
                        detail: session.taskSummary,
                        projectPath: projectPath,
                        engineLabel: engineLabel,
                        status: .readyForReview,
                        diffStat: diffStat,
                        createdAt: Date()
                    )
                )
            }
        }

        guard let latestCompletion = newlyCompleted.max(by: { $0.lastActivity < $1.lastActivity }) else {
            return
        }
        triggerCompanionCelebration(for: latestCompletion, totalCount: newlyCompleted.count)
    }

    func recordCompletedSessionObservations(current: [CodingSession], now: Date) {
        let currentKeys = Set(current.map(completionTrackingKey(for:)))
        completedSessionObservedAt = completedSessionObservedAt.filter { currentKeys.contains($0.key) }

        for session in current {
            let key = completionTrackingKey(for: session)
            if session.status == .completed {
                if completedSessionObservedAt[key] == nil {
                    completedSessionObservedAt[key] = now
                }
            } else {
                completedSessionObservedAt.removeValue(forKey: key)
            }
        }
    }

    private func completionTrackingKey(for session: CodingSession) -> String {
        "\(session.tool.wireName):\(session.id)"
    }

    private func inferredCompletionDate(for session: CodingSession) -> Date {
        session.signal == .completed
            ? session.lastActivity
            : session.lastActivity.addingTimeInterval(Self.completedSessionInferenceDelay)
    }

    private func completionKey(for session: CodingSession) -> String {
        "\(session.id)-\(session.status.label)-\(session.lastActivity.timeIntervalSince1970)"
    }

    @MainActor
    private func triggerCompanionCelebration(for session: CodingSession, totalCount: Int) {
        companionCelebrationTitle = totalCount > 1
            ? "\(totalCount) tasks completed"
            : (session.primaryTaskText ?? session.projectName)
        companionCelebrationSequence += 1
        NotificationManager.shared.playTaskCompletionCue(
            isFocusMode: focusModeEnabled,
            soundEnabled: soundEffectsEnabled
        )
    }

    // MARK: - Persistence Helpers

    private static let companionPersonaModeKey = "companionPersonaMode"
    private static let themeKey = "ritualTheme"

    private static func loadCompanionPersonaMode() -> CompanionPersonaMode {
        let raw = UserDefaults.standard.string(forKey: companionPersonaModeKey)
        if let raw,
           let mode = CompanionPersonaMode(rawValue: raw),
           mode != .automatic,
           mode != .defaultOrb
        {
            return mode
        }
        if let raw {
            switch raw {
            case "laughingMan":
                return .cyberSignal
            case "automatic", "defaultOrb", "bladeRunnerEye", "nervHex":
                return defaultCompanionPersonaMode(for: loadTheme())
            case "singularityVoid":
                return .voidMonolith
            default:
                break
            }
        }
        return defaultCompanionPersonaMode(for: loadTheme())
    }

    private static func defaultCompanionPersonaMode(for theme: EACCThemeName) -> CompanionPersonaMode {
        switch theme {
        case .cyber:
            return .cyberSignal
        case .matrix:
            return .matrixAgent
        case .amber:
            return .amberEye
        case .voidTheme:
            return .voidMonolith
        }
    }

    private static func loadTheme() -> EACCThemeName {
        let raw = UserDefaults.standard.string(forKey: themeKey)
        if let raw, let theme = EACCThemeName(rawValue: raw) {
            return theme
        }
        if let raw {
            switch raw {
            case "bladerunner", "blood": return .amber
            case "singularity": return .voidTheme
            default: break
            }
        }
        return .cyber
    }
}
