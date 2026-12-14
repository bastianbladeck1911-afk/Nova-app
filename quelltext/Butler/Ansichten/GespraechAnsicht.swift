// Startseite (Auftrag 023): schlicht wie gewünscht. Oben der Menüknopf, in der Mitte Gruß und Gespräch,
// unten die Chatzeile mit Mikrofon. Antworten gibt es noch nicht, und die Seite sagt das.
// Das Gespräch lebt nur, solange die App offen ist. Es wird nicht gespeichert und nicht gesendet.
import SwiftUI

struct GespraechAnsicht: View {
    let menueOeffnen: () -> Void

    @Environment(\.colorScheme) private var schema
    @State private var gespraech = Gespraech()
    @FocusState private var tippt: Bool

    private static let ende = "ende"
    private var farbe: Tiefblau { .fuer(schema) }

    var body: some View {
        ScrollViewReader { rolle in
            ScrollView {
                VStack(alignment: .leading, spacing: Mass.abstand) {
                    gruss
                    ForEach(gespraech.beitraege) { beitrag in
                        zeile(beitrag)
                    }
                    if !gespraech.beitraege.isEmpty {
                        Text("Nicht gesendet: Nova ist noch nicht verbunden. Der Text bleibt nur hier und verschwindet, wenn du die App schließt.")
                            .font(.footnote)
                            .foregroundStyle(farbe.tinte2)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .padding(.leading, 48)
                            .id(GespraechAnsicht.ende)
                    }
                }
                .padding(.horizontal, Mass.rand)
                .padding(.top, 24)
                .padding(.bottom, Mass.abstand)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: gespraech.beitraege.count) { _, _ in
                withAnimation(.novaHerein) {
                    rolle.scrollTo(GespraechAnsicht.ende, anchor: .bottom)
                }
            }
        }
        .background(TiefblauGrund())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Chatzeile(tippt: $tippt) { text in
                gespraech.aufnehmen(text)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    tippt = false
                    menueOeffnen()
                } label: {
                    Image(systemName: "line.3.horizontal")
                }
                .accessibilityLabel("Menü öffnen")
            }
            ToolbarItem(placement: .principal) {
                Text("N.O.V.A.")
                    .font(.subheadline.weight(.medium))
                    .tracking(5.1)
                    .foregroundStyle(farbe.tinte2)
                    .accessibilityLabel("Nova")
            }
        }
    }

    private var gruss: some View {
        let jetzt = Date()
        let stunde = Calendar.current.component(.hour, from: jetzt)
        let datum = jetzt.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "de_DE")))
        return VStack(alignment: .leading, spacing: 6) {
            Text(Tageszeit.gruss(stunde: stunde))
                .font(.largeTitle)
                .foregroundStyle(farbe.tinte)
            Text(datum)
                .font(.title3)
                .foregroundStyle(farbe.tinte2)
            if gespraech.beitraege.isEmpty {
                Text("Schreib oder sprich. Antworten kann Nova noch nicht: Die Verbindung nach Hause kommt später.")
                    .font(.body)
                    .foregroundStyle(farbe.tinte2)
                    .padding(.top, 18)
            }
        }
        .padding(.bottom, 8)
    }

    /// Ein eigener Beitrag: rechts, auf fester Fläche (kein Glas im Inhalt).
    private func zeile(_ beitrag: Beitrag) -> some View {
        Text(beitrag.text)
            .font(.body)
            .foregroundStyle(farbe.tinte)
            .textSelection(.enabled)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(farbe.flaeche))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, 48)
    }
}
