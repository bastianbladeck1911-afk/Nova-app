import SwiftUI

/// Das Motiv hat seine eigene Bühne. Eingabe und Listen verschieben den
/// Horizont nicht und lösen beim Scrollen keine Neuberechnung der Ebenen aus.
struct KompassHorizont: View {
    @ObservedObject private var bilder = KompassBilder.gemeinsam
    @Environment(\.accessibilityReduceMotion) private var ruhig
    @Environment(\.dynamicTypeSize) private var schrift
    let datum: Date
    let nacht: Bool
    let himmel: Color
    let kompakt: Bool
    @State private var da = false

    private var anrede: String {
        switch Calendar.current.component(.hour, from: datum) {
        case 5..<11: return "Morgen"
        case 11..<18: return "Tag"
        default: return "Abend"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(datum, format: .dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "de_DE")))
                .textCase(.uppercase).tracking(1.7).font(KP.dm(12, fett: true))
                .foregroundStyle(nacht ? KP.gold : KP.rost)
            (Text("Guten ").font(KP.titel(49)) + Text(anrede).font(KP.titel(49, kursiv: true)) +
             Text(".").font(KP.titel(49)).foregroundColor(nacht ? KP.gold : KP.rost))
                .tracking(-1.9).minimumScaleFactor(0.68).lineLimit(schrift.isAccessibilitySize ? 2 : 1)
                .accessibilityAddTraits(.isHeader)
        }
        .foregroundStyle(nacht ? KP.creme : KP.wald)
        .padding(.horizontal, 22).padding(.top, kompakt ? 5 : 14)
        .frame(maxWidth: 604, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.bottom, kompakt ? 92 : 151)
        .background {
            let ebenen = bilder.ebenen
            Canvas { g, size in
                let w = size.width, h = size.height
                let szene: CGFloat = kompakt ? 142 : 221
                let s = max(szene / 600, w / 1035)
                let x = w / 2 - 517.5 * s
                let kante = h - szene * 0.83
                func ebene(_ name: String, _ rect: CGRect) {
                    g.draw(ebenen[name] ?? Image(decorative: "Kompass" + name), in: rect)
                }
                func licht(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ farbe: Color) {
                    let p = Path(ellipseIn: CGRect(x: x-r, y: y-r, width: 2*r, height: 2*r))
                    g.fill(p, with: .color(farbe))
                }
                func nebel(_ farbe: Color, _ von: CGFloat, _ bis: CGFloat) {
                    g.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                        Gradient(colors: [farbe, farbe.opacity(0)]), startPoint: CGPoint(x: 0, y: von),
                        endPoint: CGPoint(x: 0, y: bis)))
                }
                let sx = w * 0.79, sy = h - szene * 0.58
                if nacht {
                    let links = (w - 1370 * s) * 0.33
                    ebene("Night", CGRect(x: links, y: h - szene * 1.48, width: 1370*s, height: 1.5*szene))
                    ebene("Stars", CGRect(x: links, y: kante-0.42*szene, width: 1370*s, height: szene*0.83))
                    licht(sx, sy, szene*0.097, KP.gold)
                    licht(sx+szene*0.042, sy-szene*0.027, szene*0.09, KP.tief)
                    ebene("Shore", CGRect(x: links, y: kante, width: 1370*s, height: 0.87*szene))
                } else {
                    ebene("Sky", CGRect(x: x, y: h-1.44*szene, width: 1035*s, height: 1.45*szene))
                    licht(sx, sy, szene*0.215, KP.creme.opacity(0.19))
                    licht(sx, sy, szene*0.164, Color(hex: 0xfff9d5))
                    ebene("Birds", CGRect(x: sx-szene*0.24, y: sy-szene*0.18,
                                          width: szene*0.49, height: szene*0.18))
                    ebene("Mountains", CGRect(x: x, y: kante, width: 1035*s, height: 1.01*szene))
                    ebene("Boat", CGRect(x: w*0.57, y: h-0.29*szene, width: 0.16*szene, height: 0.15*szene))
                    ebene("Forest", CGRect(x: x, y: kante+0.21*szene, width: 1035*s, height: 0.8*szene))
                }
                nebel(himmel, kante-0.03*szene, kante+0.31*szene)
                nebel(KP.tief, h-1, h-0.29*szene)
            }
            .background(himmel)
            .scaleEffect(ruhig || da ? 1 : 1.04, anchor: .bottom)
            .clipped()
            .onAppear { withAnimation(ruhig ? nil : .easeOut(duration: 0.64)) { da = true } }
            .accessibilityHidden(true).allowsHitTesting(false)
        }
    }
}
