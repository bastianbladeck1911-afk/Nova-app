// Einstieg der App (Auftrag 023: erste echte Funktionen).
// Diese Fassung bleibt ganz auf dem iPhone: Sie verbindet sich mit niemandem und sendet nichts.
// Sie fragt beim Start nach keiner Erlaubnis; gefragt wird erst, wenn der Nutzer eine Funktion antippt.
// Die Bildschirme und Dienste aus Auftrag 006 (Ansichten/Ansichten.swift, Dienste/) liegen weiter im Ordner,
// werden aber nicht mitgebaut (quelltext/project.yml, „excludes“). Sie kommen mit der Verbindung nach Hause zurück.
import SwiftUI

@main
struct ButlerApp: App {
    var body: some Scene {
        WindowGroup {
            WurzelAnsicht()
        }
    }
}
