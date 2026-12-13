// Probe-Bildschirm des ersten Baus (Auftrag 016, Paket A2). ENTWURF, nie übersetzt. Gestaltung: Designer, 12.12.2026.
// Zweck: Der Probe-Bau zeigt nur diesen einen Bildschirm und sagt ehrlich, dass er noch nichts kann.
// Kein Knopf, kein Feld, kein Verweis, kein Netz, keine Bewegung. Liest nur die eigene Versionsnummer aus dem App-Paket.
// Bild „NovaMarke“: dieselbe Datei wie das App-Symbol; getauscht wird mit bauablauf/symbol_setzen.py.
import SwiftUI

/// Wortlaut: Vorschlag aus dem Auftrag (der Texter hat ihn noch nicht abgestimmt). Nur hier ändern; ein Test hält ihn fest.
enum ProbeText {
    static let name = "N.O.V.A."
    static let titel = "Probe-Bau"
    static let satz = "Diese Version kann noch nichts. Sie zeigt nur, dass der Weg auf dein iPhone klappt."
}

private extension Color {
    init(hex: UInt32, deckung: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: deckung)
    }
}

/// Farben aus der Liste „Tiefblau“ (arbeit/probebilder/a2/tiefblau-farben.css). Keine anderen Werte.
private struct Tiefblau {
    let grund1, grund2, grund3, tinte, tinte2, tinte3, schatten, kante: Color
    static let dunkel = Tiefblau(grund1: Color(hex: 0x05122B), grund2: Color(hex: 0x020818), grund3: Color(hex: 0x000000),
                                 tinte: Color(hex: 0xEEF0F3), tinte2: Color(hex: 0xA3ACBA), tinte3: Color(hex: 0x7A8496),
                                 schatten: Color(hex: 0x010205, deckung: 0.55),
                                 kante: Color(hex: 0xEEF0F3, deckung: 0.16))   // glas-kante 16 %: Lichtkante um das Symbol
    static let hell = Tiefblau(grund1: Color(hex: 0xF5F8FC), grund2: Color(hex: 0xE9EEF5), grund3: Color(hex: 0xD9E1EC),
                               tinte: Color(hex: 0x0E1D33), tinte2: Color(hex: 0x4A5669), tinte3: Color(hex: 0x55617A),
                               schatten: Color(hex: 0x0E1D33, deckung: 0.10),
                               kante: Color(hex: 0x0E1D33, deckung: 0.10))     // linie
}

struct ProbeAnsicht: View {
    @Environment(\.colorScheme) private var schema
    private var farbe: Tiefblau { schema == .dark ? .dunkel : .hell }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let nummer = info?["CFBundleShortVersionString"] as? String ?? "–"
        let bau = info?["CFBundleVersion"] as? String ?? "–"
        return "Version \(nummer) (\(bau))"
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Grund: Verlauf von der Mitte (40 % Höhe) zum Rand, keine Farbfläche
                RadialGradient(stops: [.init(color: farbe.grund1, location: 0),
                                       .init(color: farbe.grund2, location: 0.58),
                                       .init(color: farbe.grund3, location: 1)],
                               center: UnitPoint(x: 0.5, y: 0.4), startRadius: 0,
                               endRadius: max(geo.size.width, geo.size.height) * 0.8)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    Image("NovaMarke")
                        .resizable().interpolation(.high)
                        .frame(width: 88, height: 88)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .background(RoundedRectangle(cornerRadius: 21, style: .continuous)   // 1 pt Kante außen
                            .fill(farbe.kante).padding(-1))
                        .shadow(color: farbe.schatten, radius: 16, x: 0, y: 12)
                        .accessibilityHidden(true)
                        .padding(.bottom, 36)
                    Text(ProbeText.name)
                        .font(.subheadline.weight(.medium))          // 15 pt
                        .tracking(5.1)                               // 0,34 em, wie die Marke am Monitor
                        .foregroundStyle(farbe.tinte2)
                        .padding(.bottom, 14)
                    Text(ProbeText.titel)
                        .font(.largeTitle.weight(.semibold))         // 34 pt
                        .tracking(-0.4)
                        .foregroundStyle(farbe.tinte)
                        .padding(.bottom, 16)
                    Text(ProbeText.satz)
                        .font(.body)                                 // 17 pt, Zeile 24
                        .lineSpacing(2)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(farbe.tinte2)
                        .frame(maxWidth: 300)
                }
                .padding(.horizontal, 40)
                .offset(y: -geo.size.height * 0.05)                  // Block optisch etwas über der Mitte (45 %)
                .accessibilityElement(children: .combine)
            }
            .overlay(alignment: .bottom) {
                Text(version)
                    .font(.footnote)                                 // 13 pt
                    .monospacedDigit()
                    .foregroundStyle(farbe.tinte3)
                    .padding(.bottom, 16)                            // 16 pt über dem Startbalken
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)          // große Schrift ja, aber ohne Überlauf
    }
}

#Preview("Dunkel") { ProbeAnsicht().preferredColorScheme(.dark) }
#Preview("Hell") { ProbeAnsicht().preferredColorScheme(.light) }
