// Tages-Startblatt (Runde 4): der obere Teil der Karte „Heute“. Eine ruhige Zustandszeile, genau eine hervorgehobene
// Sache mit höchstens einer Aktion, darunter bis zu drei Aufgaben aus „Mein Tag“ mit echtem Hakenkreis.
// Was hier steht, entscheidet allein `Startblatt.bilden` (Modell, getestet). Diese Ansicht zeichnet nur.
// Farben nur aus Tiefblau. Das Hellblau erscheint genau einmal: am Kreis der nächsten Aufgabe.
// Schrift nur in Textstilen (wächst mit der Systemschrift), Fingerziele mindestens 44 Punkte.
import SwiftUI

struct TagesStartblatt: View {
    let jetzt: Date
    /// Bringt die wartende Karte im Gespräch ins Bild. Ohne diesen Weg zeigt das Blatt den Satz ohne Knopf.
    var entscheidungZeigen: (() -> Void)?

    @EnvironmentObject private var nova: Nova
    @EnvironmentObject private var mappe: Tagesmappe
    @Environment(\.colorScheme) private var schema
    @Environment(\.colorSchemeContrast) private var kontrast
    @Environment(\.dynamicTypeSize) private var schrift
    @Environment(\.accessibilityReduceMotion) private var ohneBewegung
    @ScaledMetric(relativeTo: .body) private var kreis: CGFloat = 26
    @State private var gehakt: Set<UUID> = []
    @State private var zuletztGehakt: UUID?

    private var farbe: Tiefblau { .fuer(schema) }
    /// Nebentext. Bei „Kontrast erhöhen“ in voller Tinte.
    private var neben: Color { kontrast == .increased ? farbe.tinte : farbe.tinte2 }
    private var strich: CGFloat { kontrast == .increased ? 2.5 : 1.75 }

    /// Runde 7: Die Ableitung aus dem laufenden Zustand liegt im Modell (`Startblatt.aus`) und ist dort getestet.
    private var blatt: Startblatt {
        Startblatt.aus(nova, planLesbar: mappe.bereit, plan: mappe.plan, jetzt: jetzt)
    }

