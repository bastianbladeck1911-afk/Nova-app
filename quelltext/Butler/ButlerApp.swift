// Einstieg der App (Auftrag 006; Auftrag 016: Probe-Bau). ENTWURF, ungebaut.
// Der Probe-Bau zeigt nur den Probe-Bildschirm. Er legt keinen Butler an, liest keinen Schlüssel und redet mit niemandem.
// Die vier Bildschirme aus Auftrag 006 (Ansichten.swift) und die Dienste liegen weiter im Ordner, werden im Probe-Bau
// aber nicht mitgebaut (quelltext/project.yml, „excludes“). Sie kommen mit dem ersten echten Bau zurück.
import SwiftUI

@main
struct ButlerApp: App {
    var body: some Scene {
        WindowGroup {
            ProbeAnsicht()
        }
    }
}
