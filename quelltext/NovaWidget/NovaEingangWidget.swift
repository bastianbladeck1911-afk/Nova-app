import Foundation
import SwiftUI
import WidgetKit

// Der einzige Inhalt im Zeitplan ist das öffentliche Tagesdatum.
// Der Einstieg trägt keine Nutzdaten. Die App prüft die Anmeldung selbst.
private struct Tagesdatum: TimelineEntry {
    let date: Date
}

private struct Tageswechsel: TimelineProvider {
    func placeholder(in context: Context) -> Tagesdatum {
        Tagesdatum(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (Tagesdatum) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Tagesdatum>) -> Void) {
        let jetzt = Date()
        let kalender = Calendar.current
        let heute = kalender.startOfDay(for: jetzt)
        var tage = [Tagesdatum(date: jetzt)]
        for abstand in 1...7 {
            if let datum = kalender.date(byAdding: .day, value: abstand, to: heute) {
                tage.append(Tagesdatum(date: kalender.startOfDay(for: datum)))
            }
        }
        completion(Timeline(entries: tage, policy: .atEnd))
    }
}

private enum Farben {
    static let tief = Color(red: 0.043, green: 0.153, blue: 0.176)
    static let see = Color(red: 0.09, green: 0.33, blue: 0.34)
    static let creme = Color(red: 1, green: 0.988, blue: 0.95)
    static let gold = Color(red: 1, green: 0.824, blue: 0.62)
}

private struct Windrose: View {
    let akzent: Color
    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().strokeBorder(lineWidth: 1).opacity(0.35)
                ForEach(0..<24, id: \.self) { i in
                    Capsule()
                        .frame(width: i.isMultiple(of: 6) ? 2 : 1,
                               height: d * (i.isMultiple(of: 6) ? 0.105 : 0.05))
                        .offset(y: -d * 0.39)
                        .rotationEffect(.degrees(Double(i) * 15))
                        .opacity(i.isMultiple(of: 6) ? 1 : 0.5)
                }
                Image(systemName: "location.north.fill")
                    .font(.system(size: d * 0.47, weight: .medium))
                    .rotationEffect(.degrees(29))
                    .foregroundStyle(akzent).widgetAccentable()
            }
            .frame(width: d, height: d)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

private struct Eingangskarte: View {
    let datum: Date
    @Environment(\.widgetFamily) private var familie
    @Environment(\.widgetRenderingMode) private var modus
    @Environment(\.showsWidgetContainerBackground) private var mitGrund
    private var farbig: Bool { modus == .fullColor && mitGrund }
    private var tinte: Color { farbig ? Farben.creme : .primary }
    private var akzent: Color { farbig ? Farben.gold : .primary }
    private var kurz: String {
        datum.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "de_DE")))
    }
    private var lang: String {
        datum.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "de_DE")))
    }

    var body: some View {
        inhalt
            .containerBackground(for: .widget) {
                LinearGradient(colors: [Farben.see, Farben.tief], startPoint: .topTrailing, endPoint: .bottomLeading)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Nova, Eingang öffnen, " + lang)
            .widgetURL(URL(string: "novakompass://eingang"))
    }

    @ViewBuilder private var inhalt: some View {
        switch familie {
        case .accessoryInline:
            Label("Nova · Eingang · " + kurz, systemImage: "tray")
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "tray").font(.caption.bold()).widgetAccentable()
                    Text(datum, format: .dateTime.day()).font(.headline)
                }
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("Nova · Eingang", systemImage: "tray").font(.headline).widgetAccentable()
                Text(kurz).font(.subheadline)
            }.lineLimit(1).minimumScaleFactor(0.8)
        default:
            startbild(breit: familie == .systemMedium)
        }
    }

    private func startbild(breit: Bool) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "tray.fill").foregroundStyle(akzent).widgetAccentable()
                    Text("NOVA").tracking(2.2)
                    Spacer(minLength: 0)
                    if !breit { Windrose(akzent: akzent).frame(width: 34, height: 34) }
                }.font(.system(.caption, design: .rounded, weight: .bold))
                Spacer(minLength: 3)
                Text(breit ? lang : kurz)
                    .font(.system(.subheadline, design: .rounded, weight: .medium))
                    .foregroundStyle(akzent).widgetAccentable()
                    .lineLimit(breit ? 2 : 1)
                Text("Eingang").font(.system(size: breit ? 35 : 28, weight: .medium, design: .serif))
                    .lineLimit(1).tracking(-0.7)
            }
            .minimumScaleFactor(0.72)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if breit {
                Windrose(akzent: akzent).frame(maxWidth: 106, maxHeight: 106)
            }
        }
        .foregroundStyle(tinte)
    }
}

@main
struct NovaEingangWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NovaEingang", provider: Tageswechsel()) { eintrag in
            Eingangskarte(datum: eintrag.date)
        }
        .configurationDisplayName("Nova · Eingang")
        .description("Zeigt das Datum und öffnet deinen geschützten Eingang in Nova.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}
