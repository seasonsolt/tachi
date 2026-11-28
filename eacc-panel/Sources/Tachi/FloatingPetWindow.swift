import AppKit
import SwiftUI
import UniformTypeIdentifiers

private let desktopAuroraTeal = Color(red: 52.0 / 255.0, green: 211.0 / 255.0, blue: 153.0 / 255.0)
private let desktopAuroraAmber = Color(red: 245.0 / 255.0, green: 158.0 / 255.0, blue: 11.0 / 255.0)
private let desktopAuroraRed = Color(red: 248.0 / 255.0, green: 113.0 / 255.0, blue: 113.0 / 255.0)

// Behind-window vibrancy: subtle macOS glass layer paired with an opaque-enough
// obsidian tint so text stays razor-sharp over both bright white and dark apps.
private struct GlassBackdrop: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .underWindowBackground

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
    }
}

private struct BubbleSkinStyle {
    var cornerRadius: CGFloat = 16
    var isOpaque = false
    var monolithMarker = false
    var matrixEffects = false

    static func forTheme(_ theme: EACCThemeName) -> BubbleSkinStyle {
        switch theme {
        case .matrix:
            return BubbleSkinStyle(cornerRadius: 14, matrixEffects: true)
        case .voidTheme:
            return BubbleSkinStyle(cornerRadius: 14, isOpaque: true, monolithMarker: true)
        case .cyber, .amber:
            return BubbleSkinStyle()
        }
    }
}

private struct MonolithMarker: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 1, style: .continuous)
            .fill(Color(white: 0.1))
            .frame(width: 5, height: 12)
    }
}

struct FloatingPetWindowPlacement {
    static let horizontalMargin: CGFloat = 24
    static let bottomOffset: CGFloat = 72

    static func initialFrame(size: CGSize, visibleFrame: CGRect) -> CGRect {
        clampedFrame(
            origin: CGPoint(
                x: visibleFrame.maxX - size.width - horizontalMargin,
                y: visibleFrame.minY + bottomOffset
            ),
            size: size,
            visibleFrame: visibleFrame
        )
    }

    static func restoredFrame(savedOrigin: CGPoint, size: CGSize, visibleFrame: CGRect) -> CGRect {
        clampedFrame(origin: savedOrigin, size: size, visibleFrame: visibleFrame)
    }

    static func resizedFrame(currentFrame: CGRect, newSize: CGSize, visibleFrame _: CGRect) -> CGRect {
        CGRect(
            origin: CGPoint(
                x: currentFrame.maxX - newSize.width,
                y: currentFrame.minY
            ),
            size: newSize
        )
    }

    static func draggedFrame(anchorOrigin: CGPoint, anchorMouse: CGPoint, currentMouse: CGPoint, size: CGSize) -> CGRect {
        CGRect(
            origin: CGPoint(
                x: anchorOrigin.x + (currentMouse.x - anchorMouse.x),
                y: anchorOrigin.y + (currentMouse.y - anchorMouse.y)
            ),
            size: size
        )
    }

    private static func clampedFrame(origin: CGPoint, size: CGSize, visibleFrame: CGRect) -> CGRect {
        let maxX = max(visibleFrame.minX, visibleFrame.maxX - size.width)
        let maxY = max(visibleFrame.minY, visibleFrame.maxY - size.height)
        let x = min(max(origin.x, visibleFrame.minX), maxX)
        let y = min(max(origin.y, visibleFrame.minY), maxY)

        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }
}

@MainActor
final class FloatingPetWindowController {
    static let shared = FloatingPetWindowController()

    private var panel: NSPanel?
    private var dragAnchorMouse: NSPoint?
    private var dragAnchorOrigin: NSPoint?

