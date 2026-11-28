import SwiftUI

// MARK: - EACC Semantic Status Colors (theme-independent)

let redAccent = Color(red: 1.0, green: 0.28, blue: 0.28)
let purpleAccent = Color(red: 0.58, green: 0.38, blue: 1.0)
let matrixGreen = Color(red: 0, green: 0.9, blue: 0.4)

private let auroraGreen = Color(red: 52.0 / 255.0, green: 211.0 / 255.0, blue: 153.0 / 255.0)
private let auroraAmber = Color(red: 245.0 / 255.0, green: 158.0 / 255.0, blue: 11.0 / 255.0)
private let auroraRed = Color(red: 248.0 / 255.0, green: 113.0 / 255.0, blue: 113.0 / 255.0)
private let auroraMuted = Color(red: 148.0 / 255.0, green: 163.0 / 255.0, blue: 184.0 / 255.0)

// Whole-surface CRT flicker for the Matrix skin (design sn-flicker): steady
// for most of a 7s cycle, then two brief brightness drops near the end.
struct CRTFlickerModifier: ViewModifier {
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.keyframeAnimator(initialValue: 1.0, repeating: true) { view, value in
                view.opacity(value)
            } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(1.0, duration: 6.44)
                    LinearKeyframe(0.82, duration: 0.07)
                    LinearKeyframe(1.0, duration: 0.07)
                    LinearKeyframe(1.0, duration: 0.21)
                    LinearKeyframe(0.9, duration: 0.07)
                    LinearKeyframe(1.0, duration: 0.14)
                }
            }
        } else {
            content
        }
    }
}

// CRT scanline overlay for the Matrix skin (design .mtx-scan): thin dark
// lines every 4pt plus a bottom vignette. Shared by the menu panel and the
// companion bubble.
struct CRTScanlines: View {
    var body: some View {
        ZStack {
            Canvas { context, size in
                var y: CGFloat = 2
                while y < size.height {
                    context.fill(
                        Path(CGRect(x: 0, y: y, width: size.width, height: 1)),
                        with: .color(Color(red: 0, green: 0.1, blue: 0.04).opacity(0.22))
                    )
                    y += 4
                }
            }
            .blendMode(.overlay)

            RadialGradient(
                colors: [.clear, Color.black.opacity(0.4)],
                center: .top,
                startRadius: 40,
                endRadius: 560
            )
            .opacity(0.55)
        }
        .allowsHitTesting(false)
    }
}

private struct RitualPanelBackdrop: View {
    let themeColors: EACCThemeColors
    let accent: Color
    let theme: EACCThemeName

    private var baseColor: Color {
        switch theme {
        case .cyber:
            return Color(red: 0.055, green: 0.065, blue: 0.088)
        case .matrix:
            return Color(red: 0.025, green: 0.045, blue: 0.03)
        case .amber:
            return Color(red: 0.068, green: 0.055, blue: 0.048)
        case .voidTheme:
            return Color(red: 0.965, green: 0.961, blue: 0.945)
        }
    }

    var body: some View {
        ZStack {
            baseColor

            if theme == .matrix {
                MatrixRainView()
                    .opacity(0.08)
                CRTScanlines()
                    .opacity(0.35)
            }
        }
    }
}

private struct RitualDivider: View {
    let themeColors: EACCThemeColors
    let accent: Color

    var body: some View {
        Rectangle()
            .fill(themeColors.cardBorder)
            .frame(height: 0.5)
    }
}

private struct RitualSectionModifier: ViewModifier {
    let themeColors: EACCThemeColors
    let accent: Color

    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(themeColors.cardBg.opacity(0.65))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(themeColors.cardBorder, lineWidth: 0.75)
            )
    }
}

private struct RitualFieldModifier: ViewModifier {
    let themeColors: EACCThemeColors
    let accent: Color

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(themeColors.cardBg.opacity(0.8))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(themeColors.cardBorder, lineWidth: 0.75)
            )
    }
}

private struct RitualDataCardModifier: ViewModifier {
    let themeColors: EACCThemeColors
    let emphasis: Color
    let radius: CGFloat

    private var isLight: Bool {
        themeColors.bg == EACCThemeColors.forTheme(.voidTheme).bg
    }

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(isLight ? Color.black.opacity(0.028) : Color.white.opacity(0.032))
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        isLight ? Color.black.opacity(0.075) : Color.white.opacity(0.075),
                        lineWidth: 0.75
                    )
            )
    }
}

private struct AuroraStatusDot: View {
    let color: Color
    var isActive = true

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .shadow(color: isActive ? color.opacity(0.45) : .clear, radius: 4)
    }
}

private struct AuroraDashedDivider: View {
    var body: some View {
        Rectangle()
            .fill(auroraMuted.opacity(0.14))
            .frame(height: 0.5)
    }
}

private extension View {
    func ritualSection(themeColors: EACCThemeColors, accent: Color) -> some View {
        modifier(RitualSectionModifier(themeColors: themeColors, accent: accent))
    }

    func ritualField(themeColors: EACCThemeColors, accent: Color) -> some View {
        modifier(RitualFieldModifier(themeColors: themeColors, accent: accent))
    }

    func ritualDataCard(themeColors: EACCThemeColors, emphasis: Color? = nil, radius: CGFloat = 12) -> some View {
        modifier(
            RitualDataCardModifier(
                themeColors: themeColors,
                emphasis: emphasis ?? themeColors.accent,
                radius: radius
            )
        )
    }
}

// MARK: - Content View

private struct MenuContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct ContentView: View {
    @Bindable var vm: ViewModel

    private let panelWidth: CGFloat = 384
    private let scrollMaxHeight: CGFloat = 560
    @State private var measuredContentHeight: CGFloat = 0

    private var panelColors: EACCThemeColors {
        vm.panelThemeColors
    }

    private var skin: EACCThemeColors { panelColors }
    private var isLight: Bool { vm.selectedTheme == .voidTheme }
    private var subtleFill: Color { isLight ? Color.black.opacity(0.05) : Color.white.opacity(0.06) }

