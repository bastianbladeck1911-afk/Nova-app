import SwiftUI
import WebKit
import AVFoundation

/// Lichterdorf (Auftrag 043, Bauphase P4): App-Hülle um das fest eingebaute Spiel (Quellen/index.html).
/// Kein Netz für das Spiel, keine Fremdbibliothek, keine Datenerfassung.
@main
struct LichterdorfApp: App {
    @StateObject private var bruecke = Bruecke()

    init() {
        // Spieltöne: mischen sich mit anderer Musik und schweigen, wenn der Stummschalter an ist
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
    }

    var body: some Scene {
        WindowGroup {
            Hauptansicht(bruecke: bruecke)
        }
    }
}

/// Vollbild-Spiel; meldet Hintergrund und Vordergrund an das Spiel weiter.
struct Hauptansicht: View {
    let bruecke: Bruecke
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Spielfeld(bruecke: bruecke)
            .ignoresSafeArea() // Ränder (Notch, Home-Balken) regelt die Seite selbst über env(safe-area-inset-*)
            .background(Color(red: 10 / 255, green: 16 / 255, blue: 38 / 255).ignoresSafeArea())
            .preferredColorScheme(.dark) // helle Statusleiste auf dem Nachthimmel
            .onChange(of: phase) { _, neu in
                switch neu {
                case .background: bruecke.zustandMelden(hintergrund: true)
                case .active: bruecke.zustandMelden(hintergrund: false)
                default: break
                }
            }
    }
}

/// Zeigt das Spiel in einem WKWebView. Kein Netz: Es wird nur die Datei aus dem App-Paket geladen.
struct Spielfeld: UIViewRepresentable {
    let bruecke: Bruecke

    func makeUIView(context: Context) -> WKWebView {
        bruecke.ansichtBauen()
    }

    func updateUIView(_ ansicht: WKWebView, context: Context) {}
}
