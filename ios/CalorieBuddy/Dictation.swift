import AVFoundation
import Speech
import SwiftUI

/// Tap to start, tap again to stop. Also stops by itself after a pause (2.5 s of quiet after speaking,
/// 8 s if nothing is said) or after 45 s. Calls `onFinish` with whatever was heard.
@MainActor
final class Dictation: ObservableObject {
    @Published var isListening = false
    @Published var transcript = ""
    @Published var problem: String?

    private let recognizer = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var silenceTimer: Timer?
    private var maxTimer: Timer?
    private var onFinish: ((String) -> Void)?
    private var finished = false

    func toggle(onFinish: @escaping (String) -> Void) {
        if isListening { stop() } else { Task { await start(onFinish: onFinish) } }
    }

    func start(onFinish: @escaping (String) -> Void) async {
        problem = nil
        guard await Self.authorize() else {
            problem = "Calorie Buddy needs the microphone and speech recognition. Turn them on in Settings › Calorie Buddy."
            return
        }
        guard let recognizer, recognizer.isAvailable else {
            problem = "Speech recognition isn't available right now. Please type instead."
            return
        }
        self.onFinish = onFinish
        finished = false
        transcript = ""

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            request = req

            let input = engine.inputNode
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in
                req.append(buffer)
            }
            engine.prepare()
            try engine.start()
            isListening = true

            task = recognizer.recognitionTask(with: req) { [weak self] result, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let result {
                        self.transcript = result.bestTranscription.formattedString
                        self.armSilence(after: 2.5)
                        if result.isFinal { self.finish() }
                    }
                    if error != nil { self.finish() }
                }
            }
            armSilence(after: 8)
            maxTimer = Timer.scheduledTimer(withTimeInterval: 45, repeats: false) { [weak self] _ in
                Task { @MainActor in self?.stop() }
            }
        } catch {
            problem = "Couldn't start the microphone. Please try again."
            cleanUp()
        }
    }

    func stop() {
        guard isListening else { return }
        request?.endAudio()
        // The final result usually arrives right after endAudio; don't wait forever for it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.finish() }
        stopAudio()
    }

    private func armSilence(after seconds: TimeInterval) {
        silenceTimer?.invalidate()
        silenceTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.stop() }
        }
    }

    private func stopAudio() {
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        isListening = false
        silenceTimer?.invalidate()
        maxTimer?.invalidate()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        stopAudio()
        task?.cancel()
        cleanUp()
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { onFinish?(text) }
    }

    private func cleanUp() {
        task = nil
        request = nil
        isListening = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private static func authorize() async -> Bool {
        let speech: Bool = await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }
}

/// Round mic button that turns into a stop square while listening.
struct MicButton: View {
    @ObservedObject var dictation: Dictation
    var size: CGFloat = 72
    var onText: (String) -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            dictation.toggle(onFinish: onText)
        } label: {
            Image(systemName: dictation.isListening ? "stop.fill" : "mic.fill")
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(Circle().fill(dictation.isListening ? Color.red : Color.accentColor))
                .overlay(Circle().stroke(Color.accentColor.opacity(dictation.isListening ? 0.35 : 0), lineWidth: 8).scaleEffect(1.15))
        }
        .accessibilityLabel(dictation.isListening ? "Stop listening" : "Say what you ate")
    }
}
