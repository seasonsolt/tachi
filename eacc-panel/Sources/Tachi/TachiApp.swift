import AppKit
import SwiftUI

final class TachiAppDelegate: NSObject, NSApplicationDelegate {
    var onDidFinishLaunching: (@MainActor () -> Void)?
    private var didFinish = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        didFinish = true
        let callback = onDidFinishLaunching
        Task { @MainActor in
            callback?()
        }
    }

    func runWhenReady(_ block: @escaping @MainActor () -> Void) {
        onDidFinishLaunching = block
        if didFinish {
            Task { @MainActor in block() }
        }
    }
}

@main
struct TachiApp: App {
    @NSApplicationDelegateAdaptor(TachiAppDelegate.self) private var appDelegate
    private let vm = ViewModel()

    // WebSocket sidecar for eacc-screen
    private let wsServer = WebSocketServer(port: 3666)
    private let statsWatcher = StatsWatcher()
    private let sessionsWatcher = SessionsWatcher()
    private let themeWatcher = ThemeWatcher()
    private let claudeUsageMonitor = ClaudeUsageMonitor()
    private let bridge: EACCBridge

    private let recipeRuntime = RecipeRuntime()

    init() {
        NotificationManager.shared.requestAuthorization()

        // Wire up the EACC bridge (includes theme watcher)
        bridge = EACCBridge(
            wsServer: wsServer,
            statsWatcher: statsWatcher,
            sessionsWatcher: sessionsWatcher,
            themeWatcher: themeWatcher
        )

        // Connect ViewModel ↔ Bridge for theme sync & unified data feeds
        vm.bridge = bridge
        bridge.onThemeChanged = { [vm] theme in
            vm.handleExternalThemeChange(theme)
        }
        bridge.onClaudeCodeChanged = { [vm] data in
            vm.upsertSource(id: "claude-code", name: "Claude Code", data: data)
        }

        // Single unified session scan feeds both WebSocket (bridge) and native UI (ViewModel)
        sessionsWatcher.onCodingSessionsChange = { [vm] sessions in
            Task { @MainActor in
                vm.applyScannedSessions(sessions)
            }
        }

        // Connect RecipeRuntime to ViewModel + Bridge
        vm.recipeRuntime = recipeRuntime
        bridge.recipeRuntime = recipeRuntime

        // Native Claude Code transcript usage feeds both menu bar card and EACCBridge
        claudeUsageMonitor.onUpdate = { [vm, bridge] snapshot in
            vm.claudeUsage = snapshot
            vm.evaluateBudgetAutopilot()
            bridge.updateClaudeCodeFromUsage(snapshot)
        }

        // Wire real manual refresh callbacks
        vm.onManualUsageRefresh = { [claudeUsageMonitor] in
            claudeUsageMonitor.refresh()
        }
        vm.onManualSessionScan = { [sessionsWatcher] in
            sessionsWatcher.scanNow()
        }
        vm.onFloatingPetVisibilityChanged = { [vm] visible in
            Task { @MainActor in
                if visible {
                    FloatingPetWindowController.shared.show(vm: vm)
                } else {
                    FloatingPetWindowController.shared.hide()
                }
            }
        }
        vm.onHotkeyPresetChanged = { [vm] preset in
            Task { @MainActor in
                GlobalHotkeyManager.shared.register(preset: preset) {
                    QuickDelegateWindowController.shared.toggle(vm: vm)
                }
            }
        }

        // Install default recipes if first run
        RecipeStore.installDefaults()

        bridge.start()
        wsServer.start()
        statsWatcher.start()
        sessionsWatcher.start()
        themeWatcher.start()
        recipeRuntime.start()
        claudeUsageMonitor.start()

        appDelegate.runWhenReady { [vm] in
            if vm.floatingPetVisible {
                FloatingPetWindowController.shared.show(vm: vm)
            }
            GlobalHotkeyManager.shared.register(preset: vm.globalHotkeyPreset) {
                QuickDelegateWindowController.shared.toggle(vm: vm)
            }
        }
    }

    var body: some Scene {
        MenuBarExtra {
            ContentView(vm: vm)
        } label: {
            ZStack(alignment: .leading) {
                Text(vm.menuBarWidthTemplate)
                    .hidden()
                if vm.isLoading && vm.sessions.isEmpty {
                    Text("\u{23f3}")
                } else {
                    HStack(spacing: 4) {
                        // Fixed-width face slot prevents animation from nudging numbers.
                        ZStack {
                            Text(vm.companionPersona.menuFaceWidthSample)
                                .hidden()
                            Text(vm.menuBarFace)
                        }
                        if !vm.menuBarSuffix.isEmpty {
                            Text(vm.menuBarSuffix)
                        }
                    }
                }
            }
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .fixedSize()
                .task {
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(1))
                        vm.advanceMenuAnimation()
                        vm.tickFocusTimer()
                    }
                }
                .task(id: vm.refreshInterval) {
                    await vm.refreshCodexQuota(force: false)
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(vm.refreshInterval))
                        await vm.refreshCodexQuota(force: false)
                    }
                }
        }
        .menuBarExtraStyle(.window)
    }
}