    var body: some View {
        VStack(spacing: 0) {
            header
            RitualDivider(themeColors: panelColors, accent: panelColors.accent)
            if vm.isLoading && vm.sessions.isEmpty {
                loadingView
            } else {
                scrollContent
            }
            RitualDivider(themeColors: panelColors, accent: panelColors.accent)
            footer
        }
        .frame(width: panelWidth)
        .clipped()
        .background {
            RitualPanelBackdrop(
                themeColors: panelColors,
                accent: panelColors.accent,
                theme: vm.selectedTheme
            )
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    isLight ? Color.black.opacity(0.10) : Color.white.opacity(0.10),
                    lineWidth: 0.75
                )
        )
        .shadow(color: .black.opacity(isLight ? 0.18 : 0.55), radius: 28, y: 16)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                QuickDelegateWindowController.shared.show(vm: vm)
            } label: {
                ZStack {
                    Circle()
                        .fill(subtleFill)
                    CompanionPetView(
                        persona: vm.companionPersona,
                        mood: vm.companionMood,
                        accent: vm.companionPetAccent,
                        themeColors: panelColors,
                        hasMotion: vm.companionHasMotion,
                        motionScale: 0.14,
                        motionTempo: vm.companionMotionTempo
                    )
                    .frame(width: 96, height: 96)
                    .scaleEffect(0.42)
                }
                .frame(width: 42, height: 42)
                .clipShape(Circle())
                .overlay(
                    Circle().strokeBorder(
                        vm.blockedSessionCount > 0
                            ? auroraAmber.opacity(0.65)
                            : (isLight ? Color.black.opacity(0.10) : Color.white.opacity(0.12)),
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(.plain)
            .help("Delegate to Tachi (\(vm.globalHotkeyPreset.shortLabel))")

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 6) {
                    Text(activeTaskTitle)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(panelColors.textPrimary)
                        .lineLimit(1)

                    if vm.blockedSessionCount > 0 {
                        Text("!\(vm.blockedSessionCount)")
                            .font(skin.mono(9.5, weight: .bold).monospacedDigit())
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(auroraAmber.opacity(0.20)))
                            .foregroundStyle(auroraAmber)
                    }
                }

                HStack(spacing: 5) {
                    if let todayCost = vm.claudeUsage?.today.costUSD, todayCost > 0 {
                        Text("\(formatCost(todayCost)) today")
                            .font(skin.mono(10.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(panelColors.textSecondary)
                        Text("·")
                            .foregroundStyle(panelColors.textMuted)
                    }
                    Text(activeTaskSubtitle)
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundStyle(panelColors.textMuted)
                        .lineLimit(1)
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

            CompanionPersonaMenu(vm: vm, accent: panelColors.accent)

            Button {
                Task { await vm.refresh(force: true) }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11.5, weight: .semibold))
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(subtleFill)
                    )
                    .foregroundStyle(panelColors.textSecondary)
            }
            .buttonStyle(.plain)
            .help("Refresh sessions, usage & quota")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }

    private var activeTaskTitle: String {
        let count = vm.activeSessions.count + vm.activeDelegationTasks.count
        if count == 1 { return "1 active session" }
        if count > 1 { return "\(count) active sessions" }
        return vm.focusModeEnabled ? "Flow shield active" : "All agents quiet"
    }

    private var activeTaskSubtitle: String {
        if let blocked = vm.blockedSessions.first {
            return "\(blocked.projectName) needs input"
        }
        guard let lastUpdated = vm.lastUpdated else { return "syncing…" }
        let seconds = max(0, Int(Date().timeIntervalSince(lastUpdated).rounded()))
        if seconds < 5 { return "synced now" }
        if seconds < 60 { return "synced \(seconds)s ago" }
        return "synced \(seconds / 60)m ago"
    }

    private var syncStatusText: String {
        let total = vm.recipeSources.count
        let connected = vm.recipeSources.filter { $0.data.connected }.count
        let pulse = "pulse \(Int(vm.sessionRefreshInterval))s"

        guard total > 0 else { return "all synced · \(pulse)" }
        if connected == total { return "all synced · \(pulse)" }
        return "\(connected)/\(total) synced · \(pulse)"
    }

    private var footer: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(auroraGreen)
                Text(syncStatusText)
                    .font(skin.mono(10, weight: .semibold))
                    .foregroundStyle(panelColors.textSecondary)
                    .lineLimit(1)
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

            Menu {
                Toggle(isOn: Binding(
                    get: { vm.floatingPetVisible },
                    set: { vm.setFloatingPetVisible($0) }
                )) {
                    Text("Show Desktop Pet")
                }

                Toggle(isOn: Binding(
                    get: { vm.focusModeEnabled },
                    set: { vm.setFocusModeEnabled($0) }
                )) {
                    Text("Calm Focus Shield (mute non-urgent)")
                }

                Toggle(isOn: Binding(
                    get: { vm.soundEffectsEnabled },
                    set: { vm.setSoundEffectsEnabled($0) }
                )) {
                    Text("Sound Cues")
                }

                Divider()

                Menu("Global Delegate Hotkey") {
                    ForEach(GlobalHotkeyPreset.allCases, id: \.self) { preset in
                        Button {
                            vm.setGlobalHotkeyPreset(preset)
                        } label: {
                            HStack {
                                Text(preset.label)
                                if vm.globalHotkeyPreset == preset {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Menu("Default Delegation Engine") {
                    ForEach(DelegationEngine.allCases, id: \.self) { engine in
                        Button {
                            vm.setDefaultDelegationEngine(engine)
                        } label: {
                            HStack {
                                Text(engine.displayName)
                                if vm.delegateEngine == engine {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Menu("Flow Soundscape") {
                    ForEach(AmbientSoundscape.allCases, id: \.self) { soundscape in
                        Button {
                            vm.setAmbientSoundscape(soundscape)
                        } label: {
                            HStack {
                                Text(soundscape.label)
                                if vm.ambientSoundscape == soundscape {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Menu("Daily Budget Alert") {
                    ForEach([0.0, 10.0, 25.0, 50.0, 100.0], id: \.self) { limit in
                        Button {
                            vm.setDailyBudgetLimitUSD(limit)
                        } label: {
                            HStack {
                                Text(limit == 0 ? "Off" : "$\(Int(limit)) / day")
                                if Int(vm.dailyBudgetLimitUSD) == Int(limit) {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Toggle(isOn: Binding(
                    get: { vm.syncMacOSFocusShortcut },
                    set: { vm.setSyncMacOSFocusShortcut($0) }
                )) {
                    Text("Sync macOS Focus (Shortcuts)")
                }

                Toggle(isOn: Binding(
                    get: { vm.allowCodexRemoteCredits },
                    set: { vm.setAllowCodexRemoteCredits($0) }
                )) {
                    Text("Fetch Codex Reset Credits (network)")
                }

                if TachiPreferences.shared.canManageLaunchAtLogin {
                    Toggle(isOn: Binding(
                        get: { vm.launchAtLoginEnabled },
                        set: { vm.setLaunchAtLogin($0) }
                    )) {
                        Text("Launch at Login")
                    }
                }

                Divider()

                Menu("Quota Refresh Interval") {
                    ForEach([15.0, 30.0, 60.0, 120.0], id: \.self) { interval in
                        Button {
                            vm.refreshInterval = interval
                        } label: {
                            HStack {
                                Text("\(Int(interval))s")
                                if vm.refreshInterval == interval {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                if !vm.availableCLIs.isEmpty {
                    Divider()
                    Text("CLIs: \(vm.availableCLIs.map(\.engine.label).joined(separator: ", "))")
                }
            } label: {
                footerIcon("slider.horizontal.3", tint: panelColors.textSecondary)
            }
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .help("Preferences")

            Button {
                if let url = URL(string: "https://e-acc.ai?server=127.0.0.1:3666") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                footerIcon("arrow.up.forward.app", tint: panelColors.accent)
            }
            .buttonStyle(.plain)
            .help("Open second-monitor altar")

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                footerIcon("power", tint: auroraRed)
            }
            .buttonStyle(.plain)
            .help("Quit Tachi")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(isLight ? Color.black.opacity(0.03) : Color.black.opacity(0.22))
    }

    private func footerIcon(_ systemName: String, tint: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 11, weight: .medium))
            .frame(width: 28, height: 26)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(subtleFill)
            )
            .foregroundStyle(tint.opacity(0.88))
    }

    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView()
                .scaleEffect(0.8)
            Text("Initializing ritual link...")
                .font(skin.mono(12))
                .foregroundStyle(panelColors.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var scrollContent: some View {
        // Measure the natural content height and clamp the ScrollView to
        // min(content, scrollMaxHeight). A plain `.frame(maxHeight:) +
        // .fixedSize(vertical:)` fights the ScrollView once content exceeds the
        // cap — fixedSize forces full content height, so the menu balloons and
        // the MenuBarExtra window oscillates. Measuring gives a definite,
        // capped, scrollable height with no layout cycle.
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                quickControlStrip
                if let banner = vm.lastActionBanner {
                    actionBannerView(banner)
                }
                if vm.showFlowControls || vm.focusTimer.isRunning || vm.ambientPlaying {
                    flowShieldCard
                }
                if vm.showDailyDigest {
                    dailyDigestCard
                }
                if !vm.blockedSessions.isEmpty || !vm.activeDelegationTasks.isEmpty || !vm.unreadInboxItems.isEmpty {
                    sentinelInboxCard
                }
                if let usage = vm.claudeUsage,
                   usage.month.costUSD > 0 || !usage.month.models.isEmpty {
                    claudeUsageCard(usage)
                }
                if let snapshot = vm.codexRateLimits {
                    codexUsageSection(snapshot)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .background(
                GeometryReader { geo in
                    Color.clear.preference(key: MenuContentHeightKey.self, value: geo.size.height)
                }
            )
        }
        .frame(maxWidth: .infinity)
        .frame(height: measuredContentHeight <= 0
            ? nil
            : min(measuredContentHeight, scrollMaxHeight))
        .onPreferenceChange(MenuContentHeightKey.self) { measuredContentHeight = $0 }
    }

    private var companionSection: some View {
        CompanionCard(vm: vm)
    }

    // MARK: - Quick Delegation & Flow Controls

    private var quickControlStrip: some View {
        VStack(spacing: 8) {
            // Spotlight-style pseudo-input launcher
            Button {
                QuickDelegateWindowController.shared.show(vm: vm)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(panelColors.accent)
                    Text("Delegate anything to Tachi…")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(panelColors.textSecondary)
                    Spacer()
                    if !vm.globalHotkeyPreset.shortLabel.isEmpty && vm.globalHotkeyPreset != .disabled {
                        Text(vm.globalHotkeyPreset.shortLabel)
                            .font(skin.mono(9.5, weight: .medium))
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 2)
                            .background(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(subtleFill)
                            )
                            .foregroundStyle(panelColors.textMuted)
                    }
                }
                .padding(.horizontal, 11)
                .frame(height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isLight ? Color.black.opacity(0.035) : Color.white.opacity(0.045))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            isLight ? Color.black.opacity(0.09) : Color.white.opacity(0.09),
                            lineWidth: 0.75
                        )
                )
            }
            .buttonStyle(.plain)
            .help("Open Quick Delegate command bar (\(vm.globalHotkeyPreset.shortLabel))")

            // Compact tool strip
            HStack(spacing: 6) {
                controlToggleButton(
                    icon: vm.focusTimer.isRunning || vm.focusModeEnabled ? "moon.fill" : "moon",
                    label: vm.focusTimer.isRunning ? vm.focusTimer.formattedRemaining : "Focus",
                    active: vm.showFlowControls || vm.focusTimer.isRunning || vm.focusModeEnabled,
                    tint: purpleAccent
                ) {
                    vm.showFlowControls.toggle()
                }
                .help("Native Flow Shield (Focus timer & ambient audio)")

                controlToggleButton(
                    icon: "doc.text",
                    label: "Digest",
                    active: vm.showDailyDigest,
                    tint: auroraGreen
                ) {
                    vm.showDailyDigest.toggle()
                }
                .help("Daily Vibe Digest")

                controlToggleButton(
                    icon: vm.floatingPetVisible ? "sparkles" : "eye.slash",
                    label: "Pet",
                    active: vm.floatingPetVisible,
                    tint: panelColors.accent
                ) {
                    vm.setFloatingPetVisible(!vm.floatingPetVisible)
                }
                .help(vm.floatingPetVisible ? "Hide desktop pet" : "Show desktop pet")

                controlToggleButton(
                    icon: vm.soundEffectsEnabled ? "speaker.wave.2" : "speaker.slash",
                    label: "",
                    active: vm.soundEffectsEnabled,
                    tint: panelColors.textPrimary
                ) {
                    vm.setSoundEffectsEnabled(!vm.soundEffectsEnabled)
                }
                .help(vm.soundEffectsEnabled ? "Mute sound cues" : "Enable sound cues")
            }
        }
    }

    private func actionBannerView(_ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(panelColors.accent)
            Text(text)
                .font(skin.mono(10, weight: .semibold))
                .foregroundStyle(panelColors.textPrimary)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(panelColors.accent.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(panelColors.accent.opacity(0.28), lineWidth: 1)
        )
    }

    // MARK: - Native Flow Shield Card (Focus Timer + Procedural Ambient Audio)

    private var flowShieldCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Text("Flow Shield")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(panelColors.textPrimary)
                Spacer()
                Button {
                    vm.setFocusModeEnabled(!vm.focusModeEnabled)
                } label: {
                    Text(vm.focusModeEnabled ? "Calm Mute On" : "Calm Mute Off")
                        .font(.system(size: 10, weight: .medium))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(vm.focusModeEnabled ? purpleAccent.opacity(0.16) : subtleFill)
                        )
                        .foregroundStyle(vm.focusModeEnabled ? purpleAccent : panelColors.textMuted)
                }
                .buttonStyle(.plain)
                .help("Silence routine completion notifications during flow")
            }

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(vm.focusTimer.formattedRemaining)
                        .font(skin.mono(26, weight: .bold).monospacedDigit())
                        .foregroundStyle(panelColors.textPrimary)
                    if vm.focusTimer.batchedInboxCount > 0 {
                        Text("\(vm.focusTimer.batchedInboxCount) batched in inbox")
                            .font(skin.mono(9, weight: .medium))
                            .foregroundStyle(purpleAccent)
                    } else {
                        Text(vm.focusTimer.isRunning ? "deep flow active" : "\(vm.focusTimer.durationMinutes)m focus block")
                            .font(skin.mono(9, weight: .medium))
                            .foregroundStyle(panelColors.textMuted)
                    }
                }

                Spacer()

                HStack(spacing: 4) {
                    ForEach([25, 50, 90], id: \.self) { mins in
                        let selected = vm.focusTimer.durationMinutes == mins
                        Button {
                            vm.resetFocusTimer(minutes: mins)
                        } label: {
                            Text("\(mins)m")
                                .font(skin.mono(9, weight: selected ? .bold : .medium))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(selected ? purpleAccent.opacity(0.18) : auroraMuted.opacity(0.08))
                                )
                                .foregroundStyle(selected ? purpleAccent : panelColors.textMuted)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Button {
                    if vm.focusTimer.isRunning {
                        vm.pauseFocusTimer()
                    } else {
                        vm.startFocusTimer()
                    }
                } label: {
                    Image(systemName: vm.focusTimer.isRunning ? "pause.fill" : "play.fill")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 28, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(purpleAccent.opacity(0.20))
                        )
                        .foregroundStyle(purpleAccent)
                }
                .buttonStyle(.plain)
                .help(vm.focusTimer.isRunning ? "Pause focus block" : "Start focus block")

                Button {
                    vm.resetFocusTimer()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 26, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(auroraMuted.opacity(0.10))
                        )
                        .foregroundStyle(panelColors.textSecondary)
                }
                .buttonStyle(.plain)
                .help("Reset focus timer")
            }

            // Thin progress rail
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(auroraMuted.opacity(0.12))
                    Capsule()
                        .fill(purpleAccent)
                        .frame(width: max(0, geo.size.width * vm.focusTimer.progress))
                }
            }
            .frame(height: 3)

            AuroraDashedDivider()

            // Procedural ambient soundscape controls
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    ForEach(AmbientSoundscape.allCases, id: \.self) { soundscape in
                        let selected = vm.ambientSoundscape == soundscape
                        Button {
                            vm.setAmbientSoundscape(soundscape)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: soundscape.icon)
                                    .font(.system(size: 9, weight: .semibold))
                                Text(soundscape.label)
                                    .font(skin.mono(9, weight: selected ? .bold : .medium))
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(selected ? panelColors.accent.opacity(0.16) : auroraMuted.opacity(0.06))
                            )
                            .foregroundStyle(selected ? panelColors.accent : panelColors.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    Button {
                        vm.toggleAmbientAudio()
                    } label: {
                        Image(systemName: vm.ambientPlaying ? "stop.fill" : "waveform")
                            .font(.system(size: 10, weight: .bold))
                            .frame(width: 24, height: 24)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill((vm.ambientPlaying ? panelColors.accent : auroraMuted).opacity(0.14))
                            )
                            .foregroundStyle(vm.ambientPlaying ? panelColors.accent : panelColors.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .help(vm.ambientPlaying ? "Stop ambient audio" : "Play ambient audio")
                }

                if vm.ambientSoundscape != .silence {
                    HStack(spacing: 8) {
                        Image(systemName: "speaker.wave.1")
                            .font(.system(size: 9))
                            .foregroundStyle(panelColors.textMuted)
                        Slider(
                            value: Binding(
                                get: { vm.ambientVolume },
                                set: { vm.setAmbientVolume($0) }
                            ),
                            in: 0.05...1.0
                        )
                        .controlSize(.mini)
                        .tint(panelColors.accent)
                        Text("\(Int((vm.ambientVolume * 100).rounded()))%")
                            .font(skin.mono(9, weight: .medium).monospacedDigit())
                            .foregroundStyle(panelColors.textMuted)
                            .frame(width: 30, alignment: .trailing)
                    }
                }
            }
        }
        .padding(14)
        .ritualDataCard(themeColors: panelColors, emphasis: purpleAccent, radius: 12)
    }

    // MARK: - Daily Vibe Digest Card

    private var dailyDigestCard: some View {
        let digest = vm.dailyVibeDigest
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Daily Digest")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(panelColors.textPrimary)
                Spacer()
                Text(digest.dateLabel)
                    .font(skin.mono(10, weight: .regular).monospacedDigit())
                    .foregroundStyle(panelColors.textMuted)
            }

            HStack(spacing: 12) {
                digestMetric("DELIVERED", value: "\(digest.deliveredCount)", tint: auroraGreen)
                digestMetric("IDEAS", value: "\(digest.ideasCount)", tint: auroraAmber)
                digestMetric("OPEN", value: "\(digest.openSessionsCount)", tint: panelColors.accent)
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(formatCost(digest.todayCostUSD))
                        .font(skin.mono(12, weight: .bold).monospacedDigit())
                        .foregroundStyle(panelColors.accent)
                    Text(formatCount(digest.todayTokens))
                        .font(skin.mono(9, weight: .medium).monospacedDigit())
                        .foregroundStyle(panelColors.textMuted)
                }
            }

            if !digest.projectsTouched.isEmpty {
                Text("Projects: \(digest.projectsTouched.joined(separator: " · "))")
                    .font(skin.mono(9, weight: .medium))
                    .foregroundStyle(panelColors.textSecondary)
                    .lineLimit(1)
            }

            if digest.highlights.isEmpty {
                Text("No completed deliveries yet today — press ⌥Space to delegate.")
                    .font(skin.mono(10, weight: .medium))
                    .foregroundStyle(panelColors.textMuted)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(digest.highlights.prefix(4).enumerated()), id: \.offset) { _, line in
                        Text("• \(line)")
                            .font(skin.mono(10, weight: .medium))
                            .foregroundStyle(panelColors.textPrimary)
                            .lineLimit(1)
                    }
                }
            }

            HStack(spacing: 8) {
                Button {
                    vm.copyDailyDigestMarkdown()
                } label: {
                    Label("Copy Markdown", systemImage: "doc.on.doc")
                        .font(skin.mono(10, weight: .bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(auroraGreen.opacity(0.14))
                        )
                        .foregroundStyle(auroraGreen)
                }
                .buttonStyle(.plain)

                Button {
                    vm.openTodayDailyMemoryFile()
                } label: {
                    Label("Open Log", systemImage: "doc.text")
                        .font(skin.mono(10, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(auroraMuted.opacity(0.10))
                        )
                        .foregroundStyle(panelColors.textSecondary)
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
        .padding(14)
        .ritualDataCard(themeColors: panelColors, emphasis: auroraGreen, radius: 12)
    }

    private func digestMetric(_ label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(skin.mono(14, weight: .bold).monospacedDigit())
                .foregroundStyle(tint)
            Text(label)
                .font(skin.mono(8, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(panelColors.textMuted)
        }
    }

    private func controlToggleButton(
        icon: String,
        label: String,
        active: Bool,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .medium))
                if !label.isEmpty {
                    Text(label)
                        .font(.system(size: 11, weight: active ? .semibold : .medium))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, label.isEmpty ? 9 : 10)
            .frame(maxWidth: label.isEmpty ? nil : .infinity)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(active ? tint.opacity(0.14) : subtleFill)
            )
            .foregroundStyle(active ? tint : panelColors.textSecondary)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Active Sentinel & Inbox Card (Always accessible even if floating pet is hidden)

    private var sentinelInboxCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(vm.blockedSessionCount > 0 ? "Needs Attention" : "Inbox")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(vm.blockedSessionCount > 0 ? auroraAmber : panelColors.textPrimary)
                Spacer()
                if vm.inboxUnreadCount > 0 {
                    Button("Clear") {
                        vm.dismissAllInboxItems()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(panelColors.textMuted)
                }
            }

            // Blocked sessions pinned first
            ForEach(vm.blockedSessions.prefix(3)) { session in
                Button {
                    vm.openCompanionTask(session)
                } label: {
                    HStack(spacing: 8) {
                        Text(session.attention.badge)
                            .font(skin.mono(8, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill((session.attention == .errorLoop ? auroraRed : auroraAmber).opacity(0.16))
                            )
                            .foregroundStyle(session.attention == .errorLoop ? auroraRed : auroraAmber)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.projectName)
                                .font(skin.mono(10, weight: .bold))
                                .foregroundStyle(panelColors.textPrimary)
                                .lineLimit(1)
                            Text(session.liveStatusLine ?? session.displayTitle)
                                .font(skin.mono(10, weight: .medium))
                                .foregroundStyle(panelColors.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.forward")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(panelColors.accent)
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(auroraAmber.opacity(0.06)))
                }
                .buttonStyle(.plain)
            }

            // Active delegations
            ForEach(vm.activeDelegationTasks.prefix(3)) { task in
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.55)
                        .frame(width: 14, height: 14)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(task.resolvedSkill.label) · \(task.projectName)")
                            .font(skin.mono(9, weight: .bold))
                            .foregroundStyle(panelColors.accent)
                        Text(task.outputSummary ?? task.compactPrompt)
                            .font(skin.mono(10, weight: .medium))
                            .foregroundStyle(panelColors.textPrimary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button {
                        vm.cancelDelegation(id: task.id)
                    } label: {
                        Image(systemName: "xmark.circle")
                            .font(.system(size: 12))
                            .foregroundStyle(panelColors.textMuted)
                    }
                    .buttonStyle(.plain)
                    .help("Cancel")
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(panelColors.accent.opacity(0.06)))
            }

            // Unread completed inbox items
            if !vm.unreadInboxItems.isEmpty {
                if !vm.blockedSessions.isEmpty || !vm.activeDelegationTasks.isEmpty {
                    AuroraDashedDivider()
                }
                ForEach(vm.unreadInboxItems.prefix(4)) { item in
                    menuInboxRow(item)
                }
            }
        }
        .padding(14)
        .ritualDataCard(
            themeColors: panelColors,
            emphasis: vm.blockedSessionCount > 0 ? auroraAmber : panelColors.accent,
            radius: 12
        )
    }

    private func menuInboxRow(_ item: InboxItem) -> some View {
        let tint: Color = item.status == .failed ? auroraRed : (item.status == .idea ? auroraAmber : auroraGreen)
        let isExpanded = vm.expandedInboxIds.contains(item.id)
        let expandableBody: String? = {
            var blocks: [String] = []
            if let branch = item.branchName, !branch.isEmpty {
                blocks.append("Branch: \(branch)")
            }
            if let msg = item.draftCommitMessage, !msg.isEmpty {
                blocks.append("Commit Draft:\n\(msg)")
            }
            if let prTitle = item.draftPRTitle, !prTitle.isEmpty {
                blocks.append("PR Title: \(prTitle)")
            }
            if let prBody = item.draftPRBody, !prBody.isEmpty {
                blocks.append("PR Body:\n\(prBody)")
            } else if let detail = item.detail?.trimmingCharacters(in: .whitespacesAndNewlines), !detail.isEmpty {
                blocks.append(String(detail.prefix(1200)))
            }
            return blocks.isEmpty ? nil : blocks.joined(separator: "\n\n")
        }()

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(item.status.badge)
                    .font(skin.mono(8, weight: .bold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(tint.opacity(0.14)))
                    .foregroundStyle(tint)
                Text("\(item.projectName) · \(item.engineLabel)")
                    .font(skin.mono(9, weight: .medium))
                    .foregroundStyle(panelColors.textMuted)
                    .lineLimit(1)
                Spacer()
                if expandableBody != nil {
                    Button {
                        vm.toggleInboxExpanded(id: item.id)
                    } label: {
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(panelColors.textMuted)
                    }
                    .buttonStyle(.plain)
                    .help(isExpanded ? "Collapse detail" : "Inspect full detail")
                }

                Button {
                    vm.copyInboxItem(item)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10))
                        .foregroundStyle(panelColors.textSecondary)
                }
                .buttonStyle(.plain)
                .help("Copy summary")

                if item.externalURL != nil {
                    Button {
                        vm.openInboxExternalURL(item)
                    } label: {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 10))
                            .foregroundStyle(panelColors.accent)
                    }
                    .buttonStyle(.plain)
                    .help("Open CI run in browser")
                }

                if item.worktreePath != nil || item.logPath != nil {
                    Button {
                        vm.openInboxItemLocation(item)
                    } label: {
                        Image(systemName: "folder")
                            .font(.system(size: 10))
                            .foregroundStyle(panelColors.accent)
                    }
                    .buttonStyle(.plain)
                    .help("Open worktree or log")
                }

                if item.worktreePath != nil {
                    Button {
                        vm.cleanupInboxWorktree(item)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10))
                            .foregroundStyle(auroraRed.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                    .help("Remove isolated worktree & dismiss")
                }

                Button {
                    vm.dismissInboxItem(id: item.id)
                } label: {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(auroraGreen)
                }
                .buttonStyle(.plain)
                .help("Mark reviewed")
            }

            Button {
                if expandableBody != nil {
                    vm.toggleInboxExpanded(id: item.id)
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(skin.display(12, weight: .semibold))
                        .foregroundStyle(panelColors.textPrimary)
                        .lineLimit(isExpanded ? 3 : 1)

                    Text(item.diffStat ?? item.summary)
                        .font(skin.mono(10, weight: .medium))
                        .foregroundStyle(panelColors.textSecondary)
                        .lineLimit(isExpanded ? 4 : 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded, let bodyText = expandableBody {
                ScrollView {
                    Text(bodyText)
                        .font(skin.mono(9.5, weight: .regular))
                        .foregroundStyle(panelColors.textSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 120)
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.black.opacity(0.22))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(panelColors.cardBorder, lineWidth: 1)
                )
            }

            if item.hasCommitDraft || item.hasPRDraft || item.worktreePath != nil || item.status == .failed || item.kind == .sessionCompleted {
                HStack(spacing: 6) {
                    if item.kind == .sessionCompleted && !item.projectPath.isEmpty {
                        Button {
                            vm.wrapInboxProject(item)
                        } label: {
                            Text("Wrap")
                                .font(skin.mono(9, weight: .bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(panelColors.accent.opacity(0.14))
                                )
                                .foregroundStyle(panelColors.accent)
                        }
                        .buttonStyle(.plain)
                        .help("Draft commit message & PR description")
                    }

                    if item.status == .failed && item.kind == .delegationResult {
                        Button {
                            vm.retryInboxItem(item)
                        } label: {
                            Text("Retry")
                                .font(skin.mono(9, weight: .bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(auroraAmber.opacity(0.16))
                                )
                                .foregroundStyle(auroraAmber)
                        }
                        .buttonStyle(.plain)
                        .help("Retry delegated task")
                    }

                    if item.worktreePath != nil && item.branchName != nil {
                        Button {
                            vm.mergeInboxWorktree(item)
                        } label: {
                            Text("Merge Branch")
                                .font(skin.mono(9, weight: .bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(auroraGreen.opacity(0.16))
                                )
                                .foregroundStyle(auroraGreen)
                        }
                        .buttonStyle(.plain)
                        .help("Merge isolated worktree branch into current branch (requires clean tree)")
                    }

                    if item.hasCommitDraft {
                        Button {
                            vm.confirmInboxCommit(item)
                        } label: {
                            Text("Confirm Commit")
                                .font(skin.mono(9, weight: .bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(panelColors.accent.opacity(0.16))
                                )
                                .foregroundStyle(panelColors.accent)
                        }
                        .buttonStyle(.plain)
                        .help("Stage & commit with drafted message")

                        Button {
                            vm.copyInboxCommit(item)
                        } label: {
                            Text("Copy Msg")
                                .font(skin.mono(9, weight: .semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(auroraMuted.opacity(0.10))
                                )
                                .foregroundStyle(panelColors.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }

                    if item.hasPRDraft {
                        Button {
                            vm.copyInboxPR(item)
                        } label: {
                            Text("Copy PR")
                                .font(skin.mono(9, weight: .semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(auroraMuted.opacity(0.10))
                                )
                                .foregroundStyle(panelColors.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }
                .padding(.top, 2)
            }
        }
        .padding(.vertical, 3)
    }

    // MARK: - Claude Usage

    private func claudeUsageCard(_ usage: ClaudeUsageSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .firstTextBaseline) {
                Text("Claude Code")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(panelColors.textPrimary)
                Spacer()
                Text("Local")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(panelColors.textMuted)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(formatCost(usage.today.costUSD))
                    .font(skin.mono(22, weight: .semibold).monospacedDigit())
                    .foregroundStyle(panelColors.textPrimary)
                Text("today · \(formatCount(usage.today.totalTokens))")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(panelColors.textMuted)
                Spacer()
            }

            HStack(spacing: 16) {
                claudeUsagePeriod("7d", window: usage.week)
                claudeUsagePeriod("30d", window: usage.month)
                Spacer()
            }

            if !usage.week.models.isEmpty {
                VStack(spacing: 6) {
                    AuroraDashedDivider()
                    ForEach(usage.week.models) { model in
                        claudeUsageModelRow(model)
                    }
                }
            }
        }
        .padding(14)
        .ritualDataCard(themeColors: panelColors, emphasis: panelColors.accent, radius: 12)
    }

    private func claudeUsagePeriod(_ label: String, window: ClaudeUsageWindow) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(panelColors.textMuted)
            Text(formatCost(window.costUSD))
                .font(skin.mono(11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(panelColors.textSecondary)
            Text(formatCount(window.totalTokens))
                .font(skin.mono(10, weight: .regular).monospacedDigit())
                .foregroundStyle(panelColors.textMuted)
        }
    }

    private func claudeUsageModelRow(_ model: ClaudeModelUsage) -> some View {
        HStack(spacing: 8) {
            Text(shortClaudeModelName(model.model))
                .font(skin.mono(10.5, weight: .regular))
                .foregroundStyle(panelColors.textSecondary)
                .lineLimit(1)
            Spacer()
            Text(formatCost(model.costUSD))
                .font(skin.mono(10.5, weight: .medium).monospacedDigit())
                .foregroundStyle(panelColors.textPrimary)
            Text(formatCount(model.totalTokens))
                .font(skin.mono(9.5, weight: .regular).monospacedDigit())
                .foregroundStyle(panelColors.textMuted)
                .frame(width: 46, alignment: .trailing)
        }
    }

    /// Shorten model ids for display: strip the "claude-" prefix and any trailing
    /// YYYYMMDD date suffix ("claude-haiku-4-5-20251001" → "haiku-4-5").
    private func shortClaudeModelName(_ model: String) -> String {
        var name = model
        if name.hasPrefix("claude-") {
            name = String(name.dropFirst("claude-".count))
        }
        name = name.replacingOccurrences(
            of: #"-\d{8}$"#,
            with: "",
            options: .regularExpression
        )
        return name.isEmpty ? model : name
    }

    // MARK: - Codex Usage

    private func codexUsageSection(_ snapshot: CodexRateLimitSnapshot) -> some View {
        CodexQuotaCard(snapshot: snapshot, themeColors: panelColors)
    }

}

// MARK: - Companion Card

struct CompanionCard: View {
    let vm: ViewModel

    private var panelColors: EACCThemeColors {
        vm.panelThemeColors
    }

    private var skin: EACCThemeColors { panelColors }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                mascotBadge

                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 8) {
                        Text(vm.companionMood.badge)
                            .font(skin.mono(10, weight: .bold))
                            .tracking(1.1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(panelColors.accent.opacity(0.10))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(panelColors.accent.opacity(0.25), lineWidth: 1)
                            )
                            .foregroundStyle(panelColors.accent)

                        if vm.blockedSessionCount > 0 {
                            Text("!\(vm.blockedSessionCount) blocked")
                                .font(skin.mono(10, weight: .bold).monospacedDigit())
                                .foregroundStyle(auroraAmber)
                        } else if vm.inboxUnreadCount > 0 {
                            Text("\(vm.inboxUnreadCount) in inbox")
                                .font(skin.mono(10, weight: .semibold).monospacedDigit())
                                .foregroundStyle(auroraGreen)
                        } else if let todayCost = vm.claudeUsage?.today.costUSD, todayCost > 0 {
                            Text("\(formatCost(todayCost)) today")
                                .font(skin.mono(10, weight: .semibold).monospacedDigit())
                                .foregroundStyle(skin.textMuted)
                        }
                    }

                    Text(vm.companionHeadline)
                        .font(skin.display(19, weight: .semibold))
                        .foregroundStyle(panelColors.textPrimary)
                        .lineLimit(2)

                    Text(vm.companionSubtitle)
                        .font(skin.mono(12, weight: .medium))
                        .foregroundStyle(panelColors.textSecondary)
                        .lineLimit(2)
                }
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            }
            // Session counts moved to the "AI CODING SESSIONS" header so the
            // menu shows them once, next to the list they summarize.
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            panelColors.accent.opacity(0.055),
                            panelColors.accent.opacity(0.012)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(panelColors.accent.opacity(0.15), lineWidth: 1)
        )
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [panelColors.accent, skin.accentEdge],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 3)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture {
            QuickDelegateWindowController.shared.show(vm: vm)
        }
        .contextMenu {
            CompanionPersonaActions(vm: vm)
        }
        .help("Tap to delegate a task (⌥Space)")
    }

    @ViewBuilder
    private var mascotBadge: some View {
        if vm.companionPersona == .voidMonolith {
            monolithWhiteRoom
        } else {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                panelColors.accent.opacity(0.18),
                                panelColors.accent.opacity(0.04)
                            ],
                            center: .center,
                            startRadius: 4,
                            endRadius: 42
                        )
                    )

                CompanionPetView(
                    persona: vm.companionPersona,
                    mood: vm.companionMood,
                    accent: vm.companionPetAccent,
                    themeColors: panelColors,
                    hasMotion: vm.companionHasMotion,
                    motionScale: 0.18,
                    motionTempo: vm.companionMotionTempo
                )
                .frame(width: 108, height: 108)
                .scaleEffect(0.56)
            }
            .frame(width: 66, height: 66)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(panelColors.accent.opacity(0.35), lineWidth: 2))
        }
    }

    // Odyssey (5A/5B): the monolith scene is a composition — eclipse, slab,
    // shadow, reflection — so it gets an uncropped white-room stage instead
    // of the circular badge that beheads it.
    private var monolithWhiteRoom: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.953, green: 0.953, blue: 0.933),
                    Color(red: 0.902, green: 0.902, blue: 0.875),
                    Color(red: 0.863, green: 0.863, blue: 0.831)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            CompanionPetView(
                persona: vm.companionPersona,
                mood: vm.companionMood,
                accent: vm.companionPetAccent,
                themeColors: panelColors,
                hasMotion: vm.companionHasMotion,
                motionScale: 0.18,
                motionTempo: vm.companionMotionTempo
            )
            .frame(width: 108, height: 108)
            .scaleEffect(0.82)
        }
        .frame(width: 92, height: 92)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.black.opacity(0.08), lineWidth: 1)
        )
    }

}

