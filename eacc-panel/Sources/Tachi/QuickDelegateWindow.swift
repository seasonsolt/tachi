import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Quick Delegate Command Bar (Raycast / Spotlight-grade Native Surface)

private final class KeyableDelegatePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        orderOut(nil)
    }
}

private struct CommandGlassBackdrop: NSViewRepresentable {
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

@MainActor
final class QuickDelegateWindowController {
    static let shared = QuickDelegateWindowController()

    private var panel: KeyableDelegatePanel?
    private var localKeyMonitor: Any?
    private var globalMouseMonitor: Any?
    private var previousFrontmostApp: NSRunningApplication?
    private var lastShownAt: Date = .distantPast

    func toggle(vm: ViewModel, projectPath: String? = nil, attachments: [String] = []) {
        if let panel, panel.isVisible, attachments.isEmpty, projectPath == nil,
           Date().timeIntervalSince(lastShownAt) > 0.25
        {
            hide()
            return
        }
        show(vm: vm, projectPath: projectPath, attachments: attachments)
    }

    func show(vm: ViewModel, projectPath: String? = nil, attachments: [String] = []) {
        if let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != ProcessInfo.processInfo.processIdentifier
        {
            previousFrontmostApp = front
        }
        vm.prepareQuickDelegate(projectPath: projectPath, attachments: attachments)

        let size = CGSize(width: 600, height: 184)
        let panel: KeyableDelegatePanel
        if let existing = self.panel {
            panel = existing
        } else {
            let created = KeyableDelegatePanel(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            // Set isFloatingPanel BEFORE level (setting isFloatingPanel resets level to .floating).
            created.isFloatingPanel = true
            created.level = .popUpMenu
            created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            created.hidesOnDeactivate = false
            created.becomesKeyOnlyIfNeeded = false
            created.isOpaque = false
            created.backgroundColor = .clear
            created.hasShadow = true
            created.isReleasedWhenClosed = false
            self.panel = created
            panel = created
        }

        let content = QuickDelegateView(vm: vm) { [weak self] in
            self?.hide()
        }
        if let hosting = panel.contentView as? NSHostingView<QuickDelegateView> {
            hosting.rootView = content
        } else {
            panel.contentView = NSHostingView(rootView: content)
        }

        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        if let visible = screen?.visibleFrame {
            let x = visible.midX - size.width / 2
            let y = visible.minY + visible.height * 0.64 - size.height / 2
            panel.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
        }

        lastShownAt = Date()
        NSApp.activate()
        panel.orderFrontRegardless()
        panel.makeKeyAndOrderFront(nil)
        installDismissMonitors()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak panel] in
            guard let panel, panel.isVisible else { return }
            NSApp.activate()
            panel.orderFrontRegardless()
            panel.makeKeyAndOrderFront(nil)
        }
    }

    func hide() {
        VoiceDictationController.shared.stop()
        panel?.orderOut(nil)
        removeDismissMonitors()
        if let prev = previousFrontmostApp, !prev.isTerminated {
            prev.activate()
        }
        previousFrontmostApp = nil
    }

    private func installDismissMonitors() {
        removeDismissMonitors()
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Esc
                self?.hide()
                return nil
            }
            return event
        }
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                guard Date().timeIntervalSince(self.lastShownAt) > 0.25 else { return }
                let loc = NSEvent.mouseLocation
                if !panel.frame.contains(loc) {
                    self.hide()
                }
            }
        }
    }

    private func removeDismissMonitors() {
        if let monitor = localKeyMonitor {
            NSEvent.removeMonitor(monitor)
            localKeyMonitor = nil
        }
        if let monitor = globalMouseMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseMonitor = nil
        }
    }
}

// MARK: - SwiftUI Command Bar Content

struct QuickDelegateView: View {
    @Bindable var vm: ViewModel
    let onDismiss: () -> Void

    @FocusState private var isInputFocused: Bool
    @State private var isDropTargeted = false

    private var skin: EACCThemeColors { vm.panelThemeColors }
    private var isLight: Bool { vm.selectedTheme == .voidTheme }

    private var surfaceFill: Color {
        switch vm.selectedTheme {
        case .voidTheme:
            return Color(red: 0.965, green: 0.961, blue: 0.945)
        case .matrix:
            return Color(red: 0.03, green: 0.055, blue: 0.035).opacity(0.94)
        case .amber:
            return Color(red: 0.075, green: 0.062, blue: 0.055).opacity(0.94)
        case .cyber:
            return Color(red: 0.065, green: 0.078, blue: 0.105).opacity(0.92)
        }
    }

