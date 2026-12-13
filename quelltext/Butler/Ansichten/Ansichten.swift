// Die vier Bildschirme als Platzhalter (Auftrag 006). ENTWURF, ungebaut. Aussehen und Texte: Paket P1.
import SwiftUI

struct StartAnsicht: View {
    @EnvironmentObject var butler: Butler
    var body: some View {
        List(butler.bericht?.zeilen ?? ["Noch nicht verbunden."], id: \.self) { Text($0) }
            .task { try? await butler.berichtHolen() }
    }
}

struct SprechenAnsicht: View {
    @EnvironmentObject var butler: Butler
    @State private var text = ""
    var body: some View {
        VStack {
            TextField("Was soll ich tun?", text: $text)
            Button("Senden") { Task { try? await butler.auftrag(text, gesprochen: false); text = "" } }
            Button("Butler nach vorne holen") { Task { try? await butler.nachVorne() } }
        }
        .padding()
    }
}

struct FreigabeAnsicht: View {
    @EnvironmentObject var butler: Butler
    var body: some View {
        List(butler.freigaben) { eintrag in
            VStack(alignment: .leading) {
                Text("Willst du das wirklich bestätigen?")
                Text(eintrag.was)      // nur Text; nichts daraus wird ausgeführt
                HStack {
                    Button("Ja") { Task { try? await butler.antworten(eintrag, ja: true) } }
                    Button("Nein") { Task { try? await butler.antworten(eintrag, ja: false) } }
                }
                .buttonStyle(.bordered)
            }
        }
        .task { try? await butler.freigabenHolen() }
    }
}

struct VerbindenAnsicht: View {
    @EnvironmentObject var butler: Butler
    @State private var code = ""
    var body: some View {
        VStack {
            Text("Gib den Code ein, den der Butler am Mini-PC zeigt.")
            TextField("Code", text: $code)
            Button("Verbinden") { Task { try? await butler.anmelden(code: code) } }
        }
        .padding()
    }
}
