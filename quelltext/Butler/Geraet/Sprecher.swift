// Cedar liest auf Wunsch eine fertige Antwort vor. Die lokale Stimme
// bleibt bei fehlendem Zugang, knappem Guthaben und Fehlern verfügbar.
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
    private var spieler: AVAudioPlayer?
    private var beobachtung: Task<Void, Never>?

    func stopp() {
        beenden()
        hinweis = ""
    }

    private func beenden() {
        beobachtung?.cancel()
        beobachtung = nil
        spieler?.stop()
        spieler = nil
        _ = ausgabe.stopSpeaking(at: .immediate)
        if spricht { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        spricht = false
    }

    private func stimme() -> AVSpeechSynthesisVoice? {
        let liste = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("de-") }
            .sorted { ($0.language == "de-DE" ? 0 : 1, $0.name) < ($1.language == "de-DE" ? 0 : 1, $1.name) }
        switch wahl {
        case "cedar": return liste.first { $0.gender == .male } ?? AVSpeechSynthesisVoice(language: "de-DE")
        case "mann": return liste.first { $0.gender == .male }
        case "frau": return liste.first { $0.gender == .female }
        case "system": return AVSpeechSynthesisVoice(language: "de-DE")
        default: return nil
        }
    }

    func lies(_ text: String, mit nova: Nova) {
        stopp()
        guard wahl != "aus", !text.isEmpty else { return }
        spricht = true
        beobachtung = Task { [weak self] in
            guard let ich = self, !Task.isCancelled else { return }
            if ich.wahl == "cedar" {
                ich.hinweis = "Cedar bereitet die Stimme vor …"
                let vorher = nova.basis?.sitzung
                let antwort = await nova.vorlesen(text)
                guard !Task.isCancelled else { return }
                guard vorher == nova.basis?.sitzung else { ich.stopp(); return }
                if antwort.spielbar, let ton = try? AVAudioPlayer(data: antwort.ton),
                   ich.aktivieren(), ton.play() {
                    ich.spieler = ton
                    ich.hinweis = ""
                } else {
                    ich.hinweis = antwort.hinweis
                }
            }
            if ich.spieler == nil {
                guard let stimme = ich.stimme() else {
                    ich.hinweis += " Die deutsche iPhone-Stimme fehlt. Bitte lade sie unter Bedienungshilfen."
                    ich.beenden()
                    return
                }
                guard ich.aktivieren() else {
                    ich.hinweis += " Vorlesen ist gerade nicht möglich."
                    ich.beenden()
                    return
                }
                let satz = AVSpeechUtterance(string: text)
                satz.voice = stimme
                ich.ausgabe.speak(satz)
            }
            repeat {
                do { try await Task.sleep(nanoseconds: 300_000_000) } catch { return }
            } while ich.spieler?.isPlaying == true || ich.ausgabe.isSpeaking
            guard !Task.isCancelled else { return }
            ich.beenden()
        }
    }

    private func aktivieren() -> Bool {
        let ton = AVAudioSession.sharedInstance()
        do {
            try ton.setCategory(.ambient, mode: .default)
            try ton.setActive(true, options: [])
            return true
        } catch { return false }
    }
}
