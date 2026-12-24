import XCTest
@testable import Butler

#if APP_TESTS && targetEnvironment(simulator)
private final class TestLeitung: Verbindung {
    var antworten: [String?] = []
    private(set) var nachrichten: [Nachricht] = []
    var waehrendVersand: (@MainActor () async -> Void)?

    func sende(_ nachricht: Nachricht, an adresse: String, fingerabdruck: String) async throws -> Data {
        nachrichten.append(nachricht)
        if let ablauf = waehrendVersand {
            waehrendVersand = nil
            await ablauf()
        }
        guard !antworten.isEmpty, let text = antworten.removeFirst() else {
            throw URLError(.notConnectedToInternet)
        }
        // Ausschließlich für die Testleitung die jeweils aktuelle Rückfrage spiegeln.
        if text.contains("ECHO_PROBE") {
            let frage = try JSONDecoder().decode(Koerper<TagesblickSenden>.self, from: Data(nachricht.koerper.utf8))
            return Data(text.replacingOccurrences(of: "ECHO_PROBE", with: frage.inhalt.probe).utf8)
        }
        if text.contains("ECHO_CHAT") {
            let frage = try JSONDecoder().decode(Koerper<ChatSenden>.self, from: Data(nachricht.koerper.utf8))
            return Data(text.replacingOccurrences(of: "ECHO_CHAT", with: frage.inhalt.vorgang ?? "").utf8)
        }
        return Data(text.utf8)
    }
}

