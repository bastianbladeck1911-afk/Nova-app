import Foundation

/// Nur ein ausdrücklich als unberechnet abgewiesener Sortierwunsch darf erneut starten.
/// Ein ungewisser Abschluss bleibt gesperrt. Kein Schalt-, Versand- oder Bestätigungsauftrag.
struct Sortierpause: Codable, Equatable {
    enum Phase: String, Codable { case warten, wirdGeprueft, ergebnis, ungewiss, angehalten }
    let id: UUID
    let text: String
    var bestaetigbar: Bool? = nil
    var serverWartet: Bool? = nil
    var grund: String? = nil
    var hatBeleg: Bool { bestaetigbar == true }

    static func eingang(_ text: String, jetzt: Date) -> Self {
        var p = Self(text: text, jetzt: jetzt)
        p.bestaetigbar = true
        p.ab = jetzt
        return p
    }

    mutating func nachNeustart() {
        guard phase == .wirdGeprueft else { return }
        phase = hatBeleg ? .warten : .ungewiss
        if hatBeleg { ab = .distantPast }
    }
    var ab: Date
    var versuche: Int
    var phase: Phase
    var punkte: [Gedanke]
    var frage: String

    init(text: String, jetzt: Date) {
        id = UUID()
        self.text = text
        ab = jetzt.addingTimeInterval(30 * 60)
        versuche = 0
        phase = .warten
        punkte = []
        frage = ""
    }

    mutating func starten(_ jetzt: Date) -> Bool {
        guard phase == .warten && jetzt >= ab else { return false }
        phase = .wirdGeprueft
        versuche += 1
        return true
    }

    mutating func ergebnis(_ antwort: Gedankenantwort?, jetzt: Date) {
        guard phase == .wirdGeprueft else { return }
        if hatBeleg {
            serverWartet = false
            guard let antwort else {
                phase = .warten
                grund = "Die Verbindung fehlt. Ich hole den Stand mit demselben Auftrag nach."
                ab = jetzt.addingTimeInterval(min(300, Double(max(1, versuche)) * 30))
                return
            }
            switch antwort.zustand {
            case "wartet":
                phase = .warten
                serverWartet = true
                grund = nil
                ab = max(jetzt.addingTimeInterval(30), Date(timeIntervalSince1970: Double(antwort.ab ?? 0)))
            case "belegt", "laeuft":
                phase = .warten
                grund = antwort.hinweis
                ab = jetzt.addingTimeInterval(60)
            case "fertig" where !antwort.punkte.isEmpty || !antwort.frage.isEmpty:
                phase = .ergebnis
                grund = nil
                punkte = antwort.punkte
                frage = antwort.frage
            default:
                phase = .ungewiss
                grund = antwort.hinweis.isEmpty ? nil : antwort.hinweis
            }
            return
        }
        guard let antwort else { phase = .ungewiss; return }
        if antwort.pause == true {
            if versuche >= 4 { phase = .angehalten; return }
            phase = .warten
            ab = jetzt.addingTimeInterval(60 * min(300, 30 * pow(2.0, Double(min(versuche, 4)))))
        } else if antwort.hinweis.isEmpty && (!antwort.punkte.isEmpty || !antwort.frage.isEmpty) {
            phase = .ergebnis
            punkte = antwort.punkte
            frage = antwort.frage
        } else {
            phase = .ungewiss
        }
    }

    var meldung: String {
        if phase == .warten && hatBeleg {
            if serverWartet == true { return "Das Abo pausiert. Der Nova-Server macht später von selbst weiter." }
            return grund ?? "Dein Text ist sicher. Ich warte auf die Verbindung."
        }
        if phase == .ungewiss, let grund { return grund }
        if phase == .wirdGeprueft { return "Ich prüfe gerade den Stand." }
        switch phase {
        case .warten: return "Das Abo pausiert. Ich versuche es nach der Pause bei geöffneter App erneut."
        case .wirdGeprueft, .ungewiss: return "Die Antwort ist noch unklar. Ich sende nichts doppelt."
        case .angehalten: return "Das Abo bleibt gesperrt. Dein Text wartet als Entwurf."
        case .ergebnis: return "Deine Gedanken sind sortiert. Die Entscheidung bleibt bei dir."
        }
    }
}