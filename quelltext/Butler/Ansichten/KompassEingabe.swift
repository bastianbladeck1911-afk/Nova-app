import SwiftUI

struct KompassEingabe: View {
    @EnvironmentObject private var nova: Nova
    @EnvironmentObject private var mappe: Tagesmappe
    @Binding var notiz: Schnellnotiz
    @FocusState.Binding var schreibt: Bool
    let gespeichert: UUID?
    let sitzung: Bool
    let bearbeiten: (Tagesaufgabe) -> Void
    let details: (Tagesaufgabe) -> Void
    let abgeschlossen: (UUID) -> Void

    private var offen: Bool { schreibt || !nova.einwurf.isEmpty }
    private var gueltig: Bool {
        nova.einwurf.count <= 160 && !nova.einwurf.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var vorschlag: Date? { Tageshilfe.vorschlag(nova.einwurf, jetzt: Date()) }
    private var projekt: String {
        if let name = notiz.projekt { return name.rawValue }
        let auto = Tagesprojekt.vorschlag(nova.einwurf)
        return auto == .offen ? "Projekt" : auto.rawValue
    }

    var body: some View {
        VStack(spacing: 4) {
            if let id = gespeichert, nova.einwurf.isEmpty,
               let a = mappe.plan.punkte.first(where: { $0.id == id }) {
                Button { schreibt = false; bearbeiten(a) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("Lokal gespeichert · " + ablageort(a)).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "pencil")
                    }.frame(minHeight: 44).padding(.horizontal, 10)
                }
                .font(KP.dm(14, fett: true)).foregroundStyle(KP.gold)
                .accessibilityLabel("Lokal gespeichert · " + ablageort(a) + " · Ändern")
                .accessibilityIdentifier("einwurf-gesichert")
            }
            if offen && !mappe.meldung.isEmpty {
                Text(mappe.meldung).font(KP.dm(14)).foregroundStyle(KP.gold)
            }
            VStack(spacing: 0) {
                if offen { auswahl }
                HStack(spacing: 6) {
                    Button {
                        details(notiz.entwurf(nova.einwurf, jetzt: Date()))
                    } label: {
                        KPSymbol.plus.bild(18).frame(width: 44, height: 44)
                            .background(KP.wald.opacity(0.08), in: Circle())
                    }.accessibilityLabel("Mit Datum oder Projekt festhalten")
                        .accessibilityIdentifier("start-einwurf").disabled(!mappe.bereit)

                    let platz = sitzung ? "Sitzungspunkt …" : "Gedanke festhalten …"
                    TextField(platz, text: $nova.einwurf, prompt: Text(platz).foregroundColor(KP.wald.opacity(0.72)),
                              axis: .vertical)
                        .lineLimit(1...3).focused($schreibt)
                        .autocorrectionDisabled(true).font(KP.dm(16))
                        .frame(minHeight: 44).accessibilityIdentifier("kompass-eingabe")
                        .disabled(!mappe.bereit)
                    if offen {
                        Button(action: festhalten) {
                            Image(systemName: "checkmark").font(.body.bold()).foregroundStyle(KP.creme)
                                .frame(width: 44, height: 44)
                                .background(KP.wald.opacity(gueltig ? 1 : 0.38), in: Circle())
                        }.accessibilityLabel("Gedanke speichern").accessibilityIdentifier("kompass-speichern")
                            .disabled(!mappe.bereit || !gueltig)
                    } else if sitzung {
                        Button { schreibt = true } label: {
                            Image(systemName: "pencil").foregroundStyle(KP.creme)
                                .frame(width: 44, height: 44).background(KP.wald, in: Circle())
                        }.accessibilityLabel("Punkt notieren").disabled(!mappe.bereit)
                    } else {
                        NavigationLink(value: ChatEinstieg.mikrofon) {
                            KPSymbol.mic.bild(23).foregroundStyle(KP.creme)
                                .frame(width: 44, height: 44).background(KP.wald, in: Circle())
                        }.accessibilityLabel("Mit Nova sprechen")
                            .disabled(nova.basisLaedt || nova.unterwegs != nil || nova.chatUngeklaert)
                    }
                }
            }
            .padding(7).foregroundStyle(KP.wald).background(KP.creme, in: RoundedRectangle(cornerRadius: 28))
        }
        .sensoryFeedback(.success, trigger: gespeichert) { _, neu in neu != nil }
    }

    private var auswahl: some View {
        HStack(spacing: 4) {
            ScrollView(.horizontal) {
                HStack(spacing: 9) {
                    Menu {
                        Projektwahl(notiz: $notiz)
                    } label: {
                        HStack(spacing: 5) { Text(projekt); Image(systemName: "chevron.down").font(.caption2) }
                            .frame(minHeight: 44)
                    }.accessibilityLabel("Projekt wählen · " + projekt)
                    if let zeit = vorschlag {
                        let datum = zeit.formatted(.dateTime.day().month().hour().minute().locale(Locale(identifier: "de_DE")))
                        wahl(datum, aktiv: notiz.termin == zeit) {
                            notiz.termin = notiz.termin == zeit ? nil : zeit
                            notiz.heute = false
                        }
                    }
                    wahl("Heute", aktiv: notiz.heute) {
                        notiz.heute.toggle()
                        notiz.termin = nil
                    }.accessibilityIdentifier("einwurf-heute")
                }.padding(.horizontal, 8)
            }.scrollIndicators(.hidden)
            if nova.einwurf.count > 140 {
                Text("\(nova.einwurf.count)/160").foregroundStyle(nova.einwurf.count > 160 ? KP.rost : KP.wald)
            }
            if schreibt {
                Button { schreibt = false } label: {
                    Image(systemName: "keyboard.chevron.compact.down").frame(width: 44, height: 44)
                }.accessibilityLabel("Tastatur schließen").accessibilityIdentifier("einwurf-tastatur")
            }
        }.font(KP.dm(14, fett: true))
    }

    private func wahl(_ text: String, aktiv: Bool, aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            HStack(spacing: 5) {
                Image(systemName: aktiv ? "checkmark" : "plus").font(.caption.bold())
                Text(text)
            }.padding(.horizontal, 12).padding(.vertical, 7)
                .foregroundStyle(aktiv ? KP.creme : KP.wald)
                .background(aktiv ? KP.wald : KP.wald.opacity(0.07), in: Capsule())
                .frame(minHeight: 44)
        }.accessibilityAddTraits(aktiv ? .isSelected : [])
    }

    private func ablageort(_ a: Tagesaufgabe) -> String {
        if a.fertig { return "Erledigt" }
        if a.pausiert { return "Pausiert" }
        let tag = Tagesauswahl(mappe.plan, jetzt: Date())
        let ort = tag.heute.contains { $0.id == a.id } ? "Heute" :
            tag.spaeter.contains { $0.id == a.id } ? "Später" : "Eingang"
        return a.projekt == .offen ? ort : ort + " · " + a.projekt.rawValue
    }

    private func festhalten() {
        let jetzt = Date()
        let a = notiz.entwurf(nova.einwurf, jetzt: jetzt)
        guard a.gueltig, mappe.speichern(a) else { return }
        abgeschlossen(a.id)
    }
}

