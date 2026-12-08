import Foundation
import AVFoundation
import Speech

@Observable
@MainActor
final class SpeechService: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = SpeechService()

    var isRecording = false
    var transcribedText = ""
    var audioLevel: CGFloat = 0.0
    var permissionDenied = false

    var isSpeaking = false
    var speakingMessageId: UUID? = nil

    private var audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var silenceTimer: Timer?
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "it-IT")) ?? SFSpeechRecognizer()
    private let synthesizer = AVSpeechSynthesizer()
    private var onSpeechFinished: (@MainActor () -> Void)?
    private var onSilenceDetected: (@MainActor () -> Void)?

    override private init() {
        super.init()
        synthesizer.delegate = self
    }

    // MARK: - Speech-to-Text (Live Dictation & Voice Mode)

    func startRecording(onFinalSilence: (@MainActor () -> Void)? = nil) {
        stopSpeaking()
        stopRecording()
        self.onSilenceDetected = onFinalSilence

        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard status == .authorized else {
                    self.permissionDenied = true
                    self.onSilenceDetected = nil
                    return
                }
                self.beginAudioSession()
            }
        }
    }

    private func beginAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            #if compiler(>=6.2)
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker, .allowBluetoothHFP])
            #else
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker, .allowBluetooth])
            #endif
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            self.recognitionRequest = request

            let inputNode = audioEngine.inputNode
            let recordingFormat = inputNode.outputFormat(forBus: 0)

            Self.installAudioTap(on: inputNode, format: recordingFormat, request: request) { [weak self] level in
                Task { @MainActor [weak self] in
                    self?.audioLevel = level
                }
            }

            audioEngine.prepare()
            try audioEngine.start()

            isRecording = true
            transcribedText = ""

            recognitionTask = speechRecognizer?.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let result {
                        self.transcribedText = result.bestTranscription.formattedString
                        self.silenceTimer?.invalidate()
                        if self.onSilenceDetected != nil, !self.transcribedText.isEmpty {
                            self.silenceTimer = Timer.scheduledTimer(withTimeInterval: 1.65, repeats: false) { [weak self] _ in
                                Task { @MainActor [weak self] in
                                    self?.onSilenceDetected?()
                                }
                            }
                        }
                    }
                    if error != nil || (result?.isFinal == true) {
                        self.silenceTimer?.invalidate()
                    }
                }
            }
        } catch {
            stopRecording()
        }
    }

    func stopRecording() {
        silenceTimer?.invalidate()
        silenceTimer = nil
        onSilenceDetected = nil
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        isRecording = false
        audioLevel = 0.0
    }

    // MARK: - Text-to-Speech (Read Aloud & Voice Mode)

    func speak(
        text: String,
        messageId: UUID? = nil,
        voiceIdentifier: String = "",
        rate: Double = 0.52,
        onComplete: (@MainActor () -> Void)? = nil
    ) {
        stopSpeaking()
        let cleanText = text
            .replacingOccurrences(of: "```[\\s\\S]*?```", with: "Blocco di codice.", options: .regularExpression)
            .replacingOccurrences(of: "[#*`_~>]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleanText.isEmpty else {
            onComplete?()
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true)
        } catch {}

        let utterance = AVSpeechUtterance(string: cleanText)
        if !voiceIdentifier.isEmpty, let customVoice = AVSpeechSynthesisVoice(identifier: voiceIdentifier) {
            utterance.voice = customVoice
        } else {
            utterance.voice = AVSpeechSynthesisVoice(language: "it-IT") ?? AVSpeechSynthesisVoice(language: "en-US")
        }
        utterance.rate = Float(rate)
        utterance.pitchMultiplier = 1.02

        self.speakingMessageId = messageId
        self.isSpeaking = true
        self.onSpeechFinished = onComplete
        synthesizer.speak(utterance)
    }

    func stopSpeaking() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
        speakingMessageId = nil
        onSpeechFinished = nil
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            let callback = self.onSpeechFinished
            self.isSpeaking = false
            self.speakingMessageId = nil
            self.onSpeechFinished = nil
            callback?()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
            self.speakingMessageId = nil
            self.onSpeechFinished = nil
        }
    }

    /// Nonisolated CoreAudio tap setup so realtime audio threads never capture @MainActor self
    private nonisolated static func installAudioTap(
        on inputNode: AVAudioInputNode,
        format: AVAudioFormat,
        request: SFSpeechAudioBufferRecognitionRequest,
        onLevel: @escaping @Sendable (CGFloat) -> Void
    ) {
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
            let level = computeNormalizedRMS(buffer: buffer)
            onLevel(level)
        }
    }

    private nonisolated static func computeNormalizedRMS(buffer: AVAudioPCMBuffer) -> CGFloat {
        guard let channelData = buffer.floatChannelData?[0] else { return 0 }
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<frames {
            let s = channelData[i]
            sum += s * s
        }
        let rms = sqrt(sum / Float(frames))
        let db = 20 * log10(max(rms, 0.00001))
        let normalized = max(0, min(1, (db + 52) / 42))
        return CGFloat(normalized)
    }
}
