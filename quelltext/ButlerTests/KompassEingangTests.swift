import XCTest
@testable import Butler

final class KompassEingangTests: XCTestCase {
    private var kalender: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }
    private func zeit(_ tag: Int, _ stunde: Int) -> Date {
        kalender.date(from: DateComponents(year: 2027, month: 3, day: tag, hour: stunde))!
    }
    private func server(_ id: String, _ titel: String) -> Merkaufgabe {
        Merkaufgabe(platz: id, titel: titel, status: "offen", ergebnis: "", quelle: "", anbieter: "")
    }

    func testEingangQuellenUndTagesgrenzeBeiSommerzeit() {
        let jetzt = zeit(28, 12)
        let termin = Termin(id: "1", titel: "Proben", beginn: zeit(28, 15), ganztags: false)
        let hinweis = Aufgabe(id: "1", titel: "Probe vorbereiten", faellig: zeit(27, 21))
        let apple = AppleTag(termine: [termin], erinnerungen: [hinweis], jetzt: jetzt, kalender: kalender)
        var a = server("1", "Training")
        a.tag = "2027-03-29"
        a.uhr = "00:00"
        let plan = Tagesplan(punkte: [Tagesaufgabe(titel: "Anrufen", faellig: zeit(28, 14))])
        let liste = KompassEingang(plan: plan, apple: apple, server: [a], jetzt: jetzt, kalender: kalender)
        XCTAssertEqual(liste.sichtbar(.heute).map(\.titel), ["Probe vorbereiten", "Anrufen", "Proben"])
        XCTAssertEqual(liste.sichtbar(.offen).map(\.titel), ["Probe vorbereiten", "Anrufen", "Training"])
        XCTAssertEqual(Set(liste.sichtbar(.alle).map(\.id)).count, 4)
        XCTAssertTrue(liste.sichtbar(.neu).isEmpty)
    }

    func testEingangGedankenSuchbarNachProjektUndSchritt() {
        let jetzt = zeit(28, 12)
        let plan = Tagesplan(punkte: [
            Tagesaufgabe(titel: "Molton bestellen", naechster: "Bühne messen"),
            Tagesaufgabe(titel: "Berichtsheft nachtragen"),
            Tagesaufgabe(titel: "Abgelegt", abgelegt: true),
            Tagesaufgabe(titel: "Fertig", fertig: true),
            Tagesaufgabe(titel: "Später", pausiert: true)
        ])
        let apple = AppleTag(erinnerungen: [Aufgabe(id: "1", titel: "Idee", faellig: nil)], jetzt: jetzt)
        let liste = KompassEingang(plan: plan, apple: apple, server: [], jetzt: jetzt, kalender: kalender)
        XCTAssertEqual(liste.sichtbar(.neu).map(\.titel), ["Berichtsheft nachtragen", "Molton bestellen", "Idee"])
        XCTAssertEqual(liste.sichtbar(.alle, suche: "  BÜHNE   jugendclub ").map(\.titel), ["Molton bestellen"])
        XCTAssertEqual(liste.sichtbar(.alle, suche: "Erinnerungen").map(\.titel), ["Idee"])
        XCTAssertTrue(liste.sichtbar(.heute).isEmpty)
    }

    func testEingangVerknuepfungNurMitIdentitaetUndPassendemStand() {
        let jetzt = zeit(28, 12)
        let a = server("1", "Bestellen")
        let b = server("2", "Bestellen")
        var plan = Tagesplan(punkte: [a.tagesentwurf])
        func zeilen() -> [KompassEingang.Zeile] {
            KompassEingang(plan: plan, apple: AppleTag(jetzt: jetzt), server: [a, b],
                            jetzt: jetzt, kalender: kalender).sichtbar(.alle)
        }
        XCTAssertEqual(zeilen().count, 2)
        XCTAssertEqual(zeilen().filter(\.verknuepft).count, 1)
        plan.punkte[0].faellig = zeit(28, 14)
        XCTAssertEqual(zeilen().count, 3)
        plan.punkte[0].fertig = true
        XCTAssertEqual(zeilen().map(\.quelle), ["Nova", "Nova"])
    }

    func testEingangFokusBleibtVornUndAbgeschlosseneBleibenDraussen() {
        let jetzt = zeit(28, 12)
        let fokus = Tagesaufgabe(titel: "Erster Schritt")
        let plan = Tagesplan(punkte: [fokus, Tagesaufgabe(titel: "Alt", faellig: zeit(27, 15))], fokus: fokus.id)
        let fertig = Merkaufgabe(platz: "1", titel: "Fertig", status: "fertig", ergebnis: "", quelle: "", anbieter: "")
        let liste = KompassEingang(plan: plan, apple: AppleTag(jetzt: jetzt), server: [fertig],
                                    jetzt: jetzt, kalender: kalender)
        XCTAssertEqual(liste.sichtbar(.heute).map(\.titel), ["Erster Schritt", "Alt"])
        XCTAssertTrue(liste.sichtbar(.alle, suche: "Fertig").isEmpty)
    }
}
