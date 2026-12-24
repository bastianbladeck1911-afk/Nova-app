#if DEBUG && APP_TESTS && targetEnvironment(simulator)
import Foundation

// Kein externer Dienst: ausschließlich die fiktive Antwortleitung zur tatsächlichen WurzelAnsicht.
private struct UmstellungProbeLeitung: Verbindung {
    enum Antwort: Equatable { case offline, fehlt, ungueltig, gueltig }
    let antwort: Antwort
    let nachweis: Bool
    func sende(_ nachricht: Nachricht, an adresse: String, fingerabdruck: String) async throws -> Data {
        if antwort == .offline { throw URLError(.notConnectedToInternet) }
        let wert = try JSONSerialization.jsonObject(with: Data(nachricht.koerper.utf8)) as? [String: Any]
        let text: String
        switch wert?["art"] as? String {
        case "basis_anfrage": text = #"{"ok":true,"grund":"ok","daten":{"anfang":"probe"}}"#
        case "basis_start", "basis_lesen": text = #"{"ok":true,"grund":"ok","daten":{"sitzung":"probe","beleg":"eins","konten":[],"andere":[],"aufgaben":[],"anbieter":"kurz","ruhe":"normal","hinweis":"","verbrauch":0,"grenze":5,"kosten":0,"sicherung":false,"still":true}}"#
        case "verlauf_holen": text = #"{"ok":true,"grund":"ok","daten":{"beitraege":[],"mehr":false}}"#
        case "fragen_holen":
            // Nur beim dritten Prozess: sichtbare, erfundene Frage beweist, dass der Abruf verarbeitet wurde.
            let fragen = nachweis ? #"[{"kennung":"umstell-probe-frisch","text":"Prüfabruf angekommen","empfehlung":"","stufe":"einfach","pruefwert":"probe","laeuft_ab_in":1800}]"# : "[]"
            let teile = #"{"ok":true,"grund":"ok","daten":{"fragen":\#(fragen),"auftraege":[],"abschluesse":[]"#
            switch antwort {
            case .fehlt: text = teile + "}}"
            case .ungueltig: text = teile + #","umstellung":{"zustand":"verfallen","fassung":1}}}"#
            case .gueltig:
                let kennung = "00aa11bb22cc33dd", zeit = 1_798_000_000
                let pruefwert = Umstellungsvermerk.anzeigewert(kennung: kennung, zeit: zeit)
                text = teile + #","umstellung":{"zustand":"verfallen","fassung":1,"kennung":"\#(kennung)","zeit":\#(zeit),"pruefwert":"\#(pruefwert)"}}}"#
            case .offline: throw URLError(.notConnectedToInternet)
            }
        case "tagesblick_senden":
            // Keine Kalenderdaten; nur die fiktive Bereinigungsantwort auf eine von Nova gebildete Testanfrage.
            let k = try JSONDecoder().decode(Koerper<TagesblickSenden>.self, from: Data(nachricht.koerper.utf8))
            text = #"{"ok":true,"grund":"ok","daten":{"probe":"\#(k.inhalt.probe)","gespeichert":true,"geleert":true}}"#
        case "basis_ende", "push_abmelden": text = #"{"ok":true,"grund":"ok","daten":{}}"#
        default: throw URLError(.notConnectedToInternet)
        }
        return Data(text.utf8)
    }
}

