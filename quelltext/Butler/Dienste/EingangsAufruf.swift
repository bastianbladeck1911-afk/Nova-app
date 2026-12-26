import Foundation
import Combine
import SwiftUI
import AppIntents

// Der Kurzbefehl trifft keine Entscheidung, liest keinen Inhalt und erteilt keine Freigabe.
struct NovaEingangOeffnen: AppIntent {
    static var title: LocalizedStringResource = "Eingang öffnen"
    static var description = IntentDescription("Öffnet nach der Anmeldung den persönlichen Eingang.")
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    static var openAppWhenRun: Bool { true }

    @MainActor
    func perform() async throws -> some IntentResult {
        EingangsWunsch.gemeinsam.vormerken()
        return .result()
    }
}

struct NovaKurzbefehle: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NovaEingangOeffnen(), phrases: [
            "Öffne den Eingang in \(.applicationName)",
            "Zeige meinen Eingang in \(.applicationName)"
        ], shortTitle: "Eingang öffnen", systemImageName: "tray")
    }
}

struct EingangsAnfrage: Equatable {
    let erzeugt: Date
    func gueltig(am zeit: Date) -> Bool {
        let alter = zeit.timeIntervalSince(erzeugt)
        return alter >= 0 && alter <= 90
    }
    static func passend(_ ort: URL) -> Bool {
        ort.absoluteString == "novakompass://eingang"
    }
}

@MainActor final class EingangsWunsch: ObservableObject {
    static let gemeinsam = EingangsWunsch()
    @Published var anfrage: EingangsAnfrage?
    func vormerken() { anfrage = EingangsAnfrage(erzeugt: Date()) }
}

/// Verwendet dieselbe Anmeldesperre und denselben Navigationsstapel wie das App-Symbol.
struct GeraeteAufruf: ViewModifier {
    @ObservedObject var nova: Nova
    @Binding var weg: NavigationPath
    @Binding var menue: Bool
    @ObservedObject private var wunsch = EingangsWunsch.gemeinsam
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .onOpenURL { url in
                guard EingangsAnfrage.passend(url) else { return }
                wunsch.vormerken()
            }
            .onChange(of: wunsch.anfrage, initial: true) { _,_ in pruefen() }
            .onChange(of: phase) { _,neu in
                if neu == .background { wunsch.anfrage = nil }
                else if neu == .active { pruefen() }
            }
            .onChange(of: nova.basis?.sitzung) { alt,neu in
                if let alt, alt != neu { wunsch.anfrage = nil }
                else { pruefen() }
            }
            .onChange(of: nova.nurAufgaben) { _,_ in pruefen() }
            .onChange(of: nova.gekoppelt) { _,neu in
                if !neu { wunsch.anfrage = nil }
            }
    }
    private func pruefen() {
        guard let anfrage = wunsch.anfrage else { return }
        guard anfrage.gueltig(am: Date()) else { wunsch.anfrage = nil; return }
        guard phase == .active, nova.gekoppelt, nova.wurzelweg == .gespraech,
              let basis = nova.basis, !basis.sitzung.isEmpty,
              basis.eingeschraenkt != true else { return }
        wunsch.anfrage = nil
        // Keinen gerade geöffneten Editor verwerfen.
        guard weg.isEmpty else { return }
        menue = false
        weg.append(KompassZiel.eingang)
    }
}
