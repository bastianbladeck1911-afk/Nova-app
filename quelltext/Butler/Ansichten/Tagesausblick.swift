import SwiftUI
import EventKit
import Combine

/// Kompass und Aufgaben verwenden dieselbe freigegebene Auswahl wie das Dashboard.
/// Keine automatische Anfrage beim Start, keine Speicherung von Titeln in der Tagesmappe.
struct AppleUebersicht {
    var tag = AppleTag(jetzt: Date())
    var hinweis: String?
    var laedt = false
    var erlaubt = false
}

private struct Lesezeit: Equatable {
    let sitzung: String
    let wahl: Privatwahl
    let kalender, listen: Bool
    let wechsel: Int
    let minute: Int
    let zone: TimeZone
}

struct MitAppleTerminen<Inhalt: View>: View {
    let automatisch: Bool
    let inhalt: (AppleUebersicht) -> Inhalt

    @EnvironmentObject private var nova: Nova
    @Environment(\.scenePhase) private var phase
    @AppStorage(AppAblauf.morgen.schluessel) private var aktiv = true
    @State private var wechsel = 0
    @State private var stand: Lesezeit?
    @State private var cache = AppleUebersicht()

    init(automatisch: Bool, @ViewBuilder inhalt: @escaping (AppleUebersicht) -> Inhalt) {
        self.automatisch = automatisch
        self.inhalt = inhalt
    }

    var body: some View {
        TimelineView(.everyMinute) { zeit in
            let auftrag = anfrage(zeit.date)
            inhalt(uebersicht(auftrag))
                .task(id: auftrag) {
                    guard let auftrag, auftrag.wahl.aktiv else { leeren(); return }
                    await lesen(auftrag, jetzt: zeit.date)
                }
        }
        .onReceive(NotificationCenter.default.publisher(for: .novaPrivatwahl)) { _ in
            leeren()
            wechsel += 1
        }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)
            .debounce(for: .milliseconds(200), scheduler: RunLoop.main)) { _ in
            leeren()
            wechsel += 1
        }
        .onDisappear { leeren() }
    }

    private func anfrage(_ jetzt: Date) -> Lesezeit? {
        guard phase == .active, let basis = nova.basis, !basis.sitzung.isEmpty,
              basis.eingeschraenkt != true,
              !automatisch || (aktiv && Tageszugang.ueberblick(jetzt)) else { return nil }
        let wahl = Privatwahl.aktuell
        return Lesezeit(sitzung: basis.sitzung, wahl: wahl, kalender: wahl.termineFreigegeben,
                        listen: wahl.listenFreigegeben, wechsel: wechsel,
                        minute: Int(jetzt.timeIntervalSince1970 / 60), zone: .current)
    }

    private func leeren() {
        stand = nil
        cache = AppleUebersicht()
    }

    private func lesen(_ auftrag: Lesezeit, jetzt: Date) async {
        var events: [Termin]?
        var auftraege: [Aufgabe]?
        if auftrag.kalender {
            events = await Task.detached(priority: .userInitiated) { Leser.termine(ab: jetzt) }.value
        }
        guard !Task.isCancelled, auftrag == anfrage(Date()) else { return }
        if auftrag.listen { auftraege = await Leser.aufgaben() }
        guard !Task.isCancelled, auftrag == anfrage(Date()) else { return }
        let tag = await Task.detached(priority: .userInitiated) { [events, auftraege] in
            AppleTag(termine: events ?? [], erinnerungen: auftraege ?? [], jetzt: jetzt)
        }.value
        guard !Task.isCancelled, auftrag == anfrage(Date()) else { return }
        var fehlt: [String] = []
        if events == nil { fehlt.append("Kalender") }
        if auftraege == nil { fehlt.append("Erinnerungen") }
        cache = AppleUebersicht(tag: tag,
            hinweis: fehlt.isEmpty ? nil : fehlt.joined(separator: " und ") + " prüfen",
            erlaubt: true
        )
        stand = auftrag
    }

    private func uebersicht(_ auftrag: Lesezeit?) -> AppleUebersicht {
        guard let auftrag else { return AppleUebersicht() }
        guard auftrag.wahl.aktiv else {
            return AppleUebersicht(hinweis: "Kalender und Listen auswählen", erlaubt: true)
        }
        // Beim Minutenwechsel erst nach dem Nachladen austauschen. Bei Widerruf
        // oder Sitzungswechsel niemals Inhalte der vorherigen Freigabe zeigen.
        if let stand, stand.sitzung == auftrag.sitzung, stand.wahl == auftrag.wahl,
           stand.kalender == auftrag.kalender, stand.listen == auftrag.listen,
           stand.wechsel == auftrag.wechsel, stand.zone == auftrag.zone,
           (0...1).contains(auftrag.minute - stand.minute) {
            return cache
        }
        return AppleUebersicht(laedt: true, erlaubt: true)
    }
}

struct AppleZeile: View {
    let zeile: AppleTag.Zeile
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: zeile.symbol).frame(width: 22).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: zeile.titel).font(KP.dm(16, fett: true)).lineLimit(2)
                Text(zeile.quelle + " · " + zeile.wann).font(KP.dm(14))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }
}

