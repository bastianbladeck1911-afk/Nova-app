// Stand und Abfrage der sieben Erlaubnisse (Auftrag 023; Kamera seit Auftrag 025). Entscheiden tut immer das iPhone, nie die App.
// Gefragt wird nur, wenn der Nutzer eine Funktion antippt, nie beim Start. Zurücknehmen kann er jede Erlaubnis
// in den iPhone-Einstellungen; die App liest den Stand neu, sobald sie wieder vorne ist.
// Hier wird nichts gelesen außer dem Stand selbst, nichts gespeichert und nichts gesendet.
import SwiftUI
import EventKit
import Contacts
import Photos
import AVFoundation
import Speech

@MainActor
final class Erlaubnisse: ObservableObject {
    /// Stand jeder Erlaubnis, wie ihn das iPhone zuletzt genannt hat.
    @Published private(set) var alle: [ErlaubnisArt: ErlaubnisStand] = [:]

    init() {
        auffrischen()
    }

    func stand(_ art: ErlaubnisArt) -> ErlaubnisStand {
        alle[art] ?? .offen
    }

    /// Liest den Stand aller Erlaubnisse neu. Fragt niemanden und löst kein Fenster aus.
    func auffrischen() {
        var neu: [ErlaubnisArt: ErlaubnisStand] = [:]
        for art in ErlaubnisArt.allCases {
            neu[art] = ErlaubnisAbfrage.lesen(art)
        }
        if neu != alle {
            alle = neu
        }
    }

    /// Bittet das iPhone, den Nutzer zu fragen. Wurde schon einmal entschieden, zeigt das iPhone nichts mehr.
    func fragen(_ art: ErlaubnisArt) async {
        await ErlaubnisAbfrage.fragen(art)
        auffrischen()
    }
}

/// Die Aufrufe an das iPhone. Bewusst nicht an die Oberfläche gebunden: Das iPhone antwortet auf eigenen Fäden.
enum ErlaubnisAbfrage {
    static func lesen(_ art: ErlaubnisArt) -> ErlaubnisStand {
        switch art {
        case .kalender:
            return ausKalender(EKEventStore.authorizationStatus(for: .event))
        case .erinnerungen:
            return ausKalender(EKEventStore.authorizationStatus(for: .reminder))
        case .kontakte:
            switch CNContactStore.authorizationStatus(for: .contacts) {
            case .authorized: return .erlaubt
            case .notDetermined: return .offen
            case .denied: return .abgelehnt
            case .restricted: return .gesperrt
            default: return .auswahl          // ab iOS 18: der Nutzer hat nur einen Teil freigegeben
            }
        case .fotos:
            switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
            case .authorized: return .erlaubt
            case .limited: return .auswahl
            case .notDetermined: return .offen
            case .restricted: return .gesperrt
            default: return .abgelehnt
            }
        case .mikrofon:
            switch AVAudioApplication.shared.recordPermission {
            case .granted: return .erlaubt
            case .undetermined: return .offen
            default: return .abgelehnt
            }
        case .sprache:
            switch SFSpeechRecognizer.authorizationStatus() {
            case .authorized: return .erlaubt
            case .notDetermined: return .offen
            case .restricted: return .gesperrt
            default: return .abgelehnt
            }
        case .kamera:
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: return .erlaubt
            case .notDetermined: return .offen
            case .restricted: return .gesperrt
            default: return .abgelehnt
            }
        }
    }

    /// Kalender und Erinnerungen: Lesen geht nur mit vollem Zugriff. „Nur hinzufügen“ reicht zum Anzeigen nicht.
    private static func ausKalender(_ stand: EKAuthorizationStatus) -> ErlaubnisStand {
        switch stand {
        case .fullAccess: return .erlaubt
        case .notDetermined: return .offen
        case .restricted: return .gesperrt
        default: return .abgelehnt
        }
    }

    static func fragen(_ art: ErlaubnisArt) async {
        switch art {
        case .kalender:
            _ = try? await EKEventStore().requestFullAccessToEvents()
        case .erinnerungen:
            _ = try? await EKEventStore().requestFullAccessToReminders()
        case .kontakte:
            _ = try? await CNContactStore().requestAccess(for: .contacts)
        case .fotos:
            _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        case .mikrofon:
            _ = await AVAudioApplication.requestRecordPermission()
        case .sprache:
            await withCheckedContinuation { (weiter: CheckedContinuation<Void, Never>) in
                SFSpeechRecognizer.requestAuthorization { _ in
                    weiter.resume()
                }
            }
        case .kamera:
            _ = await AVCaptureDevice.requestAccess(for: .video)
        }
    }
}
