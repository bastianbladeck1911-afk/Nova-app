// Lokales Diktat. Das Mikrofon läuft nur im Vordergrund nach ausdrücklichem Start.
// Ein Abschnitt endet vor dem Zeitlimit der Erkennung. Der nächste hört die
// letzte Sekunde bereits mit. Ton wird weder in Dateien geschrieben noch versendet.
import SwiftUI
import Speech
import AVFoundation

@MainActor
final class Zuhoerer: ObservableObject {
    @Published private(set) var hoert = false
    @Published private(set) var wartet = false
    @Published private(set) var meldung: String?

    private let aufnahme = Aufnahme()
    private var erkenner: SFSpeechRecognizer?
    private var aufgabe: SFSpeechRecognitionTask?
    private var durchgang = 0
    private var uhr: Task<Void, Never>?
    private var verlauf = DiktatVerlauf()
    private var ausgabe: ((String) -> Void)?
    private var wechselt = false
    private var wechselBei: TimeInterval?

    func starten(ausgabe: @escaping (String) -> Void) {
        abbrechen()
        meldung = nil
        guard let lokal = SFSpeechRecognizer(locale: Locale(identifier: "de-DE")),
              lokal.isAvailable, lokal.supportsOnDeviceRecognition else {
            meldung = "Dieses iPhone kann Sprache gerade nicht ohne Internet erkennen. Deshalb nehme ich nichts auf."
            return
        }
        do {
            self.ausgabe = ausgabe
            erkenner = lokal
            try aufnahme.starten()
            hoert = true
            erkennen()
        } catch {
            abbrechen()
            meldung = "Das Mikrofon lässt sich gerade nicht starten. Versuch es gleich noch einmal."
        }
    }

    private func erkennen() {
        guard let erkenner, erkenner.supportsOnDeviceRecognition,
              erkenner.isAvailable, let jetzt = aufnahme.weiche.aktuell else {
            unterbrochen()
            return
        }
        durchgang += 1
        let nummer = durchgang
        aufgabe = erkenner.recognitionTask(with: jetzt) { [weak self] ergebnis, fehler in
            let teil = ergebnis?.bestTranscription
            let text = teil?.formattedString
            let zeiten = teil?.segments.map { $0.timestamp } ?? []
            let von = zeiten.first
            let bis = teil?.segments.last.map { $0.timestamp + $0.duration }
            let fertig = ergebnis?.isFinal == true
            let problem = fehler != nil
            Task { @MainActor [weak self] in
                guard let ich = self, nummer == ich.durchgang else { return }
                if let text, !text.isEmpty {
                    ich.verlauf.uebernehmen(text, von: von, bis: bis, wortzeiten: zeiten)
                    ich.ausgabe?(ich.verlauf.text)
                }
                if fertig || problem {
                    ich.abschluss(fehler: problem)
                }
            }
        }
        if wartet {
            aufnahme.weiche.tonAus()
            frist()
            return
        }
        uhr = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: 43_000_000_000)
                guard let ich = self, ich.durchgang == nummer, ich.hoert else { return }
                ich.wechselBei = ich.aufnahme.weiche.vorbereiten()
                try await Task.sleep(nanoseconds: 1_000_000_000)
                guard ich.durchgang == nummer, ich.hoert else { return }
                ich.wechselt = true
                ich.aufnahme.weiche.wechseln()
                ich.frist()
            } catch { return }
        }
    }

    /// Die alte Erkennung erhält Zeit fürs Schlusswort. Der neue Ton kommt
    /// bereits beim nächsten Auftrag an, auch während wir darauf warten.
    private func frist() {
        uhr?.cancel()
        let nummer = durchgang
        uhr = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 2_500_000_000) } catch { return }
            guard let ich = self, nummer == ich.durchgang else { return }
            ich.abschluss(fehler: true)
        }
    }

    private func abschluss(fehler: Bool) {
        uhr?.cancel()
        if !wechselt {
            if wartet {
                if fehler { meldung = "Bitte prüfe die letzten Wörter. Dein Text bleibt hier." }
                abbrechen()
                return
            }
            guard !fehler, hoert else { unterbrochen(); return }
            // Auch nach einer längeren Sprechpause kann schon ein Endergebnis kommen.
            aufnahme.weiche.wechseln()
        }
        durchgang += 1
        aufgabe?.cancel()
        aufgabe = nil
        verlauf.naechsterAbschnitt(mitUeberlappung: wechselBei != nil, wechselBei: wechselBei)
        wechselt = false
        wechselBei = nil
        erkennen()
    }

    func beenden() {
        guard hoert else { return }
        hoert = false
        wartet = true
        aufnahme.stoppen()
        if !wechselt {
            aufnahme.weiche.tonAus()
            frist()
        }
    }

    private func unterbrochen() {
        abbrechen()
        meldung = "Die Aufnahme wurde unterbrochen. Dein Text bleibt hier. Tippe zum Weitersprechen aufs Mikrofon."
    }

    func abbrechen() {
        durchgang += 1
        uhr?.cancel()
        uhr = nil
        aufnahme.stoppen()
        aufnahme.weiche.tonAus()
        aufgabe?.cancel()
        aufgabe = nil
        erkenner = nil
        ausgabe = nil
        verlauf = DiktatVerlauf()
        wechselt = false
        wechselBei = nil
        hoert = false
        wartet = false
    }
}

