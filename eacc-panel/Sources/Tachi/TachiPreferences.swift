import Foundation
import ServiceManagement

// MARK: - Delegation Engine Choice

enum DelegationEngine: String, CaseIterable, Codable, Sendable, Equatable {
    case auto
    case claude
    case codex
    case antigravity

    var label: String {
        switch self {
        case .auto: return "Auto"
        case .claude: return "Claude"
        case .codex: return "Codex"
        case .antigravity: return "agy"
        }
    }

    var displayName: String {
        switch self {
        case .auto: return "Auto (best available)"
        case .claude: return "Claude Code"
        case .codex: return "Codex CLI"
        case .antigravity: return "Antigravity (agy)"
        }
    }
}

// MARK: - Global Hotkey Presets (Zero Accessibility Permission via Carbon)

enum GlobalHotkeyPreset: String, CaseIterable, Codable, Sendable, Equatable {
    case optionSpace = "option_space"
    case controlSpace = "control_space"
    case optionCommandSpace = "option_command_space"
    case shiftCommandD = "shift_command_d"
    case disabled = "disabled"

    var label: String {
        switch self {
        case .optionSpace: return "⌥Space (Default)"
        case .controlSpace: return "⌃Space"
        case .optionCommandSpace: return "⌥⌘Space"
        case .shiftCommandD: return "⇧⌘D"
        case .disabled: return "Disabled"
        }
    }

    var shortLabel: String {
        switch self {
        case .optionSpace: return "⌥Space"
        case .controlSpace: return "⌃Space"
        case .optionCommandSpace: return "⌥⌘Space"
        case .shiftCommandD: return "⇧⌘D"
        case .disabled: return "Off"
        }
    }

    var compactGlyph: String {
        switch self {
        case .optionSpace: return "⌥␣"
        case .controlSpace: return "⌃␣"
        case .optionCommandSpace: return "⌥⌘␣"
        case .shiftCommandD: return "⇧⌘D"
        case .disabled: return ""
        }
    }
}

// MARK: - Local Preferences (UserDefaults + SMAppService)

final class TachiPreferences: @unchecked Sendable {
    static let shared = TachiPreferences()

    private let defaults: UserDefaults

    private enum Keys {
        static let floatingPetVisible = "tachi.floatingPetVisible"
        static let floatingPetOriginX = "tachi.floatingPetOriginX"
        static let floatingPetOriginY = "tachi.floatingPetOriginY"
        static let floatingPetHasOrigin = "tachi.floatingPetHasOrigin"
        static let soundEffectsEnabled = "tachi.soundEffectsEnabled"
        static let focusModeEnabled = "tachi.focusModeEnabled"
        static let allowCodexRemoteCredits = "tachi.allowCodexRemoteCredits"
        static let defaultDelegationEngine = "tachi.defaultDelegationEngine"
        static let focusDurationMinutes = "tachi.focusDurationMinutes"
        static let ambientSoundscape = "tachi.ambientSoundscape"
        static let ambientVolume = "tachi.ambientVolume"
        static let dailyBudgetLimitUSD = "tachi.dailyBudgetLimitUSD"
        static let globalHotkeyPreset = "tachi.globalHotkeyPreset"
        static let syncMacOSFocusShortcut = "tachi.syncMacOSFocusShortcut"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var floatingPetVisible: Bool {
        get {
            guard defaults.object(forKey: Keys.floatingPetVisible) != nil else { return true }
            return defaults.bool(forKey: Keys.floatingPetVisible)
        }
        set { defaults.set(newValue, forKey: Keys.floatingPetVisible) }
    }

