import SwiftUI
import UIKit

@MainActor
final class KompassBilder: ObservableObject {
    static let gemeinsam = KompassBilder()
    @Published private(set) var ebenen: [String: Image] = [:]
    func vorbereiten() async {
        guard ebenen.isEmpty else { return }
        var bilder: [String: Image] = [:]
        for name in ["Night","Stars","Shore","Sky","Birds","Mountains","Boat","Forest","Map"] {
            guard !Task.isCancelled, let bild = UIImage(named: "Kompass" + name) else { return }
            let fertig = await bild.byPreparingForDisplay()
            bilder[name] = Image(uiImage: fertig ?? bild)
        }
        ebenen = bilder
    }
}

enum KP {
    static let wald = Color(hex: 0x10383b), creme = Color(hex: 0xfffcf2)
    static let sand = Color(hex: 0xfbf8ef), gold = Color(hex: 0xffd29e)
    static let rost = Color(hex: 0xaa4826), tief = Color(hex: 0x0b272d)

    static func dm(_ size: CGFloat = 17, fett: Bool = false) -> Font {
        .custom(fett ? "DMSans-Bold" : "DMSans-Regular", size: size, relativeTo: .body)
    }
    static func titel(_ size: CGFloat, kursiv: Bool = false) -> Font {
        .custom(kursiv ? "Fraunces-Italic" : "Fraunces-Regular", size: size, relativeTo: .title)
    }
    static func weich(_ wert: CGFloat, _ anfang: CGFloat, _ ende: CGFloat) -> CGFloat {
        0.5 - 0.5 * cos(.pi * min(1, max(0, (wert - anfang) / (ende - anfang))))
    }
}

/// Die Zeit steuert ausschließlich die Zeichnung innerhalb des bereits freigegebenen Zweigs.
struct Bergsee: View, Animatable {
    @ObservedObject var bilder = KompassBilder.gemeinsam
    var morgen: CGFloat
    var tag: CGFloat = 0
    var karte: CGFloat = 0
    var ruhig = false
    var animatableData: CGFloat {
        get { morgen }
        set { morgen = newValue }
    }

