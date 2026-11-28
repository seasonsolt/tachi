import AVFoundation
import Foundation
import Speech

// MARK: - Opt-In Native Voice Dictation for Quick Delegate
// Requests Speech/Microphone permissions strictly on explicit user tap (never at launch).

@MainActor
final class VoiceDictationController {
    static let shared = VoiceDictationController()

    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private(set) var isListening = false

    func start(
        onTranscript: @escaping @MainActor (String) -> Void,
        onStateChange: @escaping @MainActor (Bool, String?) -> Void
    ) {
        if isListening {
            stop()
            onStateChange(false, nil)
            return
        }

        SFSpeechRecognizer.requestAuthorization { [weak self] authStatus in
            Task { @MainActor in
                guard let self else { return }
                guard authStatus == .authorized else {
                    onStateChange(false, "Grant Speech Recognition in System Settings")
                    return
                }
                self.beginSession(onTranscript: onTranscript, onStateChange: onStateChange)
            }
        }
    }

    func stop() {
        isListening = false
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
        if let engine = audioEngine {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
            audioEngine = nil
        }
    }

    private func beginSession(
        onTranscript: @escaping @MainActor (String) -> Void,
        onStateChange: @escaping @MainActor (Bool, String?) -> Void
    ) {
        stop()

        guard let recognizer = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
              recognizer.isAvailable
        else {
            onStateChange(false, "Speech recognizer unavailable")
            return
        }

        let engine = AVAudioEngine()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else {
            onStateChange(false, "No microphone input available")
            return
        }

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }

        do {
            engine.prepare()
            try engine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            onStateChange(false, "Microphone start failed")
            return
        }

        audioEngine = engine
        recognitionRequest = request
        isListening = true
        onStateChange(true, nil)

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                if let result {
                    let text = result.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty {
                        onTranscript(text)
                    }
                    if result.isFinal {
                        self.stop()
                        onStateChange(false, nil)
                    }
                } else if error != nil {
                    let wasListening = self.isListening
                    self.stop()
                    if wasListening {
                        onStateChange(false, nil)
                    }
                }
            }
        }
    }
}
