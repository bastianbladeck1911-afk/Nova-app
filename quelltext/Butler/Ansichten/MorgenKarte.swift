import SwiftUI
import EventKit
import Combine

struct MorgenKarte: View {
    @EnvironmentObject private var sprecher: Sprecher
    @EnvironmentObject private var nova: Nova
    @EnvironmentObject private var mappe: Tagesmappe
    @EnvironmentObject private var zuhoerer: Zuhoerer
    @Environment(\.scenePhase) private var phase
    @State private var erneuern = 0
    @State private var text: String?
    @State private var zugeklappt = false
    @State private var einrichten = false
    @State private var cedarFrage = false
    @State private var zumLesen: String?

    var body: some View {
        TimelineView(.everyMinute) { zeit in
            let jetzt = zeit.date
            if phase == .active && nova.basis != nil && Morgenblick.offen(jetzt) {
                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        zugeklappt.toggle()
                    } label: {
                        HStack {
                            Label("Heute", systemImage: "sunrise.fill").font(.headline)
                            Spacer()
                            Text(jetzt, format: .dateTime.weekday(.wide).day().month(.wide))
                                .font(.subheadline)
                            Image(systemName: zugeklappt ? "chevron.down" : "chevron.up")
                        }.frame(minHeight: 40).contentShape(Rectangle())
                    }
                    if !zugeklappt {
                        NavigationLink { TagesplanAnsicht() } label: {
                            Label("Mein Tag", systemImage: "checklist").font(.subheadline.weight(.medium))
                        }
                        if let text {
                            Text(text).font(.body).fixedSize(horizontal: false, vertical: true)
                            HStack {
                                if sprecher.spricht {
                                    Button("Stopp") { sprecher.stopp() }
                                } else if sprecher.wahl != "aus" {
                                    Button {
                                        if sprecher.wahl == "cedar" { zumLesen = text; cedarFrage = true }
                                        else { lesen() }
                                    } label: {
                                        Label(sprecher.wahl == "cedar" ? "Mit Cedar vorlesen" : "Vorlesen", systemImage: "speaker.wave.2")
                                    }.disabled(zuhoerer.hoert)
                                }
                                Spacer()
                                Button { erneuern += 1 } label: { Image(systemName: "arrow.clockwise") }
                                    .accessibilityLabel("Überblick aktualisieren")
                            }.font(.subheadline.weight(.medium)).frame(minHeight: 44)
                        } else if einrichten {
                            NavigationLink("Private Kalender und Listen auswählen") { PrivatwahlAnsicht() }
                        } else {
                            ProgressView("Ich schaue nach …")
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
            text = nil
            erneuern += 1
        }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)
            .debounce(for: .seconds(2), scheduler: RunLoop.main)) { _ in
                erneuern += 1
        }
        .onChange(of: mappe.plan.punkte) { _, _ in erneuern += 1 }
        .onChange(of: text) { _, neu in
            if zumLesen != neu { cedarFrage = false; zumLesen = nil }
        }
        .onChange(of: phase) { _, neu in
            if neu != .active { text = nil; cedarFrage = false; zumLesen = nil }
        }
        .alert("Mit Cedar vorlesen?", isPresented: $cedarFrage) {
            Button("Einmal vorlesen") {
                if let zumLesen, zumLesen == text, sprecher.wahl == "cedar" { lesen() }
                zumLesen = nil
            }
            Button("Abbrechen", role: .cancel) { zumLesen = nil }
        } message: {
            Text("Der kurze Überblick geht dafür an OpenAI. Wenn Cedar nicht verfügbar ist, übernimmt die iPhone-Stimme.")
        }
    }

    private func lesen() {
        guard let text, phase == .active, !zuhoerer.hoert, nova.basis != nil,
              Morgenblick.offen(Date()) else { return }
        sprecher.lies(text, mit: nova)
    }

    private func laden(_ jetzt: Date) async {
        let w = Privatwahl.aktuell
        let speicher = EKEventStore()
        let termine = !w.erlaubt(.event, in: speicher).isEmpty
        let listen = !w.erlaubt(.reminder, in: speicher).isEmpty
        var ereignisse: [Termin]?
        var aufgaben: [Aufgabe]?
        if termine {
            let t = await Task.detached { Leser.termine(ab: jetzt) }.value
            ereignisse = Uebersicht.ohneDoppelte(t, kalender: .current)
        }
        if listen { aufgaben = await Leser.aufgaben() }
        guard !Task.isCancelled, w == Privatwahl.aktuell, phase == .active, nova.basis != nil else { return }
        let lokal = mappe.plan.offen.filter { $0.faellig != nil }.map {
            Aufgabe(id: $0.id.uuidString, titel: $0.titel, faellig: $0.faellig)
        }
        if !lokal.isEmpty { aufgaben = (aufgaben ?? []) + lokal }
        text = Morgenblick.text(jetzt: jetzt, termine: ereignisse, erinnerungen: aufgaben)
        einrichten = text == nil
    }
}