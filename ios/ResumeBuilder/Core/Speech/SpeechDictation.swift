import Foundation
import Speech
import AVFoundation

/// Live speech to text using Apple's Speech framework. It asks for on-device recognition whenever
/// the device supports it, so audio stays on the phone.
@MainActor
final class SpeechDictation: ObservableObject {

    enum State: Equatable {
        case idle
        case listening
        case denied(String)
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var transcript = ""
    /// True when recognition runs fully on the device.
    @Published private(set) var isOnDevice = false

    private let recognizer = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer()
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    var isListening: Bool { state == .listening }

    // MARK: Control

    func start() async {
        guard !isListening else { return }
        transcript = ""

        guard let recognizer, recognizer.isAvailable else {
            state = .failed("Speech recognition isn't available right now for your language.")
            return
        }
        guard await Self.requestSpeechAccess() else {
            state = .denied("Allow Speech Recognition for this app in Settings.")
            return
        }
        guard await Self.requestMicrophoneAccess() else {
            state = .denied("Allow Microphone access for this app in Settings.")
            return
        }

        do {
            try begin(with: recognizer)
        } catch {
            stopEngine()
            state = .failed("Couldn't start listening. Check that no other app is using the microphone.")
        }
    }

    func stop() {
        guard isListening else { return }
        request?.endAudio()
        stopEngine()
        state = .idle
    }

    func reset() {
        task?.cancel()
        stopEngine()
        transcript = ""
        state = .idle
    }

    // MARK: Internals

    private func begin(with recognizer: SFSpeechRecognizer) throws {
        task?.cancel()
        task = nil

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
            isOnDevice = true
        } else {
            isOnDevice = false
        }
        self.request = request

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        engine.prepare()
        try engine.start()

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let result { self.transcript = result.bestTranscription.formattedString }
                if error != nil || result?.isFinal == true {
                    self.stopEngine()
                    if self.state == .listening { self.state = .idle }
                }
            }
        }
        state = .listening
    }

    private func stopEngine() {
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        request = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private static func requestSpeechAccess() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    private static func requestMicrophoneAccess() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }
}
