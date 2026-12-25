// Das Seitenmenü (Auftrag 023): eine Glasfläche, die von links hereingleitet. Vier Einträge, kein Chatverlauf.
// Schließen: Kreuz, Tipp neben das Menü oder nach links wischen. Mit „Bewegung reduzieren“ blendet es nur ein.
import SwiftUI

struct Seitenmenue: View {
    @Binding var offen: Bool
    let waehlen: (Bereich) -> Void

    @Environment(\.colorScheme) private var schema
    @Environment(\.accessibilityReduceMotion) private var wenigBewegung

    private var farbe: Tiefblau { .fuer(schema) }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                if offen {
                    farbe.grund3.opacity(0.6)
                        .ignoresSafeArea()
                        .onTapGesture { offen = false }
                        .accessibilityHidden(true)
                        .transition(.opacity)

                    ScrollView { tafel }
                        .padding(.top, geo.safeAreaInsets.top + 8)
                        .padding(.bottom, geo.safeAreaInsets.bottom + 8)
                        .frame(width: min(geo.size.width * 0.84, 340), alignment: .topLeading)
                        .frame(maxHeight: .infinity, alignment: .topLeading)
                        .modifier(Glas(form: UnevenRoundedRectangle(bottomTrailingRadius: 36, topTrailingRadius: 36, style: .continuous)))
                        .ignoresSafeArea()
                        .gesture(DragGesture(minimumDistance: 24).onEnded { zug in
                            if zug.translation.width < -60 {
                                offen = false
                            }
                        })
                        .accessibilityAddTraits(.isModal)
                        .transition(wenigBewegung ? .opacity : .move(edge: .leading))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .allowsHitTesting(offen)
        .animation(offen ? Animation.novaHerein : Animation.novaHinaus, value: offen)
    }

    private var tafel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("N.O.V.A.")
                    .font(KP.titel(23)).tracking(-0.8)
                    .foregroundStyle(farbe.tinte2)
                    .accessibilityLabel("Nova")
                Spacer()
                Button {
                    offen = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(farbe.tinte)
                        .frame(width: Mass.fingerziel, height: Mass.fingerziel)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Menü schließen")
                .accessibilityIdentifier("menue-schliessen")
            }
            .padding(.bottom, 28)

            ForEach([Bereich.haus, .projekte, .labor, .dashboard, .einstellungen]) { bereich in
                Button {
                    waehlen(bereich)
                } label: {
                    zeile(bereich)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("menue-" + bereich.rawValue)
            }
        }
        .padding(.leading, 24)
        .padding(.trailing, 12)
    }

    private func zeile(_ bereich: Bereich) -> some View {
        HStack(alignment: .center, spacing: 18) {
            Image(systemName: bereich.symbol)
                .font(.system(size: 21, weight: .regular))
                .foregroundStyle(farbe.tinte2)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(bereich == .projekte ? "Projekte" : bereich.titel)
                    .font(KP.titel(23))
                    .foregroundStyle(farbe.tinte)
                Text(bereich.untertitel)
                    .font(KP.dm(15))
                    .foregroundStyle(farbe.tinte2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 13)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
