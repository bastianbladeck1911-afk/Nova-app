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
///  - Runde 7: „Verbunden“ ohne Zusatz steht nur da, wenn beim Abgleich der eigenen Aufgaben nichts offen ist.
///    Was sich nicht von selbst klärt (fehlender Beleg, Abweichung, unlesbare Ablage), wird so benannt, und das Blatt
///    nennt den bestehenden Weg dorthin („Aufgaben“). Das Blatt selbst sendet und ändert dabei nichts.
struct Startblatt: Equatable {
    /// `lokal`: ohne Nova-Server mit Face ID geöffnet (nur dieses iPhone).
    enum Netz: Equatable { case verbunden, nichtErreichbar, unbekannt, lokal }

    /// Stand des Abgleichs der eigenen Aufgaben, in der Rangfolge von unten nach oben.
    enum Abgleich: Equatable {
        case keiner                // nichts offen
        case ausstehend            // auf dem iPhone gespeichert, wird von selbst gesendet
        case ungeklaert            // gesendet, Empfang unbestätigt, der Beleg wird von selbst geprüft
        case ohneBeleg             // der Nova-Server kennt keinen Beleg: klärt sich nicht von selbst
        case konflikt              // abweichender Stand: klärt sich nicht von selbst
        case unlesbar              // die Ablage auf dem iPhone ist nicht lesbar: Stand unbekannt

        var brauchtDich: Bool { self == .ohneBeleg || self == .konflikt || self == .unlesbar }
    }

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
    /// Der Abgleich klärt sich nicht von selbst. Nie nur als Farbe: Der Satz steht in `status` oder `abgleichWeg`.
    let brauchtKlaerung: Bool
    /// Text des Wegs zu „Aufgaben“ (bestehender Abgleichweg). Leer: kein Weg nötig oder hier nicht vorhanden.
    let abgleichWeg: String
    let eines: Eines
    let satz: String               // leer, wenn das Eine die erste Aufgabenzeile ist
    let aktion: Aktion?
    let aktionstitel: String
    let zeilen: [Zeile]            // höchstens drei, die erste ist die nächste Aufgabe
    let weitere: Int               // offene Aufgaben in „Mein Tag“, die hier nicht stehen
    let verweis: String            // Text des Wegs zu „Mein Tag“

    static let hoechstens = Tagesauswahl.maximum