    func show(vm: ViewModel) {
        let initialSize = DesktopPetView.panelSize(for: vm, showingPreview: false)
        if let panel {
            if !panel.isVisible {
                panel.orderFrontRegardless()
            }
            return
        }

        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        // Set isFloatingPanel BEFORE level (setting isFloatingPanel resets level to .floating).
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovableByWindowBackground = false
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isReleasedWhenClosed = false

        updateContent(vm: vm, panel: panel)
        place(panel: panel)
        panel.orderFrontRegardless()
        self.panel = panel
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func updateContent(vm: ViewModel, panel: NSPanel) {
        let view = DesktopPetView(vm: vm) { [weak self, weak panel] size in
            guard let self, let panel else { return }
            self.applySize(size, to: panel)
        } onPanelDragChange: { [weak self, weak panel] in
            guard let self, let panel else { return }
            self.applyDrag(to: panel)
        } onPanelDragEnd: { [weak self, weak panel] in
            self?.dragAnchorMouse = nil
            self?.dragAnchorOrigin = nil
            if let origin = panel?.frame.origin {
                TachiPreferences.shared.floatingPetOrigin = origin
            }
        }
        if let hosting = panel.contentView as? NSHostingView<DesktopPetView> {
            hosting.rootView = view
        } else {
            panel.contentView = NSHostingView(rootView: view)
        }
    }

    private func place(panel: NSPanel) {
        if let saved = TachiPreferences.shared.floatingPetOrigin {
            let matchingScreen = NSScreen.screens.first(where: { $0.frame.contains(saved) })
                ?? NSScreen.main
                ?? NSScreen.screens.first
            if let screen = matchingScreen {
                let restored = FloatingPetWindowPlacement.restoredFrame(
                    savedOrigin: saved,
                    size: panel.frame.size,
                    visibleFrame: screen.visibleFrame
                )
                panel.setFrameOrigin(restored.origin)
                return
            }
        }

        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let targetFrame = FloatingPetWindowPlacement.initialFrame(
            size: panel.frame.size,
            visibleFrame: screen.visibleFrame
        )
        panel.setFrameOrigin(targetFrame.origin)
    }

    private func applySize(_ size: CGSize, to panel: NSPanel, animated: Bool = true) {
        guard panel.frame.size != size else { return }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            panel.setContentSize(size)
            return
        }

        let targetFrame = FloatingPetWindowPlacement.resizedFrame(
            currentFrame: panel.frame,
            newSize: size,
            visibleFrame: screen.visibleFrame
        )

        panel.setFrame(targetFrame, display: true)
    }

    private func applyDrag(to panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        if dragAnchorMouse == nil {
            dragAnchorMouse = mouse
            dragAnchorOrigin = panel.frame.origin
        }
        guard let dragAnchorMouse, let dragAnchorOrigin else { return }

        let targetFrame = FloatingPetWindowPlacement.draggedFrame(
            anchorOrigin: dragAnchorOrigin,
            anchorMouse: dragAnchorMouse,
            currentMouse: mouse,
            size: panel.frame.size
        )
        panel.setFrameOrigin(targetFrame.origin)
    }
}

struct DesktopPetView: View {
    private static let collapsedPanelWidth: CGFloat = 168
    private static let expandedPanelWidth: CGFloat = 356
    private static let collapsedContentHeight: CGFloat = 148
    private static let previewLift: CGFloat = 152
    private static let previewOffsetY: CGFloat = 132
    private static let horizontalPadding: CGFloat = 18
    private static let verticalPadding: CGFloat = 12

    let vm: ViewModel
    var onPanelSizeChange: ((CGSize) -> Void)? = nil
    var onPanelDragChange: (() -> Void)? = nil
    var onPanelDragEnd: (() -> Void)? = nil

    @State private var isHoveringPanel = false
    @State private var isCelebrating = false
    @State private var celebrationToken = 0
    @State private var isPreviewVisible = false
    @State private var isBubbleVisible = false
    @State private var isDraggingCompanion = false
    @State private var pressStartScreenPoint: CGPoint? = nil
    @State private var isDropTargeted = false
    @State private var hoveredRowId: String? = nil
    @State private var previewDismissTask: Task<Void, Never>? = nil

    private var isShowingPreview: Bool {
        isPreviewVisible && vm.shouldShowCompanionTaskPreview && !isDraggingCompanion
    }

    private var estimatedBubbleHeight: CGFloat {
        Self.estimatedBubbleHeight(for: vm)
    }

    private var currentPanelWidth: CGFloat {
        isShowingPreview ? Self.expandedPanelWidth : Self.collapsedPanelWidth
    }

    private var contentHeight: CGFloat {
        guard isShowingPreview else { return Self.collapsedContentHeight }
        return max(Self.collapsedContentHeight, estimatedBubbleHeight + Self.previewLift)
    }

    private var panelSize: CGSize {
        CGSize(
            width: currentPanelWidth,
            height: contentHeight + (Self.verticalPadding * 2)
        )
    }

