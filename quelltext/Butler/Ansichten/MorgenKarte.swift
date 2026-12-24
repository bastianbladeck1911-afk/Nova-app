import SwiftUI
import EventKit
import Combine

struct MorgenKarte: View {
    /// Bringt eine wartende Karte im Gespräch ins Bild (für das Startblatt). Ohne Angabe gibt es dort keinen Knopf.
    var entscheidungZeigen: (() -> Void)?
    #if DEBUG && APP_TESTS && targetEnvironment(simulator)
    var probeZeit: Date? = nil  // Fiktive Uhrzeit, ausschließlich für die Ansicht im Simulator.
    #endif

    @EnvironmentObject private var sprecher: Sprecher
    @EnvironmentObject private var nova: Nova
    @EnvironmentObject private var mappe: Tagesmappe
    @EnvironmentObject private var zuhoerer: Zuhoerer
    @Environment(\.scenePhase) private var phase
    @State private var erneuern = 0
    @State private var text: String?
    @State private var zugeklappt = false
    @State private var einrichten = false
    @State private var unvollstaendig = false
    @State private var gelesenMit: Privatwahl?

    var body: some View {
        TimelineView(.everyMinute) { zeit in
            #if DEBUG && APP_TESTS && targetEnvironment(simulator)
            let jetzt = probeZeit ?? zeit.date
            #else
            let jetzt = zeit.date
            #endif
            // Runde 7: Die Karte mit dem Tagesblatt steht zu jeder Uhrzeit da. Der Überblick über Kalender und
            // Erinnerungen und das Vorlesen bleiben wie bisher auf 8 bis 22 Uhr begrenzt.
            let ueberblick = Tageszugang.ueberblick(jetzt)
            if Tageszugang.karte(vorn: phase == .active, angemeldet: nova.basis != nil) {
                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        zugeklappt.toggle()
                    } label: {
                        HStack {
                            Label("Heute", systemImage: "sunrise.fill").font(KP.dm(17,fett: true))
                            Spacer()
                            Text(jetzt, format: .dateTime.weekday(.wide).day().month(.wide))
                                .font(KP.dm(15))
                            Image(systemName: zugeklappt ? "chevron.down" : "chevron.up")
                        }.frame(minHeight: 40).contentShape(Rectangle())
                    }
                    if !zugeklappt {
                        // Runde 4: Startblatt statt des einzelnen Verweises. Der Weg zu „Mein Tag“ steht darin.
                        TagesStartblatt(jetzt: jetzt, entscheidungZeigen: entscheidungZeigen)
                        if ueberblick {
                            if unvollstaendig {
                                Text("Ein Teil deiner Auswahl ist nicht lesbar. Die Übersicht ist unvollständig.")
                                Button("Erneut prüfen") { erneuern += 1 }
                            }
                            if let text, gelesenMit == Privatwahl.aktuell {
                                Text(text).font(KP.dm(17)).fixedSize(horizontal: false, vertical: true)
                                HStack {
                                    if sprecher.spricht {
                                        Button("Stopp") { sprecher.stopp() }
                                    } else if sprecher.wahl != "aus" {
                                        Button { lesen() } label: {
                                            Label("Auf dem iPhone vorlesen", systemImage: "speaker.wave.2")
                                        }.disabled(zuhoerer.hoert)
                                    }
                                    Spacer()
                                    Button { erneuern += 1 } label: { Image(systemName: "arrow.clockwise") }
                                        .accessibilityLabel("Überblick aktualisieren")
                                }.font(KP.dm(15).weight(.medium)).frame(minHeight: 44)
                            } else if einrichten {
                                NavigationLink("Private Kalender und Listen auswählen") { PrivatwahlAnsicht() }
                            } else {
                                ProgressView("Ich schaue nach …")
                            }
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 8).glas()
                .task(id: Int(jetzt.timeIntervalSince1970 / 60) + erneuern * 10000000) {
                    await laden(jetzt)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .novaPrivatwahl)) { _ in
            sprecher.stopp()
            text = nil
            erneuern += 1
        }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in
            sprecher.stopp()
            text = nil
            erneuern += 1
        }
        .onChange(of: mappe.plan.punkte) { _, _ in erneuern += 1 }
        .onChange(of: phase) { _, neu in
            if neu != .active { text = nil; sprecher.stopp() }
        }
    }

    private func lesen() {
        guard let text, gelesenMit == Privatwahl.aktuell, phase == .active, !zuhoerer.hoert, nova.basis != nil,
              Morgenblick.offen(Date()) else { return }
        sprecher.lies(text, mit: nova, nurLokal: true)
    }

    private func laden(_ jetzt: Date) async {
        // Außerhalb von 8 bis 22 Uhr wird wie bisher weder Kalender noch Erinnerungsliste gelesen.
        guard Tageszugang.ueberblick(jetzt) else { text = nil; return }
        let w = Privatwahl.aktuell
        if gelesenMit != w {
            if gelesenMit != nil { sprecher.stopp() }
            text = nil
        }
        var ereignisse: [Termin]?
        var aufgaben: [Aufgabe]?
        if !w.kalender.isEmpty, let t = await Task.detached(operation: { Leser.termine(ab: jetzt) }).value {
            ereignisse = Uebersicht.ohneDoppelte(t, kalender: .current)
        }
        if !w.listen.isEmpty { aufgaben = await Leser.aufgaben() }
        guard !Task.isCancelled, w == Privatwahl.aktuell, phase == .active, nova.basis != nil else { return }
        gelesenMit = w
        unvollstaendig = (!w.kalender.isEmpty && ereignisse == nil) || (!w.listen.isEmpty && aufgaben == nil)
        let lokal = mappe.plan.offen.filter { $0.faellig != nil }.map {
            Aufgabe(id: $0.id.uuidString, titel: $0.titel, faellig: $0.faellig)
        }
        if !lokal.isEmpty && (w.listen.isEmpty || aufgaben != nil) { aufgaben = (aufgaben ?? []) + lokal }
        text = Morgenblick.text(jetzt: jetzt, termine: ereignisse, erinnerungen: aufgaben)
        einrichten = text == nil
    }
}