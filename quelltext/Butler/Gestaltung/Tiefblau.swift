// Gemeinsame Kompass-Palette für helle und dunkle Systemdarstellung.
import SwiftUI


extension Color {
    init(hex: UInt32, deckung: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: deckung)
    }
}

struct Tiefblau {
    let grund1, grund2, grund3: Color     // Verlauf Mitte → Rand
    let tinte, tinte2, tinte3: Color      // Text, Nebentext, gedimmt
    let flaeche: Color                    // feste Fläche für Inhalt (Listen, eigene Beiträge)
    let glas1, glas2, kante: Color        // Glas ohne Liquid Glass (ältere iPhones)
    let schatten, linie: Color
    let akzent: Color                     // nur „gleich dran“, immer mit Form
    let aktion, aufAktion: Color          // Hauptknopf: Fläche in Tinte, dunkle Schrift

    static let dunkel = Tiefblau(
        grund1: Color(hex: 0x13383D), grund2: Color(hex: 0x0B272D), grund3: Color(hex: 0x081F24),
        tinte: Color(hex: 0xFFFCF2), tinte2: Color(hex: 0xD4DEDA), tinte3: Color(hex: 0xA1B9B8),
        flaeche: Color(hex: 0x1B4245),
        glas1: Color(hex: 0xFFFCF2, deckung: 0.09), glas2: Color(hex: 0xFFFCF2, deckung: 0.03),
        kante: Color(hex: 0xFFFCF2, deckung: 0.16),
        schatten: Color(hex: 0x081F24, deckung: 0.55), linie: Color(hex: 0xFFFCF2, deckung: 0.10),
        akzent: Color(hex: 0xFFD29E), aktion: Color(hex: 0xFFFCF2), aufAktion: Color(hex: 0x0B272D))

    static let hell = Tiefblau(
        grund1: Color(hex: 0xFFFCF2), grund2: Color(hex: 0xFBF8EF), grund3: Color(hex: 0xF2EDDF),
        tinte: Color(hex: 0x10383B), tinte2: Color(hex: 0x466061), tinte3: Color(hex: 0x506867),
        flaeche: Color(hex: 0xFFFCF2),
        glas1: Color(hex: 0xFFFFFF, deckung: 0.62), glas2: Color(hex: 0xFFFFFF, deckung: 0.38),
        kante: Color(hex: 0xFFFFFF, deckung: 0.9),
        schatten: Color(hex: 0x10383B, deckung: 0.10), linie: Color(hex: 0x10383B, deckung: 0.10),
        akzent: Color(hex: 0xAA4826), aktion: Color(hex: 0x10383B), aufAktion: Color(hex: 0xFFFCF2))

    static func fuer(_ schema: ColorScheme) -> Tiefblau { schema == .dark ? .dunkel : .hell }
}

/// Der Grund jeder Seite: Ruhige Fläche mit leichter Vignette.
struct TiefblauGrund: View {
    @Environment(\.colorScheme) private var schema

    var body: some View {
        let farbe = Tiefblau.fuer(schema)
        GeometryReader { geo in
            RadialGradient(stops: [.init(color: farbe.grund1, location: 0),
                                   .init(color: farbe.grund2, location: 0.58),
                                   .init(color: farbe.grund3, location: 1)],
                           center: UnitPoint(x: 0.5, y: 0.4), startRadius: 0,
                           endRadius: max(geo.size.width, geo.size.height) * 0.8)
        }
        .ignoresSafeArea()
    }
}

/// Bewegung aus dem Grundgerüst: weich herein, schneller hinaus. Nur als Antwort auf einen Tipp.
extension Animation {
    static let novaHerein = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.4)
    static let novaHinaus = Animation.timingCurve(0.4, 0, 1, 1, duration: 0.25)
}

/// Das Maß der App in Punkten: Rand, Abstände, Ecken, kleinstes Fingerziel.
enum Mass {
    static let rand: CGFloat = 20
    static let abstand: CGFloat = 16
    static let eckeGlas: CGFloat = 24
    static let eckeKlein: CGFloat = 16
    static let knopf: CGFloat = 52
    static let fingerziel: CGFloat = 44
}