/// Nur im Simulatorprozess, nie auf einem realen iPhone oder in Release. Der echte Wurzelweg wird nicht ersetzt.
/// Die vorhandene Testnaht von Nova wertet die deterministische fiktive Gesichtsprüfung aus. Kein Face-ID-Nachweis.
@MainActor
func umstellungProbeStart(_ args: [String] = ProcessInfo.processInfo.arguments) -> Nova {
    let phasen = args.filter { $0.hasPrefix("-umstellprobe-") }
    precondition(phasen.count == 1)
    let phase = phasen[0]
    let schaden = phase.contains("schaden"), trennen = phase.contains("trennen")
    let bindung = schaden ? "Umstellung-UI-Schaden" : trennen ? "Umstellung-UI-Trennen" : "Umstellung-UI-Prozess"
    let andere = "Umstellung-UI-Trennen-Andere"
    let kennung = "00aa11bb22cc33dd", zeit = 1_798_000_000
    let original = Data(#"{"stand":1,"kennung":"00aa11bb22cc33dd","zeit":2000,"verst"#.utf8)
    let fm = FileManager.default
    do {
        let ort = try Umstellungshinweis.datei(bindung), buchort = try Aufgabenbuch.datei(bindung)
        let fremd = try Umstellungshinweis.datei(andere)
        let erst = ["-umstellprobe-erst", "-umstellprobe-schaden1", "-umstellprobe-trennen1"].contains(phase)
        if erst {
            for p in [ort, buchort] where fm.fileExists(atPath: p.path) { try fm.removeItem(at: p) }
            var buch = Aufgabenbuch()
            buch.revision = 1
            buch.liste = [Eigenstand(platz:"probe", titel:"Blumen gießen", status:"offen", tag:"", uhr:"", version:"eins")]
            try buch.speichern(buchort)
            if schaden { try original.write(to: ort) }
            if trennen {
                var h = Umstellungshinweis()
                h.uebernehmen(Umstellungsvermerk(zustand:"verfallen", fassung:1, kennung:"0123456789abcdef", zeit:zeit-100,
                    pruefwert:Umstellungsvermerk.anzeigewert(kennung:"0123456789abcdef", zeit:zeit-100)))
                try h.sichern(fremd)
            }
        } else {
            let buch = try Aufgabenbuch.lesen(buchort)
            precondition(buch.liste.map(\.titel) == ["Blumen gießen"])
            switch phase {
            case "-umstellprobe-schaden2", "-umstellprobe-schaden3":
                let bytes = try Data(contentsOf: ort)
                precondition(bytes == original, "Beschädigter erfundener Stand muss bytegleich bleiben")
            case "-umstellprobe-schaden4", "-umstellprobe-offline", "-umstellprobe-offline-ablehnung", "-umstellprobe-trennen2":
                precondition(Umstellungshinweis.lesen(ort).anzeige == .verfallen(kennung:kennung, zeit:zeit))
            case "-umstellprobe-nachher":
                precondition(Umstellungshinweis.lesen(ort).verstanden && Umstellungshinweis.lesen(ort).anzeige == .keine)
            case "-umstellprobe-trennen3":
                precondition(!fm.fileExists(atPath: ort.path), "Nur die getrennte fiktive Hinweisdatei muss entfernt sein")
                precondition(Umstellungshinweis.lesen(fremd).kennung == "0123456789abcdef")
            default: preconditionFailure("Unbekannte Prüfphase")
            }
        }
        Merker.probe = Kopplung(adresse:"", fingerabdruck:"", geraet:bindung, bestaetigt:true, laufnummer:0)
        let antwort: UmstellungProbeLeitung.Antwort
        switch phase {
        case "-umstellprobe-offline", "-umstellprobe-offline-ablehnung", "-umstellprobe-schaden4", "-umstellprobe-trennen2": antwort = .offline
        case "-umstellprobe-schaden1": antwort = .fehlt
        case "-umstellprobe-schaden2": antwort = .ungueltig
        default: antwort = .gueltig
        }
        let n = Nova(simuliertMit:UmstellungProbeLeitung(antwort:antwort, nachweis:phase == "-umstellprobe-nachher"), testbindung:bindung)
        n.testPruefen = { $0 == "Gesicht" && phase != "-umstellprobe-offline-ablehnung" }
        if phase == "-umstellprobe-trennen3" { n.testNeuGekoppelt() }
        return n
    } catch { fatalError("Fiktive Prüfablage fehlt oder ist ungültig") }
}
#elseif APP_TESTS
#error("Ausschließlich als Simulatorprobe verwendbar")
#endif