enum AppleZiel: Hashable { case plan, auswahl }

/// Auf der Startseite höchstens ein Termin und eine Erinnerung.
struct Tagesausblick: View {
    let quelle: AppleUebersicht
    @EnvironmentObject private var nova: Nova
    @Environment(\.scenePhase) private var phase

    var body: some View {
        if phase == .active, let basis = nova.basis, !basis.sitzung.isEmpty,
           basis.eingeschraenkt != true {
            // Außerhalb der Vorschauzeit liest erst der ausdrückliche Aufruf den Kalender.
            let vorschau = quelle.erlaubt && !quelle.laedt ? quelle.tag.vorschau : []
            HStack(spacing: 8) {
                NavigationLink(value: AppleZiel.plan) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 8) {
                            if vorschau.isEmpty {
                                ViewThatFits(in: .horizontal) {
                                    Label("Kalender & Erinnerungen", systemImage: "calendar").fixedSize()
                                    Label("Kalender", systemImage: "calendar")
                                }
                                .font(KP.dm(15)).foregroundStyle(KP.creme.opacity(0.85))
                                .accessibilityLabel("Kalender und Erinnerungen")
                            } else {
                                ForEach(vorschau) { eintrag in zeile(eintrag) }
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                            .foregroundStyle(KP.gold).accessibilityHidden(true)
                    }
                    .padding(.vertical, 6).frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("kompass-termine")
                .accessibilityHint("Öffnet Kalender und Erinnerungen")
                if quelle.erlaubt, !quelle.laedt, let hinweis = quelle.hinweis {
                    NavigationLink(value: AppleZiel.auswahl) {
                        Image(systemName: "calendar.badge.plus").foregroundStyle(KP.gold)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel(hinweis)
                }
            }
            .buttonStyle(.plain)
            .multilineTextAlignment(.leading)
            .foregroundStyle(KP.creme)
        }
    }

    private func zeile(_ eintrag: AppleTag.Zeile) -> some View {
        let zeit = Text(verbatim: eintrag.wann).font(KP.dm(14, fett: true)).foregroundColor(KP.gold)
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: eintrag.symbol).foregroundStyle(KP.gold).frame(width: 18)
            Text("\(zeit)   \(eintrag.titel)").font(KP.dm(16)).lineLimit(2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(eintrag.quelle + ", " + eintrag.wann + ", " + eintrag.titel)
    }
}

/// Kompakte Verknüpfung in beiden Aufgabenlisten. Die Auswahl ist dort
/// wie im Dashboard auf ausdrücklichen Aufruf auch außerhalb der Morgenübersicht lesbar.
struct AppleAufgabenAbschnitt: View {
    @EnvironmentObject private var nova: Nova
    var body: some View {
        if let basis = nova.basis, basis.eingeschraenkt != true {
            Section {
                NavigationLink { ApplePlan() } label: {
                    VStack(alignment: .leading, spacing: 7) {
                        Label("Kalender und Erinnerungen", systemImage: "calendar")
                            .font(KP.dm(16, fett: true))
                        MitAppleTerminen(automatisch: false) { quelle in
                            if quelle.laedt { ProgressView() }
                            ForEach(quelle.tag.vorschau) { eintrag in
                                AppleZeile(zeile: eintrag)
                            }
                            if !quelle.tag.eingang.isEmpty {
                                Text("Ohne Datum · \(quelle.tag.eingang.count)").font(KP.dm(14))
                            }
                            if let hinweis = quelle.hinweis { Text(hinweis).font(KP.dm(14)) }
                        }
                    }
                }
            }
        }
    }
}

struct ApplePlan: View {
    @State private var auswahl = false
    var body: some View {
        MitAppleTerminen(automatisch: false) { quelle in
            List {
                if quelle.laedt {
                    ProgressView("Kalender und Erinnerungen werden geladen …")
                } else if quelle.erlaubt {
                    if quelle.hinweis == nil && quelle.tag.heute.isEmpty {
                        Text("Heute stehen keine weiteren Termine oder Erinnerungen an.")
                    }
                    gruppe("Heute und überfällig", quelle.tag.heute)
                    gruppe("Eingang · ohne Datum", quelle.tag.eingang)
                    gruppe("Später", quelle.tag.spaeter)
                    Section {
                        Button(quelle.hinweis ?? "Auswahl ändern") { auswahl = true }
                    } footer: {
                        Text("Termine der nächsten sieben Tage und alle offenen Erinnerungen. Ändern und abhaken kannst du sie in den Apple-Apps.")
                    }
                }
            }
            .scrollContentBackground(.hidden).background(TiefblauGrund())
            .font(KP.dm())
        }
        .navigationDestination(isPresented: $auswahl) { PrivatwahlAnsicht() }
        .navigationTitle("Was steht an?")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func gruppe(_ titel: String, _ liste: [AppleTag.Zeile]) -> some View {
        if !liste.isEmpty {
            Section(titel) {
                ForEach(liste) { eintrag in AppleZeile(zeile: eintrag) }
            }
        }
    }
}