    static func bilden(planLesbar: Bool, plan: Tagesplan, netz: Netz, wartend: Int?, abgleich: Abgleich,
                       jetzt: Date, kalender: Calendar = .current) -> Startblatt {
        let status: String
        switch (netz, abgleich) {
        case (.verbunden, .keiner): status = "Verbunden mit Nova zu Hause"
        case (.verbunden, .ausstehend): status = "Verbunden · Abgleich deiner Aufgaben noch offen"
        case (.verbunden, .ungeklaert): status = "Verbunden · Empfang einer Änderung noch unbestätigt"
        case (.verbunden, .ohneBeleg): status = "Verbunden · Ein Empfangsbeleg fehlt. Das klärt sich nicht von selbst."
        case (.verbunden, .konflikt): status = "Verbunden · Abweichender Aufgabenstand. Das klärt sich nicht von selbst."
        case (.verbunden, .unlesbar): status = "Verbunden · Aufgabenstand auf diesem iPhone ungeklärt"
        case (.nichtErreichbar, _): status = "Nova zu Hause antwortet gerade nicht · Mein Tag liegt auf diesem iPhone"
        case (.unbekannt, _): status = "Verbindung zu Nova zu Hause wird geprüft"
        case (.lokal, _): status = "Ohne Nova zu Hause geöffnet · Mein Tag liegt auf diesem iPhone"
        }
        let stoerung = netz == .nichtErreichbar || netz == .lokal
        // In der lokalen Öffnung stehen die eigenen Aufgaben direkt darunter, und „Aufgaben“ gibt es dort nicht.
        let weg: String
        switch (netz == .lokal, abgleich) {
        case (true, _), (_, .keiner): weg = ""
        case (_, .ausstehend): weg = "Aufgaben öffnen"
        case (_, .ungeklaert): weg = "Empfang unter Aufgaben prüfen"
        case (_, .ohneBeleg): weg = "Fehlenden Beleg unter Aufgaben klären"
        case (_, .konflikt): weg = "Abweichung unter Aufgaben klären"
        case (_, .unlesbar): weg = "Aufgabenstand unter Aufgaben prüfen"
        }
        let klaerung = netz != .lokal && abgleich.brauchtDich
        let wartet = (wartend ?? 0) > 0

        guard planLesbar else {
            // Der Plan ist unbekannt. Eine wartende Entscheidung ist trotzdem bekannt und geht vor.
            return Startblatt(
                status: status, statusIstStoerung: stoerung, brauchtKlaerung: klaerung, abgleichWeg: weg,
                eines: wartet ? .entscheidung : .unlesbar,
                satz: wartet ? entscheidungssatz(wartend ?? 0)
                             : "Ich kann deinen Tag auf diesem iPhone gerade nicht lesen. Ich ändere nichts.",
                aktion: wartet ? .entscheidungAnsehen : .erneutOeffnen,
                aktionstitel: wartet ? "Ansehen" : "Erneut öffnen",
                zeilen: [], weitere: 0, verweis: "Mein Tag öffnen")
        }

        let heute = kalender.startOfDay(for: jetzt)
        let tag = Tagesauswahl(plan, jetzt: jetzt, kalender: kalender)
        let auswahl = tag.prioritaeten
        let uhr = DateFormatter()
        uhr.locale = Locale(identifier: "de_DE")
        uhr.calendar = kalender
        uhr.timeZone = kalender.timeZone
        let zeilen = auswahl.map { zeile($0, jetzt: jetzt, heute: heute, uhr: uhr) }
        let weitere = tag.heute.count + tag.eingang.count + tag.spaeter.count - zeilen.count
        let verweis = weitere > 0 ? "Mein Tag öffnen · \(weitere) weitere" : "Mein Tag öffnen"

        if wartet {
            return Startblatt(status: status, statusIstStoerung: stoerung, brauchtKlaerung: klaerung, abgleichWeg: weg,
                              eines: .entscheidung,
                              satz: entscheidungssatz(wartend ?? 0), aktion: .entscheidungAnsehen, aktionstitel: "Ansehen",
                              zeilen: zeilen, weitere: weitere, verweis: verweis)
        }
        if !zeilen.isEmpty {
            return Startblatt(status: status, statusIstStoerung: stoerung, brauchtKlaerung: klaerung, abgleichWeg: weg,
                              eines: .aufgabe, satz: "",
                              aktion: nil, aktionstitel: "", zeilen: zeilen, weitere: weitere, verweis: verweis)
        }
        if plan.punkte.contains(where: { $0.abgelegt != true }) {
            let hinweis = tag.heute.isEmpty
                ? "In „Mein Tag“ ist heute nichts fällig."
                : "Die übrigen Aufgaben für heute sind zurückgestellt. Du findest sie unter „Mein Tag“."
            return Startblatt(status: status, statusIstStoerung: stoerung, brauchtKlaerung: klaerung, abgleichWeg: weg,
                              eines: .nichtsFaellig,
                              satz: hinweis, aktion: nil, aktionstitel: "",
                              zeilen: [], weitere: weitere, verweis: verweis)
        }
        return Startblatt(status: status, statusIstStoerung: stoerung, brauchtKlaerung: klaerung, abgleichWeg: weg,
                          eines: .leer,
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
        if !uhr.calendar.isDate(datum, inSameDayAs: heute) && datum > heute {
            uhr.dateFormat = "d.M. · HH:mm"
            let zeit = uhr.string(from: datum)
            return Zeile(id: a.id, titel: a.titel, zeit: zeit, ueberfaellig: false,
                         vorlesen: a.titel + ", fällig am " + zeit + " Uhr")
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

// MARK: Runde 7 · Zugang und Ableitung aus dem laufenden Zustand. Ansicht und Tests nutzen dieselben Funktionen.

/// Wann der Plan „Mein Tag“ und die Karte „Heute“ zugänglich sind. Reine Regeln, keine Ansicht.
enum Tageszugang {
    /// Der Plan auf dem iPhone ist offen nach der Anmeldung oder nach der lokalen Öffnung mit Face ID. Sonst nie.
    static func planOffen(angemeldet: Bool, lokalGeoeffnet: Bool) -> Bool { angemeldet || lokalGeoeffnet }

    /// Die Karte „Heute“ mit dem Tagesblatt steht zu jeder Uhrzeit da, sobald die App vorn und angemeldet ist.
    static func karte(vorn: Bool, angemeldet: Bool) -> Bool { vorn && angemeldet }

    /// Der Überblick über Kalender und Erinnerungen samt Vorlesen bleibt wie bisher auf 8 bis 22 Uhr begrenzt.
    static func ueberblick(_ jetzt: Date, _ kalender: Calendar = .current) -> Bool { Morgenblick.offen(jetzt, kalender) }
}

extension Startblatt {
    /// Abgleichstand aus Aufgabenbuch und Belegstand. `erwartet`: Der Nova-Server führt die Aufgaben in der Fassung,
    /// zu der es eine Ablage auf dem iPhone geben muss. Fehlt sie dann, ist der Stand unbekannt und nie „nichts offen“.
    static func abgleich(buch: Aufgabenbuch?, erwartet: Bool, ohneBeleg: Set<String>) -> Abgleich {
        guard let buch else { return erwartet ? .unlesbar : .keiner }
        if buch.ausgang.contains(where: { $0.phase == "konflikt" }) { return .konflikt }
        if buch.ausgang.contains(where: { ohneBeleg.contains($0.nummer) }) { return .ohneBeleg }
        if buch.ausgang.contains(where: { $0.phase == "versucht" }) { return .ungeklaert }
        return buch.offen ? .ausstehend : .keiner
    }

    /// Das Blatt für den laufenden Zustand. Liest nur, sendet nichts, ändert nichts.
    /// „Verbunden“ heißt: Der Nova-Server hat in dieser Sitzung geantwortet (die Basis ist da) und seither ist kein
    /// Fehlschlag gemeldet. Der beim Start nur angenommene Stand ohne Antwort gilt als unbekannt.
    @MainActor
    static func aus(_ nova: Nova, planLesbar: Bool, plan: Tagesplan, jetzt: Date, kalender: Calendar = .current) -> Startblatt {
        let netz: Netz = nova.nurAufgaben ? .lokal
            : nova.stand == .verbunden && nova.basis != nil ? .verbunden
            : nova.stand == .nichtErreichbar ? .nichtErreichbar : .unbekannt
        // Die Zahl der Entscheidungen gilt nur als bekannt, wenn der Kartenstand vollständig vom Nova-Server kam.
        var wartend: Int?
        if netz == .verbunden && !nova.kartenstandFehlt {
            wartend = nova.fragen.filter { !nova.offeneAntworten.contains($0.kennung) }.count
                + nova.auftragsliste.sichtbar.filter { !nova.auftragsliste.gesperrt($0) }.count
        }
        let erwartet = nova.basis?.aufgabenVersion == 1 && nova.basis?.eingeschraenkt != true
        return bilden(planLesbar: planLesbar, plan: plan, netz: netz, wartend: wartend,
                      abgleich: abgleich(buch: nova.buch, erwartet: erwartet, ohneBeleg: nova.ohneBeleg),
                      jetzt: jetzt, kalender: kalender)
    }
}
