import Foundation

/// Tages-Startblatt (Runde 4): Was oben in der Karte „Heute“ steht, als reine Zuordnung von Zustand zu Anzeige.
/// Keine Ansicht, kein Netz, keine Berechtigung. Die Ansicht zeichnet nur, was hier herauskommt.
///
/// Regeln:
///  - Höchstens eine Sache ist hervorgehoben („das Eine“), höchstens eine Aktion gehört dazu.
///  - Unbekanntes wird nie als „nichts“ gezeigt: Ist der Plan nicht lesbar, steht das da und nicht „nichts fällig“.
///    Ist der Stand der Entscheidungen unbekannt, sagt das Blatt dazu nichts.
///  - Aussagen über „nichts fällig“ gelten nur für „Mein Tag“ auf diesem iPhone, nie für Kalender oder Server.
///  - Kein Aufgabentitel in Zustandszeile oder Hinweisen.
struct Startblatt: Equatable {
    enum Netz: Equatable { case verbunden, nichtErreichbar, unbekannt }

    enum Eines: Equatable {
        case entscheidung          // Nova wartet auf eine Entscheidung
        case unlesbar              // der Plan auf dem iPhone lässt sich nicht lesen
        case aufgabe               // die nächste Aufgabe, steht als erste Zeile
        case leer                  // lesbar, nichts angelegt oder alles archiviert
        case nichtsFaellig         // lesbar, heute nichts fällig (später oder pausiert kann es etwas geben)
    }

    enum Aktion: Equatable { case entscheidungAnsehen, erneutOeffnen, ersteAufgabe }

    struct Zeile: Equatable, Identifiable {
        let id: UUID
        let titel: String
        let zeit: String           // „14:30“, „09:00 · überfällig“, „seit 23.12.“ oder leer (ohne Termin)
        let ueberfaellig: Bool
        let vorlesen: String       // ein Satz für VoiceOver, ohne Symbole
    }

    let status: String
    let statusIstStoerung: Bool
    let eines: Eines
    let satz: String               // leer, wenn das Eine die erste Aufgabenzeile ist
    let aktion: Aktion?
    let aktionstitel: String
    let zeilen: [Zeile]            // höchstens drei, die erste ist die nächste Aufgabe
    let weitere: Int               // offene Aufgaben in „Mein Tag“, die hier nicht stehen
    let verweis: String            // Text des Wegs zu „Mein Tag“

    static let hoechstens = 3

    static func bilden(planLesbar: Bool, plan: Tagesplan, netz: Netz, wartend: Int?, abgleichOffen: Bool,
                       jetzt: Date, kalender: Calendar = .current) -> Startblatt {
        let status: String
        switch (netz, abgleichOffen) {
        case (.verbunden, false): status = "Verbunden mit Nova zu Hause"
        case (.verbunden, true): status = "Verbunden · Abgleich deiner Aufgaben noch offen"
        case (.nichtErreichbar, _): status = "Nova zu Hause antwortet gerade nicht · Mein Tag liegt auf diesem iPhone"
        case (.unbekannt, _): status = "Verbindung zu Nova zu Hause wird geprüft"
        }
        let stoerung = netz == .nichtErreichbar
        let wartet = (wartend ?? 0) > 0

        guard planLesbar else {
            // Der Plan ist unbekannt. Eine wartende Entscheidung ist trotzdem bekannt und geht vor.
            return Startblatt(
                status: status, statusIstStoerung: stoerung,
                eines: wartet ? .entscheidung : .unlesbar,
                satz: wartet ? entscheidungssatz(wartend ?? 0)
                             : "Ich kann deinen Tag auf diesem iPhone gerade nicht lesen. Ich ändere nichts.",
                aktion: wartet ? .entscheidungAnsehen : .erneutOeffnen,
                aktionstitel: wartet ? "Ansehen" : "Erneut öffnen",
                zeilen: [], weitere: 0, verweis: "Mein Tag öffnen")
        }

        let heute = kalender.startOfDay(for: jetzt)
        let morgen = kalender.date(byAdding: .day, value: 1, to: heute) ?? heute.addingTimeInterval(86_400)
        let offen = plan.offen
        let faellig = offen.filter { ($0.faellig ?? .distantFuture) < morgen }
        let ohneTermin = offen.filter { $0.faellig == nil }
        let auswahl = Array((faellig + ohneTermin).prefix(hoechstens))
        let uhr = DateFormatter()
        uhr.locale = Locale(identifier: "de_DE")
        uhr.calendar = kalender
        uhr.timeZone = kalender.timeZone
        let zeilen = auswahl.map { zeile($0, jetzt: jetzt, heute: heute, uhr: uhr) }
        let weitere = offen.count - zeilen.count
        let verweis = weitere > 0 ? "Mein Tag öffnen · \(weitere) weitere" : "Mein Tag öffnen"

        if wartet {
            return Startblatt(status: status, statusIstStoerung: stoerung, eines: .entscheidung,
                              satz: entscheidungssatz(wartend ?? 0), aktion: .entscheidungAnsehen, aktionstitel: "Ansehen",
                              zeilen: zeilen, weitere: weitere, verweis: verweis)
        }
        if !zeilen.isEmpty {
            return Startblatt(status: status, statusIstStoerung: stoerung, eines: .aufgabe, satz: "",
                              aktion: nil, aktionstitel: "", zeilen: zeilen, weitere: weitere, verweis: verweis)
        }
        if plan.punkte.contains(where: { $0.abgelegt != true }) {
            // Es gibt Aufgaben, aber keine ist heute dran: später fällig, pausiert oder erledigt.
            return Startblatt(status: status, statusIstStoerung: stoerung, eines: .nichtsFaellig,
                              satz: "In „Mein Tag“ ist heute nichts fällig.", aktion: nil, aktionstitel: "",
                              zeilen: [], weitere: weitere, verweis: verweis)
        }
        return Startblatt(status: status, statusIstStoerung: stoerung, eines: .leer,
                          satz: "„Mein Tag“ ist leer.", aktion: .ersteAufgabe, aktionstitel: "Erste Aufgabe anlegen",
                          zeilen: [], weitere: 0, verweis: "Mein Tag öffnen")
    }

    private static func entscheidungssatz(_ anzahl: Int) -> String {
        anzahl == 1 ? "Nova wartet auf deine Entscheidung." : "Nova wartet auf \(anzahl) Entscheidungen von dir."
    }

    private static func zeile(_ a: Tagesaufgabe, jetzt: Date, heute: Date, uhr: DateFormatter) -> Zeile {
        guard let datum = a.faellig else {
            return Zeile(id: a.id, titel: a.titel, zeit: "", ueberfaellig: false, vorlesen: a.titel + ", ohne Termin")
        }
        if datum < heute {
            uhr.dateFormat = "d.M."
            let tag = uhr.string(from: datum)
            return Zeile(id: a.id, titel: a.titel, zeit: "seit " + tag, ueberfaellig: true,
                         vorlesen: a.titel + ", überfällig seit " + tag)
        }
        uhr.dateFormat = "HH:mm"
        let zeit = uhr.string(from: datum)
        if datum < jetzt {
            return Zeile(id: a.id, titel: a.titel, zeit: zeit + " · überfällig", ueberfaellig: true,
                         vorlesen: a.titel + ", überfällig seit " + zeit + " Uhr")
        }
        return Zeile(id: a.id, titel: a.titel, zeit: zeit, ueberfaellig: false,
                     vorlesen: a.titel + ", heute um " + zeit + " Uhr")
    }
}