    var floatingPetOrigin: CGPoint? {
        get {
            guard defaults.bool(forKey: Keys.floatingPetHasOrigin) else { return nil }
            let x = defaults.double(forKey: Keys.floatingPetOriginX)
            let y = defaults.double(forKey: Keys.floatingPetOriginY)
            return CGPoint(x: x, y: y)
        }
        set {
            if let point = newValue {
                defaults.set(Double(point.x), forKey: Keys.floatingPetOriginX)
                defaults.set(Double(point.y), forKey: Keys.floatingPetOriginY)
                defaults.set(true, forKey: Keys.floatingPetHasOrigin)
            } else {
                defaults.set(false, forKey: Keys.floatingPetHasOrigin)
            }
        }
    }

    var soundEffectsEnabled: Bool {
        get {
            guard defaults.object(forKey: Keys.soundEffectsEnabled) != nil else { return true }
            return defaults.bool(forKey: Keys.soundEffectsEnabled)
        }
        set { defaults.set(newValue, forKey: Keys.soundEffectsEnabled) }
    }

    var focusModeEnabled: Bool {
        get { defaults.bool(forKey: Keys.focusModeEnabled) }
        set { defaults.set(newValue, forKey: Keys.focusModeEnabled) }
    }

    var allowCodexRemoteCredits: Bool {
        get {
            guard defaults.object(forKey: Keys.allowCodexRemoteCredits) != nil else { return true }
            return defaults.bool(forKey: Keys.allowCodexRemoteCredits)
        }
        set { defaults.set(newValue, forKey: Keys.allowCodexRemoteCredits) }
    }

    var defaultDelegationEngine: DelegationEngine {
        get {
            guard let raw = defaults.string(forKey: Keys.defaultDelegationEngine),
                  let engine = DelegationEngine(rawValue: raw)
            else { return .antigravity }
            return engine
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.defaultDelegationEngine) }
    }

    var focusDurationMinutes: Int {
        get {
            let stored = defaults.integer(forKey: Keys.focusDurationMinutes)
            return stored > 0 ? stored : 25
        }
        set { defaults.set(max(5, newValue), forKey: Keys.focusDurationMinutes) }
    }

    var ambientSoundscapeRaw: String {
        get { defaults.string(forKey: Keys.ambientSoundscape) ?? "warm_rain" }
        set { defaults.set(newValue, forKey: Keys.ambientSoundscape) }
    }

    var ambientVolume: Double {
        get {
            guard defaults.object(forKey: Keys.ambientVolume) != nil else { return 0.35 }
            return min(1.0, max(0.0, defaults.double(forKey: Keys.ambientVolume)))
        }
        set { defaults.set(min(1.0, max(0.0, newValue)), forKey: Keys.ambientVolume) }
    }

    /// 0 means disabled; positive values trigger a soft daily budget reminder.
    var dailyBudgetLimitUSD: Double {
        get { max(0, defaults.double(forKey: Keys.dailyBudgetLimitUSD)) }
        set { defaults.set(max(0, newValue), forKey: Keys.dailyBudgetLimitUSD) }
    }

    var globalHotkeyPreset: GlobalHotkeyPreset {
        get {
            guard let raw = defaults.string(forKey: Keys.globalHotkeyPreset),
                  let preset = GlobalHotkeyPreset(rawValue: raw)
            else { return .optionSpace }
            return preset
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.globalHotkeyPreset) }
    }

    /// Optional macOS Focus automation via Apple Shortcuts ("Tachi Focus On" / "Tachi Focus Off").
    var syncMacOSFocusShortcut: Bool {
        get { defaults.bool(forKey: Keys.syncMacOSFocusShortcut) }
        set { defaults.set(newValue, forKey: Keys.syncMacOSFocusShortcut) }
    }

    // MARK: - Launch at Login (macOS 14+ SMAppService)

    var canManageLaunchAtLogin: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    var launchAtLoginEnabled: Bool {
        guard canManageLaunchAtLogin else { return false }
        return SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    func setLaunchAtLogin(_ enabled: Bool) -> Bool {
        guard canManageLaunchAtLogin else { return false }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            NSLog("[TachiPreferences] Launch at login update failed: \(error.localizedDescription)")
            return false
        }
    }
}