private struct Projektwahl: View {
    @Binding var notiz: Schnellnotiz
    var body: some View {
        Picker("Projekt", selection: $notiz.projekt) {
            Text("Automatisch").tag(nil as Tagesprojekt?)
            ForEach(Tagesprojekt.allCases) { p in
                Text(p.rawValue).tag(Optional(p))
            }
        }
    }
}

struct Mitschrift: View {
    @EnvironmentObject private var mappe: Tagesmappe
    @Binding var notiz: Schnellnotiz
    @Binding var editor: Tagesaufgabe?
    let schreibt: Bool
    let anfangen: () -> Void
    let beenden: () -> Void

    var body: some View {
        let zeilen = notiz.zeilen(mappe.plan)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Mitschrift").font(KP.titel(schreibt ? 29 : 41)).tracking(-1.3).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Fertig", action: beenden).font(KP.dm(15, fett: true))
                    .foregroundStyle(KP.gold).frame(minHeight: 44)
            }
            if !schreibt {
                Menu { Projektwahl(notiz: $notiz) } label: {
                    Label(notiz.projekt?.rawValue ?? "Projekt wählen", systemImage: "folder")
                    Image(systemName: "chevron.down").font(.caption)
                }
                .font(KP.dm(16, fett: true)).padding(.horizontal, 17)
                .frame(minHeight: 46).background(KP.creme.opacity(0.1), in: Capsule())
                .accessibilityIdentifier("sitzung-projekt")
                Text("Jeder Haken speichert einen Punkt auf diesem Gerät. Du findest ihn später im Eingang.")
                    .font(KP.dm(15)).foregroundStyle(KP.creme.opacity(0.83))
            }
            if !mappe.bereit {
                Button("Mein Tag erneut öffnen") { mappe.laden() }.frame(minHeight: 44)
            } else if zeilen.isEmpty && !schreibt {
                Button(action: anfangen) {
                    Label("Ersten Punkt notieren", systemImage: "pencil").font(KP.dm(16, fett: true))
                        .padding(.horizontal, 20).frame(minHeight: 50)
                        .foregroundStyle(KP.tief).background(KP.gold, in: Capsule())
                }.padding(.top, 14)
            } else {
                ForEach(Array(zeilen.enumerated()), id: \.element.id) { index, a in
                    Button { editor = a } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            Text(String(format: "%02d", zeilen.count-index))
                                .font(KP.dm(14, fett: true)).monospacedDigit().foregroundStyle(KP.gold)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: a.titel).font(KP.dm(18, fett: true)).strikethrough(a.fertig)
                                Text(a.projekt.rawValue).font(KP.dm(14)).foregroundStyle(KP.creme.opacity(0.75))
                            }
                            Spacer()
                            Image(systemName: "pencil").font(.caption)
                        }.frame(minHeight: 54).contentShape(Rectangle())
                    }.accessibilityIdentifier("sitzung-punkt-\(zeilen.count-index)")
                    Rectangle().fill(KP.creme.opacity(0.14)).frame(height: 1)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 16).foregroundStyle(KP.creme)
    }
}