struct CompanionPersonaMenu: View {
    let vm: ViewModel
    var accent: Color? = nil
    var isProminent = false

    private var skin: EACCThemeColors { vm.panelThemeColors }
    private var isLight: Bool { vm.selectedTheme == .voidTheme }

    var body: some View {
        Menu {
            CompanionPersonaActions(vm: vm)
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(vm.companionPetAccent)
                    .frame(width: 6, height: 6)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(skin.textSecondary)
            }
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isLight ? Color.black.opacity(0.05) : Color.white.opacity(0.07))
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .tint(skin.textSecondary)
        .help("Switch theme & companion (\(vm.companionPersonaMode.label))")
    }
}

struct CompanionPersonaActions: View {
    let vm: ViewModel

    var body: some View {
        ForEach(CompanionPersonaMode.allCases, id: \.self) { mode in
            Button {
                vm.setCompanionPersonaMode(mode)
            } label: {
                HStack {
                    Text(mode.label)
                    if vm.companionPersonaMode == mode {
                        Image(systemName: "checkmark")
                    }
                }
            }
        }
    }
}

struct CompanionPetView: View {
    let persona: CompanionPersona
    let mood: CompanionMood
    let accent: Color
    let themeColors: EACCThemeColors
    var hasMotion: Bool = true
    var motionScale: CGFloat = 1.0
    // Animation speed multiplier driven by the number of concurrent working
    // sessions (1.0 = calm baseline).
    var motionTempo: Double = 1.0

