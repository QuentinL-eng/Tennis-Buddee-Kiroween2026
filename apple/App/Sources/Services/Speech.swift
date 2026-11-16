import AVFoundation

/// Spoken score (APP-13). The text is built by code (TennisScore), never by a model.
@MainActor
final class Speech {
    private let synth = AVSpeechSynthesizer()
    var enabled = true

    func say(_ text: String) {
        guard enabled else { return }
        synth.stopSpeaking(at: .immediate)
        synth.speak(AVSpeechUtterance(string: text))
    }
}
