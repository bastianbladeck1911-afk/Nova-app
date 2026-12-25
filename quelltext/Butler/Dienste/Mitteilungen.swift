// Mitteilungen aufs iPhone (Auftrag 026). Gefragt wird erst, wenn der Nutzer auf „einschalten“ tippt.
// Die App holt sich von Apple eine Zustell-Kennung und gibt sie nur an den Dienst zu Hause.
// Der Text einer Mitteilung ist ein fester Satz ohne Inhalte.
import SwiftUI
import UIKit
import UserNotifications

@MainActor
final class Mitteilungen: NSObject, ObservableObject {
    static let gemeinsam = Mitteilungen()
    @Published var zuOeffnen: EntscheidungsHinweis?

    @Published private(set) var kennung: String?
    @Published private(set) var erlaubt = false
    @Published private(set) var abgelehnt = false
    @Published private(set) var fehlgeschlagen = false
    private var prueflauf = 0

    /// Eine Zustellkennung holt die App nur, solange dieses iPhone gekoppelt und nicht abgewiesen ist.
    /// Sonst meldet sie sich bei iOS ab: Dann stellt iOS dieser App nichts mehr zu, auch wenn der Nova-Server
    /// die Kennung noch kennt (getrenntes oder gesperrtes Gerät).
    func pruefen(gekoppelt: Bool = true) async {
        #if DEBUG && APP_TESTS && targetEnvironment(simulator)
        guard !SimulatorNetzsperre.aktiv else { return }
        #endif
        prueflauf += 1
        let versuch = prueflauf
        let stand = await UNUserNotificationCenter.current().notificationSettings()
        guard prueflauf == versuch, !Task.isCancelled else { return }
        erlaubt = stand.authorizationStatus == .authorized && !Tageshinweise.nurLokal
        abgelehnt = stand.authorizationStatus == .denied
        if erlaubt && gekoppelt {
            UIApplication.shared.registerForRemoteNotifications()
        } else {
            if !gekoppelt { UIApplication.shared.unregisterForRemoteNotifications() }
            kennung = nil
            fehlgeschlagen = false
        }
    }

    /// Beim Trennen oder wenn der Nova-Server dieses Gerät abweist. Wirkt auf dem iPhone selbst, ohne Verbindung.
    func abmelden() {
        Tageshinweise.gemeinsam.trennen()
        prueflauf += 1
        #if DEBUG && APP_TESTS && targetEnvironment(simulator)
        if !SimulatorNetzsperre.aktiv { UIApplication.shared.unregisterForRemoteNotifications() }
        #else
        UIApplication.shared.unregisterForRemoteNotifications()
        #endif
        kennung = nil
        fehlgeschlagen = false
    }

    func einschalten() async {
        #if DEBUG && APP_TESTS && targetEnvironment(simulator)
        guard !SimulatorNetzsperre.aktiv else { return }
        #endif
        Tageshinweise.nurLokal = false
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        await pruefen()
    }

    func gescheitert() {
        kennung = nil
        fehlgeschlagen = erlaubt
    }

    func merken(_ daten: Data) {
        guard erlaubt, !daten.isEmpty else { return }
        fehlgeschlagen = false
        kennung = daten.map { String(format: "%02x", $0) }.joined()
    }
}

/// Ein Tipp ist nur Navigation. Keine Text- oder Antwortaktionen registrieren.
final class AppEmpfang: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey:Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    // In der offenen App genügt ein lautloses Banner. Fernmeldungen für Freigaben
    // bleiben wie bisher in der geschützten Aufgabenansicht.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                             willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        guard notification.request.trigger is UNCalendarNotificationTrigger,
              notification.request.identifier.hasPrefix("nova.tag.") else { return [] }
        let aktiv = await MainActor.run { Tageshinweise.gemeinsam.aktiv }
        return aktiv ? [.banner] : []
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                             didReceive response: UNNotificationResponse) async {
        guard let hinweis = EntscheidungsHinweis(response.notification.request.content.userInfo,
                  standardaktion: response.actionIdentifier == UNNotificationDefaultActionIdentifier) else { return }
        await MainActor.run { Mitteilungen.gemeinsam.zuOeffnen = hinweis }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Task { @MainActor in Mitteilungen.gemeinsam.gescheitert() }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in
            Mitteilungen.gemeinsam.merken(deviceToken)
        }
    }
}