    var body: some View {
        ZStack {
            // Contrast grounding shared by every persona and both surfaces
            // (floating window and panel) — see PetContrastScrim.
            PetContrastScrim(persona: persona, mood: mood)

            switch persona {
            case .defaultOrb:
                DefaultCompanionPetView(mood: mood, accent: accent, themeColors: themeColors, hasMotion: hasMotion, motionScale: motionScale, motionTempo: motionTempo)
            case .cyberSignal:
                CyberSignalPetView(mood: mood, accent: accent, hasMotion: hasMotion, motionScale: motionScale, motionTempo: motionTempo)
            case .matrixAgent:
                MatrixPetView(mood: mood, accent: accent, hasMotion: hasMotion, motionScale: motionScale, motionTempo: motionTempo)
            case .amberEye:
                OrigamiUnicornPetView(mood: mood, accent: accent, hasMotion: hasMotion, motionScale: motionScale, motionTempo: motionTempo)
            case .voidMonolith:
                MonolithPetView(mood: mood, accent: accent, hasMotion: hasMotion, motionScale: motionScale, motionTempo: motionTempo)
            }
        }
    }
}

private struct DefaultCompanionPetView: View {
    let mood: CompanionMood
    let accent: Color
    let themeColors: EACCThemeColors
    var hasMotion: Bool = true
    var motionScale: CGFloat = 1.0
    var motionTempo: Double = 1.0

