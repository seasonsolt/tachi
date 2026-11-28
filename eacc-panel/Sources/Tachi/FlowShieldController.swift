import AVFoundation
import Foundation

// MARK: - Ambient Soundscape Selection

enum AmbientSoundscape: String, CaseIterable, Codable, Sendable, Equatable {
    case warmRain = "warm_rain"
    case deepDrone = "deep_drone"
    case silence = "silence"

    var label: String {
        switch self {
        case .warmRain: return "Warm Rain"
        case .deepDrone: return "A-Minor Drone"
        case .silence: return "Silent"
        }
    }

    var icon: String {
        switch self {
        case .warmRain: return "cloud.rain"
        case .deepDrone: return "waveform"
        case .silence: return "speaker.slash"
        }
    }
}

// MARK: - Procedural Native Ambient Audio Engine (Zero External Audio Assets)

final class AmbientAudioEngine: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private let stateLock = NSLock()
    private var currentSoundscape: AmbientSoundscape = .warmRain
    private var targetGain: Float = 0.35
    private var isRunning = false

    // DSP state mutated exclusively on the audio render thread
    private var brownState: Float = 0
    private var pinkB0: Float = 0
    private var pinkB1: Float = 0
    private var pinkB2: Float = 0
    private var rngState: UInt64 = 0x9E3779B97F4A7C15
    private var phaseA1: Double = 0
    private var phaseE2: Double = 0
    private var phaseC3: Double = 0
    private var lfoPhase: Double = 0

    func start(soundscape: AmbientSoundscape, volume: Double) {
        update(soundscape: soundscape, volume: volume)
        guard soundscape != .silence else {
            stop()
            return
        }

        stateLock.withLock {
            if isRunning { return }
            isRunning = true
        }

        if sourceNode == nil {
            let outputFormat = engine.outputNode.outputFormat(forBus: 0)
            let sampleRate = outputFormat.sampleRate > 0 ? outputFormat.sampleRate : 44_100
            let renderFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!

            let node = AVAudioSourceNode(format: renderFormat) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
                guard let self else { return noErr }
                return self.renderAudio(frameCount: frameCount, sampleRate: sampleRate, bufferList: audioBufferList)
            }
            sourceNode = node
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: renderFormat)
        }

        if !engine.isRunning {
            do {
                try engine.start()
            } catch {
                NSLog("[AmbientAudioEngine] Failed to start audio engine: \(error.localizedDescription)")
                stateLock.withLock { isRunning = false }
            }
        }
    }

    func update(soundscape: AmbientSoundscape, volume: Double) {
        let clamped = Float(min(1.0, max(0.0, volume)))
        stateLock.withLock {
            currentSoundscape = soundscape
            targetGain = clamped
        }
        if soundscape == .silence {
            stop()
        }
    }

    func stop() {
        let wasRunning = stateLock.withLock { () -> Bool in
            let prev = isRunning
            isRunning = false
            return prev
        }
        if wasRunning || engine.isRunning {
            engine.pause()
        }
    }

    private func renderAudio(
        frameCount: UInt32,
        sampleRate: Double,
        bufferList: UnsafeMutablePointer<AudioBufferList>
    ) -> OSStatus {
        let (mode, gain) = stateLock.withLock { (currentSoundscape, targetGain) }
        let abl = UnsafeMutableAudioBufferListPointer(bufferList)
        guard mode != .silence, gain > 0.001 else {
            for buf in abl {
                memset(buf.mData, 0, Int(buf.mDataByteSize))
            }
            return noErr
        }

        let twoPi = 2.0 * Double.pi
        for frame in 0..<Int(frameCount) {
            let sample: Float
            switch mode {
            case .warmRain:
                // Fast xorshift white noise shaped into warm brown/pink rain bed
                let white = nextWhiteNoise()
                brownState = (brownState + 0.02 * white) / 1.02
                pinkB0 = 0.99765 * pinkB0 + white * 0.0990460
                pinkB1 = 0.96300 * pinkB1 + white * 0.2965164
                pinkB2 = 0.57000 * pinkB2 + white * 1.0526913
                let pink = (pinkB0 + pinkB1 + pinkB2 + white * 0.1848) * 0.035
                sample = (brownState * 1.6 + pink) * gain * 0.45

            case .deepDrone:
                // Soft A-minor dark ambient pad (A2 110Hz + E3 164.8Hz + C4 261.6Hz + gentle LFO)
                lfoPhase += twoPi * 0.08 / sampleRate
                if lfoPhase >= twoPi { lfoPhase -= twoPi }
                let breath = 0.72 + 0.28 * sin(lfoPhase)

                phaseA1 += twoPi * 110.0 / sampleRate
                phaseE2 += twoPi * 164.81 / sampleRate
                phaseC3 += twoPi * 261.63 / sampleRate
                if phaseA1 >= twoPi { phaseA1 -= twoPi }
                if phaseE2 >= twoPi { phaseE2 -= twoPi }
                if phaseC3 >= twoPi { phaseC3 -= twoPi }

                let pad = sin(phaseA1) * 0.50 + sin(phaseE2) * 0.30 + sin(phaseC3) * 0.15
                let air = nextWhiteNoise() * 0.015
                sample = Float(pad * breath) * gain * 0.22 + air * gain

            case .silence:
                sample = 0
            }

            let clamped = max(-0.85, min(0.85, sample))
            for buf in abl {
                if let ptr = buf.mData?.assumingMemoryBound(to: Float.self) {
                    ptr[frame] = clamped
                }
            }
        }
        return noErr
    }

    private func nextWhiteNoise() -> Float {
        rngState ^= rngState >> 12
        rngState ^= rngState << 25
        rngState ^= rngState >> 27
        let val = rngState &* 2_685_821_657_736_338_717
        let normalized = Float(val >> 40) / Float(1 << 24)
        return normalized * 2.0 - 1.0
    }
}

