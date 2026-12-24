import SwiftUI

struct PostAnsicht: View {
    @StateObject private var anmeldung = PostAnmeldung()
    @EnvironmentObject private var nova: Nova
    @Environment(\.scenePhase) private var phase
    @State private var post: PostLeser?
    @State private var beispiel = false
    @State private var liste: [PostBrief] = []
    @State private var suche = ""
    @State private var ungelesen = false
    @State private var meldung = ""
    @State private var vorgang: Task<Void, Never>?
    @State private var ausgewaehlt: PostBrief?

    var body: some View {
        List {
            if let post {
                Section {
                    Toggle("Nur ungelesene", isOn: $ungelesen)
                    Button("Neu laden") { laden(post.quelle, probe: beispiel, alt: post) }
                    Button(beispiel ? "Beispiel schließen" : "Sitzung trennen") { trennen() }
                } header: {
                    Text(post.quelle.rawValue + (beispiel ? " · Nur Testdaten" : " · Nur lesen"))
                } footer: {
                    Text("Die Erlaubnis gilt für das ganze eigene Postfach. Nova zeigt die letzten 20 Nachrichten aus dem Eingang. Lesen ändert nichts. Keine Anhänge, Bilder oder Weiterleitung an eine KI.")
                }
                Section("Posteingang") {
                    let treffer = liste.filter { (!ungelesen || $0.ungelesen) &&
                        (suche.isEmpty || ($0.betreff + " " + $0.von).localizedCaseInsensitiveContains(suche)) }
                    if treffer.isEmpty { Text("Keine passenden Nachrichten.") }
                    ForEach(treffer) { brief in
                        Button { ausgewaehlt = brief } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    if brief.ungelesen { Image(systemName: "envelope.badge").accessibilityLabel("Ungelesen") }
                                    Text(verbatim: brief.von).font(KP.dm(15))
                                    Spacer()
                                    if let datum = brief.datum { Text(datum, style: .date).font(KP.dm(12)) }
                                }
                                Text(verbatim: brief.betreff).font(KP.dm(17,fett: true))
                                Text(verbatim: brief.vorschau).font(KP.dm(13)).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }.buttonStyle(.plain)
                    }
                }
            } else {
                ForEach(PostQuelle.allCases) { dienst in
                    Section(dienst.rawValue) {
                        Button { laden(dienst, probe: true) } label: {
                            Label("Mit erfundener Mail testen", systemImage: "envelope.open")
                        }
                        Button("Bei \(dienst.rawValue) anmelden") { laden(dienst, probe: false) }
                            .disabled(Postprofil.ausPaket(dienst) == nil || vorgang != nil)
                        if Postprofil.ausPaket(dienst) == nil {
                            Text("Die offizielle Anmeldung ist vorbereitet. Die Freischaltung beim Anbieter fehlt noch.").font(KP.dm(13))
                        }
                    }
                }
                Section("So geht es nach der Freischaltung") {
                    Text("1. Tippe auf die Anmeldung bei deinem Anbieter.")
                    Text("2. Wähle dein eigenes Konto auf der offiziellen Seite. Gib deine Anmeldung nur dort ein.")
                    Text("3. Die Leseerlaubnis gilt für alle eigenen Mails. Erlaube nur das Lesen. Bei weiteren Rechten brich ab.")
                    Text("4. Tippe zum Abmelden auf „Sitzung trennen“. Die Sitzung endet auch, sobald Nova gesperrt wird.")
                    Text("5. Ein dauerhaft erteiltes Recht entfernst du bei deinem Anbieter unter den verbundenen Apps.")
                }
            }
            if vorgang != nil { ProgressView("Ich hole die Post …") }
            if !meldung.isEmpty { Text(meldung).font(KP.dm(16)) }
        }
        .navigationTitle("Meine Post")
        .searchable(text: $suche, prompt: "Absender oder Betreff")
        .sheet(item: $ausgewaehlt) { brief in
            if let post { BriefAnsicht(brief: brief, post: post, beispiel: beispiel) }
        }
        .onChange(of: nova.basis != nil) { _, an in if !an { trennen() } }
        .onChange(of: phase) { _, neu in if neu == .background { trennen() } }
        .onDisappear { trennen() }
    }

    private func trennen() {
        vorgang?.cancel()
        vorgang = nil
        anmeldung.abbrechen()
        post = nil
        ausgewaehlt = nil
        liste = []
        suche = ""
        meldung = ""
        ungelesen = false
    }

    private func laden(_ quelle: PostQuelle, probe: Bool, alt: PostLeser? = nil) {
        guard vorgang == nil, nova.basis != nil else { return }
        meldung = ""
        vorgang = Task {
            defer { if !Task.isCancelled { vorgang = nil } }
            do {
                let leser: PostLeser
                if let alt { leser = alt }
                else if probe { leser = .probe(quelle) }
                else { leser = try await anmeldung.starten(quelle) }
                let eintraege = try await leser.eingang()
                guard !Task.isCancelled, nova.basis != nil else { return }
                liste = eintraege
                beispiel = probe
                post = leser
            } catch {
                if !Task.isCancelled {
                    post = nil
                    liste = []
                    meldung = "Ich konnte das Postfach nicht öffnen. Du kannst es erneut versuchen."
                }
            }
        }
    }
}

private struct BriefAnsicht: View {
    let brief: PostBrief
    let post: PostLeser
    let beispiel: Bool
    @Environment(\.dismiss) private var ende
    @State private var text = "Ich lese …"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(verbatim: brief.von).font(KP.dm(15))
                    Text(verbatim: brief.betreff).font(KP.titel(23).bold())
                    Text(verbatim: text)
                }.frame(maxWidth: .infinity, alignment: .leading).padding()
            }
            .navigationTitle(beispiel ? "Erfundene Mail" : "Nur lesen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fertig") { ende() } }
            .task { text = (try? await post.lesen(brief)) ?? "Ich konnte diese Mail nicht öffnen." }
        }
    }
}