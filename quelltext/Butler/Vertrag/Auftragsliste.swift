import Foundation

/// Änderungen an einer Karte bleiben gesperrt, bis der Dienst den Zustand bestätigt.
struct Auftragsliste {
    private(set) var offen: [AuftragKarte] = []
    private var abgeschlossen = Set<String>()
    private var verborgen = Set<String>()
    private var sendet = Set<String>()
    private var unklar = Set<String>()
    // Für geänderte Aufträge ist eine neue Nummer nötig. Auch eine verspätete
    // identische alte Liste darf sie in dieser Sitzung nicht wieder freigeben.
    private var geaendert = Set<String>()
    private(set) var hinweis = ""
    var sichtbar: [AuftragKarte] { offen.filter { !verborgen.contains($0.nummer) } }
    var hatVerborgene: Bool { !verborgen.isEmpty }
    var wartet: Bool { !unklar.isEmpty }
    func gesperrt(_ k: AuftragKarte) -> Bool { sendet.contains(k.nummer) || unklar.contains(k.nummer) }

    func imVersand(_ nr: String) -> Bool { sendet.contains(nr) && !unklar.contains(nr) }

    mutating func aufnehmen(_ k: AuftragKarte) {
        guard !abgeschlossen.contains(k.nummer), !offen.contains(where: { $0.nummer == k.nummer }) else { return }
        offen.append(k)
    }
    mutating func ausblenden(_ k: AuftragKarte) {
        if !gesperrt(k) { verborgen.insert(k.nummer) }
    }
    mutating func zurueckholen() { verborgen.removeAll() }
    mutating func beginnen(_ k: AuftragKarte) -> Bool {
        guard sichtbar.contains(k), !gesperrt(k) else { return false }
        sendet.insert(k.nummer)
        hinweis = ""
        return true
    }
    mutating func offenLassen(_ k: AuftragKarte) {
        guard sendet.remove(k.nummer) != nil, !abgeschlossen.contains(k.nummer) else { return }
        unklar.insert(k.nummer)
        hinweis = "Antwort nicht bestätigt. Bitte den Stand prüfen. Ich sende nichts erneut."
    }
    mutating func erledigt(_ nummer: String, _ entscheidung: String) {
        let bekannt = offen.contains { $0.nummer == nummer }
        abgeschlossen.insert(nummer)
        geaendert.remove(nummer)
        unklar.remove(nummer)
        sendet.remove(nummer)
        verborgen.remove(nummer)
        offen.removeAll { $0.nummer == nummer }
        if bekannt {
            switch entscheidung {
            case "ja": hinweis = "Der Auftrag ist angekommen."
            case "nein": hinweis = "Kein Auftrag erteilt."
            default: hinweis = "Die Freigabe ist abgelaufen. Kein Auftrag erteilt."
            }
        }
    }
    @discardableResult
    mutating func abgleichen(_ liste: Fragen) -> Bool {
        guard let neu = liste.auftraege, let belege = liste.abschluesse else {
            // Ein fehlendes Feld ist keine leere Liste. Bekannte und neu gemeldete
            // Karten bleiben sichtbar, bis beide Teile gemeinsam vorliegen.
            for k in liste.auftraege ?? [] { aufnehmen(k) }
            unklar.formUnion(offen.map { $0.nummer })
            if !offen.isEmpty { hinweis = "Der Auftragsstand ist unvollständig. Bitte erneut prüfen." }
            return false
        }
        guard Set(neu.map { $0.nummer }).count == neu.count,
              Set(belege.map { $0.nummer }).count == belege.count,
              Set(neu.map { $0.nummer }).isDisjoint(with: belege.map { $0.nummer }) else {
            unklar.formUnion(offen.map { $0.nummer })
            hinweis = "Doppelte oder widersprüchliche Karten. Keine Freigabe."
            return false
        }
        for b in belege where ["ja", "nein", "abgelaufen"].contains(b.entscheidung) {
            erledigt(b.nummer, b.entscheidung)
        }
        for k in neu {
            if geaendert.contains(k.nummer) { continue }
            if let alt = offen.first(where: { $0.nummer == k.nummer }),
               alt.pruefwert != k.pruefwert || alt.fassung != k.fassung || alt.bis != k.bis ||
               alt.was != k.was || alt.original != k.original || alt.warum != k.warum ||
               alt.fertig_wenn != k.fertig_wenn || alt.eingefuegt != k.eingefuegt {
                geaendert.insert(k.nummer)
                unklar.insert(k.nummer)
                hinweis = "Der Auftrag hat sich geändert. Keine Freigabe."
                continue
            }
            aufnehmen(k)
            if unklar.remove(k.nummer) != nil {
                hinweis = "Der Auftrag ist weiterhin offen. Du kannst neu entscheiden."
            }
        }
        for k in offen where !neu.contains(where: { $0.nummer == k.nummer }) && !sendet.contains(k.nummer) {
            unklar.insert(k.nummer)
            hinweis = "Der Nova-Server hat den Stand dieser Karte nicht bestätigt."
        }
        return true
    }
}