// MARK: - Pure Focus Timer State Machine (Unit-Testable)

struct FocusTimerState: Equatable, Sendable {
    var durationMinutes: Int
    var remainingSeconds: Int
    var isRunning: Bool
    var startedAt: Date?
    var batchedInboxCount: Int

    init(durationMinutes: Int = 25) {
        self.durationMinutes = max(5, durationMinutes)
        self.remainingSeconds = max(5, durationMinutes) * 60
        self.isRunning = false
        self.startedAt = nil
        self.batchedInboxCount = 0
    }

    var formattedRemaining: String {
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    var progress: Double {
        let total = Double(max(1, durationMinutes * 60))
        return min(1.0, max(0.0, 1.0 - (Double(remainingSeconds) / total)))
    }

    mutating func start(minutes: Int? = nil, now: Date = Date()) {
        if let minutes {
            durationMinutes = max(5, minutes)
            remainingSeconds = durationMinutes * 60
        } else if remainingSeconds <= 0 {
            remainingSeconds = durationMinutes * 60
        }
        isRunning = true
        if startedAt == nil {
            startedAt = now
        }
    }

    mutating func pause() {
        isRunning = false
    }

    mutating func reset(minutes: Int? = nil) {
        if let minutes {
            durationMinutes = max(5, minutes)
        }
        remainingSeconds = durationMinutes * 60
        isRunning = false
        startedAt = nil
        batchedInboxCount = 0
    }

    /// Advances by 1 second. Returns true on the exact tick the focus block completes.
    mutating func tick() -> Bool {
        guard isRunning else { return false }
        if remainingSeconds > 1 {
            remainingSeconds -= 1
            return false
        }
        remainingSeconds = 0
        isRunning = false
        return true
    }

    mutating func recordBatchedDelivery() {
        guard isRunning else { return }
        batchedInboxCount += 1
    }
}

// MARK: - Wire State for Second-Monitor Projection

struct EACCFocusState: Codable, Equatable, Sendable {
    let active: Bool
    let running: Bool
    let durationMinutes: Int
    let remainingSeconds: Int
}

// MARK: - /focus Slash Command Parser (Quick Delegate -> Flow Shield)

enum FocusSlashCommand: Equatable, Sendable {
    case start(minutes: Int?)
    case pause
    case stop

    static func parse(_ raw: String) -> FocusSlashCommand? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        guard lower == "/focus" || lower.hasPrefix("/focus ") else { return nil }

        let arg = String(lower.dropFirst("/focus".count)).trimmingCharacters(in: .whitespacesAndNewlines)
        if arg.isEmpty || arg == "start" || arg == "on" {
            return .start(minutes: nil)
        }
        if arg == "pause" {
            return .pause
        }
        if arg == "stop" || arg == "off" || arg == "reset" || arg == "end" {
            return .stop
        }
        let digits = arg.replacingOccurrences(of: "m", with: "").replacingOccurrences(of: "min", with: "")
        if let mins = Int(digits), mins >= 5, mins <= 240 {
            return .start(minutes: mins)
        }
        return .start(minutes: nil)
    }
}

// MARK: - Optional macOS Focus Automation via Apple Shortcuts
// Runs user-created Shortcuts named "Tachi Focus On" / "Tachi Focus Off" only if enabled
// in preferences AND present in `shortcuts list` (zero error popups if unconfigured).

enum MacOSFocusShortcutBridge {
    static let enableShortcutName = "Tachi Focus On"
    static let disableShortcutName = "Tachi Focus Off"

    static func sync(active: Bool) {
        guard TachiPreferences.shared.syncMacOSFocusShortcut else { return }
        let targetName = active ? enableShortcutName : disableShortcutName
        DispatchQueue.global(qos: .utility).async {
            guard shortcutExists(named: targetName) else { return }
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            task.arguments = ["run", targetName]
            task.standardOutput = FileHandle.nullDevice
            task.standardError = FileHandle.nullDevice
            try? task.run()
            task.waitUntilExit()
        }
    }

    private static func shortcutExists(named name: String) -> Bool {
        guard FileManager.default.isExecutableFile(atPath: "/usr/bin/shortcuts") else { return false }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        task.arguments = ["list"]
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
        guard task.terminationStatus == 0, let output = String(data: data, encoding: .utf8) else {
            return false
        }
        return output
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .contains(name)
    }
}