    @State private var isFloating = false
    @State private var isOrbiting = false

    var body: some View {
        ZStack {
            Circle()
                .fill(accent.opacity(0.14))
                .frame(width: 94, height: 94)
                .blur(radius: 10)

            if mood == .feasting || mood == .alert {
                Circle()
                    .stroke(accent.opacity(0.34), lineWidth: 1)
                    .frame(width: 82, height: 82)
                    .rotationEffect(.degrees(isOrbiting ? 360 : 0))
                    .overlay(alignment: .top) {
                        Circle()
                            .fill(accent)
                            .frame(width: 8, height: 8)
                            .offset(y: -4)
                    }
            }

            Circle()
                .fill(accent.opacity(0.18))
                .frame(width: 18, height: 18)
                .offset(x: -22, y: -28)
            Circle()
                .fill(accent.opacity(0.18))
                .frame(width: 18, height: 18)
                .offset(x: 22, y: -28)

            Circle()
                .fill(
                    LinearGradient(
                        colors: [accent.opacity(0.65), Color.white.opacity(0.08)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                .frame(width: 72, height: 72)
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                )

            VStack(spacing: 8) {
                HStack(spacing: 14) {
                    eye
                    eye
                }
                mouth
            }
        }
        .frame(width: 108, height: 108)
        .offset(y: isFloating ? -3 * motionScale : 3 * motionScale)
        // Durations scale with the concurrent-task tempo; they re-apply whenever
        // motion (re)starts, so a busier machine bobs and orbits faster.
        .animation(hasMotion ? .easeInOut(duration: 1.8 / floatTempo).repeatForever(autoreverses: true) : .easeInOut(duration: 0.2), value: isFloating)
        .animation(hasMotion ? .linear(duration: 4.8 / motionTempo).repeatForever(autoreverses: false) : .easeInOut(duration: 0.2), value: isOrbiting)
        .onAppear {
            isFloating = hasMotion
            isOrbiting = hasMotion
        }
        .onChange(of: hasMotion) { _, enabled in
            isFloating = enabled
            isOrbiting = enabled
        }
    }

    private var floatTempo: Double { min(max(motionTempo, 1.0), 3.0) }

    @ViewBuilder
    private var eye: some View {
        switch mood {
        case .sleeping:
            Capsule()
                .fill(themeColors.textPrimary)
                .frame(width: 12, height: 2)
        case .dozing:
            Capsule()
                .fill(themeColors.textPrimary)
                .frame(width: 10, height: 3)
        case .expecting:
            Circle()
                .fill(themeColors.textPrimary)
                .frame(width: 7, height: 7)
        case .alert:
            Circle()
                .fill(themeColors.textPrimary)
                .frame(width: 8, height: 8)
                .overlay(Circle().fill(accent).frame(width: 3, height: 3))
        case .feasting:
            Circle()
                .fill(themeColors.textPrimary)
                .frame(width: 9, height: 9)
                .overlay(Circle().fill(accent).frame(width: 4, height: 4))
        }
    }

    @ViewBuilder
    private var mouth: some View {
        switch mood {
        case .feasting:
            Capsule()
                .fill(themeColors.textPrimary)
                .frame(width: 18, height: 6)
        case .alert:
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(themeColors.textPrimary)
                .frame(width: 14, height: 5)
        case .expecting:
            Circle()
                .fill(themeColors.textPrimary)
                .frame(width: 7, height: 7)
        case .dozing:
            Capsule()
                .fill(themeColors.textPrimary.opacity(0.8))
                .frame(width: 14, height: 3)
        case .sleeping:
            Capsule()
                .fill(themeColors.textPrimary.opacity(0.75))
                .frame(width: 12, height: 2)
        }
    }
}

// MARK: - Cyber Signal Pet View (SVG ring + Canvas face)
// Ring: NSImage from inline SVG text path for pixel-perfect text.
// Face: Canvas paths with mood-based opacity.
// Both layers share the same coordinate space centered on SVG origin (0,0).
// Ring rotates via GPU-accelerated SwiftUI animation (no per-frame redraw).

private struct CyberSignalPetView: View {
    let mood: CompanionMood
    let accent: Color
    var hasMotion: Bool = true
    var motionScale: CGFloat = 1.0
    var motionTempo: Double = 1.0

    @State private var isFloating = false
    // Seamless variable-speed ring: hold the frozen angle and the current
    // angular speed so a tempo change continues smoothly instead of snapping
    // back to 0°.
    @State private var ringBaseDegrees: Double = 0
    @State private var ringEpoch = Date()
    @State private var ringDegPerSec: Double = 0

    private let teal = Color(red: 0, green: 85.0 / 255.0, blue: 119.0 / 255.0)

    // Outer ring rendered once from inline SVG.
    // Uses native <textPath> — identical text distribution to laughing-man.svg.
    // viewBox is square and centered on origin so SwiftUI rotation works correctly.
    private static let ringImage: NSImage? = {
        let svg = """
        <svg viewBox="-200 -200 400 400" width="400" height="400" \
        xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">\
        <defs><path id="f" d="m123,0a123,123 0,0 1-246,0a123,123 0,0 1 246,0"/></defs>\
        <g fill="#057">\
        <circle r="160"/>\
        <circle r="150" fill="#fff"/>\
        <text font-size="28" font-stretch="condensed" font-family="Impact">\
        <textPath xlink:href="#f">TACHI LOCAL SESSION SIGNAL WATCH THE WORK KEEP THE FLOW</textPath>\
        </text>\
        </g>\
        </svg>
        """
        guard let data = svg.data(using: .utf8) else { return nil }
        return NSImage(data: data)
    }()

    private static let ringTextImage: NSImage = {
        let image = NSImage(size: NSSize(width: 400, height: 400))
        let text = Array(
            "TACHI LOCAL SESSION SIGNAL WATCH THE WORK KEEP THE FLOW "
        )
        let font = NSFont(name: "Impact", size: 22)
            ?? NSFont.systemFont(ofSize: 22, weight: .heavy)
        let color = NSColor(red: 0, green: 85.0 / 255.0, blue: 119.0 / 255.0, alpha: 1)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
        ]
        let widths = text.map {
            NSAttributedString(string: String($0), attributes: attributes).size().width
        }
        let totalWidth = widths.reduce(0, +)

        image.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high

        var cumulative: CGFloat = 0
        for (index, character) in text.enumerated() {
            let charCenter = cumulative + widths[index] / 2
            let angle = Double(charCenter / totalWidth) * 360.0
            let radians = angle * .pi / 180.0
            let radius: CGFloat = 123
            let x = 200 + radius * cos(radians)
            let y = 200 + radius * sin(radians)
            let string = NSString(string: String(character))
            let size = string.size(withAttributes: attributes)

            let transform = NSAffineTransform()
            transform.translateX(by: x, yBy: y)
            transform.rotate(byDegrees: angle + 90)
            transform.concat()
            string.draw(
                at: NSPoint(x: -size.width / 2, y: -size.height),
                withAttributes: attributes
            )
            transform.invert()
            transform.concat()

            cumulative += widths[index]
        }

        image.unlockFocus()
        return image
    }()

    private var faceOpacity: Double {
        switch mood {
        case .feasting: return 0.95
        case .alert: return 0.85
        case .expecting: return 0.75
        case .dozing: return 0.6
        case .sleeping: return 0.42
        }
    }

    var body: some View {
        ZStack {
            // Layer 1: Outer circles (NSImage from SVG)
            if let ring = Self.ringImage {
                Image(nsImage: ring)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            }

            // Layer 2: Rotating text ring. A TimelineView drives the angle from
            // accumulated phase so its speed can follow the concurrent task
            // count without snapping. Only this Image re-evaluates per frame.
            TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !hasMotion)) { timeline in
                Image(nsImage: Self.ringTextImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .rotationEffect(.degrees(ringAngle(at: timeline.date)))
            }

            // Layer 3: Static face (Canvas, redraws only on mood change)
            Canvas { context, size in
                drawFace(&context, size)
            }
        }
        .frame(width: 108, height: 108)
        .offset(y: isFloating ? -3 * motionScale : 3 * motionScale)
        .onAppear {
            resetRingSpeed()
            withAnimation(floatAnimation) { isFloating = hasMotion }
        }
        .onChange(of: hasMotion) { _, _ in
            resetRingSpeed()
            withAnimation(floatAnimation) { isFloating = hasMotion }
        }
        .onChange(of: motionTempo) { _, _ in
            // Freeze the angle reached so far, then continue at the new speed.
            let now = Date()
            ringBaseDegrees = ringAngle(at: now)
            ringEpoch = now
            ringDegPerSec = CyberSignalMotion.degreesPerSecond(hasMotion: hasMotion, tempo: motionTempo)
        }
    }

