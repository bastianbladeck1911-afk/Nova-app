import SwiftUI

struct Atlas: View {
    @ObservedObject var bilder = KompassBilder.gemeinsam
    let fortschritt: CGFloat
    let gedanken: () -> Void

    private struct Ort: Identifiable {
        let id: String
        let ziel: Bereich?
        let symbol: KPSymbol
        let punkt: CGPoint
        let farbe, grund: Color
    }

    private let orte = [
        Ort(id: "Zuhause", ziel: .haus, symbol: .home, punkt: CGPoint(x: 158,y: 371),
            farbe: Color(hex: 0xad502e), grund: Color(hex: 0xf5e1cb)),
        Ort(id: "Projekte", ziel: .projekte, symbol: .folder, punkt: CGPoint(x: 307,y: 268),
            farbe: Color(hex: 0x265e59), grund: Color(hex: 0xd7e8df)),
        Ort(id: "Gedanken", ziel: nil, symbol: .idea, punkt: CGPoint(x: 481,y: 147),
            farbe: Color(hex: 0x856120), grund: Color(hex: 0xf7eac5)),
        Ort(id: "Einstellungen", ziel: .einstellungen, symbol: .controls, punkt: CGPoint(x: 588,y: 310),
            farbe: Color(hex: 0x2e596a), grund: Color(hex: 0xdfeaed))
    ]

    var body: some View {
        VStack(spacing: 0) {
            (Text("Meine ").font(KP.titel(51.5)) + Text("Bereiche").font(KP.titel(51.5,kursiv: true)))
                .tracking(-2.6).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity,alignment: .leading).padding(.horizontal,22).padding(.top,30).padding(.bottom,10)
            (bilder.ebenen["Map"] ?? Image(decorative: "KompassMap")).resizable().aspectRatio(720.0/520,contentMode: .fit).accessibilityHidden(true)
                .overlay {
                    GeometryReader { geo in
                        let s = geo.size.width/720
                        let r = min(1,max(0,(fortschritt-0.18)/0.82))
                        let pfad = KPSymbol.route.pfad.trimmedPath(from: 0,to: r).applying(.init(scaleX: s,y: s))
                        pfad.stroke(KP.creme,lineWidth: 10*s)
                        pfad.stroke(KP.rost,style: StrokeStyle(lineWidth: 4.2*s,lineCap: .round,dash: [8*s,10*s]))
                        ForEach(orte) { ort in
                            link(ort) {
                                ort.symbol.bild(32*s,2.2).foregroundStyle(KP.creme)
                                    .frame(width: 60*s,height: 60*s).background(ort.farbe,in: Circle())
                                    .padding(5*s).background(KP.creme,in: Circle())
                                    .shadow(color: KP.tief.opacity(0.2),radius: 8,y: 3)
                                    .frame(minWidth: 44,minHeight: 44).contentShape(Rectangle())
                            }.accessibilityLabel(ort.id)
                                .position(x: ort.punkt.x*s,y: ort.punkt.y*s)
                        }
                    }
                }
            VStack(spacing: 0) {
                ForEach(orte) { ort in
                    if ort.id != orte.first?.id { Divider() }
                    link(ort) {
                        HStack(spacing: 18) {
                            ort.symbol.bild(23).foregroundStyle(ort.farbe)
                                .frame(width: 44,height: 44).background(ort.grund,in: Circle())
                            Text(ort.id).font(KP.dm(20.5,fett: true)).tracking(-0.56)
                            Spacer()
                            KPSymbol.right.bild(19)
                        }.frame(minHeight: 74).contentShape(Rectangle())
                    }
                }
            }.padding(.horizontal,24).padding(.top,-29)
        }
    }

    @ViewBuilder private func link<L: View>(_ ort: Ort, @ViewBuilder label: () -> L) -> some View {
        if let ziel = ort.ziel { NavigationLink(value: ziel, label: label) }
        else { Button(action: gedanken,label: label) }
    }
}
