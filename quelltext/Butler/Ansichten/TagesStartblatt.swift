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

    private var blatt: Startblatt {
        // „Verbunden“ heißt hier: Der Nova-Server hat in dieser Sitzung geantwortet (die Basis ist da) und seither
        // ist kein Fehlschlag gemeldet. Der beim Start nur angenommene Stand ohne Antwort gilt als unbekannt.
        let netz: Startblatt.Netz = nova.stand == .verbunden && nova.basis != nil ? .verbunden
            : nova.stand == .nichtErreichbar ? .nichtErreichbar : .unbekannt
        // Die Zahl der Entscheidungen gilt nur als bekannt, wenn der Kartenstand vollständig vom Nova-Server kam.
        var wartend: Int?
        if netz == .verbunden && !nova.kartenstandFehlt {
            wartend = nova.fragen.filter { !nova.offeneAntworten.contains($0.kennung) }.count
                + nova.auftragsliste.sichtbar.filter { !nova.auftragsliste.gesperrt($0) }.count
        }
        return Startblatt.bilden(planLesbar: mappe.bereit, plan: mappe.plan, netz: netz, wartend: wartend,
                                 abgleichOffen: nova.buch?.offen == true, jetzt: jetzt)
    }

    var body: some View {
        let b = blatt
        VStack(alignment: .leading, spacing: 12) {
            zustand(b)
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

    // MARK: Zustandszeile · eine Zeile, klein, ohne Symbolteppich. Ein Symbol nur bei einer Störung.

    @ViewBuilder private func zustand(_ b: Startblatt) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if b.statusIstStoerung {
                Image(systemName: "icloud.slash").accessibilityHidden(true)
            }
            Text(b.status).fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote)
        .foregroundStyle(b.statusIstStoerung ? farbe.tinte : neben)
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