    private var hairline: Color {
        isLight ? Color.black.opacity(0.08) : Color.white.opacity(0.08)
    }

    private var subtleFill: Color {
        isLight ? Color.black.opacity(0.05) : Color.white.opacity(0.06)
    }

    private var predictedSkill: DelegationSkill {
        DelegationIntentRouter.route(
            prompt: vm.delegatePrompt,
            requestedSkill: vm.delegateSkill,
            attachments: vm.delegateAttachments
        ).skill
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 1. Unified Hero Input (zero nested boxes)
            HStack(spacing: 12) {
                Image(systemName: predictedSkill.icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(skin.accent)
                    .frame(width: 22)

                TextField("Delegate anything… /todo /research /dispatch /wrap /watch /focus", text: $vm.delegatePrompt)
                    .textFieldStyle(.plain)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(skin.textPrimary)
                    .focused($isInputFocused)
                    .onSubmit { submitIfReady() }

                Button {
                    submitIfReady()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "return")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .frame(width: 28, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(canSubmit ? skin.accent : subtleFill)
                    )
                    .foregroundStyle(canSubmit ? (isLight ? Color.white : Color.black) : skin.textMuted)
                }
                .buttonStyle(.plain)
                .disabled(!canSubmit)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)

            // Attachments strip (only when present)
            if !vm.delegateAttachments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(vm.delegateAttachments.enumerated()), id: \.offset) { idx, item in
                            HStack(spacing: 5) {
                                Image(systemName: "paperclip")
                                    .font(.system(size: 9, weight: .medium))
                                Text(compactAttachmentLabel(item))
                                    .font(.system(size: 11, weight: .medium))
                                    .lineLimit(1)
                                Button {
                                    vm.delegateAttachments.remove(at: idx)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundStyle(skin.textMuted)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(subtleFill)
                            )
                            .foregroundStyle(skin.textSecondary)
                        }
                    }
                    .padding(.horizontal, 18)
                }
                .padding(.bottom, 10)
            }

            Rectangle()
                .fill(hairline)
                .frame(height: 0.5)

            // 2. Context & Skill Bar (borderless segmented feel)
            HStack(spacing: 8) {
                projectMenu
                skillPicker
                Spacer(minLength: 4)
                engineMenu

                Button {
                    vm.toggleVoiceDictation()
                } label: {
                    Image(systemName: vm.isVoiceDictating ? "waveform.circle.fill" : "mic")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 26, height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(vm.isVoiceDictating ? skin.accent.opacity(0.18) : Color.clear)
                        )
                        .foregroundStyle(vm.isVoiceDictating ? skin.accent : skin.textSecondary)
                }
                .buttonStyle(.plain)
                .help(vm.isVoiceDictating ? "Stop voice dictation" : "Voice dictation")

                Button {
                    attachFromClipboard()
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 11, weight: .medium))
                        .frame(width: 26, height: 24)
                        .foregroundStyle(skin.textSecondary)
                }
                .buttonStyle(.plain)
                .help("Attach clipboard")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)

            Rectangle()
                .fill(hairline)
                .frame(height: 0.5)

            // 3. Quiet status footer with tactile keycaps
            HStack(spacing: 8) {
                Circle()
                    .fill(safetyTint)
                    .frame(width: 5, height: 5)
                Text(safetyGuaranteeLabel)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(skin.textMuted)
                    .lineLimit(1)

                Spacer()

                HStack(spacing: 6) {
                    if vm.globalHotkeyPreset != .disabled {
                        keycap(vm.globalHotkeyPreset.shortLabel)
                    }
                    keycap("Esc")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(isLight ? Color.black.opacity(0.025) : Color.black.opacity(0.22))
        }
        .frame(width: 600)
        .background {
            ZStack {
                if !isLight {
                    CommandGlassBackdrop()
                }
                surfaceFill
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    isDropTargeted
                        ? skin.accent.opacity(0.85)
                        : (isLight ? Color.black.opacity(0.12) : Color.white.opacity(0.13)),
                    lineWidth: isDropTargeted ? 1.5 : 0.75
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(isLight ? 0.8 : 0.20), .clear],
                        startPoint: .top,
                        endPoint: .center
                    ),
                    lineWidth: 0.75
                )
                .allowsHitTesting(false)
        )
        .shadow(color: .black.opacity(isLight ? 0.16 : 0.48), radius: 32, y: 16)
        .onDrop(of: [.fileURL, .url, .plainText], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
                isInputFocused = true
            }
        }
    }

    private func keycap(_ text: String) -> some View {
        Text(text)
            .font(skin.mono(9.5, weight: .medium))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(subtleFill)
            )
            .foregroundStyle(skin.textMuted)
    }

    private var canSubmit: Bool {
        !vm.delegatePrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !vm.delegateAttachments.isEmpty
    }

    private var safetyTint: Color {
        if vm.voiceDictationError != nil { return Color(red: 0.96, green: 0.44, blue: 0.44) }
        if FocusSlashCommand.parse(vm.delegatePrompt) != nil { return Color(red: 0.65, green: 0.48, blue: 1.0) }
        switch predictedSkill {
        case .captureIdea: return Color(red: 0.96, green: 0.65, blue: 0.15)
        case .backgroundDispatch: return Color(red: 0.22, green: 0.82, blue: 0.62)
        case .housekeeping: return skin.accent
        case .ciWatcher, .sidekickResearch, .auto: return skin.textSecondary
        }
    }

    private var safetyGuaranteeLabel: String {
        if let voiceError = vm.voiceDictationError {
            return voiceError
        }
        if vm.isVoiceDictating {
            return "Listening on-device… speak your task or press Return"
        }
        if FocusSlashCommand.parse(vm.delegatePrompt) != nil {
            return "Flow Shield · Instant local focus timer (/focus 25 | 50 | stop)"
        }
        switch predictedSkill {
        case .captureIdea:
            return "Instant capture · saved locally to ~/.eacc/inbox.json"
        case .sidekickResearch, .auto:
            return "Read-only research · never edits files or pollutes main session"
        case .backgroundDispatch:
            return "Isolated git worktree · never mutates HEAD or auto-commits"
        case .housekeeping:
            return "Draft-only · inspects git diff & drafts Commit/PR for 1-click confirmation"
        case .ciWatcher:
            return "Silent on green · watches CI/build read-only and diagnoses failures"
        }
    }

    private var projectMenu: some View {
        let projectLabel = vm.delegateProjectPath.isEmpty
            ? "General"
            : (vm.delegateProjectPath as NSString).lastPathComponent

        return Menu {
            Button("General (no project)") {
                vm.delegateProjectPath = ""
            }
            let candidates = vm.knownProjectPaths
            if !candidates.isEmpty {
                Divider()
                ForEach(candidates, id: \.self) { path in
                    Button {
                        vm.delegateProjectPath = path
                    } label: {
                        HStack {
                            Text((path as NSString).lastPathComponent)
                            if vm.delegateProjectPath == path {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "folder")
                    .font(.system(size: 10, weight: .medium))
                Text(projectLabel)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(skin.accent.opacity(0.12))
            )
            .foregroundStyle(skin.accent)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
    }

    private var skillPicker: some View {
        HStack(spacing: 2) {
            ForEach(DelegationSkill.allCases, id: \.self) { skill in
                let selected = vm.delegateSkill == skill
                Button {
                    vm.delegateSkill = skill
                } label: {
                    Text(skill.label)
                        .font(.system(size: 11, weight: selected ? .semibold : .regular))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(selected ? subtleFill : Color.clear)
                        )
                        .foregroundStyle(selected ? skin.textPrimary : skin.textMuted)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var engineMenu: some View {
        Menu {
            ForEach(DelegationEngine.allCases, id: \.self) { engine in
                Button {
                    vm.delegateEngine = engine
                } label: {
                    HStack {
                        Text(engine.displayName)
                        if vm.delegateEngine == engine {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(vm.delegateEngine.label)
                    .font(.system(size: 11, weight: .medium))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(skin.textMuted)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(subtleFill)
            )
            .foregroundStyle(skin.textSecondary)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
    }

    private func submitIfReady() {
        guard canSubmit else { return }
        VoiceDictationController.shared.stop()
        vm.isVoiceDictating = false
        vm.submitQuickDelegate()
        onDismiss()
    }

    private func attachFromClipboard() {
        let pb = NSPasteboard.general
        if let str = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !str.isEmpty
        {
            let clipped = String(str.prefix(600))
            if !vm.delegateAttachments.contains(clipped) {
                vm.delegateAttachments.append(clipped)
            }
        }
    }

    private func compactAttachmentLabel(_ raw: String) -> String {
        if raw.hasPrefix("/") {
            return (raw as NSString).lastPathComponent
        }
        return SessionProviderSupport.sanitizeTaskText(raw, maxLength: 28) ?? raw
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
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
                        if !vm.delegateAttachments.contains(path) {
                            vm.delegateAttachments.append(path)
                        }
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
                        let clipped = String(text.prefix(600))
                        if !vm.delegateAttachments.contains(clipped) {
                            vm.delegateAttachments.append(clipped)
                        }
                    }
                }
            }
        }
        return accepted
    }
}