    private func ringAngle(at date: Date) -> Double {
        ringBaseDegrees + ringDegPerSec * date.timeIntervalSince(ringEpoch)
    }

    private func resetRingSpeed() {
        let now = Date()
        ringBaseDegrees = ringAngle(at: now)
        ringEpoch = now
        ringDegPerSec = CyberSignalMotion.degreesPerSecond(hasMotion: hasMotion, tempo: motionTempo)
    }

    private var floatAnimation: Animation {
        // The gentle bob picks up tempo too, but bounded so it stays subtle.
        let duration = 2.2 / min(max(motionTempo, 1.0), 3.0)
        return hasMotion
            ? .easeInOut(duration: duration).repeatForever(autoreverses: true)
            : .easeInOut(duration: 0.2)
    }

    // All coordinates use the same 400×400 space as the ring SVG viewBox.
    // SVG origin (0,0) = center of both layers.
    private func drawFace(_ context: inout GraphicsContext, _ size: CGSize) {
        let s = min(size.width, size.height)
        let sc = s / 400.0
        let cx = s / 2
        let cy = s / 2

        func px(_ v: CGFloat) -> CGFloat { cx + v * sc }
        func py(_ v: CGFloat) -> CGFloat { cy + v * sc }
        func pd(_ v: CGFloat) -> CGFloat { v * sc }

        // Inner teal circle r=115 — masks the ring text underneath
        context.fill(
            Path(ellipseIn: CGRect(x: px(0) - pd(115), y: py(0) - pd(115),
                                   width: pd(230), height: pd(230))),
            with: .color(teal))

        // Inner white circle r=95
        context.fill(
            Path(ellipseIn: CGRect(x: px(0) - pd(95), y: py(0) - pd(95),
                                   width: pd(190), height: pd(190))),
            with: .color(.white))

        // Face features (mood opacity)
        context.drawLayer { fc in
            fc.opacity = faceOpacity

            // Top tick (m-8-119h16 l2,5h-20z)
            var tick = Path()
            tick.move(to: CGPoint(x: px(-8), y: py(-119)))
            tick.addLine(to: CGPoint(x: px(8), y: py(-119)))
            tick.addLine(to: CGPoint(x: px(10), y: py(-114)))
            tick.addLine(to: CGPoint(x: px(-10), y: py(-114)))
            tick.closeSubpath()
            fc.fill(tick, with: .color(teal))

            // Right ear (circle cx=160 r=40)
            fc.fill(
                Path(ellipseIn: CGRect(x: px(160) - pd(40), y: py(0) - pd(40),
                                       width: pd(80), height: pd(80))),
                with: .color(teal))

            // Visor (m-95-20v-20h255a40,40 0,0 1 0,80h-55v-20z)
            var visor = Path()
            visor.move(to: CGPoint(x: px(-95), y: py(-20)))
            visor.addLine(to: CGPoint(x: px(-95), y: py(-40)))
            visor.addLine(to: CGPoint(x: px(160), y: py(-40)))
            visor.addArc(center: CGPoint(x: px(160), y: py(0)), radius: pd(40),
                         startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            visor.addLine(to: CGPoint(x: px(105), y: py(40)))
            visor.addLine(to: CGPoint(x: px(105), y: py(20)))
            visor.closeSubpath()
            fc.fill(visor, with: .color(teal))

            // Smile (outer r=85, inner r=65)
            var smile = Path()
            smile.move(to: CGPoint(x: px(-85), y: py(0)))
            smile.addArc(center: CGPoint(x: px(0), y: py(0)), radius: pd(85),
                         startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
            smile.addLine(to: CGPoint(x: px(65), y: py(0)))
            smile.addArc(center: CGPoint(x: px(0), y: py(0)), radius: pd(65),
                         startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
            smile.closeSubpath()
            fc.fill(smile, with: .color(teal))

            // Chin bar (m-65 20v20h140v-20z)
            var chin = Path()
            chin.move(to: CGPoint(x: px(-65), y: py(20)))
            chin.addLine(to: CGPoint(x: px(-65), y: py(40)))
            chin.addLine(to: CGPoint(x: px(75), y: py(40)))
            chin.addLine(to: CGPoint(x: px(75), y: py(20)))
            chin.closeSubpath()
            fc.fill(chin, with: .color(teal))
        }

        // White highlight (m-115-20v10h25v30h250a20,20 0,0 0 0,-40z)
        var hl = Path()
        hl.move(to: CGPoint(x: px(-115), y: py(-20)))
        hl.addLine(to: CGPoint(x: px(-115), y: py(-10)))
        hl.addLine(to: CGPoint(x: px(-90), y: py(-10)))
        hl.addLine(to: CGPoint(x: px(-90), y: py(20)))
        hl.addLine(to: CGPoint(x: px(160), y: py(20)))
        hl.addArc(center: CGPoint(x: px(160), y: py(0)), radius: pd(20),
                   startAngle: .degrees(90), endAngle: .degrees(-90), clockwise: true)
        hl.closeSubpath()
        context.fill(hl, with: .color(.white))

        // Eyes (mood opacity)
        context.drawLayer { ec in
            ec.opacity = faceOpacity

            var le = Path()
            le.move(to: CGPoint(x: px(-20), y: py(10)))
            le.addCurve(to: CGPoint(x: px(-64), y: py(10)),
                        control1: CGPoint(x: px(-37), y: py(-4)),
                        control2: CGPoint(x: px(-47), y: py(-4)))
            le.addCurve(to: CGPoint(x: px(-20), y: py(10)),
                        control1: CGPoint(x: px(-58), y: py(-15)),
                        control2: CGPoint(x: px(-27), y: py(-15)))
            le.closeSubpath()
            ec.fill(le, with: .color(teal))

            var re = Path()
            re.move(to: CGPoint(x: px(60), y: py(10)))
            re.addCurve(to: CGPoint(x: px(16), y: py(10)),
                        control1: CGPoint(x: px(43), y: py(-4)),
                        control2: CGPoint(x: px(33), y: py(-4)))
            re.addCurve(to: CGPoint(x: px(60), y: py(10)),
                        control1: CGPoint(x: px(22), y: py(-15)),
                        control2: CGPoint(x: px(53), y: py(-15)))
            re.closeSubpath()
            ec.fill(re, with: .color(teal))
        }
    }
}

// MARK: - Codex Quota Card

struct CodexQuotaCard: View {
    let snapshot: CodexRateLimitSnapshot
    let themeColors: EACCThemeColors

    private var skin: EACCThemeColors { themeColors }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("Codex Quota")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(themeColors.textPrimary)
                if let name = snapshot.limitName ?? snapshot.limitId, !name.isEmpty {
                    Text("· \(name)")
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundStyle(skin.textMuted)
                        .lineLimit(1)
                }
                Spacer()
                if let count = snapshot.resetCreditCount {
                    Text("\(count) resets")
                        .font(skin.mono(10.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(themeColors.accent)
                }
            }

            VStack(spacing: 10) {
                ForEach(snapshot.windows, id: \.kind.rawValue) { window in
                    quotaWindowRow(window)
                }
            }

            if !snapshot.availableResetCredits.isEmpty {
                VStack(spacing: 6) {
                    AuroraDashedDivider()
                    ForEach(Array(snapshot.availableResetCredits.prefix(4).enumerated()), id: \.offset) { index, credit in
                        resetCreditRow(index: index, credit: credit)
                    }
                    if snapshot.availableResetCredits.count > 4 {
                        Text("+\(snapshot.availableResetCredits.count - 4) more")
                            .font(.system(size: 10, weight: .regular))
                            .foregroundStyle(skin.textMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.top, snapshot.windows.isEmpty ? 0 : 2)
            } else if (snapshot.resetCreditCount ?? 0) > 0 {
                Text("Reset valid dates unavailable")
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(skin.textMuted)
            }
        }
        .padding(14)
        .ritualDataCard(themeColors: themeColors, emphasis: themeColors.accent, radius: 12)
    }

    private func quotaWindowRow(_ window: CodexRateLimitWindow) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(window.validityLabel) window")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(skin.textSecondary)
                Spacer()
                Text("\(formatPercent(window.remainingPercent))%")
                    .font(skin.mono(11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(remainingColor(window.remainingPercent))
                Text("· resets \(formatResetDate(window.resetsAt))")
                    .font(.system(size: 10.5, weight: .regular))
                    .foregroundStyle(skin.textMuted)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(auroraMuted.opacity(0.14))
                    Capsule()
                        .fill(remainingColor(window.remainingPercent))
                        .frame(width: max(3, geo.size.width * CGFloat(window.remainingPercent) / 100))
                }
            }
            .frame(height: 4)
        }
    }

    private func resetCreditRow(index: Int, credit: CodexResetCredit) -> some View {
        HStack(spacing: 8) {
            Text("Reset \(index + 1)")
                .font(skin.mono(11, weight: .semibold))
                .foregroundStyle(themeColors.textSecondary)
                .frame(width: 58, alignment: .leading)
            Text("valid until")
                .font(skin.mono(10, weight: .medium))
                .foregroundStyle(skin.textMuted)
            Spacer()
            Text(formatResetValidDate(credit.expiresAt))
                .font(skin.mono(11, weight: .bold).monospacedDigit())
                .foregroundStyle(themeColors.accent)
        }
    }

    private func remainingColor(_ value: Double) -> Color {
        if value < 5 { return auroraRed }
        if value < 20 { return auroraAmber }
        return auroraGreen
    }

    private func formatPercent(_ value: Double) -> String {
        if value.rounded() == value {
            return "\(Int(value))"
        }
        return String(format: "%.1f", value)
    }

    private func formatResetDate(_ date: Date) -> String {
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.locale = Locale.autoupdatingCurrent
        if calendar.isDateInToday(date) {
            formatter.dateFormat = "HH:mm"
        } else if calendar.component(.year, from: date) == calendar.component(.year, from: Date()) {
            formatter.dateFormat = "M/d"
        } else {
            formatter.dateFormat = "yyyy/M/d"
        }
        return formatter.string(from: date)
    }

    private func formatResetValidDate(_ date: Date?) -> String {
        guard let date else { return "unknown" }
        let formatter = DateFormatter()
        formatter.locale = Locale.autoupdatingCurrent
        formatter.dateFormat = "EEE M/d HH:mm"
        return formatter.string(from: date)
    }
}

// MARK: - Matrix Static Wallpaper

struct MatrixRainView: View {
    private static let glyphs: [String] = "アウエカキケコシスセタチツテトナニネノハヒフヘホマミムメモヤユヨラリルレロワン0123456789ABCDEF".map { String($0) }
    private static let colSpacing: Double = 18
    private static let fontSize: CGFloat = 11

    private struct FrozenColumn {
        let x: Double
        let chars: [(glyph: String, y: Double, alpha: Double, isHead: Bool)]
    }

    @State private var frozen: [FrozenColumn] = []

    var body: some View {
        GeometryReader { geo in
            Canvas(rendersAsynchronously: true) { ctx, size in
                draw(ctx: ctx, size: size)
            }
            .onAppear { generate(width: geo.size.width, height: geo.size.height) }
            .onChange(of: geo.size) { _, s in generate(width: s.width, height: s.height) }
        }
        .overlay {
            // Top-down vignette glow
            LinearGradient(
                stops: [
                    .init(color: matrixGreen.opacity(0.06), location: 0),
                    .init(color: .clear, location: 0.35),
                    .init(color: .clear, location: 0.7),
                    .init(color: matrixGreen.opacity(0.04), location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .allowsHitTesting(false)
        }
        .overlay {
            // Radial center highlight
            RadialGradient(
                colors: [matrixGreen.opacity(0.05), .clear],
                center: .center,
                startRadius: 20,
                endRadius: 280
            )
            .allowsHitTesting(false)
        }
        .allowsHitTesting(false)
    }

    private func generate(width: Double, height: Double) {
        let colCount = Int(width / Self.colSpacing)
        var rng = SystemRandomNumberGenerator()
        frozen = (0..<colCount).map { i in
            let x = Double(i) * Self.colSpacing + 4
            let length = Int.random(in: 5...18, using: &rng)
            let headY = Double.random(in: 0...height, using: &rng)

            let chars: [(String, Double, Double, Bool)] = (0..<length).compactMap { j in
                let y = headY - Double(j) * Double(Self.fontSize)
                guard y > -Double(Self.fontSize), y < height + Double(Self.fontSize) else { return nil }
                let alpha: Double
                let isHead: Bool
                if j == 0 {
                    alpha = Double.random(in: 0.55...0.85, using: &rng)
                    isHead = true
                } else {
                    let fade = 1.0 - Double(j) / Double(length)
                    alpha = fade * Double.random(in: 0.12...0.30, using: &rng)
                    isHead = false
                }
                let glyph = Self.glyphs.randomElement(using: &rng)!
                return (glyph, y, alpha, isHead)
            }
            return FrozenColumn(x: x, chars: chars)
        }
    }

    private func draw(ctx: GraphicsContext, size: CGSize) {
        let font = Font.system(size: Self.fontSize, design: .monospaced)
        for col in frozen {
            for ch in col.chars {
                let color: Color = ch.isHead
                    ? .white.opacity(ch.alpha)
                    : matrixGreen.opacity(ch.alpha)
                var text = ctx.resolve(Text(ch.glyph).font(font))
                text.shading = .color(color)

                // Subtle glow for head chars
                if ch.isHead {
                    var glow = ctx.resolve(Text(ch.glyph).font(font))
                    glow.shading = .color(matrixGreen.opacity(ch.alpha * 0.4))
                    ctx.drawLayer { inner in
                        inner.addFilter(.blur(radius: 4))
                        inner.draw(glow, at: CGPoint(x: col.x, y: ch.y), anchor: .topLeading)
                    }
                }

                ctx.draw(text, at: CGPoint(x: col.x, y: ch.y), anchor: .topLeading)
            }
        }
    }
}

// MARK: - EACC Helpers

/// Compact USD cost formatting shared by the token-usage cards.
private func formatCost(_ cost: Double) -> String {
    if cost >= 1000 {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        return "$" + (formatter.string(from: NSNumber(value: cost)) ?? "\(Int(cost))")
    }
    if cost >= 1 { return String(format: "$%.2f", cost) }
    if cost > 0 { return String(format: "$%.4f", cost) }
    return "$0"
}

/// Compact token-count formatting (K/M/B) shared by the token-usage cards.
private func formatCount(_ count: Int) -> String {
    count >= 1_000_000_000 ? String(format: "%.1fB", Double(count) / 1_000_000_000) :
    count >= 1_000_000 ? String(format: "%.1fM", Double(count) / 1_000_000) :
    count >= 1_000 ? String(format: "%.1fK", Double(count) / 1_000) :
    "\(count)"
}

/// Gold color used as a mid-range utilization indicator (theme-independent).
private let utilGold = Color(red: 1.0, green: 0.78, blue: 0.2)

func ritualColorForUtil(_ v: Int, accent: Color) -> Color {
    if v < 50 { return accent }
    if v < 80 { return utilGold }
    return redAccent
}

func colorForUtil(_ v: Int, accent: Color) -> Color {
    ritualColorForUtil(v, accent: accent)
}
