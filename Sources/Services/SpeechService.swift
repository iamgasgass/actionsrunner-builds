import Foundation
import AVFoundation
import Speech
import Observation

@MainActor
@Observable
public final class SpeechDictationService {
    public private(set) var isRecording: Bool = false
    public private(set) var transcribedText: String = ""
    public private(set) var audioLevel: Float = 0.0
    public private(set) var permissionError: String?

    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let recognizer: SFSpeechRecognizer?

    public init(locale: Locale = Locale(identifier: "it-IT")) {
        self.recognizer = SFSpeechRecognizer(locale: locale) ?? SFSpeechRecognizer()
    }

    public func startDictation(onUpdate: @escaping @MainActor (String) -> Void) async {
        stopDictation()
        permissionError = nil

        let speechAuthorized = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }

        guard speechAuthorized else {
            permissionError = "Autorizzazione riconoscimento vocale negata nelle Impostazioni iOS."
            return
        }

        let micAuthorized: Bool
        if #available(iOS 17.0, *) {
            micAuthorized = await AVAudioApplication.requestRecordPermission()
        } else {
            micAuthorized = await withCheckedContinuation { continuation in
                AVAudioSession.sharedInstance().requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
        }

        guard micAuthorized else {
            permissionError = "Autorizzazione microfono negata nelle Impostazioni iOS."
            return
        }

        guard let recognizer, recognizer.isAvailable else {
            permissionError = "Servizio di dettatura vocale temporaneamente non disponibile."
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let engine = AVAudioEngine()
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.addsPunctuation = true

            let inputNode = engine.inputNode
            let recordingFormat = inputNode.outputFormat(forBus: 0)

            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
                request.append(buffer)
                let rms = Self.computeNormalizedRMS(buffer: buffer)
                Task { @MainActor [weak self] in
                    self?.audioLevel = rms
                }
            }

            engine.prepare()
            try engine.start()

            self.audioEngine = engine
            self.recognitionRequest = request
            self.transcribedText = ""
            self.isRecording = true

            self.recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let result {
                        let text = result.bestTranscription.formattedString
                        self.transcribedText = text
                        onUpdate(text)
                    }
                    if error != nil || (result?.isFinal ?? false) {
                        self.stopDictation()
                    }
                }
            }
        } catch {
            permissionError = "Errore avvio audio: \(error.localizedDescription)"
            stopDictation()
        }
    }

    public func stopDictation() {
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()

        audioEngine = nil
        recognitionRequest = nil
        recognitionTask = nil
        isRecording = false
        audioLevel = 0.0
    }

    private nonisolated static func computeNormalizedRMS(buffer: AVAudioPCMBuffer) -> Float {
        guard let channelData = buffer.floatChannelData?[0] else { return 0 }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return 0 }

        var sum: Float = 0
        for i in 0..<frameLength {
            let sample = channelData[i]
            sum += sample * sample
        }
        let rms = sqrt(sum / Float(frameLength))
        return min(1.0, max(0.0, rms * 9.0))
    }
}

@MainActor
@Observable
public final class VoiceSynthesisService: NSObject, AVSpeechSynthesizerDelegate {
    public private(set) var isSpeaking: Bool = false
    private let synthesizer = AVSpeechSynthesizer()
    private var onFinishedCallback: (@MainActor () -> Void)?

    public override init() {
        super.init()
        synthesizer.delegate = self
    }

    public func speak(_ text: String, onFinished: (@MainActor () -> Void)? = nil) {
        stop()
        let cleaned = Self.stripMarkdownForSpeech(text)
        guard !cleaned.isEmpty else {
            onFinished?()
            return
        }

        onFinishedCallback = onFinished
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true)
        } catch {}

        let utterance = AVSpeechUtterance(string: cleaned)
        utterance.voice = AVSpeechSynthesisVoice(language: "it-IT")
        utterance.rate = 0.51
        utterance.pitchMultiplier = 1.02

        isSpeaking = true
        synthesizer.speak(utterance)
    }

    public func stop() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
        onFinishedCallback = nil
    }

    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isSpeaking = false
            let callback = self.onFinishedCallback
            self.onFinishedCallback = nil
            callback?()
        }
    }

    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.isSpeaking = false
            self?.onFinishedCallback = nil
        }
    }

    private nonisolated static func stripMarkdownForSpeech(_ raw: String) -> String {
        var result = raw
        if let regex = try? NSRegularExpression(pattern: "```[\\s\\S]*?```", options: []) {
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: " Ho preparato il codice nell'interfaccia. ")
        }
        result = result.replacingOccurrences(of: "**", with: "")
        result = result.replacingOccurrences(of: "##", with: "")
        result = result.replacingOccurrences(of: "`", with: "")
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