// Nur diese Übergabe wird gleichzeitig vom Mikrofon und der Oberfläche benutzt.
final class TonWeiche: @unchecked Sendable {
    private let schloss = NSLock()
    private var dauer: TimeInterval = 0
    private var vorlauf: TimeInterval = 0
    private var ziel: SFSpeechAudioBufferRecognitionRequest?
    private var naechste: SFSpeechAudioBufferRecognitionRequest?

    var aktuell: SFSpeechAudioBufferRecognitionRequest? {
        schloss.withLock { ziel }
    }

    private func lokal() -> SFSpeechAudioBufferRecognitionRequest {
        let neu = SFSpeechAudioBufferRecognitionRequest()
        neu.shouldReportPartialResults = true
        neu.requiresOnDeviceRecognition = true
        neu.addsPunctuation = true
        return neu
    }

    func vorbereiten() -> TimeInterval {
        let neu = lokal()
        return schloss.withLock {
            naechste = neu
            vorlauf = 0
            return dauer
        }
    }

    func wechseln() {
        let alt = schloss.withLock {
            let bisher = ziel
            ziel = naechste ?? lokal()
            dauer = naechste == nil ? 0 : vorlauf
            naechste = nil
            return bisher
        }
        alt?.endAudio()
    }

    func anlegen(_ stueck: AVAudioPCMBuffer) {
        schloss.withLock {
            let laenge = Double(stueck.frameLength) / max(1, stueck.format.sampleRate)
            dauer += laenge
            if naechste != nil { vorlauf += laenge }
            ziel?.append(stueck)
            naechste?.append(stueck)
        }
    }

    func tonAus() {
        let (alt, rest) = schloss.withLock {
            let beide = (ziel, naechste)
            ziel = nil
            naechste = nil
            return beide
        }
        alt?.endAudio()
        rest?.endAudio()
    }
}

enum AufnahmeFehler: Error {
    case keinMikrofon
}

/// Ton und Erkennung. Bewusst nicht an die Oberfläche gebunden: Beide melden sich auf eigenen Fäden.
final class Aufnahme {
    private lazy var maschine = AVAudioEngine()
    let weiche = TonWeiche()
    private var abgriff = false      // hängt die Erkennung gerade am Mikrofon?
    private var sitzungAn = false    // ist die Ton-Sitzung des iPhones gerade für uns aktiv?

    func starten() throws {
        let sitzung = AVAudioSession.sharedInstance()
        try sitzung.setCategory(.record, mode: .measurement, options: .duckOthers)
        try sitzung.setActive(true, options: .notifyOthersOnDeactivation)
        sitzungAn = true

        weiche.wechseln()
        let eingang = maschine.inputNode
        let format = eingang.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw AufnahmeFehler.keinMikrofon
        }
        eingang.installTap(onBus: 0, bufferSize: 1024, format: format) { [weiche] stueck, _ in
            weiche.anlegen(stueck)
        }
        abgriff = true
        maschine.prepare()
        try maschine.start()
    }

    func stoppen() {
        if abgriff {
            maschine.stop()
            maschine.inputNode.removeTap(onBus: 0)
            abgriff = false
        }
        if sitzungAn {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            sitzungAn = false
        }
    }
}
