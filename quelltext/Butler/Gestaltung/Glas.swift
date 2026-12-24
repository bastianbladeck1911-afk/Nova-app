// Ruhige, deckende Karten halten auch lange Texte und Fehlermeldungen lesbar.
import SwiftUI

struct Glas<Umriss: Shape>: ViewModifier {
    let form: Umriss
    var bedienbar = false
    @Environment(\.colorScheme) private var schema

    func body(content: Content) -> some View {
        let farbe = Tiefblau.fuer(schema)
        content.background {
            form.fill(farbe.flaeche)
                .overlay(form.stroke(farbe.tinte.opacity(bedienbar ? 0.22 : 0.12), lineWidth: 1))
                .shadow(color: farbe.schatten, radius: 8, y: 3)
        }
    }
}

extension View {
    /// Glas mit runden Ecken (Kacheln, Chatzeile).
    func glas(ecke: CGFloat = Mass.eckeGlas, bedienbar: Bool = false) -> some View {
        modifier(Glas(form: RoundedRectangle(cornerRadius: ecke, style: .continuous), bedienbar: bedienbar))
    }

    /// Rundes Glas (Knöpfe).
    func glasRund(bedienbar: Bool = true) -> some View {
        modifier(Glas(form: Circle(), bedienbar: bedienbar))
    }
}
