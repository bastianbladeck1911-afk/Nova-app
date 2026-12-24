import XCTest

// Wirklicher Wurzelweg. Nur synthetische Leitung und deterministische Entscheidung der Simulator-Testnaht;
// weder echtes Face ID noch gekoppelte Hardware werden vorgetäuscht oder als bestanden behauptet.
final class UmstellungBedienungTests: XCTestCase {
    private let app = XCUIApplication()
    private let titel = "Frühere Auftragskarten sind verfallen"
    private let unklar = "Umstellung nicht prüfbar"

    @MainActor private func element(_ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: name).firstMatch
    }
    @MainActor private func starten(_ phase: String) {
        app.launchArguments = [phase, "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 45))
    }
    @MainActor private func online(_ phase: String) {
        starten(phase)
        // Der reguläre App-Start meldet sich an. Erst die echte Gesprächsansicht zählt.
        XCTAssertTrue(element("menue-oeffnen").waitForExistence(timeout: 45))
    }
    @MainActor private func offline(_ phase: String) -> XCUIElement {
        starten(phase)
        let lokal = app.buttons["Lokale Aufgaben mit Face ID öffnen"]
        XCTAssertTrue(lokal.waitForExistence(timeout: 45))
        return lokal
    }
    @MainActor private func schliessen() {
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15))
    }
    @MainActor private func keinHinweis(_ wo: String) {
        for name in ["umstellungshinweis", "umstellungshinweis-lokal", "umstellungshinweis-lokal-text", "umstellung-verstanden"] {
            XCTAssertFalse(element(name).exists, wo + ": " + name)
        }
        XCTAssertFalse(app.staticTexts[titel].exists, wo)
        XCTAssertFalse(app.staticTexts[unklar].exists, wo)
    }
    @MainActor private func lokalOeffnen(_ lokal: XCUIElement) {
        lokal.tap()
        XCTAssertTrue(app.navigationBars["Meine Aufgaben"].waitForExistence(timeout: 45), "Echte Wurzel nach der fiktiven lokalen Prüfung")
    }
    @MainActor private func hinrollen(_ ziel: XCUIElement, hoch: Bool = true) -> Bool {
        for _ in 0..<8 {
            if ziel.exists && ziel.isHittable { return true }
            if hoch { app.swipeUp() } else { app.swipeDown() }
        }
        return ziel.exists && ziel.isHittable
    }
    @MainActor private func onlineKarte(_ erwartet: String) {
        let zeile = app.staticTexts[erwartet]
        if !zeile.exists { _ = hinrollen(zeile, hoch: false) }
        XCTAssertTrue(zeile.waitForExistence(timeout: 30))
    }
    @MainActor private func lokalesVerstanden() {
        let weg = app.buttons.matching(identifier: "umstellung-verstanden").firstMatch
        // Nach dem Scrollen kann der Knopf noch teilweise unter der Titelleiste liegen.
        // Die echte Schaltfläche in den sichtbaren Bereich bringen und genau einmal betätigen.
        XCTAssertTrue(hinrollen(weg, hoch: false) || hinrollen(weg))
        let fenster = app.windows.firstMatch.frame
        if weg.frame.minY < fenster.minY + 120 {
            app.swipeDown()
        } else if weg.frame.maxY > fenster.maxY - 38 {
            app.swipeUp()
        }
        XCTAssertTrue(weg.wait(for: \.isHittable, toEqual: true, timeout: 15))
        weg.tap()
        XCTAssertTrue(weg.waitForNonExistence(timeout: 20), "Lokale Bestätigung nach einem Tippen")
        keinHinweis("verstanden")
    }

    // R10-R12: echte Prozesse, richtiger Wurzelpfad, Ablehnung, lokaler Zugriff, einmalige Bestätigung und erneuter Abruf.
    @MainActor func testNeustartInGetrenntenProzessen() throws {
        continueAfterFailure = false
        online("-umstellprobe-erst")
        onlineKarte(titel)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@", "Ob eine offen war, ist nicht bekannt")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@", "00AA-11BB-22CC-33DD")).firstMatch.exists)
        XCTAssertFalse(app.buttons["Ja"].exists)
        XCTAssertFalse(app.buttons["Nein"].exists)
        schliessen()

        let abgelehnt = offline("-umstellprobe-offline-ablehnung")
        keinHinweis("gesperrt vor der fiktiven Prüfung")
        abgelehnt.tap()
        let unbefugt = XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == true"), object:app.navigationBars["Meine Aufgaben"])
        XCTAssertEqual(XCTWaiter.wait(for:[unbefugt], timeout:3), .timedOut, "Die fiktive Ablehnung darf nicht später öffnen")
        XCTAssertTrue(abgelehnt.waitForExistence(timeout: 15))
        XCTAssertFalse(app.navigationBars["Meine Aufgaben"].exists)
        keinHinweis("fiktive Gesichtsprüfung abgelehnt")
        schliessen()

        let lokal = offline("-umstellprobe-offline")
        keinHinweis("Offline-Kaltstart gesperrt")
        lokalOeffnen(lokal)
        XCTAssertTrue(element("umstellungshinweis-lokal").waitForExistence(timeout: 20))
        XCTAssertTrue(element("umstellungshinweis-lokal-text").label.contains("Nova sendet beim Wechsel nichts erneut"))
        XCTAssertFalse(app.buttons["Auftragsstand prüfen"].exists)
        let aufgabe = app.buttons["Blumen gießen abhaken"]
        let sperren = app.buttons["Sperren und zurück"]
        XCTAssertTrue(hinrollen(aufgabe), "Die Aufgabe bleibt erreichbar")
        XCTAssertTrue(hinrollen(sperren), "Die Liste bleibt bis zum Ende zugänglich")
        XCTAssertTrue(hinrollen(element("umstellung-verstanden"), hoch:false))
        lokalesVerstanden()
        XCTAssertTrue(hinrollen(aufgabe, hoch:false) || hinrollen(aufgabe))
        schliessen()

        online("-umstellprobe-nachher")
        let anzeigen = element("kompass-karten-oeffnen")
        XCTAssertTrue(anzeigen.waitForExistence(timeout: 30))
        XCTAssertTrue(hinrollen(anzeigen))
        anzeigen.tap()
        // Die echte Fragenansicht ist der Nachweis, dass der gleichzeitige Vermerk tatsächlich verarbeitet wurde.
        let frisch = app.staticTexts.matching(identifier:"kartenfrage").matching(NSPredicate(format:"label == %@", "Prüfabruf angekommen")).firstMatch
        XCTAssertTrue(frisch.waitForExistence(timeout:30))
        keinHinweis("Neustart und gleiche Servermeldung")
        schliessen()
    }

    // Fables Linux-Multi-Prozess-Fall als echter Simulator-UI-Ablauf: beschädigte Bytes werden an JEDER Prozessgrenze
    // im fiktiven App-Container geprüft. Fehlendes/ungültiges Feld darf nicht entwarnen oder die Datei neu schreiben.
    @MainActor func testBeschaedigterStandInGetrenntenProzessen() throws {
        continueAfterFailure = false
        for phase in ["-umstellprobe-schaden1", "-umstellprobe-schaden2"] {
            online(phase)
            onlineKarte(unklar)
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@", "gemerkte Stand zu einer Umstellung von Nova ist beschädigt")).firstMatch.exists)
            XCTAssertFalse(element("umstellung-verstanden").exists)
            schliessen()
        }
        online("-umstellprobe-schaden3")
        onlineKarte(titel)
        let verstanden = app.buttons.matching(identifier:"umstellung-verstanden").firstMatch
        // Die echte SwiftUI-Liste kann die Schaltfläche unterhalb des sichtbaren Ausschnitts zeichnen.
        XCTAssertTrue(hinrollen(verstanden) || hinrollen(verstanden, hoch:false), "R12-UI-REPAIRED-BUTTON")
        XCTAssertTrue(verstanden.wait(for: \.isHittable, toEqual:true, timeout:20), "R12-UI-REPAIRED-BUTTON")
        schliessen()
        let lokal = offline("-umstellprobe-schaden4")
        keinHinweis("reparierter Stand noch gesperrt")
        lokalOeffnen(lokal)
        XCTAssertTrue(element("umstellungshinweis-lokal").waitForExistence(timeout: 20))
        lokalesVerstanden()
        schliessen()
    }

    @MainActor func testTrennenInGetrenntenProzessen() throws {
        continueAfterFailure = false
        online("-umstellprobe-trennen1")
        onlineKarte(titel)
        schliessen()
        _ = offline("-umstellprobe-trennen2")
        keinHinweis("vor bewusstem Trennen")
        let trennen = app.buttons["Gerät neu verbinden"]
        XCTAssertTrue(trennen.waitForExistence(timeout: 20)); trennen.tap()
        let ja = app.buttons["Ja, Verbindung auf diesem Gerät entfernen"]
        XCTAssertTrue(ja.waitForExistence(timeout: 20)); ja.tap()
        XCTAssertTrue(element("menue-oeffnen").waitForExistence(timeout: 45))
        keinHinweis("getrennt")
        schliessen()
        // Im Start-Helfer sind Abwesenheit des getrennten und Bestand des fremden fiktiven Vermerks Pflicht.
        // Die nächste Kopplung ist ausdrücklich eine fiktive Modell-Kopplung, keine echte Registrierung.
        online("-umstellprobe-trennen3")
        onlineKarte(titel)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@", "Nach der Uhr dieses iPhones wurde es erst danach verbunden")).firstMatch.exists)
        schliessen()
    }

    // Negative Laufzeitprobe: der Hintergrund sperrt die echte Wurzel und zeigt danach ohne lokale Prüfung nichts.
    @MainActor func testHintergrundSperrtUndZeigtNichts() throws {
        continueAfterFailure = false
        online("-umstellprobe-erst")
        onlineKarte(titel)
        schliessen()
        lokalOeffnen(offline("-umstellprobe-offline"))
        XCTAssertTrue(element("umstellungshinweis-lokal").waitForExistence(timeout: 20))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for:.runningBackground, timeout:15) || app.state == .runningBackgroundSuspended)
        app.activate()
        XCTAssertTrue(app.wait(for:.runningForeground, timeout:15))
        XCTAssertTrue(app.navigationBars["Meine Aufgaben"].waitForNonExistence(timeout:20))
        keinHinweis("nach Hintergrund und Sperre")
        // Die lokale Prüfung muss erneut ausgelöst werden. Die frühere Bestätigung wurde nicht verändert.
        let erneut = app.buttons["Lokale Aufgaben mit Face ID öffnen"]
        XCTAssertTrue(erneut.waitForExistence(timeout:45))
        lokalOeffnen(erneut)
        XCTAssertTrue(element("umstellungshinweis-lokal").waitForExistence(timeout:20))
        schliessen()
    }
}
