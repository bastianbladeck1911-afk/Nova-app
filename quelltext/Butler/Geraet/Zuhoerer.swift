// Sprechen statt Tippen (Auftrag 023): Das iPhone macht aus gesprochenen Worten Text für die Chatzeile.
// Feste Regel: Die Erkennung läuft nur auf dem iPhone. Kann das Gerät das gerade nicht ohne Internet,
// nimmt die App gar nicht erst auf und sagt es. Der Ton wird nie gespeichert und nie gesendet.
// Aufgenommen wird nur zwischen dem Tipp auf das Mikrofon und dem Tipp auf Stopp, höchstens eine Minute,
// und nie, wenn die App im Hintergrund ist.
import SwiftUI
import Speech
import AVFoundation

@MainActor
final class Zuhoerer: ObservableObject {
    /// Längste Aufnahme am Stück, in Sekunden. Danach hört die App von selbst auf.
    static let hoechstdauer = 60

    @Published private(set) var hoert = false
    @Published private(set) var gehoert = ""       // Text des laufenden Durchgangs
    @Published private(set) var meldung: String?   // Satz für den Nutzer, wenn es nicht geht

    private let aufnahme = Aufnahme()
    private var durchgang = 0                      // Nummer des Durchgangs; Verspätetes aus alten Durchgängen wird verworfen
    private var uhr: Task<Void, Never>?

    func starten() {
        uhr?.cancel()
        durchgang += 1
        let nummer = durchgang
        gehoert = ""
        meldung = nil

        guard let erkenner = SFSpeechRecognizer(locale: Locale(identifier: "de-DE")),
              erkenner.isAvailable, erkenner.supportsOnDeviceRecognition else {
            meldung = "Dieses iPhone kann Sprache gerade nicht ohne Internet erkennen. Deshalb nehme ich nichts auf."
            return
        }
        do {
            try aufnahme.starten(erkenner: erkenner) { [weak self] text, schluss in
                guard let ich = self else { return }
                Task { @MainActor in
                    ich.empfangen(text, schluss: schluss, durchgang: nummer)
                }
            }
            hoert = true
            uhr = Task {
                try? await Task.sleep(for: .seconds(Zuhoerer.hoechstdauer))
                if !Task.isCancelled {
                    self.beenden()
                }
            }
        } catch {
            aufnahme.abbrechen()
            meldung = "Das Mikrofon lässt sich gerade nicht starten. Versuch es gleich noch einmal."
        }
    }

    /// „Fertig gesprochen“: Der Ton endet sofort. Das letzte Wort der Erkennung darf noch ankommen.
    func beenden() {
        uhr?.cancel()
        uhr = nil
        aufnahme.beenden()
        hoert = false
    }

    /// Alles sofort beenden und Verspätetes verwerfen (Senden, App im Hintergrund).
    func abbrechen() {
        durchgang += 1
        uhr?.cancel()
        uhr = nil
        aufnahme.abbrechen()
        hoert = false
    }

    private func empfangen(_ text: String?, schluss: Bool, durchgang nummer: Int) {
        guard nummer == durchgang else { return }
        if let text, !text.isEmpty {
            gehoert = text
        }
        if schluss, hoert {
            beenden()
        }
    }
}

enum AufnahmeFehler: Error {
    case keinMikrofon
}

/// Ton und Erkennung. Bewusst nicht an die Oberfläche gebunden: Beide melden sich auf eigenen Fäden.
final class Aufnahme {
    private lazy var maschine = AVAudioEngine()
    private var anfrage: SFSpeechAudioBufferRecognitionRequest?
    private var aufgabe: SFSpeechRecognitionTask?
    private var abgriff = false      // hängt die Erkennung gerade am Mikrofon?
    private var sitzungAn = false    // ist die Ton-Sitzung des iPhones gerade für uns aktiv?

    func starten(erkenner: SFSpeechRecognizer, melde: @escaping @Sendable (_ text: String?, _ schluss: Bool) -> Void) throws {
        abbrechen()

        let sitzung = AVAudioSession.sharedInstance()
        try sitzung.setCategory(.record, mode: .measurement, options: .duckOthers)
        try sitzung.setActive(true, options: .notifyOthersOnDeactivation)
        sitzungAn = true

        let neu = SFSpeechAudioBufferRecognitionRequest()
        neu.shouldReportPartialResults = true
        neu.requiresOnDeviceRecognition = true      // nie über das Netz; ein Test hält diese Zeile fest
        neu.addsPunctuation = true

        let eingang = maschine.inputNode
        let format = eingang.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw AufnahmeFehler.keinMikrofon
        }
        eingang.installTap(onBus: 0, bufferSize: 1024, format: format) { stueck, _ in
            neu.append(stueck)
        }
        abgriff = true
        maschine.prepare()
        try maschine.start()

        anfrage = neu
        aufgabe = erkenner.recognitionTask(with: neu) { ergebnis, fehler in
            let schluss = fehler != nil || (ergebnis?.isFinal ?? false)
            melde(ergebnis?.bestTranscription.formattedString, schluss)
        }
    }

    /// Ton aus. Die Erkennung bekommt das Ende gemeldet und darf ihr Schlusswort noch liefern.
    func beenden() {
        if abgriff {
            maschine.stop()
            maschine.inputNode.removeTap(onBus: 0)
            abgriff = false
        }
        if sitzungAn {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            sitzungAn = false
        }
        anfrage?.endAudio()
        anfrage = nil
    }

    /// Ton aus und Erkennung verwerfen.
    func abbrechen() {
        beenden()
        aufgabe?.cancel()
        aufgabe = nil
    }
}
