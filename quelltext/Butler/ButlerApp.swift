// Einstieg der App (Auftrag 025: Anbindung an Nova auf dem Mini-PC).
// Die App redet mit genau einer Gegenstelle: dem Dienst auf dem Mini-PC, im privaten Netz, nach einmaligem Koppeln.
// Im Quelltext steht keine Adresse und kein Schlüssel. Kontakte und Fotos bleiben auf dem iPhone; Termine und Erinnerungen gehen nur bei einer Frage danach an Nova.
// Sie fragt beim Start nach keiner Erlaubnis; gefragt wird erst, wenn der Nutzer eine Funktion antippt.
import SwiftUI

@main
struct ButlerApp: App {
    @UIApplicationDelegateAdaptor(AppEmpfang.self) private var empfang

    var body: some Scene {
        WindowGroup {
            #if DEBUG && APP_TESTS && targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("-startblatttest") {
                TagesStartblattProbeAnsicht()
            } else if ProcessInfo.processInfo.arguments.contains("-kompasseinwurf") {
                KompassEinwurfProbe()
            } else if ProcessInfo.processInfo.arguments.contains("-morgenkartentest") {
                MorgenKarteProbeAnsicht()
            } else if ProcessInfo.processInfo.arguments.contains("-raumtest") {
                RaumtestAnsicht()
            } else if ProcessInfo.processInfo.arguments.contains("-kartentest") {
                KartentestAnsicht()
            } else {
                WurzelAnsicht()
            }
            #else
            WurzelAnsicht()
            #endif
        }
    }
}
