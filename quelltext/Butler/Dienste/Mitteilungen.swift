// Mitteilungen aufs iPhone (Auftrag 026). Gefragt wird erst, wenn der Nutzer auf „einschalten“ tippt.
// Die App holt sich von Apple eine Zustell-Kennung und gibt sie nur an den Dienst zu Hause.
// Der Text einer Mitteilung ist ein fester Satz ohne Inhalte.
import SwiftUI
import UIKit
import UserNotifications

@MainActor
final class Mitteilungen: NSObject, ObservableObject {
    static let gemeinsam = Mitteilungen()

    @Published private(set) var kennung: String?
    @Published private(set) var erlaubt = false
    @Published private(set) var abgelehnt = false

    func pruefen() async {
        let stand = await UNUserNotificationCenter.current().notificationSettings()
        erlaubt = stand.authorizationStatus == .authorized
        abgelehnt = stand.authorizationStatus == .denied
        if erlaubt {
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    func einschalten() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        await pruefen()
    }

    func merken(_ daten: Data) {
        kennung = daten.map { String(format: "%02x", $0) }.joined()
    }
}

/// Nimmt nur Apples Antwort mit der Zustell-Kennung entgegen.
final class AppEmpfang: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in
            Mitteilungen.gemeinsam.merken(deviceToken)
        }
    }
}
