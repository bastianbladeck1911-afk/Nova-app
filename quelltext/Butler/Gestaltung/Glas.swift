// Glasflächen der App (Auftrag 023). Ab iOS 26 nimmt die App das echte Liquid Glass des iPhones.
// Auf älteren iPhones zeichnet sie dieselbe Fläche selbst: Tönung, Lichtkante, Schatten, mit Unschärfe dahinter.
// Regel aus dem Grundgerüst: Glas nur für Bedienflächen und Kacheln, nie Glas auf Glas.
import SwiftUI

struct Glas<Umriss: Shape>: ViewModifier {
    let form: Umriss
    /// Bedienbares Glas (Knöpfe) antwortet ab iOS 26 sichtbar auf den Finger.
    var bedienbar = false
    @Environment(\.colorScheme) private var schema

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(Glass.regular.interactive(bedienbar), in: form)
        } else {
            content.background(ersatz)
        }
    }

    private var ersatz: some View {
        let farbe = Tiefblau.fuer(schema)
        return form
            .fill(.ultraThinMaterial)
            .overlay(form.fill(LinearGradient(colors: [farbe.glas1, farbe.glas2], startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(form.stroke(farbe.kante, lineWidth: 1))
            .shadow(color: farbe.schatten.opacity(0.5), radius: 12, x: 0, y: 6)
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
