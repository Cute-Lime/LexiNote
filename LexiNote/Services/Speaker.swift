import AVFoundation
import Foundation

/// 用系統語音朗讀英文
@MainActor
final class Speaker {
    static let shared = Speaker()

    private let synthesizer = AVSpeechSynthesizer()
    private var lastSpeechAt: Date?
    private var speakTask: Task<Void, Never>?
    private var cachedVoices: [String: AVSpeechSynthesisVoice] = [:]
    private var isAudioSessionConfigured = false

    private init() {
        configureAudioSessionIfNeeded()
    }

    func speak(_ text: String, language: String = "en-US") {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        speakTask?.cancel()
        configureAudioSessionIfNeeded()

        let now = Date()
        let needsWarmup = lastSpeechAt.map { now.timeIntervalSince($0) > 1.5 } ?? true

        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let voice = preferredVoice(for: language)

        if needsWarmup {
            // 先用靜音短音喚醒音訊輸出與 TTS 引擎，延遲約 220ms 再正式朗讀，避免第一個音節被消音
            let warmup = AVSpeechUtterance(string: "a")
            warmup.voice = voice
            warmup.rate = 0.55
            warmup.volume = 0
            synthesizer.speak(warmup)

            speakTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled, let self else { return }
                self.enqueueUtterance(trimmed, voice: voice)
            }
        } else {
            enqueueUtterance(trimmed, voice: voice)
        }
    }

    private func enqueueUtterance(_ text: String, voice: AVSpeechSynthesisVoice?) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = 0.48
        utterance.pitchMultiplier = 1.0
        utterance.volume = 1.0
        synthesizer.speak(utterance)
        lastSpeechAt = Date()
    }

    private func configureAudioSessionIfNeeded() {
        let session = AVAudioSession.sharedInstance()
        if !isAudioSessionConfigured {
            try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            isAudioSessionConfigured = true
        }
        try? session.setActive(true, options: [])
    }

    private func preferredVoice(for language: String) -> AVSpeechSynthesisVoice? {
        if let cached = cachedVoices[language] {
            return cached
        }
        let voice = AVSpeechSynthesisVoice.speechVoices().first {
            $0.language == language && $0.quality == .enhanced
        } ?? AVSpeechSynthesisVoice(language: language)
        if let voice {
            cachedVoices[language] = voice
        }
        return voice
    }
}
