import SwiftUI
import CryptoKit

/// Nur nach Anmeldung. Ein eigener, geschützter Ordner je Kopplung.
@MainActor
final class Tagesmappe: ObservableObject {
    @Published private(set) var plan = Tagesplan()
    @Published private(set) var bereit = false
    @Published var meldung = ""
    private var ordner: URL?
    private var gelesen: Data?
    @Published private(set) var arbeitet = false
    private var lauf = UUID()
    @Published private(set) var schritt: LetzteAenderung?

    private func ziel() throws -> URL {
        guard let geraet = Merker.lesen()?.geraet, !geraet.isEmpty else { throw CocoaError(.fileReadNoPermission) }
        let teil = SHA256.hash(data: Data(geraet.utf8)).map { String(format: "%02x", $0) }.joined()
        return try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                           appropriateFor: nil, create: true)
            .appendingPathComponent("Tagesplan", isDirectory: true).appendingPathComponent(teil, isDirectory: true)
    }

    func schliessen() {
        lauf = UUID()
        arbeitet = false
        ordner = nil
        gelesen = nil
        plan = Tagesplan()
        schritt = nil
        bereit = false
        meldung = ""
    }

    func laden() {
        schliessen()
        do {
            let ort = try ziel()
            try FileManager.default.createDirectory(at: ort, withIntermediateDirectories: true,
                                                    attributes: [.protectionKey: FileProtectionType.complete])
            let datei = ort.appendingPathComponent("aktuell")
            if FileManager.default.fileExists(atPath: datei.path) {
                let daten = try Data(contentsOf: datei)
                plan = try JSONDecoder().decode(Tagesplan.self, from: daten)
                plan.pause?.nachNeustart()
                gelesen = daten
            }
            ordner = ort
            bereit = true
        } catch { meldung = "Dein Plan lässt sich gerade nicht öffnen. Ich überschreibe nichts." }
    }

    @discardableResult
    func speichern(_ a: Tagesaufgabe) -> Bool {
        var neu = plan
        guard bereit, ordner != nil, neu.merken(a) else {
            meldung = "Bitte öffne die Aufgabe erneut und prüfe deinen Text."
            return false
        }
        let vorher = plan
        guard schreiben(neu) else { return false }
        if let alt = vorher.punkte.first(where: { $0.id == a.id }),
           let aktuell = neu.punkte.first(where: { $0.id == a.id }) {
            schritt = LetzteAenderung(aufgabe: alt, danach: aktuell, fokus: vorher.fokus)
        } else {
            schritt = nil
        }
        return true
    }

    func rueckgaengig() {
        guard bereit, let neu = schritt?.zurueck(in: plan) else {
            meldung = "Der Eintrag hat sich geändert. Ich lasse den neuen Stand bestehen."
            schritt = nil
            return
        }
        if schreiben(neu) { schritt = nil }
    }

    @discardableResult
    func vormerken(_ eintrag: Sortierpause?) -> Bool {
        var neu = plan
        neu.pause = eintrag
        return schreiben(neu)
    }

    func weiter(_ nova: Nova, jetzt: Date = Date()) async {
        guard !arbeitet, let sitzung = nova.basis?.sitzung, var p = plan.pause,
              !p.hatBeleg || nova.basis?.fortsetzen == true, p.starten(jetzt), vormerken(p) else { return }
        let start = lauf
        arbeitet = true
        defer { if start == lauf { arbeitet = false } }
        let antwort = await nova.ordnen(text: p.text, bisher: "", vorgang: p.hatBeleg ? p.id : nil)
        guard start == lauf, nova.basis?.sitzung == sitzung, plan.pause?.id == p.id else { return }
        p.ergebnis(antwort, jetzt: Date())
        if !vormerken(p) { laden() }
    }

    /// Ist der Auftrag vielleicht schon auf dem Server, muss die Rücknahme bestätigt sein.
    func anhalten(_ nova: Nova, _ p: Sortierpause) async -> Bool {
        guard !arbeitet, plan.pause == p, let sitzung = nova.basis?.sitzung else { return false }
        if !p.hatBeleg || p.phase == .ungewiss || p.versuche == 0 { return true }
        let start = lauf
        arbeitet = true
        defer { if start == lauf { arbeitet = false } }
        let a = await nova.ordnen(text: p.text, bisher: "", vorgang: p.id, stoppen: true)
        guard start == lauf, plan.pause == p, nova.basis?.sitzung == sitzung else { return false }
        if a?.zustand == "gestoppt" { return true }
        if let a, a.zustand == "fertig" {
            var neu = p
            neu.phase = .wirdGeprueft
            neu.ergebnis(a, jetzt: Date())
            vormerken(neu)
        }
        return false
    }

    private func schreiben(_ neu: Tagesplan) -> Bool {
        guard bereit, let ort = ordner else { return false }
        do {
            guard try ziel() == ort else { throw CocoaError(.fileWriteNoPermission) }
            let datei = ort.appendingPathComponent("aktuell")
            let vorher = FileManager.default.fileExists(atPath: datei.path) ? try Data(contentsOf: datei) : nil
            guard gelesen == vorher else { laden(); meldung = "Dein Plan hat sich geändert. Bitte prüfe ihn noch einmal."; return false }
            if let vorher, !plan.nurPruefung(gegen: neu) {
                let kopie = ort.appendingPathComponent("vorher-" + UUID().uuidString)
                try vorher.write(to: kopie, options: [.atomic, .completeFileProtection])
                guard try Data(contentsOf: kopie) == vorher else { throw CocoaError(.fileWriteUnknown) }
            }
            let daten = try JSONEncoder().encode(neu)
            try daten.write(to: datei, options: [.atomic, .completeFileProtection])
            gelesen = daten
            plan = neu
            meldung = ""
            return true
        } catch {
            meldung = "Speichern hat nicht geklappt. Dein bisheriger Plan bleibt erhalten."
            return false
        }
    }
}