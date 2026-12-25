import SwiftUI
import UserNotifications
import UIKit

/// Ausschließlich lokale Erinnerungen. Der Auftrag an iOS enthält weder Titel der
/// Aufgabe noch Kennungen, Adressen oder Daten aus dem Tagesplan.
@MainActor
final class Tageshinweise: ObservableObject {
    static let gemeinsam = Tageshinweise()
    private static let praefix = "nova.tag."
    private static let schalter = "Tageshinweise.aktiv"
    private static let beginn = "Tageshinweise.ab"
    private static let schluss = "Tageshinweise.bis"
    private static let pause = "Tageshinweise.pause"
    // Die gemeinsame iOS-Erlaubnis schaltet nicht nebenbei Push vom Mini-PC ein.
    // Auf Geräten mit bereits aktivem Push ändert sich dadurch nichts.
    static var nurLokal: Bool {
        get { UserDefaults.standard.bool(forKey: "Tageshinweise.nurLokal") }
        set { UserDefaults.standard.set(newValue, forKey: "Tageshinweise.nurLokal") }
    }

    @Published private(set) var aktiv: Bool
    @Published private(set) var fenster: Hinweisfenster
    @Published private(set) var fragt = false
    @Published private(set) var gesperrt = false
    @Published private(set) var fehler = false
    private var lauf = 0
    private var arbeitet = false
    private var restzeit: UIBackgroundTaskIdentifier = .invalid
    private var naechste: [Date]?

    private init() {
        let wahl = UserDefaults.standard
        aktiv = wahl.bool(forKey: Self.schalter)
        let ab = wahl.integer(forKey: Self.beginn)
        let bis = wahl.integer(forKey: Self.schluss)
        fenster = Hinweisfenster(ab: (5...14).contains(ab) ? ab : 8,
                                 bis: (15...23).contains(bis) ? bis : 21,
                                 pauseSeit: wahl.object(forKey: Self.pause) as? Date)
    }

    func erlauben(_ mappe: Tagesmappe) async {
        #if DEBUG && APP_TESTS && targetEnvironment(simulator)
        guard !SimulatorNetzsperre.aktiv else { return }
        #endif
        guard !fragt, mappe.bereit else { return }
        fragt = true
        defer { fragt = false }
        let start = lauf
        let dienst = UNUserNotificationCenter.current()
        let status = await dienst.notificationSettings().authorizationStatus
        guard start == lauf, mappe.bereit else { return }
        if status != .authorized { Self.nurLokal = true }
        do {
            let erlaubt = try await dienst.requestAuthorization(options: [.alert, .sound])
            guard start == lauf, mappe.bereit else { return }
            gesperrt = !erlaubt
            guard erlaubt else { ausschalten(); return }
            aktiv = true
            UserDefaults.standard.set(true, forKey: Self.schalter)
            aktualisieren(mappe.plan)
        } catch { if start == lauf { fehler = true } }
    }

    func ausschalten() {
        lauf += 1
        aktiv = false
        UserDefaults.standard.set(false, forKey: Self.schalter)
        fehler = false
        vorplanen([])
    }

    func trennen() {
        ausschalten()
        fenster = Hinweisfenster()
        for key in [Self.beginn, Self.schluss, Self.pause] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    func aendern(_ neu: Hinweisfenster, plan: Tagesplan) {
        fenster = neu
        let wahl = UserDefaults.standard
        wahl.set(neu.ab, forKey: Self.beginn)
        wahl.set(neu.bis, forKey: Self.schluss)
        wahl.set(neu.pauseSeit, forKey: Self.pause)
        aktualisieren(plan)
    }

    func aktualisieren(_ plan: Tagesplan) {
        guard aktiv else { return }
        vorplanen(fenster.zeiten(plan, jetzt: Date()))
    }

    // Ein einziger Schreiber. Wenn mehrere Änderungen während einer iOS-Anfrage
    // eintreffen, gleicht der letzte Stand auch bereits begonnene Aufträge ab.
    private func vorplanen(_ zeiten: [Date]) {
        #if DEBUG && APP_TESTS && targetEnvironment(simulator)
        guard !SimulatorNetzsperre.aktiv else { return }
        #endif
        naechste = zeiten
        guard !arbeitet else { return }
        arbeitet = true
        // Auch beim direkten Sperren nach „Erledigt“ muss iOS noch Zeit zum
        // Entfernen der Erinnerung haben. Der Auftrag enthält nur Zeitpunkte.
        restzeit = UIApplication.shared.beginBackgroundTask(withName: "Tageshinweise") { [weak self] in
            Task { @MainActor in self?.beenden() }
        }
        Task {
            defer { arbeitet = false; beenden() }
            while let zeiten = naechste {
                naechste = nil
                await abgleichen(zeiten)
            }
        }
    }

    private func beenden() {
        let id = restzeit
        guard id != .invalid else { return }
        restzeit = .invalid
        UIApplication.shared.endBackgroundTask(id)
    }

    private func abgleichen(_ zeiten: [Date]) async {
        let dienst = UNUserNotificationCenter.current()
        let status = await dienst.notificationSettings().authorizationStatus
        guard naechste == nil else { return }
        fehler = false
        gesperrt = status == .denied
        let ziel = aktiv && status == .authorized ? zeiten : []
        let anfragen = await dienst.pendingNotificationRequests()
        let vorhanden = Set(anfragen.map(\.identifier).filter { $0.hasPrefix(Self.praefix) })
        let angezeigt = await dienst.deliveredNotifications()
        guard naechste == nil else { return }
        let alte = angezeigt.map { $0.request.identifier }.filter { $0.hasPrefix(Self.praefix) }
        if !alte.isEmpty { dienst.removeDeliveredNotifications(withIdentifiers: alte) }

        let geplant = ziel.map { Self.praefix + String(Int($0.timeIntervalSince1970)) }
        let entfernen = vorhanden.subtracting(geplant)
        if !entfernen.isEmpty { dienst.removePendingNotificationRequests(withIdentifiers: Array(entfernen)) }

        for (zeit, id) in zip(ziel, geplant) where !vorhanden.contains(id) && zeit > Date() {
            guard naechste == nil else { return }
            let inhalt = UNMutableNotificationContent()
            inhalt.title = "Mein Tag"
            inhalt.body = "In Nova wartet dein nächster Schritt."
            inhalt.sound = .default
            let teile = Calendar.current.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: zeit)
            let ausloeser = UNCalendarNotificationTrigger(dateMatching: teile, repeats: false)
            let auftrag = UNNotificationRequest(identifier: id, content: inhalt, trigger: ausloeser)
            do { try await dienst.add(auftrag) }
            catch { fehler = true }
        }
    }
}