    var body: some View {
        let b = blatt
        VStack(alignment: .leading, spacing: 12) {
            zustand(b)
            if !b.abgleichWeg.isEmpty { AbgleichVerweis(titel: b.abgleichWeg, tinte: farbe.tinte) }
            if !b.satz.isEmpty { dasEine(b) }
            if !b.zeilen.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(b.zeilen.enumerated()), id: \.element.id) { stelle, zeile in
                        reihe(zeile, vorn: stelle == 0 && b.eines == .aufgabe)
                    }
                }
                .animation(ohneBewegung ? nil : .novaHerein, value: b.zeilen)
            }
            if let id = zuletztGehakt, let letzter = mappe.schritt, letzter.aufgabe.id == id {
                Button {
                    mappe.rueckgaengig()
                    zuletztGehakt = nil
                } label: {
                    Label("Abhaken rückgängig", systemImage: "arrow.uturn.backward")
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: Mass.fingerziel)
                }
            }
            if !mappe.meldung.isEmpty {
                Text(mappe.meldung).font(.footnote).foregroundStyle(neben)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if b.aktion != .ersteAufgabe {
                NavigationLink { TagesplanAnsicht() } label: {
                    HStack(spacing: 6) {
                        Text(b.verweis).font(.subheadline.weight(.medium))
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).accessibilityHidden(true)
                    }
                    .foregroundStyle(farbe.tinte)
                    .frame(minHeight: Mass.fingerziel)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("startblatt-mein-tag")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Zustandszeile · eine Zeile, klein, ohne Symbolteppich. Ein Symbol nur bei einer Störung oder wenn
    // der Abgleich dich braucht. Der Satz sagt es immer selbst, das Symbol kommt nur dazu.

    @ViewBuilder private func zustand(_ b: Startblatt) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if b.statusIstStoerung {
                Image(systemName: "icloud.slash").accessibilityHidden(true)
            } else if b.brauchtKlaerung {
                Image(systemName: "exclamationmark.triangle").accessibilityHidden(true)
            }
            Text(b.status).fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote)
        .foregroundStyle(b.statusIstStoerung || b.brauchtKlaerung ? farbe.tinte : neben)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("startblatt-zustand")
    }

    // MARK: Das Eine · ein Satz, höchstens ein Knopf

    @ViewBuilder private func dasEine(_ b: Startblatt) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(b.satz)
                .font(.title3.weight(.semibold))
                .foregroundStyle(farbe.tinte)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            switch b.aktion {
            case .some(.entscheidungAnsehen):
                if let entscheidungZeigen {
                    Button { entscheidungZeigen() } label: { knopf(b.aktionstitel) }
                        .accessibilityHint("Zeigt die Karte im Gespräch")
                }
            case .some(.erneutOeffnen):
                Button { mappe.laden() } label: { knopf(b.aktionstitel) }
            case .some(.ersteAufgabe):
                NavigationLink { TagesplanAnsicht() } label: { knopf(b.aktionstitel) }
                    .accessibilityIdentifier("startblatt-mein-tag")
            case .none:
                EmptyView()
            }
        }
        .accessibilityIdentifier("startblatt-eines")
    }

    private func knopf(_ titel: String) -> some View {
        Text(titel)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(farbe.aufAktion)
            .padding(.horizontal, 18)
            .frame(minHeight: Mass.fingerziel)
            .background(Capsule().fill(farbe.aktion))
    }

    // MARK: Aufgabenzeile · links der Hakenkreis, daneben Titel und Zeit. Der Text führt zu „Mein Tag“.

    @ViewBuilder private func reihe(_ z: Startblatt.Zeile, vorn: Bool) -> some View {
        let fertig = gehakt.contains(z.id)
        let rand = vorn ? farbe.akzent : neben
        HStack(alignment: .center, spacing: 2) {
            Button { abhaken(z) } label: {
                ZStack {
                    Circle().strokeBorder(rand, lineWidth: strich)
                    if fertig {
                        Circle().fill(vorn ? farbe.akzent : farbe.aktion)
                        Image(systemName: "checkmark")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(farbe.aufAktion)
                    }
                }
                .frame(width: kreis, height: kreis)
                .frame(minWidth: Mass.fingerziel, minHeight: Mass.fingerziel)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(fertig || !mappe.bereit)
            .accessibilityLabel("Abhaken: " + z.titel)
            .accessibilityValue(fertig ? "erledigt" : "offen")
            NavigationLink { TagesplanAnsicht() } label: {
                Group {
                    if schrift.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 2) { titel(z, vorn: vorn, fertig: fertig); zeit(z) }
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            titel(z, vorn: vorn, fertig: fertig)
                            Spacer(minLength: 8)
                            zeit(z)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: Mass.fingerziel, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(z.vorlesen)
            .accessibilityHint("Öffnet Mein Tag")
        }
        .animation(ohneBewegung ? nil : .novaHerein, value: fertig)
    }

    private func titel(_ z: Startblatt.Zeile, vorn: Bool, fertig: Bool) -> some View {
        Text(z.titel)
            .font(vorn ? .headline : .body)
            .foregroundStyle(fertig ? neben : farbe.tinte)
            .strikethrough(fertig)
            .lineLimit(schrift.isAccessibilitySize ? 4 : 2)
            .multilineTextAlignment(.leading)
    }

    @ViewBuilder private func zeit(_ z: Startblatt.Zeile) -> some View {
        if !z.zeit.isEmpty {
            // „Überfällig“ steht als Wort da und zusätzlich kräftiger, nie nur als Farbe.
            Text(z.zeit)
                .font(.subheadline.weight(z.ueberfaellig ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(z.ueberfaellig ? farbe.tinte : neben)
                .lineLimit(1)
        }
    }

    /// Der Haken erscheint sofort, die Aufgabe wird kurz danach abgeschlossen (ohne Wartezeit bei „Bewegung reduzieren“).
    /// Abgeschlossen wird der dann aktuelle Stand der Aufgabe, über denselben Weg wie „Erledigt“ in „Mein Tag“.
    private func abhaken(_ z: Startblatt.Zeile) {
        guard mappe.bereit, !gehakt.contains(z.id),
              let vorher = mappe.plan.punkte.first(where: { $0.id == z.id }), vorher.aktiv else { return }
        gehakt.insert(z.id)
        Task { @MainActor in
            if !ohneBewegung { try? await Task.sleep(nanoseconds: 450_000_000) }
            // Nur abschließen, wenn die Aufgabe seit dem Tipp unverändert ist. Sonst würde eine Wiederholung,
            // die inzwischen anderswo erledigt wurde, ein zweites Mal weitergeschaltet.
            if var neu = mappe.plan.punkte.first(where: { $0.id == z.id }), neu.aktiv, neu.stand == vorher.stand {
                neu.abschliessen(am: Date())
                if mappe.speichern(neu) { zuletztGehakt = z.id }
            }
            gehakt.remove(z.id)
        }
    }
}

/// Runde 7 · Der Weg vom Blatt zum bestehenden Abgleich unter „Aufgaben“. Nur Navigation: kein Senden, keine Änderung.
/// Was dort möglich ist (erneut senden, Fassung wählen, Stand prüfen), bleibt dort und verlangt dort den eigenen Tipp.
struct AbgleichVerweis: View {
    let titel: String
    let tinte: Color

    var body: some View {
        NavigationLink(value: MeineSeite.aufgaben) {
            HStack(spacing: 6) {
                Text(titel).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(tinte)
            .frame(minHeight: Mass.fingerziel)
            .contentShape(Rectangle())
        }
        .accessibilityHint("Öffnet Aufgaben. Dort steht, was offen ist. Hier wird nichts gesendet.")
        .accessibilityIdentifier("startblatt-abgleich")
    }
}

/// Runde 7 · „Mein Tag“ in der lokalen Öffnung ohne Nova-Server (nach Face ID). Bewusst schlicht für eine Liste:
/// nur Text und genau ein Verweis je Zeile. Abgehakt und geändert wird in „Mein Tag“ selbst, nicht hier.
struct LokalerTagAbschnitt: View {
    @EnvironmentObject private var nova: Nova
    @EnvironmentObject private var mappe: Tagesmappe

    var body: some View {
        // Ohne Minutentakt: Die Liste zeichnet neu, sobald sich Plan oder Zustand ändern. „Überfällig“ kann bis dahin
        // um Minuten nachlaufen. Maßgeblich ist „Mein Tag“ selbst.
        let b: Startblatt = Startblatt.aus(nova, planLesbar: mappe.bereit, plan: mappe.plan, jetzt: Date())
        Section("Mein Tag") {
            Text(b.status).font(.footnote).accessibilityIdentifier("lokal-tag-zustand")
            if !b.satz.isEmpty { Text(b.satz) }
            ForEach(b.zeilen) { zeile in LokaleTageszeile(zeile: zeile) }
            if b.eines == .unlesbar {
                Button("Erneut öffnen") { mappe.laden() }
            } else {
                NavigationLink(b.verweis) { TagesplanAnsicht() }
                    .accessibilityIdentifier("lokal-mein-tag")
            }
        }
    }
}

/// Eine Aufgabe aus „Mein Tag“, nur zum Lesen. „Überfällig“ steht als Wort da.
struct LokaleTageszeile: View {
    let zeile: Startblatt.Zeile

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(zeile.titel)
            if !zeile.zeit.isEmpty {
                Text(zeile.zeit).font(.subheadline.weight(zeile.ueberfaellig ? .semibold : .regular)).monospacedDigit()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(zeile.vorlesen)
    }
}