    private var usesLaunchAwayCelebration: Bool {
        vm.companionPersona == .voidMonolith
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if isShowingPreview {
                taskBubble
                    .offset(x: -4, y: -Self.previewOffsetY + (isBubbleVisible ? 0 : 6))
                    .opacity(isBubbleVisible ? 1 : 0)
                    .scaleEffect(isBubbleVisible ? 1 : 0.985, anchor: .bottomTrailing)
                    .animation(.easeOut(duration: 0.16), value: isBubbleVisible)
            }

            ZStack {
                if isCelebrating && !usesLaunchAwayCelebration {
                    TaskCompletionBurstView(accent: vm.companionPetAccent, token: celebrationToken)
                        .offset(x: -8, y: -10)
                }

                if vm.blockedSessionCount > 0 || isDropTargeted {
                    Circle()
                        .stroke(
                            isDropTargeted
                                ? vm.panelThemeColors.accent.opacity(0.85)
                                : (vm.blockedSessions.contains(where: { $0.attention == .errorLoop }) ? desktopAuroraRed : desktopAuroraAmber).opacity(0.75),
                            lineWidth: isDropTargeted ? 2 : 1.5
                        )
                        .frame(width: 112, height: 112)
                        .blur(radius: isDropTargeted ? 1 : 2)
                }

                CompanionPetView(
                    persona: vm.companionPersona,
                    mood: vm.companionMood,
                    accent: vm.companionPetAccent,
                    themeColors: vm.themeColors,
                    hasMotion: vm.companionHasMotion,
                    motionScale: 0.12,
                    motionTempo: vm.companionMotionTempo
                )
                .scaleEffect(companionCelebrationScale)
                .rotationEffect(.degrees(companionCelebrationRotation))
                .offset(y: companionCelebrationOffsetY)
                .opacity(companionCelebrationOpacity)
                .blur(radius: companionCelebrationBlur)
                .shadow(color: vm.companionPetAccent.opacity(companionCelebrationShadowOpacity), radius: 22, y: 4)
                .frame(width: 124, height: 124)
                .overlay(alignment: .topTrailing) {
                    petCornerBadge
                        .offset(x: -4, y: 4)
                }
                .contentShape(Rectangle())
                .onDrop(of: [.fileURL, .url, .plainText], isTargeted: $isDropTargeted) { providers in
                    handlePetDrop(providers: providers)
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            let current = NSEvent.mouseLocation
                            if pressStartScreenPoint == nil {
                                pressStartScreenPoint = current
                            }
                            if !isDraggingCompanion, let start = pressStartScreenPoint {
                                let distance = hypot(current.x - start.x, current.y - start.y)
                                if distance > 6 {
                                    beginCompanionDrag()
                                }
                            }
                            if isDraggingCompanion {
                                onPanelDragChange?()
                            }
                        }
                        .onEnded { _ in
                            let wasDragging = isDraggingCompanion
                            pressStartScreenPoint = nil
                            isDraggingCompanion = false
                            if wasDragging {
                                onPanelDragEnd?()
                            } else {
                                collapsePreviewInstantly()
                                QuickDelegateWindowController.shared.toggle(vm: vm)
                            }
                        }
                )
            }
        }
        .frame(width: currentPanelWidth - (Self.horizontalPadding * 2), height: contentHeight, alignment: .bottomTrailing)
        .padding(.horizontal, Self.horizontalPadding)
        .padding(.vertical, Self.verticalPadding)
        .background(Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHoveringPanel = hovering
            guard !isDraggingCompanion else { return }
            if hovering {
                showPreview()
            } else {
                hoveredRowId = nil
                schedulePreviewDismissIfNeeded()
            }
        }
        .onAppear {
            onPanelSizeChange?(panelSize)
        }
        .onChange(of: vm.shouldShowCompanionTaskPreview) { _, newValue in
            if !newValue {
                isHoveringPanel = false
                collapsePreviewInstantly()
            }
            onPanelSizeChange?(panelSize)
        }
        .onChange(of: vm.companionTaskVisibleSessions.count) { _, _ in
            onPanelSizeChange?(panelSize)
        }
        .onChange(of: vm.activeDelegationTasks.count) { _, _ in
            onPanelSizeChange?(panelSize)
        }
        .onChange(of: vm.inboxUnreadCount) { _, _ in
            onPanelSizeChange?(panelSize)
        }
        .onChange(of: vm.companionTaskOverflowCount) { _, _ in
            onPanelSizeChange?(panelSize)
        }
        .onChange(of: vm.companionCelebrationSequence) { _, newValue in
            guard newValue > 0 else { return }
            celebrationToken = newValue
            withAnimation(usesLaunchAwayCelebration ? .easeInOut(duration: 0.72) : .spring(response: 0.22, dampingFraction: 0.55)) {
                isCelebrating = true
            }
            Task {
                try? await Task.sleep(for: .milliseconds(950))
                await MainActor.run {
                    withAnimation(usesLaunchAwayCelebration ? .easeOut(duration: 0.18) : .easeOut(duration: 0.24)) {
                        isCelebrating = false
                    }
                }
            }
        }
        .contextMenu {
            Button("Delegate to Tachi… (\(vm.globalHotkeyPreset.shortLabel))") {
                QuickDelegateWindowController.shared.show(vm: vm)
            }
            Button(vm.focusTimer.isRunning
                ? "Pause Focus (\(vm.focusTimer.formattedRemaining))"
                : "Start \(vm.focusTimer.durationMinutes)m Focus"
            ) {
                if vm.focusTimer.isRunning {
                    vm.pauseFocusTimer()
                } else {
                    vm.startFocusTimer()
                }
            }
            Button(vm.ambientPlaying
                ? "Stop Ambient (\(vm.ambientSoundscape.label))"
                : "Play Ambient (\(vm.ambientSoundscape == .silence ? AmbientSoundscape.warmRain.label : vm.ambientSoundscape.label))"
            ) {
                vm.toggleAmbientAudio()
            }
            Toggle(isOn: Binding(
                get: { vm.focusModeEnabled },
                set: { vm.setFocusModeEnabled($0) }
            )) {
                Text("Calm Focus Shield")
            }
            Toggle(isOn: Binding(
                get: { vm.soundEffectsEnabled },
                set: { vm.setSoundEffectsEnabled($0) }
            )) {
                Text("Sound Cues")
            }
            Divider()
            CompanionPersonaActions(vm: vm)
            Divider()
            Button("Hide Desktop Pet") {
                vm.setFloatingPetVisible(false)
            }
        }
        .help("Click or press \(vm.globalHotkeyPreset.shortLabel) to delegate · Drop files/logs · Drag to move")
    }

    private var companionCelebrationScale: CGFloat {
        guard isCelebrating else { return 1.0 }
        return usesLaunchAwayCelebration ? 0.68 : 1.12
    }

    private var companionCelebrationRotation: Double {
        guard isCelebrating else { return 0 }
        return usesLaunchAwayCelebration ? -1.5 : 7
    }

    private var companionCelebrationOffsetY: CGFloat {
        guard isCelebrating else { return 0 }
        return usesLaunchAwayCelebration ? -92 : 0
    }

    private var companionCelebrationOpacity: Double {
        guard isCelebrating else { return 1 }
        return usesLaunchAwayCelebration ? 0 : 1
    }

    private var companionCelebrationBlur: CGFloat {
        guard isCelebrating else { return 0 }
        return usesLaunchAwayCelebration ? 1.6 : 0
    }

    private var companionCelebrationShadowOpacity: Double {
        guard isCelebrating else { return 0 }
        return usesLaunchAwayCelebration ? 0.0 : 0.28
    }

    private static let bubbleFadeDuration: Duration = .milliseconds(160)

    private func showPreview() {
        previewDismissTask?.cancel()
        previewDismissTask = nil
        guard !isDraggingCompanion, vm.shouldShowCompanionTaskPreview else {
            collapsePreviewInstantly()
            return
        }
        if isPreviewVisible {
            withAnimation(.easeOut(duration: 0.16)) { isBubbleVisible = true }
            return
        }
        isBubbleVisible = false
        setPreviewVisibleWithoutLayoutAnimation(true)
        onPanelSizeChange?(Self.panelSize(for: vm, showingPreview: true))
        Task { @MainActor in
            guard isPreviewVisible, !isDraggingCompanion else { return }
            withAnimation(.easeOut(duration: 0.16)) { isBubbleVisible = true }
        }
    }

    private func schedulePreviewDismissIfNeeded() {
        previewDismissTask?.cancel()
        guard !isHoveringPanel else { return }

        previewDismissTask = Task {
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard !isHoveringPanel else { return }
                withAnimation(.easeOut(duration: 0.16)) {
                    isBubbleVisible = false
                }
            }
            try? await Task.sleep(for: Self.bubbleFadeDuration)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard !isHoveringPanel else { return }
                setPreviewVisibleWithoutLayoutAnimation(false)
                onPanelSizeChange?(Self.panelSize(for: vm, showingPreview: false))
            }
        }
    }

    private func beginCompanionDrag() {
        isDraggingCompanion = true
        isHoveringPanel = false
        collapsePreviewInstantly()
    }

    private func collapsePreviewInstantly() {
        previewDismissTask?.cancel()
        previewDismissTask = nil
        isBubbleVisible = false
        setPreviewVisibleWithoutLayoutAnimation(false)
        onPanelSizeChange?(Self.panelSize(for: vm, showingPreview: false))
    }

    private func setPreviewVisibleWithoutLayoutAnimation(_ visible: Bool) {
        var transaction = Transaction()
        transaction.animation = nil
        withTransaction(transaction) {
            isPreviewVisible = visible
        }
    }

    static func panelSize(for vm: ViewModel, showingPreview: Bool) -> CGSize {
        let estimatedBubbleHeight = estimatedBubbleHeight(for: vm)
        let contentHeight = showingPreview
            ? max(collapsedContentHeight, estimatedBubbleHeight + previewLift)
            : collapsedContentHeight
        return CGSize(
            width: showingPreview ? expandedPanelWidth : collapsedPanelWidth,
            height: contentHeight + (verticalPadding * 2)
        )
    }

    // Compact Linear-style row metrics (~56pt per row instead of 96pt pill cards)
    private static let bubbleRowHeight: CGFloat = 60
    private static let bubbleVisibleRowCap: Int = 5
    private static var bubbleViewportHeight: CGFloat {
        CGFloat(bubbleVisibleRowCap) * bubbleRowHeight
    }

    private static func estimatedBubbleHeight(for vm: ViewModel) -> CGFloat {
        let totalCount = vm.companionTaskVisibleSessions.count + vm.activeDelegationTasks.count + vm.unreadInboxItems.count
        let rows = min(max(1, totalCount), bubbleVisibleRowCap)
        let hasInboxHeader: CGFloat = (!vm.unreadInboxItems.isEmpty && (!vm.companionTaskVisibleSessions.isEmpty || !vm.activeDelegationTasks.isEmpty)) ? 26 : 0
        let footerHeight: CGFloat = totalCount > bubbleVisibleRowCap ? 28 : 0
        return 46 + hasInboxHeader + (CGFloat(rows) * bubbleRowHeight) + footerHeight
    }

    @ViewBuilder
    private var petCornerBadge: some View {
        if vm.blockedSessionCount > 0 {
            let isError = vm.blockedSessions.contains(where: { $0.attention == .errorLoop })
            Text("!\(vm.blockedSessionCount)")
                .font(.system(size: 10, weight: .bold, design: .monospaced).monospacedDigit())
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(isError ? desktopAuroraRed : desktopAuroraAmber))
                .foregroundStyle(Color.black)
                .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
        } else if vm.inboxUnreadCount > 0 {
            Text("\(vm.inboxUnreadCount)")
                .font(.system(size: 10, weight: .bold, design: .monospaced).monospacedDigit())
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(vm.panelThemeColors.accent))
                .foregroundStyle(vm.selectedTheme == .voidTheme ? Color.white : Color.black)
                .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
        }
    }

    private func handlePetDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let path: String?
                    if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                        path = url.path
                    } else if let url = item as? URL {
                        path = url.path
                    } else {
                        path = nil
                    }
                    guard let path else { return }
                    Task { @MainActor in
                        QuickDelegateWindowController.shared.show(vm: vm, attachments: [path])
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
                    let text: String?
                    if let str = item as? String { text = str }
                    else if let data = item as? Data { text = String(data: data, encoding: .utf8) }
                    else { text = nil }
                    guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                    Task { @MainActor in
                        QuickDelegateWindowController.shared.show(vm: vm, attachments: [String(text.prefix(600))])
                    }
                }
            }
        }
        return accepted
    }

    // MARK: - Modern Floating Command Card (No Speech Tail, High-Contrast Obsidian / Alabaster)

    private var taskBubble: some View {
        let panelColors = vm.panelThemeColors
        let style = BubbleSkinStyle.forTheme(vm.selectedTheme)
        let isLight = style.isOpaque
        let hairline = isLight ? Color.black.opacity(0.08) : Color.white.opacity(0.08)
        let totalCount = vm.companionTaskVisibleSessions.count + vm.activeDelegationTasks.count + vm.unreadInboxItems.count
        let overflow = max(0, totalCount - Self.bubbleVisibleRowCap)

        return VStack(alignment: .leading, spacing: 0) {
            // Crisp compact header
            HStack(spacing: 8) {
                if style.monolithMarker {
                    MonolithMarker()
                } else {
                    Circle()
                        .fill(vm.blockedSessionCount > 0 ? desktopAuroraAmber : panelColors.accent)
                        .frame(width: 7, height: 7)
                }

                Text(vm.companionTaskHeader)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(panelColors.textPrimary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if vm.focusTimer.isRunning {
                    HStack(spacing: 3) {
                        Image(systemName: "moon.fill")
                            .font(.system(size: 8, weight: .bold))
                        Text(vm.focusTimer.formattedRemaining)
                            .font(panelColors.mono(10, weight: .semibold).monospacedDigit())
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(purpleAccent.opacity(0.18)))
                    .foregroundStyle(purpleAccent)
                }

                Button {
                    collapsePreviewInstantly()
                    QuickDelegateWindowController.shared.show(vm: vm)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isLight ? Color.black.opacity(0.05) : Color.white.opacity(0.07))
                        )
                        .foregroundStyle(panelColors.textSecondary)
                }
                .buttonStyle(.plain)
                .help("Delegate (\(vm.globalHotkeyPreset.shortLabel))")

                CompanionPersonaMenu(vm: vm, accent: panelColors.accent)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)

            Rectangle()
                .fill(hairline)
                .frame(height: 0.5)

            sessionList(panelColors: panelColors, style: style, hairline: hairline)

            if overflow > 0 {
                Rectangle()
                    .fill(hairline)
                    .frame(height: 0.5)
                HStack {
                    Text("\(overflow) more · scroll")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(panelColors.textSecondary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(isLight ? Color.black.opacity(0.02) : Color.black.opacity(0.22))
            }
        }
        .frame(width: 316, alignment: .leading)
        .background(bubbleSurface(style: style, panelColors: panelColors))
        .clipShape(RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)
                .strokeBorder(
                    isLight
                        ? Color.black.opacity(0.12)
                        : (style.matrixEffects ? panelColors.accent.opacity(0.32) : Color.white.opacity(0.12)),
                    lineWidth: 0.75
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(isLight ? 0.75 : 0.22), .clear],
                        startPoint: .top,
                        endPoint: .center
                    ),
                    lineWidth: 0.75
                )
                .allowsHitTesting(false)
        )
        .shadow(color: .black.opacity(isLight ? 0.16 : 0.45), radius: 28, y: 12)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func bubbleSurface(
        style: BubbleSkinStyle,
        panelColors: EACCThemeColors
    ) -> some View {
        ZStack {
            if style.isOpaque {
                Color(red: 0.965, green: 0.961, blue: 0.945)
            } else {
                GlassBackdrop()
                switch vm.selectedTheme {
                case .matrix:
                    Color(red: 0.03, green: 0.055, blue: 0.035).opacity(0.92)
                case .amber:
                    Color(red: 0.075, green: 0.062, blue: 0.055).opacity(0.92)
                case .cyber, .voidTheme:
                    Color(red: 0.065, green: 0.078, blue: 0.105).opacity(0.90)
                }
            }

            if style.matrixEffects {
                CRTScanlines()
                    .opacity(0.5)
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func sessionList(panelColors: EACCThemeColors, style: BubbleSkinStyle, hairline: Color) -> some View {
        let sessions = vm.companionTaskVisibleSessions
        let delegations = vm.activeDelegationTasks
        let inbox = vm.unreadInboxItems
        let totalRows = sessions.count + delegations.count + inbox.count

        let rows = VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(sessions.enumerated()), id: \.element.id) { idx, session in
                if idx > 0 {
                    Rectangle()
                        .fill(hairline)
                        .frame(height: 0.5)
                        .padding(.leading, 28)
                }
                taskPreviewItem(session, panelColors: panelColors, style: style)
            }

            if !delegations.isEmpty {
                if !sessions.isEmpty {
                    Rectangle().fill(hairline).frame(height: 0.5)
                }
                ForEach(Array(delegations.enumerated()), id: \.element.id) { idx, task in
                    if idx > 0 {
                        Rectangle().fill(hairline).frame(height: 0.5).padding(.leading, 28)
                    }
                    delegationRow(task, panelColors: panelColors)
                }
            }

            if !inbox.isEmpty {
                if !sessions.isEmpty || !delegations.isEmpty {
                    Rectangle().fill(hairline).frame(height: 0.5)
                }
                HStack {
                    Text("Inbox · \(inbox.count)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(panelColors.textMuted)
                    Spacer()
                    Button("Clear") {
                        vm.dismissAllInboxItems()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(panelColors.textSecondary)
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 4)

                ForEach(Array(inbox.prefix(6).enumerated()), id: \.element.id) { idx, item in
                    if idx > 0 {
                        Rectangle().fill(hairline).frame(height: 0.5).padding(.leading, 28)
                    }
                    inboxBubbleRow(item, panelColors: panelColors, isLight: style.isOpaque)
                }
            }
        }

        if totalRows > Self.bubbleVisibleRowCap {
            ScrollView(.vertical, showsIndicators: false) { rows }
                .frame(height: Self.bubbleViewportHeight)
        } else {
            rows
        }
    }

    // Clean Linear-style session row: 6pt status dot + clear title + quiet single-line meta + hover arrow
    private func taskPreviewItem(
        _ session: CodingSession,
        panelColors: EACCThemeColors,
        style: BubbleSkinStyle
    ) -> some View {
        let rowId = "session-\(session.id)"
        let isHovered = hoveredRowId == rowId
        let dotColor: Color = session.needsAttention
            ? (session.attention == .errorLoop ? desktopAuroraRed : desktopAuroraAmber)
            : sessionStatusTint(session)

        return Button {
            vm.openCompanionTask(session)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 6.5, height: 6.5)
                    .padding(.top, 5.5)

                VStack(alignment: .leading, spacing: 3) {
                    Text(vm.companionTaskLine(for: session))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(panelColors.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if let live = session.liveStatusLine, !live.isEmpty, session.needsAttention {
                        Text("\(session.attention.badge) · \(live)")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(dotColor)
                            .lineLimit(1)
                    }

                    HStack(spacing: 5) {
                        Text(compactProjectName(vm.companionTaskProject(for: session)))
                            .font(panelColors.mono(10.5, weight: .medium))
                            .foregroundStyle(panelColors.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text("·")
                            .foregroundStyle(panelColors.textMuted)
                        Text(session.tool.rawValue)
                            .font(.system(size: 10.5, weight: .regular))
                            .foregroundStyle(panelColors.textMuted)
                            .lineLimit(1)
                        if session.status == .waitingForInput && !session.needsAttention {
                            Text("· waiting")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(desktopAuroraAmber.opacity(0.9))
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isHovered ? panelColors.accent : panelColors.textMuted.opacity(0.45))
                    .padding(.top, 3)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                isHovered
                    ? (style.isOpaque ? Color.black.opacity(0.045) : Color.white.opacity(0.055))
                    : Color.clear
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                hoveredRowId = rowId
            } else if hoveredRowId == rowId {
                hoveredRowId = nil
            }
        }
        .help("Jump to \(session.tool.rawValue) (\(session.projectName))")
    }

    private func delegationRow(_ task: DelegationTask, panelColors: EACCThemeColors) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ProgressView()
                .scaleEffect(0.48)
                .frame(width: 10, height: 10)
                .padding(.top, 4)

            VStack(alignment: .leading, spacing: 2.5) {
                Text(task.compactPrompt)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(panelColors.textPrimary)
                    .lineLimit(1)
                Text(task.outputSummary ?? "\(task.resolvedSkill.label) · \(task.projectName)")
                    .font(.system(size: 10.5, weight: .regular))
                    .foregroundStyle(panelColors.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                vm.cancelDelegation(id: task.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(panelColors.textMuted)
            }
            .buttonStyle(.plain)
            .padding(.top, 3)
            .help("Cancel delegated task")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private func inboxBubbleRow(_ item: InboxItem, panelColors: EACCThemeColors, isLight: Bool) -> some View {
        let tint: Color = item.status == .failed
            ? desktopAuroraRed
            : (item.status == .idea ? desktopAuroraAmber : desktopAuroraTeal)
        let subtleBg = isLight ? Color.black.opacity(0.05) : Color.white.opacity(0.07)

        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 10) {
                Circle()
                    .fill(tint)
                    .frame(width: 6.5, height: 6.5)
                    .padding(.top, 5)

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(item.title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(panelColors.textPrimary)
                        .lineLimit(2)

                    Text(item.diffStat ?? item.summary)
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundStyle(panelColors.textSecondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 8) {
                    if item.externalURL != nil {
                        Button {
                            vm.openInboxExternalURL(item)
                        } label: {
                            Image(systemName: "arrow.up.right.square")
                                .font(.system(size: 10.5))
                                .foregroundStyle(panelColors.accent)
                        }
                        .buttonStyle(.plain)
                        .help("Open CI run")
                    }

                    Button {
                        vm.copyInboxItem(item)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 10))
                            .foregroundStyle(panelColors.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .help("Copy result")

                    Button {
                        vm.dismissInboxItem(id: item.id)
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(desktopAuroraTeal)
                    }
                    .buttonStyle(.plain)
                    .help("Mark reviewed")
                }
                .padding(.top, 2)
            }

            if item.hasCommitDraft || item.hasPRDraft || item.worktreePath != nil || item.status == .failed || item.kind == .sessionCompleted {
                HStack(spacing: 5) {
                    if item.kind == .sessionCompleted && !item.projectPath.isEmpty {
                        compactActionChip("Wrap", tint: panelColors.accent, bg: panelColors.accent.opacity(0.14)) {
                            vm.wrapInboxProject(item)
                        }
                    }
                    if item.status == .failed && item.kind == .delegationResult {
                        compactActionChip("Retry", tint: desktopAuroraAmber, bg: desktopAuroraAmber.opacity(0.15)) {
                            vm.retryInboxItem(item)
                        }
                    }
                    if item.worktreePath != nil && item.branchName != nil {
                        compactActionChip("Merge", tint: desktopAuroraTeal, bg: desktopAuroraTeal.opacity(0.15)) {
                            vm.mergeInboxWorktree(item)
                        }
                    }
                    if item.hasCommitDraft {
                        compactActionChip("Commit", tint: panelColors.accent, bg: panelColors.accent.opacity(0.16)) {
                            vm.confirmInboxCommit(item)
                        }
                        compactActionChip("Copy Msg", tint: panelColors.textSecondary, bg: subtleBg) {
                            vm.copyInboxCommit(item)
                        }
                    }
                    if item.hasPRDraft {
                        compactActionChip("Copy PR", tint: panelColors.textSecondary, bg: subtleBg) {
                            vm.copyInboxPR(item)
                        }
                    }
                    Spacer()
                }
                .padding(.leading, 16)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func compactActionChip(_ title: String, tint: Color, bg: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(bg))
                .foregroundStyle(tint)
        }
        .buttonStyle(.plain)
    }

    private func compactProjectName(_ raw: String) -> String {
        if raw.count > 24 {
            let head = raw.prefix(12)
            let tail = raw.suffix(8)
            return "\(head)…\(tail)"
        }
        return raw
    }

    private func sessionStatusTint(_ session: CodingSession) -> Color {
        switch session.status {
        case .working: return vm.panelThemeColors.accent
        case .waitingForInput: return desktopAuroraAmber
        case .completed: return desktopAuroraTeal
        case .idle: return vm.panelThemeColors.textMuted
        }
    }
}

private struct TaskCompletionBurstView: View {
    let accent: Color
    let token: Int

    @State private var isAnimating = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(accent.opacity(0.36), lineWidth: 2)
                .frame(width: 78, height: 78)
                .scaleEffect(isAnimating ? 1.45 : 0.35)
                .opacity(isAnimating ? 0 : 0.9)

            ForEach(0..<10, id: \.self) { index in
                let angle = (Double(index) / 10.0) * (.pi * 2)
                Circle()
                    .fill(index.isMultiple(of: 2) ? accent : Color.white.opacity(0.95))
                    .frame(width: index.isMultiple(of: 3) ? 10 : 7, height: index.isMultiple(of: 3) ? 10 : 7)
                    .offset(
                        x: isAnimating ? cos(angle) * 58 : 0,
                        y: isAnimating ? sin(angle) * 58 : 0
                    )
                    .scaleEffect(isAnimating ? 0.75 : 0.2)
                    .opacity(isAnimating ? 0 : 1)
            }
        }
        .frame(width: 156, height: 156)
        .id(token)
        .onAppear {
            withAnimation(.easeOut(duration: 0.9)) {
                isAnimating = true
            }
        }
    }
}
