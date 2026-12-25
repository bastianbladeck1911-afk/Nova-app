import LocalAuthentication

/// Nur im Arbeitsspeicher. iOS authentifiziert bei der Anmeldung den Freigabeschlüssel.
/// Nach der Serverbestätigung darf ausschließlich die Haussteuerung diesen Kontext
/// wiederverwenden. Jeder Schaltwunsch erhält weiterhin seine eigene Signatur.
final class HausAnmeldung {
    enum Fehler: Error { case gesperrt }

    private var kontext: LAContext?
    private var geraet: String?
    private var sitzung: String?

    func fuerNachricht(_ art: NachrichtArt, mit schluessel: SchluesselArt,
                       geraet: String, sitzung: String?) throws -> LAContext? {
        switch art {
        case .basisStart:
            guard schluessel == .freigabe, kontext == nil, sitzung == nil else { throw Fehler.gesperrt }
            let neu = LAContext()
            kontext = neu
            self.geraet = geraet
            return neu
        case .hausSchalten:
            guard schluessel == .freigabe, let kontext, kontext.interactionNotAllowed,
                  self.geraet == geraet, let sitzung, self.sitzung == sitzung else {
                throw Fehler.gesperrt
            }
            return kontext
        default:
            // Für Browser, Konten, Rückfragen und andere Freigaben gilt der bisherige Weg.
            return nil
        }
    }

    func bestaetigen(geraet: String, sitzung: String) throws {
        guard let kontext, self.geraet == geraet, self.sitzung == nil, !sitzung.isEmpty else {
            throw Fehler.gesperrt
        }
        // Gilt die biometrische Anmeldung nicht mehr, stoppt iOS den Vorgang ohne Dialog.
        kontext.interactionNotAllowed = true
        self.sitzung = sitzung
    }

    func beenden() {
        kontext?.invalidate()
        kontext = nil
        geraet = nil
        sitzung = nil
    }

    deinit { kontext?.invalidate() }
}