    var body: some View {
        let ebenen = bilder.ebenen
        Canvas { ctx, size in
            let sx = size.width / 420, sy = size.height / 910
            // Auf breiten Fenstern mehr Landschaft zeigen und die Hütte im linken Viertel halten.
            let s = max(sy, sx * 0.54)
            ctx.scaleBy(x: s, y: sy)
            let breite = size.width / s
            let rand = breite - 420
            let p = KP.weich(morgen, 0.35, 0.96)
            let k = ruhig ? (tag < 0.5 ? CGFloat.zero : 1) : tag
            let licht = KP.weich(p, 0, 0.88) * (1 - KP.weich(k, 0.1, 0.91))
            func bild(_ g: inout GraphicsContext, _ name: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
                g.draw(ebenen[name] ?? Image(decorative: "Kompass" + name), in: CGRect(x: x, y: y, width: w, height: h))
            }
            func kreis(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: x-r, y: y-r, width: 2*r, height: 2*r))
            }
            func glanz(_ g: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ farbe: Color) {
                g.fill(kreis(x,y,r), with: .radialGradient(Gradient(colors: [farbe, .clear]),
                    center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
            }
            func verlauf(_ g: inout GraphicsContext, _ a: CGFloat, _ b: CGFloat) {
                g.fill(Path(CGRect(x: 0, y: a, width: breite, height: 910-a)),
                       with: .linearGradient(Gradient(colors: [KP.tief.opacity(0), KP.tief]),
                                             startPoint: CGPoint(x: 0,y: a), endPoint: CGPoint(x: 0,y: b)))
            }
            if licht < 1 {
                let x = -235.74 + rand * 0.18 + (ruhig ? 0 : k*14.15)
                let y = -32 + (ruhig ? 0 : 22*k)
                bild(&ctx,"Night",x,y,1370,930)
                bild(&ctx,"Stars",x+12*k,y,1370,511.5)
                for i in 0..<24 {
                    ctx.fill(kreis(CGFloat(10+i*193%395),CGFloat(69+i*123%387),0.9), with: .color(KP.creme.opacity(0.65)))
                }
                bild(&ctx,"Shore",x-1.79+6.43*k,y+409.2,1370,520.8)
                glanz(&ctx,x+309.62,y+758.88,27,Color(hex: 0xffb25f, deckung: 0.27))
                verlauf(&ctx,817,897)
            }
            if licht > 0 {
                ctx.opacity = licht
                ctx.drawLayer { g in
                    let x = -412.05 + rand*0.5
                    let y = ruhig ? 0 : (1-p)*81-k*148
                    let d = ruhig ? 0 : p*6
                    let sonne = x+740.671875+d
                    let oben = y+310.08+(1-p)*159+k*163
                    bild(&g,"Sky",x,y-50,1035,866)
                    glanz(&g,sonne,oben,145,Color(hex: 0xfffae3, deckung: 0.62))
                    g.fill(kreis(sonne,oben,71), with: .linearGradient(Gradient(colors: [Color(hex: 0xfffff6),Color(hex: 0xfff2bb)]),
                        startPoint: CGPoint(x: sonne,y: oben-71), endPoint: CGPoint(x: sonne,y: oben+71)))
                    bild(&g,"Birds",x+651.661875+d,y+195.56-15*p,323.44,118.32)
                    bild(&g,"Mountains",x+d*0.7,y+195.84,1035,620.16)
                    bild(&g,"Boat",x+668.875-19*p-12*k,y+541.82+sin(p*9)*1.1,90.56,84.86)
                    bild(&g,"Forest",x-d*2,y*1.35+326.4,1035,489.6)
                    verlauf(&g,636-197*k,816-148*k)
                }
            }
            ctx.opacity = 1
            if k > 0.48 {
                ctx.opacity = KP.weich(k,0.48,0.97) * (1-KP.weich(karte,0,0.58))
                ctx.translateBy(x: breite*0.77, y: ruhig ? 158 : 158+78*(1-k)-karte*270)
                glanz(&ctx,0,0,80,Color(hex: 0xffd7a4, deckung: 0.26))
                ctx.fill(KPSymbol.mond.pfad, with: .color(Color(hex: 0xffe4ae)))
            }
        }
        .background(KP.tief).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct Kompass: View, Animatable {
    var fortschritt: CGFloat
    var ziel: CGPoint
    var nacht = false
    var winkel: CGFloat = 0
    var scan: CGFloat = 0
    var animatableData: CGFloat {
        get { fortschritt }
        set { fortschritt = newValue }
    }

    var body: some View {
        Canvas { g, size in
            let t = fortschritt
            let f = KP.weich(t,0.30,0.90)
            let bogen = sin(.pi*f)
            let start = CGPoint(x: size.width/2, y: size.height*333/910)
            g.translateBy(x: start.x+(ziel.x-start.x)*f+47*bogen, y: start.y+(ziel.y-start.y)*f-30*bogen)
            let skala = min(1,size.height/720)*(1-f)+0.207*f
            g.scaleBy(x: skala, y: skala)
            let tinte = nacht ? KP.creme : KP.wald
            let farbe = f < 0.66 ? KP.gold : tinte
            func ring(_ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: -r,y: -r,width: 2*r,height: 2*r))
            }
            if f < 1 {
                var a = g
                a.opacity = 1-f
                a.fill(ring(178), with: .radialGradient(Gradient(colors: [KP.gold.opacity(0.13), .clear]), center: .zero, startRadius: 0, endRadius: 178))
                for r in [CGFloat(108),98] {
                    a.stroke(ring(r), with: .color(KP.gold.opacity(r == 108 ? 0.28 : 0.4)), lineWidth: 0.8)
                }
                for j in 0..<72 {
                    let lang = j%3 == 0
                    var p = Path()
                    p.move(to: CGPoint(x: 0,y: lang ? -87 : -91))
                    p.addLine(to: CGPoint(x: 0,y: -96))
                    a.stroke(p, with: .color(farbe.opacity(lang ? 0.93 : 0.54)), lineWidth: lang ? 1.6 : 0.9)
                    if j%18 == 0 { a.fill(KPSymbol.raute.pfad, with: .color(KP.gold)) }
                    a.rotate(by: .degrees(5))
                }
                if t == 0 {
                    a.rotate(by: .radians(scan*3.25-2.33))
                    for laenge in [1.11,0.51] {
                        var p = Path()
                        p.addArc(center: .zero, radius: 108, startAngle: .radians(-laenge), endAngle: .zero, clockwise: false)
                        a.stroke(p, with: .color(KP.gold), lineWidth: 1.6)
                        a.fill(ring(2.9).offsetBy(dx: 108,dy: 0), with: .color(KP.creme))
                        a.rotate(by: .degrees(180))
                    }
                } else {
                    let w = min(1,t*2)
                    a.stroke(ring(78+125*w), with: .color(KP.gold.opacity(1-w)), lineWidth: 1.8)
                }
            }
            g.stroke(ring(78), with: .color(farbe), lineWidth: 1.45+7.5*f)
            for _ in 0..<4 {
                var p = Path()
                p.move(to: CGPoint(x: 0,y: -78))
                p.addLine(to: CGPoint(x: 0,y: -64))
                g.stroke(p, with: .color(farbe), lineWidth: 3+5*f)
                g.rotate(by: .degrees(90))
            }
            if t == 0 {
                g.scaleBy(x: 73/24, y: 73/24)
                g.stroke(KPSymbol.face.pfad.offsetBy(dx: -12,dy: -12), with: .color(KP.creme),
                         style: StrokeStyle(lineWidth: 1.26,lineCap: .round,lineJoin: .round))
                g.fill(Path(CGRect(x: -13,y: -9*cos(scan*4.71),width: 26,height: 0.45)), with: .color(KP.gold.opacity(0.66)))
            } else if t < 0.35 {
                g.stroke(KPSymbol.haken.pfad.trimmedPath(from: 0,to: min(1,t*6)), with: .color(KP.creme),
                         style: StrokeStyle(lineWidth: 6,lineCap: .round,lineJoin: .round))
            } else {
                let n = KP.weich(t,0.34,0.55)
                g.scaleBy(x: n,y: n)
                g.rotate(by: .degrees(-120+153*KP.weich(t,0.35,0.84)+winkel))
                g.fill(KPSymbol.nord.pfad, with: .color(f < 0.5 || nacht ? KP.gold : Color(hex: 0xc55b33)))
                g.fill(KPSymbol.sued.pfad, with: .color(farbe))
                g.fill(ring(9), with: .color(nacht ? KP.wald : KP.creme))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
