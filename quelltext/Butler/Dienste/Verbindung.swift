// Der Weg zum Butler (Auftrag 006). ENTWURF, ungebaut.
// In diesem Gerüst gibt es keine Adresse und keinen Zugriff auf das Netz. Die echte Verbindung kommt erst in Teil 2,
// nach der Absicherung, und nur über das Anmelden mit dem einmaligen Code.
import Foundation

protocol Verbindung {
    func sende(_ nachricht: Nachricht) async throws -> Data
}

/// Übungs-Verbindung: antwortet immer mit einer festen Ablehnung. Sie redet mit niemandem.
struct UebungsVerbindung: Verbindung {
    func sende(_ nachricht: Nachricht) async throws -> Data {
        Data(#"{"ok":false,"grund":"unbekanntes_geraet","daten":{}}"#.utf8)
    }
}
