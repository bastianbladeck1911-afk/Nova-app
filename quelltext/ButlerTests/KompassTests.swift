import XCTest
@testable import Butler

final class KompassTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1800000000)

    func testPauseNeustartUndAblauf() throws {
        var uhr = Fokuszeit(aufgabe: UUID())
        uhr.umschalten(start)
        uhr.umschalten(start.addingTimeInterval(31))
        let daten = try JSONEncoder().encode(uhr)
        var neu = try JSONDecoder().decode(Fokuszeit.self, from: daten)
        XCTAssertEqual(neu.sekunden(start.addingTimeInterval(900)),269)
        neu.umschalten(start.addingTimeInterval(900))
        XCTAssertEqual(neu.sekunden(start.addingTimeInterval(1168)),1)
        XCTAssertEqual(neu.sekunden(start.addingTimeInterval(1169)),0)
        neu.umschalten(start.addingTimeInterval(1170))
        XCTAssertEqual(neu.sekunden(start.addingTimeInterval(1170)),300)
    }

    func testAlteMappe() throws {
        let p = try JSONDecoder().decode(Tagesplan.self,from: Data(#"{"punkte":[]}"#.utf8))
        XCTAssertNil(p.uhr)
        XCTAssertNil(Tagesauswahl(p,jetzt: start).fokus)
    }

    func testFokusBleibtBeimAnlegenUndEndetMitAufgabe() throws {
        var p = Tagesplan()
        XCTAssertTrue(p.merken(Tagesaufgabe(titel: "A")))
        var a = try XCTUnwrap(p.zuletzt)
        p.fokussieren(Fokuszeit(aufgabe: a.id))
        p.uhr?.umschalten(start)
        XCTAssertTrue(p.merken(Tagesaufgabe(titel: "B")))
        XCTAssertEqual(p.fokus,a.id)
        a.abschliessen(am: start)
        XCTAssertTrue(p.merken(a))
        XCTAssertFalse(p.merken(a))
        XCTAssertNil(p.uhr)
        let heute = Tagesauswahl(p,jetzt: start)
        XCTAssertEqual(heute.anzahlHeute,1)
        XCTAssertNil(heute.fokus)
        XCTAssertTrue(heute.heute.isEmpty)
        XCTAssertEqual(heute.eingang.map(\.titel), ["B"])
        let morgen = Tagesauswahl(p,jetzt: start.addingTimeInterval(86400))
        XCTAssertEqual(morgen.anzahlHeute,0)
        XCTAssertEqual(morgen.erledigt.count,1)
    }

    func testSerieUndFilter() throws {
        var a = Tagesaufgabe(titel: "Serie",faellig: start,wiederholung: .taeglich)
        a.abschliessen(am: start)
        let plan = Tagesplan(punkte: [a,Tagesaufgabe(titel: "Pause",pausiert: true)])
        let tag = Tagesauswahl(plan,jetzt: start)
        XCTAssertEqual(tag.anzahlHeute,1)
        XCTAssertTrue(tag.heute.isEmpty)
        XCTAssertEqual(tag.spaeter,[a])
        XCTAssertEqual(tag.erledigt,[a])
        XCTAssertEqual(Tagesauswahl(plan,jetzt: try XCTUnwrap(a.faellig)).heute,[a])
    }
}

final class TagesauswahlTests: XCTestCase {
    private var kalender: Calendar {
        var wert = Calendar(identifier: .gregorian)
        wert.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return wert
    }
    private var jetzt: Date {
        kalender.date(from: DateComponents(year: 2027, month: 3, day: 28, hour: 10))!
    }
    private func tag(_ plan: Tagesplan, nach sekunden: TimeInterval = 0) -> Tagesauswahl {
        Tagesauswahl(plan, jetzt: jetzt.addingTimeInterval(sekunden), kalender: kalender)
    }

    func testEingangOhneTagesdruckUndTermineBleibenSichtbar() {
        var plan = Tagesplan()
        for i in 1...10 { XCTAssertTrue(plan.merken(Tagesaufgabe(titel: "Gedanke \(i)"))) }
        let eingang = tag(plan)
        XCTAssertEqual(eingang.eingang.count, 10)
        XCTAssertNil(eingang.fokus)
        XCTAssertTrue(eingang.prioritaeten.isEmpty)
        XCTAssertTrue(eingang.heute.isEmpty)
        let daten = [-86400, -60, 0, 60, 120]
        for s in daten.reversed() {
            XCTAssertTrue(plan.merken(Tagesaufgabe(titel: "Probe", faellig: jetzt.addingTimeInterval(Double(s)))))
        }
        let liste = tag(plan)
        XCTAssertEqual(liste.heute.compactMap(\.faellig), daten.map { jetzt.addingTimeInterval(Double($0)) })
        XCTAssertEqual(liste.prioritaeten, Array(liste.heute.prefix(3)))
        XCTAssertEqual(liste.eingang.count, 10)
    }

    func testNaechsteFristBleibtNebenAltlastenUndFokusSichtbar() {
        let rest = (1...5).map { Tagesaufgabe(titel: "Rest", faellig: jetzt.addingTimeInterval(-3600 * Double($0))) }
        let bald = Tagesaufgabe(titel: "Bald", faellig: jetzt.addingTimeInterval(600))
        var plan = Tagesplan(punkte: rest + [bald])
        XCTAssertEqual(tag(plan).fokus?.id, bald.id)
        plan.fokussieren(Fokuszeit(aufgabe: rest[0].id))
        XCTAssertEqual(tag(plan).fokus?.id, rest[0].id)
        XCTAssertTrue(tag(plan).prioritaeten.contains(bald))
        XCTAssertEqual(Set(tag(plan).heute.map(\.id)), Set(plan.offen.map(\.id)))
    }

    func testFokusVorFristenOhneDoppelteEintraege() {
        let spaeter = Tagesaufgabe(titel: "Morgen", faellig: jetzt.addingTimeInterval(86400))
        let heute = Tagesaufgabe(titel: "Heute", faellig: jetzt)
        let idee = Tagesaufgabe(titel: "Eine Idee")
        var plan = Tagesplan(punkte: [heute, spaeter, idee])
        plan.fokussieren(Fokuszeit(aufgabe: idee.id))
        XCTAssertEqual(tag(plan).heute, [idee, heute])
        XCTAssertTrue(tag(plan).eingang.isEmpty)
        XCTAssertEqual(tag(plan).spaeter, [spaeter])
        plan.fokussieren(Fokuszeit(aufgabe: spaeter.id))
        XCTAssertEqual(tag(plan).heute, [spaeter, heute])
        XCTAssertEqual(tag(plan).eingang, [idee])
        XCTAssertTrue(tag(plan).spaeter.isEmpty)
        let blatt = Startblatt.bilden(planLesbar: true, plan: plan, netz: .lokal, wartend: 0,
                                      abgleich: .keiner, jetzt: jetzt, kalender: kalender)
        XCTAssertEqual(blatt.zeilen.first?.id, spaeter.id)
        XCTAssertEqual(blatt.zeilen.first?.zeit, "29.3. · 10:00")
        XCTAssertEqual(blatt.weitere, 1)
    }

    func testWiedervorlageLoestFokusUndSchontFristUndSerie() throws {
        var a = Tagesaufgabe(titel: "Prüfen", faellig: jetzt.addingTimeInterval(300), wiederholung: .taeglich)
        var plan = Tagesplan(punkte: [a])
        plan.fokussieren(Fokuszeit(aufgabe: a.id))
        plan.uhr?.umschalten(jetzt)
        a.erinnereSpaeter(jetzt: jetzt)
        XCTAssertEqual(a.ruheBis, jetzt.addingTimeInterval(300))
        XCTAssertTrue(plan.merken(a))
        XCTAssertNil(plan.uhr)
        XCTAssertNil(plan.fokus)
        XCTAssertNil(tag(plan).fokus)
        XCTAssertEqual(tag(plan).heute.first?.faellig, jetzt.addingTimeInterval(300))
        XCTAssertNil(tag(plan, nach: 299).fokus)
        let blatt = Startblatt.bilden(planLesbar: true, plan: plan, netz: .lokal, wartend: 0,
                                      abgleich: .keiner, jetzt: jetzt, kalender: kalender)
        XCTAssertTrue(blatt.satz.contains("zurückgestellt"))
        XCTAssertEqual(blatt.weitere, 1)
        var zurueck = try XCTUnwrap(tag(plan, nach: 300).fokus)
        zurueck.abschliessen(am: jetzt.addingTimeInterval(320), kalender: kalender)
        XCTAssertNil(zurueck.ruheBis)
        XCTAssertEqual(zurueck.faellig, jetzt.addingTimeInterval(86700))
    }

    func testAufschubBleibtNachNeustartUndLaesstSichVorzeitigBeenden() throws {
        var a = Tagesaufgabe(titel: "Prüfen", faellig: jetzt.addingTimeInterval(-60))
        let b = Tagesaufgabe(titel: "Nächste", faellig: jetzt)
        var plan = Tagesplan(punkte: [a, b])
        a.erinnereSpaeter(jetzt: jetzt)
        XCTAssertTrue(plan.merken(a))
        var neu = try JSONDecoder().decode(Tagesplan.self, from: JSONEncoder().encode(plan))
        XCTAssertEqual(tag(neu).fokus?.id, b.id)
        XCTAssertEqual(tag(neu).heute.last?.faellig, jetzt.addingTimeInterval(-60))
        XCTAssertEqual(tag(neu, nach: 900).fokus?.id, a.id)
        neu.fokussieren(Fokuszeit(aufgabe: a.id))
        XCTAssertEqual(tag(neu).fokus?.id, a.id)
        XCTAssertNil(tag(neu).fokus?.ruheBis)
        XCTAssertFalse(neu.merken(plan.punkte[0]))
    }

    func testUndatierteWiedervorlageOhneKuenstlicheFrist() {
        var a = Tagesaufgabe(titel: "Idee")
        a.erinnereSpaeter(jetzt: jetzt)
        let plan = Tagesplan(punkte: [a])
        XCTAssertNil(a.faellig)
        XCTAssertNil(tag(plan).fokus)
        XCTAssertEqual(tag(plan, nach: 900).fokus?.id, a.id)
        XCTAssertNil(tag(plan, nach: 900).fokus?.faellig)
    }

    func testProjektVorschlaegeUndManuelleWahl() throws {
        var aufgabe = Tagesaufgabe(titel: "Molton fürs nächste Jugendclub-Fest bestellen")
        XCTAssertEqual(aufgabe.projekt, .jugendclub)
        XCTAssertTrue(aufgabe.winzig.contains("Bestellliste"))
        aufgabe.projektwahl = .privat
        let kopie = try JSONDecoder().decode(Tagesaufgabe.self, from: JSONEncoder().encode(aufgabe))
        XCTAssertEqual(kopie.projekt, .privat)
        aufgabe.projektwahl = .offen
        XCTAssertEqual(aufgabe.projekt, .offen)
        aufgabe.projektwahl = nil
        aufgabe.titel = "TAUCHTEAM – Website prüfen"
        XCTAssertEqual(aufgabe.projekt, .tauchen)
        XCTAssertTrue(aufgabe.winzig.contains("Seite"))
        aufgabe.naechster = "Anmeldung öffnen"
        XCTAssertEqual(aufgabe.winzig, "Anmeldung öffnen")
        XCTAssertEqual(Tagesprojekt.vorschlag("Jugendclub und Tauchteam kontaktieren"), .offen)
        XCTAssertEqual(Tagesprojekt.vorschlag("Anspielung"), .offen)
        XCTAssertEqual(Tagesprojekt.vorschlag("Berichtsheft nachtragen"), .arbeit)
    }

    func testAlterPlanMitAufgabeLesbarUndOhneFalschenTermin() throws {
        let daten = Data(#"{"punkte":[{"id":"12345678-ABCD-1234-ABCD-123456789012","titel":"Idee","naechster":"","wiederholung":"Einmal","pausiert":false,"fertig":false,"stand":1}]}"#.utf8)
        let plan = try JSONDecoder().decode(Tagesplan.self, from: daten)
        let a = try XCTUnwrap(tag(plan).eingang.first)
        XCTAssertNil(a.projektwahl)
        XCTAssertNil(a.ruheBis)
        XCTAssertEqual(a.projekt, .offen)
        XCTAssertNil(tag(plan).fokus)
    }
}