final class AblaufTests: XCTestCase {
    #if DEBUG && APP_TESTS && targetEnvironment(simulator)
    // Netz-Rückkehr im lokalen Aufgabenmodus: kein stiller Abgleich, ein verständlicher nächster Schritt,
    // Abgleich erst nach derselben Anmeldung mit Face ID wie sonst. Alle Daten sind erfunden.
    private func rueckkehrArten(_ l: TestLeitung) throws -> [String] {
        try l.nachrichten.map { n in
            let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(n.koerper.utf8)) as? [String:Any])
            return (obj["art"] as? String ?? "?") + ":" + (obj["schluessel"] as? String ?? "?")
        }
    }
    private func rueckkehrBasis(_ status: String, fassung: String, folge: Int = 1) -> String {
        let daten = #""hausFest":true,"aufgabenVersion":1,"folgeAufgaben":FOLGE,"aufgaben":[{"platz":"probe","titel":"Testpflanze","status":"STATUS","ergebnis":"","quelle":"","anbieter":"","fassung":"FASSUNG"}]"#
            .replacingOccurrences(of:"FOLGE",with:String(folge))
            .replacingOccurrences(of:"STATUS",with:status)
            .replacingOccurrences(of:"FASSUNG",with:fassung)
        return basis.replacingOccurrences(of:#""aufgaben":[]"#,with:daten)
    }
    @MainActor
    private func rueckkehrStart(_ l: TestLeitung, haken: Bool = true) async throws -> (Nova, URL, Eigenstand) {
        let id = "Rueckkehr" + UUID().uuidString.replacingOccurrences(of:"-",with:"")
        let datei = try Aufgabenbuch.datei(id)
        var b = Aufgabenbuch()
        let a = Eigenstand(platz:"probe",titel:"Testpflanze",status:"offen",tag:"",uhr:"",version:"eins")
        b.liste = [a]
        try b.speichern(datei)
        let n = Nova(simuliertMit:l,testbindung:id)
        l.antworten = [nil]
        await n.anmelden()
        XCTAssertEqual(n.stand,.nichtErreichbar)
        n.testPruefen = { $0 == "Gesicht" }
        await n.lokalOeffnen()
        XCTAssertTrue(n.nurAufgaben)
        if haken { XCTAssertTrue(n.lokalAbhaken(a)) }
        return (n,datei,a)
    }

    @MainActor
    func testNetzRueckkehrSendetLokalNichts() async throws {
        let l = TestLeitung()
        let (n,datei,_) = try await rueckkehrStart(l)
        defer { try? FileManager.default.removeItem(at:datei) }
        XCTAssertTrue(n.lokalerSchritt.contains("offline"))
        XCTAssertTrue(n.lokalerSchritt.contains("Deine Änderung bleibt auf diesem iPhone"))
        let vorher = l.nachrichten.count
        // Auch mit bereitliegenden Antworten darf die Rückkehr des Netzes allein nichts auslösen.
        l.antworten = [anfang,rueckkehrBasis("offen",fassung:"eins"),verlauf,fragen]
        await n.netzZurueck()
        await n.netzZurueck()
        await n.abgleichen()
        XCTAssertEqual(l.nachrichten.count,vorher,"Ohne Anmeldung darf nichts gesendet werden")
        XCTAssertTrue(n.nurAufgaben)
        XCTAssertNil(n.basis)
        XCTAssertTrue(n.netzWiederDa)
        XCTAssertTrue(n.lokalerSchritt.contains("wieder Netz"))
        XCTAssertTrue(n.lokalerSchritt.contains("Face ID"))
        XCTAssertTrue(n.lokalerSchritt.contains("deine Änderung"))
        XCTAssertFalse(n.lokalerSchritt.contains("Testpflanze"),"Kein Aufgabentitel im Hinweis")
        XCTAssertEqual(n.buch?.ausgang.count,1)
        XCTAssertEqual(n.buch?.ausgang.first?.phase,"lokal")
        // Fällt das Netz wieder weg, verschwindet die Aufforderung.
        n.netzVerloren()
        XCTAssertFalse(n.netzWiederDa)
        XCTAssertTrue(n.lokalerSchritt.contains("offline"))
        // Sperren räumt den Hinweis weg, die Änderung bleibt in der Datei.
        await n.netzZurueck()
        n.sperren()
        XCTAssertFalse(n.netzWiederDa)
        XCTAssertEqual(try Aufgabenbuch.lesen(datei).ausgang.count,1)
        // Gesperrt und ohne lokale Öffnung gibt es keinen Seiteneinstieg.
        await n.lokalAnmelden()
        XCTAssertEqual(l.nachrichten.count,vorher)
    }

    @MainActor
    func testNetzRueckkehrAbgleichNurNachAnmeldung() async throws {
        let l = TestLeitung()
        let (n,datei,_) = try await rueckkehrStart(l)
        defer { try? FileManager.default.removeItem(at:datei) }
        let vorher = l.nachrichten.count
        await n.netzZurueck()
        let nummer = try XCTUnwrap(n.buch?.ausgang.first?.nummer)
        let beleg = #"{"ok":true,"grund":"ok","daten":{"nummer":"NUMMER","status":"gespeichert"}}"#.replacingOccurrences(of:"NUMMER",with:nummer)
        l.antworten = [anfang,rueckkehrBasis("offen",fassung:"eins"),verlauf,fragen,beleg,rueckkehrBasis("fertig",fassung:"zwei",folge:2)]
        await n.lokalAnmelden()
        XCTAssertFalse(n.nurAufgaben)
        XCTAssertFalse(n.netzWiederDa)
        XCTAssertEqual(n.stand,.verbunden)
        XCTAssertNotNil(n.basis)
        XCTAssertEqual(n.buch?.ausgang.count,0)
        XCTAssertEqual(n.buch?.liste.first?.status,"fertig")
        XCTAssertTrue(n.lokaleAntwort.contains("Vom Nova-Server bestätigt"))
        XCTAssertEqual(try Aufgabenbuch.lesen(datei).ausgang.count,0)
        // Reihenfolge: Die Änderung geht erst nach der Anmeldung mit dem Freigabeschlüssel hinaus, genau einmal.
        let arten = Array(try rueckkehrArten(l).dropFirst(vorher))
        XCTAssertEqual(arten,["basis_anfrage:geraet","basis_start:freigabe","verlauf_holen:geraet","fragen_holen:geraet","basis_posten:geraet","basis_lesen:geraet"])
        let post = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(l.nachrichten[vorher+4].koerper.utf8)) as? [String:Any])
        let inhalt = try XCTUnwrap(post["inhalt"] as? [String:Any])
        XCTAssertEqual(inhalt["sitzung"] as? String,"probe","Nur mit der frischen Sitzung")
        XCTAssertEqual(inhalt["nummer"] as? String,nummer)
        XCTAssertEqual(inhalt["modus"] as? String,"setzen")
    }

    @MainActor
    func testNetzRueckkehrOhneServerBleibtLokal() async throws {
        let l = TestLeitung()
        let (n,datei,a) = try await rueckkehrStart(l)
        defer { try? FileManager.default.removeItem(at:datei) }
        await n.netzZurueck()
        // 1. Das iPhone hat Netz, der Nova-Server antwortet nicht.
        var vorher = l.nachrichten.count
        l.antworten = [nil]
        await n.lokalAnmelden()
        XCTAssertEqual(l.nachrichten.count,vorher+1)
        XCTAssertTrue(n.nurAufgaben)
        XCTAssertNil(n.basis)
        XCTAssertFalse(n.basisLaedt)
        XCTAssertFalse(n.netzWiederDa)
        XCTAssertEqual(n.buch?.ausgang.count,1)
        XCTAssertTrue(n.lokaleAntwort.contains("noch nicht erreichbar"))
        XCTAssertTrue(n.lokaleAntwort.contains("bleibt auf diesem iPhone"))
        XCTAssertFalse(n.lokalAbhaken(a),"Kein zweiter Haken")
        // 2. Die Anmeldung wird nicht bestätigt (Kosten ungleich null): kein Wechsel, kein Abgleich.
        vorher = l.nachrichten.count
        l.antworten = [anfang,rueckkehrBasis("offen",fassung:"eins").replacingOccurrences(of:#""kosten":0"#,with:#""kosten":1"#)]
        await n.lokalAnmelden()
        XCTAssertEqual(l.nachrichten.count,vorher+2)
        XCTAssertTrue(n.nurAufgaben)
        XCTAssertNil(n.basis)
        XCTAssertTrue(n.lokaleAntwort.contains("nicht bestätigt"))
        // 3. Der Nova-Server lässt das Gerät nicht mehr zu: kein Abgleich, die Liste bleibt.
        vorher = l.nachrichten.count
        l.antworten = [#"{"ok":false,"grund":"geraet_gesperrt"}"#]
        await n.lokalAnmelden()
        XCTAssertEqual(l.nachrichten.count,vorher+1)
        XCTAssertTrue(n.nurAufgaben)
        XCTAssertNil(n.basis)
        XCTAssertTrue(n.lokaleAntwort.contains("nicht mehr zu"))
        XCTAssertEqual(n.buch?.ausgang.count,1)
        XCTAssertEqual(try Aufgabenbuch.lesen(datei).ausgang.first?.phase,"lokal")
        XCTAssertFalse(try rueckkehrArten(l).contains { $0.hasPrefix("basis_posten") })
    }

    @MainActor
    func testNetzRueckkehrSperreWaehrendAnmeldung() async throws {
        let l = TestLeitung()
        let (n,datei,_) = try await rueckkehrStart(l)
        defer { try? FileManager.default.removeItem(at:datei) }
        await n.netzZurueck()
        let vorher = l.nachrichten.count
        // Die App geht während der Anmeldung in den Hintergrund: Die späte Antwort öffnet nichts mehr.
        l.antworten = [anfang,rueckkehrBasis("offen",fassung:"eins"),verlauf,fragen]
        l.waehrendVersand = { n.sperren() }
        await n.lokalAnmelden()
        XCTAssertEqual(l.nachrichten.count,vorher+1)
        XCTAssertFalse(n.nurAufgaben)
        XCTAssertNil(n.basis)
        XCTAssertNil(n.buch)
        XCTAssertEqual(try Aufgabenbuch.lesen(datei).ausgang.count,1)
        XCTAssertEqual(n.ausstehendLokal,1)
    }

    @MainActor
    func testNetzRueckkehrKonfliktBleibtSichtbar() async throws {
        let l = TestLeitung()
        let (n,datei,_) = try await rueckkehrStart(l)
        defer { try? FileManager.default.removeItem(at:datei) }
        await n.netzZurueck()
        let nummer = try XCTUnwrap(n.buch?.ausgang.first?.nummer)
        // Zu Hause wurde die Aufgabe inzwischen geändert. Der Dienst meldet die Abweichung, nichts wird überschrieben.
        let beleg = #"{"ok":true,"grund":"ok","daten":{"nummer":"NUMMER","status":"konflikt"}}"#.replacingOccurrences(of:"NUMMER",with:nummer)
        let server = rueckkehrBasis("wartet",fassung:"drei",folge:2)
        l.antworten = [anfang,server,verlauf,fragen,beleg,server]
        await n.lokalAnmelden()
        XCTAssertFalse(n.nurAufgaben)
        XCTAssertEqual(n.buch?.ausgang.count,1)
        XCTAssertEqual(n.buch?.ausgang.first?.phase,"konflikt")
        XCTAssertEqual(n.basis?.aufgaben.first?.status,"wartet")
        XCTAssertTrue(n.buch?.hinweis.contains("Beide Fassungen bleiben erhalten") == true)
        XCTAssertEqual(try Aufgabenbuch.lesen(datei).ausgang.first?.phase,"konflikt")
        XCTAssertEqual(try rueckkehrArten(l).filter { $0.hasPrefix("basis_posten") }.count,1)
    }

    @MainActor
    func testNetzRueckkehrOhneAenderung() async throws {
        let l = TestLeitung()
        let (n,datei,_) = try await rueckkehrStart(l,haken:false)
        defer { try? FileManager.default.removeItem(at:datei) }
        XCTAssertTrue(n.lokalerSchritt.contains("Sobald du wieder Netz hast"))
        await n.netzZurueck()
        XCTAssertTrue(n.lokalerSchritt.contains("Stand vom Nova-Server"))
        let vorher = l.nachrichten.count
        l.antworten = [anfang,rueckkehrBasis("offen",fassung:"eins"),verlauf,fragen]
        await n.lokalAnmelden()
        XCTAssertFalse(n.nurAufgaben)
        XCTAssertEqual(Array(try rueckkehrArten(l).dropFirst(vorher)),["basis_anfrage:geraet","basis_start:freigabe","verlauf_holen:geraet","fragen_holen:geraet"])
    }

    // Ein offline gesetzter Haken darf durch „Gerät neu verbinden“ nicht still verloren gehen.
    // Vor der Korrektur trennte entkoppeln() ohne Hinweis und löschte die Schlüssel für den Abgleich.
    @MainActor
    func testTrennenVerliertKeinenHaken() async throws {
        let l = TestLeitung()
        let id = "Trennprobe" + UUID().uuidString.replacingOccurrences(of:"-",with:"")
        let datei = try Aufgabenbuch.datei(id)
        defer { try? FileManager.default.removeItem(at:datei) }
        var b = Aufgabenbuch()
        let a = Eigenstand(platz:"probe",titel:"Testpflanze",status:"offen",tag:"",uhr:"",version:"eins")
        b.liste = [a]
        try b.speichern(datei)
        let n = Nova(simuliertMit:l,testbindung:id)
        XCTAssertEqual(n.ausstehendLokal,0)
        XCTAssertNil(n.trennWarnung)
        l.antworten = [nil]
        await n.anmelden()
        n.testPruefen = { $0 == "Gesicht" }
        await n.lokalOeffnen()
        XCTAssertTrue(n.lokalAbhaken(a))
        XCTAssertFalse(n.lokalAbhaken(a), "Derselbe Haken ein zweites Mal")
        XCTAssertEqual(n.ausstehendLokal,1)
        n.sperren()
        // Gesperrt und offline bleibt nur die Anzahl lesbar, kein Inhalt.
        XCTAssertNil(n.buch)
        XCTAssertEqual(n.ausstehendLokal,1)
        XCTAssertFalse(n.entkoppeln())
        XCTAssertTrue(n.gekoppelt)
        XCTAssertNotEqual(n.stand,.nichtGekoppelt)
        XCTAssertTrue(n.meldung?.contains("Eine Änderung liegt bisher nur auf diesem iPhone") == true)
        XCTAssertFalse(n.meldung?.contains("Testpflanze") == true)
        XCTAssertEqual(try Aufgabenbuch.lesen(datei).ausgang.count,1)

        // Nach einem Neustart gilt derselbe Schutz.
        let neu = Nova(simuliertMit:l,testbindung:id)
        XCTAssertEqual(neu.ausstehendLokal,1)
        XCTAssertFalse(neu.entkoppeln())
        XCTAssertTrue(neu.gekoppelt)
        // Nur die ausdrückliche Entscheidung trennt. Die lokale Datei wird dabei nicht gelöscht.
        XCTAssertTrue(neu.entkoppeln(trotzAusstehend:true))
        XCTAssertFalse(neu.gekoppelt)
        XCTAssertEqual(neu.stand,.nichtGekoppelt)
        let danach = try Aufgabenbuch.lesen(datei)
        XCTAssertEqual(danach.ausgang.count,1)
        XCTAssertEqual(danach.liste.first?.status,"fertig")

        // Eine unlesbare Ablage ist ungeklärt und nie „nichts offen“.
        let kaputt = Nova(simuliertMit:l,testbindung:id)
        try Data("{".utf8).write(to:datei)
        XCTAssertNil(kaputt.ausstehendLokal)
        XCTAssertFalse(kaputt.entkoppeln())
        XCTAssertTrue(kaputt.gekoppelt)
        XCTAssertTrue(kaputt.meldung?.contains("nicht lesen") == true)

        // Ohne lokale Ablage und mit abgeglichenem Stand trennt der bisherige Weg direkt.
        try FileManager.default.removeItem(at:datei)
        XCTAssertEqual(kaputt.ausstehendLokal,0)
        XCTAssertTrue(kaputt.entkoppeln())
        XCTAssertFalse(kaputt.gekoppelt)
    }


    private func testZiel(_ a:Int,_ b:Int,_ d:Int = 17,_ port:Int = 8443) -> String {
        [a,b,22,d].map(String.init).joined(separator:".") + ":" + String(port)
    }
    private func heimBild() -> Koppelbild? {
        let text = ["nova-wlan1", testZiel(192,168),String(repeating:"b",count:64),String(repeating:"a",count:32)].joined(separator:"/")
        return Koppelbild.auswahl(text,heimWLAN:true)
    }

    func testZielGrenzenUndAltbestand() async throws {
        for (a,b) in [(10,0),(10,255),(172,16),(172,31),(192,168)] {
            XCTAssertTrue(Koppelbild.istHeimziel(testZiel(a,b)))
            XCTAssertFalse(Koppelbild.istAdresse(testZiel(a,b)))
        }
        for (a,b) in [(172,15),(172,32),(192,169),(100,64),(127,0),(169,254),(224,1),(8,8),(10,256)] {
            XCTAssertFalse(Koppelbild.istHeimziel(testZiel(a,b)))
        }
        let z = testZiel(10,1)
        for falsch in [testZiel(10,2,0),testZiel(10,2,255),testZiel(10,2,3,65536),testZiel(10,2,3,0),
                       "0"+z,z+"\n",z+"/n",z+"?","https://"+z,z+"@test",z+"#","::1",z.replacingOccurrences(of:"1",with:"１")] {
            XCTAssertFalse(Koppelbild.istHeimziel(falsch))
        }
        let pin=String(repeating:"b",count:64), code=String(repeating:"a",count:32)
        func text(_ prefix:String,_ ziel:String)->String { [prefix,ziel,pin,code].joined(separator:"/") }
        XCTAssertNil(Koppelbild.auswahl(text("nova-wlan1",z),heimWLAN:false))
        XCTAssertNil(Koppelbild.auswahl(text("nova1",z),heimWLAN:true))
        XCTAssertNil(Koppelbild.auswahl(text("nova-wlan1",testZiel(100,64)),heimWLAN:true))
        XCTAssertNil(Koppelbild.auswahl(text("nova-wlan1",z)+" ",heimWLAN:true))
        XCTAssertNil(Koppelbild.auswahl(text("nova-wlan1",z).uppercased(),heimWLAN:true))
        let old = try XCTUnwrap(Koppelbild.lesen(text("nova1",testZiel(100,64))))
        let alt = Kopplung(adresse:old.adresse,fingerabdruck:pin,geraet:"probe",bestaetigt:true,laufnummer:3)
        let daten = try JSONEncoder().encode(alt)
        XCTAssertFalse(String(decoding:daten,as:UTF8.self).contains("heimWLAN"))
        XCTAssertTrue(try JSONDecoder().decode(Kopplung.self,from:daten).erlaubt)
        var fremd = alt
        fremd.adresse = z
        XCTAssertFalse(fremd.erlaubt)
        #if HEIMWLAN_PROBE
        XCTAssertNotNil(heimBild())
        #else
        XCTAssertNil(heimBild())
        fremd.heimWLAN = true
        XCTAssertFalse(fremd.erlaubt)
        #endif
    }

    func testHeimwegOhneAusweichen() async throws {
        XCTAssertTrue(Heimweg.wlan(verfuegbar:true,wifi:true,mobil:false,anders:false))
        for (da,w,m,a) in [(false,true,false,false),(true,false,true,false),(true,true,true,false),(true,true,false,true)] {
            XCTAssertFalse(Heimweg.wlan(verfuegbar:da,wifi:w,mobil:m,anders:a))
        }
        #if HEIMWLAN_PROBE
        let bild = try XCTUnwrap(heimBild())
        let peer = Kopplung(adresse:bild.adresse,fingerabdruck:bild.fingerabdruck,geraet:"probe",bestaetigt:true,heimWLAN:true,laufnummer:1)
        let n = Nachricht(koerper:"Probe",unterschrift:"")
        let r = try Heimweg.anfrage(n,an:peer)
        XCTAssertFalse(r.allowsCellularAccess)
        XCTAssertEqual(r.httpMethod,"POST")
        let url = try XCTUnwrap(r.url), host = try XCTUnwrap(url.host)
        XCTAssertEqual(url.scheme,"https")
        XCTAssertEqual(url.path,"/n")
        XCTAssertFalse(peer.zielPasst(host:host,port:8444,abdruck:bild.fingerabdruck))
        XCTAssertFalse(peer.zielPasst(host:host,port:8443,abdruck:String(repeating:"c",count:64)))
        XCTAssertFalse(peer.zielPasst(host:"fremd",port:8443,abdruck:bild.fingerabdruck))
        for status in [200,301,302,307,308,401] {
            let ans = try XCTUnwrap(HTTPURLResponse(url:url,statusCode:status,httpVersion:nil,headerFields:nil))
            XCTAssertEqual(Heimweg.antwort(ans,fuer:url),status==200)
            XCTAssertFalse(Heimweg.antwort(ans,fuer:url.appendingPathComponent("anders")))
        }
        #endif
    }

    @MainActor
    func testWLANOfflineNachAblehnung() async throws {
        #if HEIMWLAN_PROBE
        final class NurProbe: Heimleitung {
            var alt = 0
            var direkt = 0
            var fremd = false
            var abgewiesen = 0
            func sende(_ n:Nachricht,an adresse:String,fingerabdruck:String) async throws -> Data {
                alt += 1
                throw VerbindungsFehler.adresse
            }
            func sendeHeim(_ n:Nachricht,an ziel:Kopplung) async throws -> Data {
                direkt += 1
                let r = try Heimweg.anfrage(n,an:ziel)
                if fremd, let host = r.url?.host, let port = r.url?.port {
                    guard ziel.zielPasst(host:host,port:port,abdruck:String(repeating:"c",count:64)) else {
                        abgewiesen += 1
                        throw VerbindungsFehler.adresse
                    }
                    XCTFail("Fremde Gegenstelle akzeptiert")
                }
                throw URLError(.notConnectedToInternet)
            }
        }
        let l = NurProbe()
        let id = UUID().uuidString
        let datei = try Aufgabenbuch.datei(id)
        var b = Aufgabenbuch()
        let a = Eigenstand(platz:"probe",titel:"Testpflanze",status:"offen",tag:"",uhr:"",version:"eins")
        b.liste = [a]
        try b.speichern(datei)
        let bild = try XCTUnwrap(heimBild())
        for nr in 1...3 {
            l.fremd = nr == 3
            let n = Nova(simuliertMit:l,testbindung:id)
            n.testWLAN(bild)
            await n.anmelden()
            XCTAssertEqual(n.stand,.nichtErreichbar)
            XCTAssertTrue(n.stand.satz.contains("Offline"))
            XCTAssertNil(n.buch)
            n.testPruefen = { $0 == "Gesicht" }
            await n.lokalOeffnen()
            XCTAssertTrue(n.nurAufgaben)
            if nr == 1 { XCTAssertTrue(n.lokalAbhaken(a)) }
            XCTAssertEqual(n.buch?.liste.first?.status,"fertig")
            XCTAssertEqual(n.buch?.ausgang.count,1)
            await n.abgleichen()
            XCTAssertEqual(l.alt,0)
            XCTAssertEqual(l.direkt,nr)
            XCTAssertEqual(l.abgewiesen,nr == 3 ? 1 : 0)
            n.sperren()
        }
        #else
        XCTAssertNil(heimBild())
        #endif
    }

    #endif

    @MainActor
    func testOeffnenLaedtNurEinmalManuellUndNachAbbruchImmer() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [anfang, basis, verlauf, fragen, verlauf, fragen, nil, verlauf, fragen]
        await app.anmelden()
        await app.auffrischen(automatisch: true)
        XCTAssertEqual(leitung.nachrichten.count, 4)
        await app.auffrischen()
        XCTAssertEqual(leitung.nachrichten.count, 6)
        await app.auffrischen()
        await app.auffrischen(automatisch: true)
        XCTAssertEqual(leitung.nachrichten.count, 9)
        XCTAssertNil(app.meldung)
    }

    @MainActor
    func testAntwortFehltDerselbeTextBleibtGesperrt() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        app.chatEntwurf = "Beispiel"
        leitung.antworten = [nil]
        XCTAssertTrue(app.senden("Beispiel", gesprochen: false))
        for _ in 0..<120 {
            if app.unterwegs == nil { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(app.chatEntwurf, "Beispiel")
        XCTAssertTrue(app.chatUngeklaert)
        let anzahl = leitung.nachrichten.count
        app.chatEntwurf = " Beispiel "
        XCTAssertFalse(app.senden(" Beispiel ", gesprochen: false))
        XCTAssertEqual(leitung.nachrichten.count, anzahl)
        let daten = try JSONEncoder().encode(app.schrift)
        let kopie = try JSONDecoder().decode(Schreibstand.self, from: daten)
        XCTAssertTrue(kopie.pruefung?.betrifft("Beispiel") == true)
        app.chatEntwurf = "Anderes Thema"
        XCTAssertFalse(app.chatUngeklaert)
        XCTAssertTrue(app.nachAbbruchGeaendert)
        XCTAssertFalse(app.senden("Anderes Thema", gesprochen: false))
        XCTAssertEqual(leitung.nachrichten.count, anzahl)
    }

    func testZuordnungAuchBeiFalscherUhr() {
        let v = UUID().uuidString
        let merk = ChatPruefung(text: "Probe", nach: 0, vorgang: v)
        let a = Beitrag(nr: 12, wer: "nutzer", text: "Probe", zeit: 1, vorgang: v)
        let b = Beitrag(nr: 14, wer: "nova", text: "Ja", zeit: 1, vorgang: v)
        let anders = Beitrag(nr: 13, wer: "nova", text: "Ja", zeit: 1)
        XCTAssertTrue(merk.passendeAntwort([a, anders, b]))
        XCTAssertFalse(merk.passendeAntwort([a, anders]))
        XCTAssertFalse(merk.passendeAntwort([a, b, b]))
        XCTAssertFalse(merk.passendeAntwort([b, a]))
    }

    func testNurPassendeNeueAntwortZaehlt() {
        let merk = ChatPruefung(text: "Probe", nach: 4)
        let paar = [Beitrag(nr: 5, wer: "nutzer", text: "Probe", zeit: 1),
                    Beitrag(nr: 6, wer: "nova", text: "Ja", zeit: 1)]
        XCTAssertTrue(merk.passendeAntwort(paar))
        let erster = ChatPruefung(text: "Probe", nach: 0, jetzt: Date(timeIntervalSince1970: 1))
        XCTAssertTrue(erster.passendeAntwort(paar))
        let alt = ChatPruefung(text: "Probe", nach: 0, jetzt: Date(timeIntervalSince1970: 100))
        XCTAssertFalse(alt.passendeAntwort(paar))
        XCTAssertFalse(merk.passendeAntwort([paar[0]]))
        XCTAssertFalse(ChatPruefung(text: "Probe", nach: 5).passendeAntwort(paar))
        XCTAssertFalse(ChatPruefung(text: "Neu", nach: 4).passendeAntwort(paar))
    }

    let verlauf = #"{"ok":true,"grund":"ok","daten":{"beitraege":[],"mehr":false}}"#
    // Eine vollständige leere Liste enthält wie im Dienst auch die Aufträge und Abschlüsse.
    let fragen = #"{"ok":true,"grund":"ok","daten":{"fragen":[],"auftraege":[],"abschluesse":[]}}"#
    let alt = #"{"ok":false,"grund":"zaehler_alt"}"#

    private let anfang = #"{"ok":true,"grund":"ok","daten":{"anfang":"probe"}}"#
    private let basis = #"{"ok":true,"grund":"ok","daten":{"sitzung":"probe","beleg":"eins","konten":[],"andere":[],"aufgaben":[],"anbieter":"kurz","ruhe":"normal","hinweis":"","verbrauch":0,"grenze":5,"kosten":0,"sicherung":false,"still":true}}"#

    @MainActor
    func testCedarMitGuthabenpause() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        let vorher = await app.vorlesen("Ein Test")
        XCTAssertFalse(vorher.spielbar)
        XCTAssertTrue(leitung.nachrichten.isEmpty)
        let pause = #"{"ok":true,"grund":"ok","daten":{"status":"reserve","ton":""}}"#
        leitung.antworten = [anfang, basis, verlauf, fragen, pause]
        await app.anmelden()
        let ergebnis = await app.vorlesen("Ein Test")
        XCTAssertFalse(ergebnis.spielbar)
        XCTAssertTrue(ergebnis.hinweis.contains("Guthaben"))
        XCTAssertEqual(leitung.nachrichten.count, 5)
        let letzte = try XCTUnwrap(leitung.nachrichten.last)
        let an = try JSONDecoder().decode(Koerper<VorleseWunsch>.self, from: Data(letzte.koerper.utf8))
        XCTAssertEqual(an.art, .basisVorlesen)
        XCTAssertEqual(an.inhalt.text, "Ein Test")
        XCTAssertEqual(NetzVerbindung.grenze(letzte), 13_200_000)
        XCTAssertEqual(NetzVerbindung.grenze(leitung.nachrichten[0]), 400_000)
        XCTAssertNil(app.auftragskarte)
        XCTAssertNil(app.vorschlag)
    }

    @MainActor
    func testCedarAusUndStopp() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [anfang, basis, verlauf, fragen]
        await app.anmelden()
        let sprecher = Sprecher()
        sprecher.wahl = "aus"
        sprecher.lies("Test", mit: app)
        XCTAssertFalse(sprecher.spricht)
        sprecher.wahl = "cedar"
        sprecher.lies("Test", mit: app)
        sprecher.stopp()
        await Task.yield()
        XCTAssertFalse(sprecher.spricht)
        XCTAssertEqual(leitung.nachrichten.count, 4)
    }

    @MainActor
    func testSortierenOhneWeitergabe() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        let gesperrt = await app.ordnen(text: "Probe", bisher: "")
        XCTAssertNil(gesperrt)
        XCTAssertTrue(leitung.nachrichten.isEmpty)
        let antwort = #"{"ok":true,"grund":"ok","daten":{"punkte":[{"art":"Idee","titel":"Malen","wann":"","schritt":"Stifte suchen."}],"frage":"","hinweis":""}}"#
        leitung.antworten = [anfang, basis, verlauf, fragen, antwort]
        await app.anmelden()
        let ergebnis = await app.ordnen(text: "Mal wieder malen", bisher: "")
        XCTAssertEqual(ergebnis?.punkte.first?.titel, "Malen")
        XCTAssertEqual(leitung.nachrichten.count, 5)
        let letzte = try XCTUnwrap(leitung.nachrichten.last)
        let an = try JSONDecoder().decode(Koerper<SortierWunsch>.self, from: Data(letzte.koerper.utf8))
        XCTAssertEqual(an.art, .basisSortieren)
        XCTAssertEqual(an.inhalt.bisher, "")
        XCTAssertEqual(app.basis?.aufgaben.count, 0)
        XCTAssertNil(app.auftragskarte)
        XCTAssertNil(app.vorschlag)
    }

    @MainActor
    func testKartenJaMitFreigabe() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [anfang, basis, verlauf, fragen, basis]
        await app.anmelden()
        let stand = try XCTUnwrap(app.basis)
        let karte = Entwurf(punkte: [Gedanke(art: "Wunsch", titel: "Malen", wann: "", schritt: "Farbe aussuchen.")])
        let plan = try XCTUnwrap(karte.plan(stand, .ja))
        let ok = await app.basisLaden(plan)
        XCTAssertTrue(ok)
        let letzte = try XCTUnwrap(leitung.nachrichten.last)
        let an = try JSONDecoder().decode(Koerper<BasisWunsch>.self, from: Data(letzte.koerper.utf8))
        XCTAssertEqual(an.art, .basisAendern)
        XCTAssertEqual(an.schluessel, .freigabe)
        XCTAssertEqual(an.inhalt.aktion, "karte_ja")
        XCTAssertTrue(an.inhalt.paket?.contains("Malen") == true)
    }

    @MainActor
    func testFunklochVorUndNachFreigabe() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [nil, anfang, nil]
        await app.anmelden()
        XCTAssertNil(app.basis)
        await app.netzZurueck()
        XCTAssertEqual(leitung.nachrichten.count, 3)
        await app.netzZurueck()
        XCTAssertEqual(leitung.nachrichten.count, 3)
        XCTAssertNil(app.basis)
    }

    @MainActor
    func testRueckkehrVorFaceID() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [nil, anfang, basis, verlauf, fragen,
                             #"{"ok":true,"grund":"ok","daten":{"gespeichert":true,"geleert":true,"probe":"ECHO_PROBE"}}"#]
        await app.anmelden()
        XCTAssertEqual(app.abgleich, "Bereinigung ausstehend")
        await app.netzZurueck()
        XCTAssertNotNil(app.basis)
        XCTAssertEqual(leitung.nachrichten.count, 6)
        XCTAssertEqual(app.abgleich, "Serverübersicht geleert")
    }

    @MainActor
    func testLangesDiktatMitVierAbschnitten() async {
        let app = Nova(simuliertMit: TestLeitung())
        var diktat = DiktatVerlauf()
        var bloecke: [String] = []
        for abschnitt in 0..<4 {
            var woerter: [String] = []
            for index in 1...120 { woerter.append("Wort" + String(abschnitt * 120 + index)) }
            bloecke.append(woerter.joined(separator: " "))
        }
        for block in bloecke {
            diktat.uebernehmen(block, von: 0, bis: 43)
            diktat.uebernehmen("")
            diktat.naechsterAbschnitt(mitUeberlappung: false)
        }
        app.chatEntwurf = diktat.text
        app.sperren()
        XCTAssertEqual(app.chatEntwurf, bloecke.joined(separator: " "))
    }

    @MainActor
    func testOeffnenBeginntEinmalMitFreigabe() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [anfang, basis, verlauf, fragen]
        let erster = try XCTUnwrap(app.beimOeffnenAnmelden())
        XCTAssertNil(app.beimOeffnenAnmelden())
        await erster.value
        XCTAssertNotNil(app.basis)
        XCTAssertNil(app.beimOeffnenAnmelden())
        XCTAssertEqual(leitung.nachrichten.count, 4)
        let zweite = try XCTUnwrap(leitung.nachrichten.dropFirst().first)
        let an = try JSONDecoder().decode(Koerper<BasisAnfang>.self, from: Data(zweite.koerper.utf8))
        XCTAssertEqual(an.art, .basisStart)
        XCTAssertEqual(an.schluessel, .freigabe)
    }

    @MainActor
    func testAbbruchBleibtGesperrtBisZumAntippen() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [anfang, nil]
        let start = try XCTUnwrap(app.beimOeffnenAnmelden())
        await start.value
        XCTAssertNil(app.basis)
        XCTAssertFalse(app.basisLaedt)
        XCTAssertNil(app.beimOeffnenAnmelden())
        XCTAssertEqual(leitung.nachrichten.count, 2)
        leitung.antworten = [anfang, basis, verlauf, fragen]
        await app.anmelden()
        XCTAssertNotNil(app.basis)
        app.sperren()
        XCTAssertNil(app.beimOeffnenAnmelden())
        XCTAssertNil(app.basis)
    }

    @MainActor
    func testEchterHintergrundErlaubtGenauEinenNeuenVersuch() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        let veraltet = try XCTUnwrap(app.beimOeffnenAnmelden())
        app.sperren(beimNaechstenOeffnen: true)
        await veraltet.value
        XCTAssertTrue(leitung.nachrichten.isEmpty)
        leitung.antworten = [anfang, basis, verlauf, fragen]
        let neu = try XCTUnwrap(app.beimOeffnenAnmelden())
        await neu.value
        XCTAssertNotNil(app.basis)
        XCTAssertNil(app.beimOeffnenAnmelden())
        app.sperren("Deine Sitzung ist abgelaufen.")
        XCTAssertNil(app.beimOeffnenAnmelden())
    }

    @MainActor
    func testOhneKopplungKeineAnmeldeanfrage() {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung, verbunden: false)
        XCTAssertNil(app.beimOeffnenAnmelden())
        XCTAssertTrue(leitung.nachrichten.isEmpty)
    }

    @MainActor
    func testPersoenlicheAnmeldung() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [anfang, basis, verlauf, fragen]
        await app.anmelden()
        XCTAssertNotNil(app.basis)
        XCTAssertEqual(leitung.nachrichten.count, 4)
        let zweite = try XCTUnwrap(leitung.nachrichten.dropFirst().first)
        let an = try JSONDecoder().decode(Koerper<BasisAnfang>.self, from: Data(zweite.koerper.utf8))
        XCTAssertEqual(an.art, .basisStart)
        XCTAssertEqual(an.schluessel, .freigabe)
        app.sperren()
        XCTAssertNil(app.basis)
        let nochOffen = await app.basisLaden()
        XCTAssertFalse(nochOffen)
    }

    @MainActor
    func testNurLesenWennJaVeraltet() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [anfang, basis, verlauf, fragen, #"{"ok":false,"grund":"abgelaufen"}"#,
                             basis.replacingOccurrences(of: "eins", with: "zwei")]
        await app.anmelden()
        let alt = try XCTUnwrap(app.basis)
        let plan = BasisPlan(alt, "Probeläufe anhalten?", "ki", "aus")
        let erfolg = await app.basisLaden(plan)
        XCTAssertFalse(erfolg)
        XCTAssertEqual(app.basis?.beleg, "zwei")
        let letzte = try XCTUnwrap(leitung.nachrichten.last)
        let neu = try JSONDecoder().decode(Koerper<BasisSitzung>.self, from: Data(letzte.koerper.utf8))
        XCTAssertEqual(neu.art, .basisLesen)
        let wiederholung = await app.basisLaden(plan)
        XCTAssertFalse(wiederholung)
        XCTAssertEqual(leitung.nachrichten.count, 6)
    }

    @MainActor
    func testAnmeldungBeiSperre() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [#"{"ok":false,"grund":"geraet_gesperrt"}"#]
        await app.anmelden()
        XCTAssertNil(app.basis)
        XCTAssertFalse(app.basisMeldung.isEmpty)
        XCTAssertEqual(leitung.nachrichten.count, 1)
    }

    @MainActor
    func testAusfallUndWiederverbindung() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [nil, verlauf, fragen]
        await app.auffrischen()
        XCTAssertEqual(app.stand, .nichtErreichbar)
        XCTAssertNotNil(app.meldung)
        XCTAssertEqual(leitung.nachrichten.count, 1)
        await app.auffrischen()
        XCTAssertEqual(app.stand, .verbunden)
        XCTAssertNil(app.meldung)
        XCTAssertEqual(leitung.nachrichten.count, 3)
    }

    @MainActor
    func testVeralteteAnfrageNurEinmalWiederholen() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [alt, alt, verlauf]
        await app.auffrischen()
        XCTAssertNotNil(app.meldung)
        XCTAssertEqual(leitung.nachrichten.count, 2)
    }

    @MainActor
    func testGesperrtUndFehlerhafteAntwort() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = ["{", #"{"ok":false,"grund":"geraet_gesperrt"}"#]
        await app.auffrischen()
        XCTAssertNotNil(app.meldung)
        await app.auffrischen()
        XCTAssertEqual(app.stand, .abgelehnt(.geraetGesperrt))
        XCTAssertEqual(leitung.nachrichten.count, 2)
    }

    @MainActor
    func testKeinWegFuerBrowserAnmeldung() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        let vorher = leitung.nachrichten.count
        for art in ["anmelden_start", "browser_anmelden", "anmelden", "text", "taste", "feld_pruefen"] {
            let ok = await app.browserEingabe(art, text: "Erfundene Eingabe")
            XCTAssertFalse(ok)
        }
        XCTAssertEqual(leitung.nachrichten.count, vorher)
        leitung.antworten = [#"{"ok":false,"grund":"nicht_erlaubt"}"#]
        let ok = await app.browserEingabe("feldtext", text: "Nur ein Beispiel")
        XCTAssertFalse(ok)
        XCTAssertEqual(leitung.nachrichten.count, vorher + 1)
        XCTAssertFalse(leitung.nachrichten.last!.koerper.contains("Nur ein Beispiel"))
    }

    @MainActor
    func testOhneVerbindungKeinVersand() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung, verbunden: false)
        XCTAssertFalse(app.senden("Probe", gesprochen: false))
        XCTAssertTrue(leitung.nachrichten.isEmpty)
    }

    private func testLicht(_ name: String, _ an: Bool, art: String = "licht") -> String {
        #"{"kennung":"\#(name)","name":"\#(name)","art":"\#(art)","an":\#(an),"erreichbar":true}"#
    }

    private func lichtAntwort(_ name: String, _ an: Bool) -> String {
        #"{"ok":true,"grund":"ok","daten":{"geraet":\#(testLicht(name, an))}}"#
    }

    private func lichtStand(_ links: Bool, _ rechts: Bool, raum: String = "Wohnen", doppelt: Bool = false) -> String {
        let dose = testLicht(doppelt ? "links" : "dose", false, art: "steckdose")
        let lampe = [testLicht("links", links), testLicht("rechts", rechts), dose,
                     testLicht("film", false, art: "szene")].joined(separator: ",")
        return #"{"ok":true,"grund":"ok","daten":{"raeume":[{"name":"\#(raum)","geraete":[\#(lampe)]},{"name":"Küche","geraete":[\#(testLicht("herd", true))]}],"hinweis":"","lampen_ohne_nachfrage":false}}"#
    }

    private func schaltauftraege(_ leitung: TestLeitung) throws -> [HausSchalten] {
        try leitung.nachrichten.compactMap { nachricht -> HausSchalten? in
            let daten = Data(nachricht.koerper.utf8)
            let kopf = try JSONDecoder().decode(Koerper<Leer>.self, from: daten)
            guard kopf.art == .hausSchalten else { return nil }
            XCTAssertEqual(kopf.schluessel, .freigabe)
            return try JSONDecoder().decode(Koerper<HausSchalten>.self, from: daten).inhalt
        }
    }

    @MainActor
    private func raumProbe(_ stand: String, stunde: Int = 12) async throws -> (Nova, TestLeitung, RaumSchaltung) {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung, raumUhr: { Date(timeIntervalSince1970: Double(86400 + stunde * 3600)) })
        await mitHausSchutz(app, leitung)
        leitung.antworten = [stand]
        await app.hausLaden()
        let plan = try XCTUnwrap(RaumSchaltung(.wohnen, in: app.raeume ?? []))
        return (app, leitung, plan)
    }

    @MainActor
    func testRaumlichtHinUndZurueckMitKontrolle() async throws {
        let aus = lichtStand(false, false)
        let an = lichtStand(true, true)
        let (app, leitung, plan) = try await raumProbe(aus)
        leitung.antworten = [aus, lichtAntwort("links", true), lichtAntwort("rechts", true), an]
        await app.raumSchalten(plan)
        XCTAssertEqual(app.raeume?.first.map(HausRegeln.raumstand), "Alle an")
        let zurueck = try XCTUnwrap(RaumSchaltung(.wohnen, in: app.raeume ?? []))
        leitung.antworten = [an, lichtAntwort("links", false), lichtAntwort("rechts", false), aus]
        await app.raumSchalten(zurueck)
        let befehle = try schaltauftraege(leitung)
        XCTAssertEqual(befehle.map(\.kennung), ["links", "rechts", "links", "rechts"])
        XCTAssertEqual(befehle.map(\.aktion), [.an, .an, .aus, .aus])
        XCTAssertTrue(befehle.allSatisfy { $0.wert == 0 })
        XCTAssertEqual(app.raeume?.first.map(HausRegeln.raumstand), "Alle aus")
        XCTAssertEqual(app.raeume?.last?.geraete.first?.an, true)
        XCTAssertNil(app.hausHinweis)
        XCTAssertEqual(app.schaltetGerade, 0)
    }

    @MainActor
    func testRaumlichtDoppeltippUndGemischterStand() async throws {
        let teil = lichtStand(true, false)
        let (app, leitung, plan) = try await raumProbe(teil)
        leitung.antworten = [teil, lichtAntwort("links", false), lichtStand(false, false)]
        leitung.waehrendVersand = {
            await app.raumSchalten(plan)
            await app.hausLaden()
        }
        await app.raumSchalten(plan)
        XCTAssertEqual(try schaltauftraege(leitung).map(\.kennung), ["links"])
        XCTAssertEqual(app.raeume?.first.map(HausRegeln.raumstand), "Alle aus")
    }

    @MainActor
    func testRaumlichtFunklochNachAnnahmeOhneWiederholung() async throws {
        let aus = lichtStand(false, false)
        let (app, leitung, plan) = try await raumProbe(aus)
        // Die Leitung zeichnet auch den letzten Befehl auf, dessen Antwort fehlt.
        leitung.antworten = [aus, lichtAntwort("links", true), nil]
        await app.raumSchalten(plan)
        XCTAssertNil(app.hausZeit)
        XCTAssertTrue(app.hausHinweis?.contains("1 von 2") == true)
        XCTAssertEqual(try schaltauftraege(leitung).map(\.kennung), ["links", "rechts"])
        leitung.antworten = [lichtStand(true, true)]
        await app.hausLaden()
        XCTAssertEqual(try schaltauftraege(leitung).count, 2)
        XCTAssertEqual(app.raeume?.first.map(HausRegeln.raumstand), "Alle an")
    }

    @MainActor
    func testRaumlichtFehlenderOderFalscherBelegStopptSofort() async throws {
        let aus = lichtStand(false, false)
        for antwort: String? in [nil, lichtAntwort("herd", true), lichtAntwort("links", false)] {
            let (app, leitung, plan) = try await raumProbe(aus)
            leitung.antworten = [aus, antwort]
            await app.raumSchalten(plan)
            XCTAssertEqual(try schaltauftraege(leitung).map(\.kennung), ["links"])
            XCTAssertTrue(app.hausHinweis?.contains("0 von 2") == true)
            XCTAssertNil(app.hausZeit)
        }
    }

    @MainActor
    func testRaumlichtAenderungDoppelteKennungUndNacht() async throws {
        let aus = lichtStand(false, false)
        for neu in [lichtStand(true, false), lichtStand(false, false, raum: "Essen"),
                    lichtStand(false, false, doppelt: true)] {
            let (app, leitung, plan) = try await raumProbe(aus)
            leitung.antworten = [neu]
            await app.raumSchalten(plan)
            XCTAssertTrue(try schaltauftraege(leitung).isEmpty)
            XCTAssertNotNil(app.meldung)
            if neu == lichtStand(false, false, doppelt: true) { XCTAssertNil(app.hausZeit) }
        }
        let (app, leitung, plan) = try await raumProbe(aus, stunde: 1)
        let vorher = leitung.nachrichten.count
        await app.raumSchalten(plan)
        XCTAssertEqual(leitung.nachrichten.count, vorher)
    }

    @MainActor
    func testRaumlichtSperrenBeendetDenAuftrag() async throws {
        let aus = lichtStand(false, false)
        let (app, leitung, plan) = try await raumProbe(aus)
        leitung.antworten = [aus, lichtAntwort("links", true)]
        leitung.waehrendVersand = { app.sperren() }
        await app.raumSchalten(plan)
        XCTAssertTrue(try schaltauftraege(leitung).isEmpty)
        XCTAssertNil(app.raeume)
        XCTAssertEqual(app.schaltetGerade, 0)
    }

    @MainActor
    func testRaumlichtZurueckBeimLesenSendetKeinenAuftrag() async throws {
        let aus = lichtStand(false, false)
        let (app, leitung, plan) = try await raumProbe(aus)
        leitung.antworten = [aus]
        leitung.waehrendVersand = { withUnsafeCurrentTask { $0?.cancel() } }
        let tastendruck = Task { await app.raumSchalten(plan) }
        await tastendruck.value
        XCTAssertTrue(tastendruck.isCancelled)
        XCTAssertTrue(try schaltauftraege(leitung).isEmpty)
        XCTAssertEqual(app.schaltetGerade, 0)
        XCTAssertNil(app.hausHinweis)
    }

    @MainActor
    func testRaumlichtEndstandHatVorrang() async throws {
        let teil = lichtStand(true, false)
        let (app, leitung, plan) = try await raumProbe(teil)
        leitung.antworten = [teil, lichtAntwort("links", false), lichtStand(false, true)]
        await app.raumSchalten(plan)
        XCTAssertEqual(try schaltauftraege(leitung).count, 1)
        XCTAssertEqual(app.raeume?.first.map(HausRegeln.raumstand), "1 von 2 an")
        XCTAssertTrue(app.meldung?.contains("weicht") == true)
    }

    @MainActor
    private func mitHausSchutz(_ app: Nova, _ leitung: TestLeitung) async {
        let geschuetzt = basis.replacingOccurrences(of: #""kosten":0"#, with: #""kosten":0,"hausFest":true"#)
        leitung.antworten = [anfang, geschuetzt, verlauf, fragen]
        await app.anmelden()
        XCTAssertFalse(app.nurSortieren)
        XCTAssertEqual(leitung.nachrichten.count, 4)
    }

    @MainActor
    func testAlteVersionSchicktNichtsAnHausOderChat() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [anfang, basis, verlauf, fragen]
        await app.anmelden()
        XCTAssertTrue(app.nurSortieren)
        app.chatEntwurf = "Beispiel"
        XCTAssertFalse(app.senden("Beispiel", gesprochen: false))
        await app.hausLaden()
        let frage = Frage(kennung: "nova-probe", text: "Probe", empfehlung: "", stufe: .faceId,
                          pruefwert: "", laeuft_ab_in: 60)
        await app.beantworten(frage, ja: true)
        XCTAssertTrue(app.zumSortieren("Beispiel", gesprochen: true))
        XCTAssertTrue(app.chatEntwurf.isEmpty)
        XCTAssertEqual(app.gedankenText, "Beispiel")
        XCTAssertEqual(app.startAbholen(), true)
        XCTAssertNil(app.startAbholen())
        app.chatEntwurf = "Zweiter Text"
        XCTAssertFalse(app.zumSortieren("Zweiter Text", gesprochen: false))
        XCTAssertEqual(app.gedankenText, "Beispiel")
        XCTAssertEqual(app.chatEntwurf, "Zweiter Text")
        XCTAssertEqual(leitung.nachrichten.count, 4)
    }

    @MainActor
    func testNachrichtUndAntwortOhneDoppelsenden() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        leitung.antworten = [#"{"ok":true,"grund":"ok","daten":{"beitrag":{"nr":1,"wer":"nutzer","text":"Probe","zeit":1},"antwort":{"nr":2,"wer":"nova","text":"OK","zeit":2},"ausgefuehrt":false}}"#]
        app.chatEntwurf = "Probe"
        XCTAssertFalse(app.senden("   ", gesprochen: false))
        XCTAssertTrue(app.senden("Probe", gesprochen: false))
        XCTAssertFalse(app.senden("Probe", gesprochen: false))
        for _ in 0..<100 {
            if app.unterwegs == nil { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertNil(app.unterwegs)
        XCTAssertNil(app.meldung)
        XCTAssertEqual(app.chatEntwurf, "")
        XCTAssertEqual(app.gespraech.beitraege.map(\.nr), [1, 2])
        XCTAssertEqual(leitung.nachrichten.count, 5)
    }

    @MainActor
    func testEntwurfOhneNetzUndBeiSperre() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        let lang = String(repeating: "Wort ", count: 2399) + "Ende!"
        app.chatEntwurf = lang
        app.gedankenText = "Eigener Entwurf"
        app.sperren()
        XCTAssertEqual(app.chatEntwurf, lang)
        XCTAssertEqual(app.gedankenText, "Eigener Entwurf")
        XCTAssertFalse(app.senden(lang + "!", gesprochen: true))
        XCTAssertTrue(leitung.nachrichten.isEmpty)
        XCTAssertFalse(app.senden(lang, gesprochen: true))
        await mitHausSchutz(app, leitung)
        XCTAssertFalse(app.senden(lang + "!", gesprochen: true))
        XCTAssertEqual(leitung.nachrichten.count, 4)
        XCTAssertTrue(app.senden(lang, gesprochen: true))
        for _ in 0..<100 {
            if app.unterwegs == nil { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertNil(app.unterwegs)
        XCTAssertNotNil(app.meldung)
        XCTAssertEqual(app.chatEntwurf, lang)
        XCTAssertEqual(app.gedankenText, "Eigener Entwurf")
    }

    @MainActor
    func testNeueEingabeBleibtStehen() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        leitung.antworten = [#"{"ok":true,"grund":"ok","daten":{"beitrag":{"nr":1,"wer":"nutzer","text":"Probe","zeit":1},"antwort":{"nr":2,"wer":"nova","text":"OK","zeit":2},"ausgefuehrt":false}}"#]
        app.chatEntwurf = "Probe"
        XCTAssertTrue(app.senden("Probe", gesprochen: true))
        app.chatEntwurf = "Schon weitergeschrieben"
        for _ in 0..<100 {
            if app.unterwegs == nil { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertNil(app.unterwegs)
        XCTAssertNil(app.meldung)
        XCTAssertEqual(app.chatEntwurf, "Schon weitergeschrieben")
    }

    @MainActor
    func testKeineAltenHauswerteNachAusfall() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        leitung.antworten = [#"{"ok":true,"grund":"ok","daten":{"messwerte":[{"art":"temperatur","name":"Probe","raum":"Test","wert":"20"}],"raeume":[],"hinweis":"","lampen_ohne_nachfrage":false}}"#, nil]
        await app.hausLaden()
        XCTAssertEqual(app.messungen.count, 1)
        XCTAssertNotNil(app.hausZeit)
        await app.hausLaden(leise: true)
        XCTAssertTrue(app.messungen.isEmpty)
        XCTAssertNil(app.hausZeit)
        XCTAssertNotNil(app.hausHinweis)
        XCTAssertEqual(leitung.nachrichten.count, 6)
    }

    @MainActor
    func testStandFehltNachVerlust() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        leitung.antworten = [#"{"ok":true,"grund":"ok","daten":{"projekte":[],"stand":{"aktualisiert":"17.12.2026 10:00","veraltet":false}}}"#, nil]
        await app.projekteLaden()
        XCTAssertEqual(app.gesamtstand?.vollstaendig, false)
        await app.projekteLaden()
        XCTAssertNil(app.gesamtstand)
        XCTAssertNil(app.projekte)
        XCTAssertNotNil(app.meldung)
    }

    @MainActor
    func testMitteilungenBrauchenBeleg() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        leitung.antworten = [nil, #"{"ok":true,"grund":"ok","daten":{}}"#]
        await app.pushAnmelden("Probe")
        XCTAssertTrue(app.pushStatus.contains("noch nicht bestätigt"))
        await app.pushAnmelden("Probe")
        XCTAssertTrue(app.pushStatus.contains("Eine Zustellung"))
        app.sperren()
        XCTAssertTrue(app.pushStatus.contains("offen"))
    }

    @MainActor
    func testAngenommenOhneAntwortNurLesenBisBeleg() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung, raumUhr: { Date(timeIntervalSince1970: 1000) })
        app.testPruefen = { _ in true }
        let offen = #"{"ok":true,"grund":"ok","daten":{"fragen":[],"auftraege":[{"nummer":"probe","pruefwert":"wert","laeuft_ab_in":300,"was":"Probe","warum":"","fertig_wenn":"","original":"Testauftrag","fassung":1,"bis":1300,"eingefuegt":false}],"abschluesse":[]}}"#
        let fertig = #"{"ok":true,"grund":"ok","daten":{"fragen":[],"auftraege":[],"abschluesse":[{"nummer":"probe","entscheidung":"ja"}]}}"#
        leitung.antworten = [anfang, basis, verlauf, offen, nil, verlauf, fertig]
        await app.anmelden()
        let karte = try XCTUnwrap(app.auftragskarte)
        await app.auftragBeantworten(karte, ja: true)
        XCTAssertTrue(app.auftragsliste.gesperrt(karte))
        await app.auftragBeantworten(karte, ja: true)
        XCTAssertEqual(leitung.nachrichten.count, 5)
        await app.auffrischen(automatisch: true)
        XCTAssertNil(app.auftragskarte)
        XCTAssertFalse(app.auftragsliste.wartet)
        XCTAssertTrue(app.auftragsliste.hinweis.contains("angekommen"))
        await app.auftragBeantworten(karte, ja: true)
        let arten = try leitung.nachrichten.dropFirst(4).map { nachricht -> String in
            let obj = try JSONSerialization.jsonObject(with: Data(nachricht.koerper.utf8)) as? [String: Any]
            return obj?["art"] as? String ?? ""
        }
        XCTAssertEqual(arten, ["auftrag_antwort", "verlauf_holen", "fragen_holen"])
    }

    @MainActor
    func testNurBestaetigteLeerung() async throws {
        let leitung = TestLeitung()
        let bindung = UUID().uuidString
        let app = Nova(simuliertMit: leitung, testbindung: bindung)
        XCTAssertEqual(app.abgleich, "Bereinigung ausstehend")
        await mitHausSchutz(app, leitung)
        leitung.antworten = [nil, #"{"ok":true,"grund":"ok","daten":{"gespeichert":true}}"#,
                             #"{"ok":true,"grund":"ok","daten":{"gespeichert":true,"geleert":true}}"#,
                             #"{"ok":true,"grund":"ok","daten":{"gespeichert":true,"geleert":true,"probe":"fremd"}}"#,
                             #"{"ok":true,"grund":"ok","daten":{"gespeichert":true,"geleert":false,"probe":"ECHO_PROBE"}}"#]
        for _ in 1...5 {
            await app.tagesblickSenden()
            XCTAssertEqual(app.abgleich, "Bereinigung ausstehend")
        }
        let zweiterStart = Nova(simuliertMit: TestLeitung(), testbindung: bindung)
        XCTAssertEqual(zweiterStart.abgleich, "Bereinigung ausstehend")
        leitung.antworten = [verlauf, fragen, #"{"ok":true,"grund":"ok","daten":{"gespeichert":true,"geleert":true,"probe":"ECHO_PROBE"}}"#]
        await app.netzZurueck()
        XCTAssertEqual(app.abgleich, "Serverübersicht geleert")
        let anzahl = leitung.nachrichten.count
        await app.tagesblickSenden()
        XCTAssertEqual(leitung.nachrichten.count, anzahl)
        let nachher = Nova(simuliertMit: TestLeitung(), testbindung: bindung)
        XCTAssertEqual(nachher.abgleich, "")
        let andere = Nova(simuliertMit: TestLeitung())
        XCTAssertEqual(andere.abgleich, "Bereinigung ausstehend")
        let pruefungen = leitung.nachrichten.compactMap {
            try? JSONDecoder().decode(Koerper<TagesblickSenden>.self, from: Data($0.koerper.utf8))
        }
        XCTAssertEqual(pruefungen.count, 6)
        XCTAssertEqual(Set(pruefungen.map { $0.inhalt.probe }).count, 6)
        await app.tagesblickSenden(manuell: true)
        XCTAssertEqual(app.abgleich, "Bereinigung ausstehend")
        XCTAssertEqual(Nova(simuliertMit: TestLeitung(), testbindung: bindung).abgleich, "Bereinigung ausstehend")
    }

    @MainActor
    func testAltbestandOhneFreigabemerkerUndFunkloch() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        leitung.antworten = [nil]
        await app.tagesblickSenden()
        XCTAssertEqual(app.abgleich, "Bereinigung ausstehend")
        leitung.antworten = [verlauf, fragen, #"{"ok":true,"grund":"ok","daten":{"gespeichert":true,"geleert":true,"probe":"ECHO_PROBE"}}"#]
        await app.netzZurueck()
        XCTAssertEqual(app.abgleich, "Serverübersicht geleert")
        for stelle in [4, 7] {
            let paket = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(leitung.nachrichten[stelle].koerper.utf8)) as? [String:Any])
            let inhalt = try XCTUnwrap(paket["inhalt"] as? [String:Any])
            XCTAssertEqual(Set(inhalt.keys), ["probe"])
            XCTAssertEqual((inhalt["probe"] as? String)?.count, 32)
        }
    }

    @MainActor
    func testNurDirekteAntwortHatSprachfreigabe() async throws {
        let l = TestLeitung()
        let n = Nova(simuliertMit: l)
        let start = basis.replacingOccurrences(of: #""kosten":0"#, with: #""kosten":0,"hausFest":true,"fortsetzen":true"#)
        let alt = #"{"ok":true,"grund":"ok","daten":{"beitraege":[{"nr":0,"wer":"nova","text":"Zwölf","zeit":1},{"nr":1,"wer":"nova","text":"ProbeKalender","zeit":1},{"nr":2,"wer":"nova","text":"ProbeListe","zeit":2,"vorgang":"vorher"}],"mehr":false}}"#
        l.antworten = [anfang,start,alt,fragen]
        await n.anmelden()
        XCTAssertEqual(n.gespraech.beitraege.count, 3)
        for b in n.gespraech.beitraege {
            XCTAssertFalse(n.darfCedarLesen(b))
            _ = await n.vorlesen(b.text)
        }
        XCTAssertEqual(l.nachrichten.count, 4)
        l.antworten = [#"{"ok":true,"grund":"ok","daten":{"beitrag":{"nr":3,"wer":"nutzer","text":"Rechne","zeit":3,"vorgang":"ECHO_CHAT"},"antwort":{"nr":4,"wer":"nova","text":"Zwölf","zeit":4,"vorgang":"ECHO_CHAT"},"ausgefuehrt":false}}"#]
        n.chatEntwurf = "Rechne"
        XCTAssertTrue(n.senden("Rechne", gesprochen: true))
        for _ in 0..<120 {
            if n.unterwegs == nil { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        let frisch = try XCTUnwrap(n.gespraech.beitraege.last)
        XCTAssertTrue(n.darfCedarLesen(frisch))
        XCTAssertEqual(frisch.text, "Zwölf")
        let frueher = try XCTUnwrap(n.gespraech.beitraege.first)
        XCTAssertEqual(frueher.text, frisch.text)
        _ = await n.vorlesen(frueher.text, antwort: frueher)
        XCTAssertEqual(l.nachrichten.count, 5)
        _ = await n.vorlesen(frisch.text, antwort: frisch)
        let roh = try XCTUnwrap(l.nachrichten.last)
        let paket = try JSONDecoder().decode(Koerper<VorleseWunsch>.self, from: Data(roh.koerper.utf8))
        XCTAssertEqual(paket.art, .basisVorlesen)
        XCTAssertEqual(paket.inhalt.text, "Zwölf")
        XCTAssertFalse(l.nachrichten.contains { $0.koerper.contains("ProbeListe") || $0.koerper.contains("ProbeKalender") })
        n.sperren()
        XCTAssertFalse(n.darfCedarLesen(frisch))
    }

    @MainActor
    func testKeineEntwarnungNachVerlorenerChatantwortUndNeuemStand() async throws {
        let l = TestLeitung()
        let nova = Nova(simuliertMit: l)
        await mitHausSchutz(nova, l)
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "Europe/Berlin")
        format.dateFormat = "dd.MM.yyyy HH:mm"
        let jetzt = try XCTUnwrap(format.date(from: "17.12.2026 10:00"))
        let leer = #"{"ok":true,"grund":"ok","daten":{"projekte":[],"stand":{"aktualisiert":"17.12.2026 10:00","veraltet":false,"fragen":{"zeit":"17.12. 09:59","anzahl":0,"liste":[]},"auftraege":{"anzahl":0,"liste":[]},"wartet":0,"karten":{"anzahl":0,"liste":[]},"gesundheit":{"zeit":"17.12. 09:00","stufe":"ok","auffaellig":[]}}}}"#
        l.antworten = [leer, nil, leer, nil]
        await nova.projekteLaden()
        let anfang = try XCTUnwrap(nova.gesamtstand)
        XCTAssertTrue(nova.keineOffenenVorgaenge(anfang, am: jetzt))
        XCTAssertFalse(nova.keineOffenenVorgaenge(anfang, am: jetzt.addingTimeInterval(7201)))
        nova.chatEntwurf = "Beispiel"
        XCTAssertTrue(nova.senden("Beispiel", gesprochen: false))
        for _ in 0..<120 where nova.unterwegs != nil {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(nova.chatUngeklaert)
        await nova.projekteLaden()
        let stand = try XCTUnwrap(nova.gesamtstand)
        XCTAssertTrue(stand.frisch(am: jetzt))
        XCTAssertEqual(nova.stand, .verbunden)
        XCTAssertFalse(nova.keineOffenenVorgaenge(stand, am: jetzt))
        nova.chatEntwurf = "Anderes Thema"
        XCTAssertFalse(nova.keineOffenenVorgaenge(stand, am: jetzt))
        await nova.projekteLaden()
        XCTAssertNil(nova.gesamtstand)
        XCTAssertFalse(nova.keineOffenenVorgaenge(stand, am: jetzt))
    }

    func testPruefzeitUnabhaengigVomStand() throws {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "Europe/Berlin")
        format.dateFormat = "dd.MM.yyyy HH:mm"
        let zeit = try XCTUnwrap(format.date(from: "01.01.2027 10:00"))
        func lesen(_ kurz: String) throws -> StandGesamt {
            let roh = #"{"aktualisiert":"01.01.2027 10:00","veraltet":false,"fragen":{"zeit":"01.01. 10:00","anzahl":0,"liste":[]},"auftraege":{"anzahl":0,"liste":[]},"wartet":0,"karten":{"anzahl":0,"liste":[]},"gesundheit":{"zeit":"\#(kurz)","stufe":"ok","auffaellig":[]}}"#
            return try JSONDecoder().decode(StandGesamt.self, from: Data(roh.utf8))
        }
        let grenze = try lesen("30.12. 22:00")
        XCTAssertTrue(grenze.ohneBefund(am: zeit))
        XCTAssertTrue(grenze.frisch(am: zeit.addingTimeInterval(60)))
        XCTAssertFalse(grenze.ohneBefund(am: zeit.addingTimeInterval(60)))
        XCTAssertTrue(try lesen("31.12. 23:59").ohneBefund(am: zeit))
        for alt in ["30.12. 21:59", "01.01. 10:01", "30.02. 10:00", "", "Heute"] {
            XCTAssertFalse(try lesen(alt).ohneBefund(am: zeit))
        }
    }

    func testStandUnbekanntAltOderOffen() throws {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier:"Europe/Berlin")
        format.dateFormat = "dd.MM.yyyy HH:mm"
        let zeit = try XCTUnwrap(format.date(from: "17.12.2026 10:00"))
        let roh = #"{"aktualisiert":"17.12.2026 10:00","veraltet":false,"fragen":{"zeit":"Heute","anzahl":0,"liste":[]},"auftraege":{"anzahl":0,"liste":[]},"wartet":0,"karten":{"anzahl":0,"liste":[]},"gesundheit":{"zeit":"Heute","stufe":"ok","auffaellig":[]}}"#
        func lesen(_ s: String) throws -> StandGesamt { try JSONDecoder().decode(StandGesamt.self, from: Data(s.utf8)) }
        let stand = try lesen(roh)
        XCTAssertTrue(stand.frisch(am: zeit))
        XCTAssertTrue(stand.ohneOffeneEintraege)
        XCTAssertFalse(stand.frisch(am: zeit.addingTimeInterval(7201)))
        XCTAssertFalse(stand.frisch(am: zeit.addingTimeInterval(-601)))
        XCTAssertFalse(try lesen(roh.replacingOccurrences(of: "false", with: "true")).frisch(am: zeit))
        XCTAssertFalse(try lesen(roh.replacingOccurrences(of: "ok", with: "unbekannt")).vollstaendig)
        for feld in ["fragen", "gesundheit", "auftraege", "karten", "wartet"] {
            XCTAssertFalse(try lesen(roh.replacingOccurrences(of: feld, with:"fehlt")).ohneOffeneEintraege)
        }
        XCTAssertFalse(try lesen(roh.replacingOccurrences(of: #""wartet":0"#, with:#""wartet":1"#)).ohneOffeneEintraege)
    }

    @MainActor
    func testFreigabeUndAblehnungGetrennt() async throws {
        let frage = Frage(kennung: "", text: "Probe", empfehlung: "", stufe: .faceId,
                          pruefwert: "", laeuft_ab_in: 60)
        for ja in [true, false] {
            let leitung = TestLeitung()
            let app = Nova(simuliertMit: leitung)
            leitung.antworten = [alt, alt]
            await app.beantworten(frage, ja: ja)
            XCTAssertEqual(leitung.nachrichten.count, 1)
            await app.beantworten(frage, ja: ja)
            XCTAssertEqual(leitung.nachrichten.count, 1)
            let erste = try XCTUnwrap(leitung.nachrichten.first)
            let daten = try JSONDecoder().decode(Koerper<FrageAntwort>.self, from: Data(erste.koerper.utf8))
            XCTAssertEqual(daten.inhalt.entscheidung, ja ? "ja" : "nein")
            XCTAssertEqual(daten.schluessel, ja ? .freigabe : .geraet)
        }
    }
}
#endif
