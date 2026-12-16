// Vorlesen mit vorhandenen iPhone-Stimmen. Keine Aufnahme, kein Anbieter.
import SwiftUI
import AVFoundation

@MainActor
final class Sprecher: ObservableObject {
    @Published private(set) var spricht = false
    @Published private(set) var hinweis = ""
    var wahl = "mann" {
        didSet { if oldValue != wahl { stopp() } }
    }
    private let ausgabe = AVSpeechSynthesizer()
    private var beobachtung: Task<Void, Never>?

    func stopp() {
        beobachtung?.cancel()
        beobachtung = nil
        _ = ausgabe.stopSpeaking(at: .immediate)
        if spricht { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        spricht = false
        hinweis = ""
    }

    private func stimme() -> AVSpeechSynthesisVoice? {
        let liste = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("de-") }
            .sorted { ($0.language == "de-DE" ? 0 : 1, $0.name) < ($1.language == "de-DE" ? 0 : 1, $1.name) }
        switch wahl {
        case "mann": return liste.first { $0.gender == .male }
        case "frau": return liste.first { $0.gender == .female }
        case "system": return AVSpeechSynthesisVoice(language: "de-DE")
        default: return nil
        }
    }

    func lies(_ text: String) {
        stopp()
        guard wahl != "aus", !text.isEmpty else { return }
        guard let stimme = stimme() else {
            hinweis = "Diese deutsche Stimme fehlt. Wähle in Nova eine andere oder lade auf dem iPhone eine Stimme unter Bedienungshilfen."
            return
        }
        let ton = AVAudioSession.sharedInstance()
        do {
            try ton.setCategory(.ambient, mode: .default)
            try ton.setActive(true, options: [])
        } catch {
            hinweis = "Vorlesen ist gerade nicht möglich."
            return
        }
        let satz = AVSpeechUtterance(string: text)
        satz.voice = stimme
        spricht = true
        ausgabe.speak(satz)
        beobachtung = Task { [weak self] in
            repeat {
                do { try await Task.sleep(nanoseconds: 300_000_000) } catch { return }
            } while self?.ausgabe.isSpeaking == true
            guard !Task.isCancelled else { return }
            self?.stopp()
        }
    }
}
