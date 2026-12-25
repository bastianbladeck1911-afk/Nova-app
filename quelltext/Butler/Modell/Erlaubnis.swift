// Die sieben Erlaubnisse, um die die App bittet (Auftrag 023; Kamera seit Auftrag 025), mit allen Texten dazu. Keine Logik, kein Zugriff.
// Jede Erlaubnis wird erst abgefragt, wenn der Nutzer die Funktion zum ersten Mal benutzt, nie beim Start.
// „infoSchluessel“ ist der Name, unter dem der Erlaubnis-Text im App-Paket steht (quelltext/project.yml).
// Fehlt er dort, beendet das iPhone die App bei der Abfrage. Ein Test prüft deshalb, dass alle sieben da sind.
import Foundation

enum ErlaubnisArt: String, CaseIterable, Identifiable, Hashable {
    case kalender, erinnerungen, kontakte, fotos, mikrofon, sprache, kamera

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .kalender: return "Kalender"
        case .erinnerungen: return "Erinnerungen"
        case .kontakte: return "Kontakte"
        case .fotos: return "Fotos"
        case .mikrofon: return "Mikrofon"
        case .sprache: return "Spracherkennung"
        case .kamera: return "Kamera"
        }
    }

    var symbol: String {
        switch self {
        case .kalender: return "calendar"
        case .erinnerungen: return "checklist"
        case .kontakte: return "person.2"
        case .fotos: return "photo.on.rectangle"
        case .mikrofon: return "mic"
        case .sprache: return "waveform"
        case .kamera: return "camera"
        }
    }

    /// Wozu Nova die Erlaubnis in dieser Version nutzt.
    var wozu: String {
        switch self {
        case .kalender: return "Nova zeigt in „Mein Tag“ und im Dashboard Termine deiner Auswahl für die nächsten sieben Tage."
        case .erinnerungen: return "Nova zeigt in „Mein Tag“ und im Dashboard offene Erinnerungen deiner ausgewählten Listen."
        case .kontakte: return "Nova zählt, wie viele Kontakte du hast. Mehr passiert in dieser Version nicht."
        case .fotos: return "Nova zählt, wie viele Fotos du freigibst. Mehr passiert in dieser Version nicht."
        case .mikrofon: return "Du sprichst, und Nova schreibt deine Worte in die Chatzeile."
        case .sprache: return "Das iPhone macht aus deinen Worten Text für die Chatzeile."
        case .kamera: return "Du scannst einmal das Bild am Monitor zu Hause. So lernt die App, wo Nova wohnt."
        }
    }

    /// Was Nova damit nicht tut.
    var grenze: String {
        switch self {
        case .kalender: return "Nova trägt nichts ein, ändert nichts und löscht nichts. Fragst du Nova nach Terminen, gehen sie dafür an deinen Mini-PC und an die KI."
        case .erinnerungen: return "Nova hakt nichts ab, ändert nichts und löscht nichts. Fragst du Nova danach, gehen sie dafür an deinen Mini-PC und an die KI."
        case .kontakte: return "Nova liest keine Namen und keine Nummern. Nur die Anzahl, und die bleibt auf deinem iPhone."
        case .fotos: return "Nova sieht sich kein Foto an und ändert keines. Nur die Anzahl, und die bleibt auf deinem iPhone."
        case .mikrofon: return "Nova hört erst zu, wenn du auf das Mikrofon tippst, und hört auf, wenn du auf Stopp tippst. Der Ton wird nicht gespeichert und verlässt dein iPhone nicht."
        case .sprache: return "Die Erkennung läuft nur auf deinem iPhone. Geht das einmal nicht ohne Internet, nimmt Nova gar nicht erst auf."
        case .kamera: return "Die Kamera läuft nur, solange die Seite zum Koppeln offen ist. Nova nimmt kein Foto auf und speichert kein Bild."
        }
    }

    var infoSchluessel: String {
        switch self {
        case .kalender: return "NSCalendarsFullAccessUsageDescription"
        case .erinnerungen: return "NSRemindersFullAccessUsageDescription"
        case .kontakte: return "NSContactsUsageDescription"
        case .fotos: return "NSPhotoLibraryUsageDescription"
        case .mikrofon: return "NSMicrophoneUsageDescription"
        case .sprache: return "NSSpeechRecognitionUsageDescription"
        case .kamera: return "NSCameraUsageDescription"
        }
    }

    /// Der Weg, auf dem der Nutzer die Erlaubnis selbst zurücknimmt.
    var zuruecknehmen: String {
        "So nimmst du die Erlaubnis zurück: iPhone-Einstellungen, dann Apps, dann Nova. Dort „\(titel)“ ausschalten. Der Knopf oben bringt dich direkt hin."
    }
}

enum ErlaubnisStand: Equatable {
    case offen        // noch nie gefragt
    case erlaubt
    case auswahl      // nur ein Teil ist freigegeben (Fotos, Kontakte)
    case abgelehnt
    case gesperrt     // vom iPhone verboten, zum Beispiel durch Bildschirmzeit

    var kurz: String {
        switch self {
        case .offen: return "Noch nicht gefragt"
        case .erlaubt: return "Erlaubt"
        case .auswahl: return "Auswahl erlaubt"
        case .abgelehnt: return "Nicht erlaubt"
        case .gesperrt: return "Vom iPhone gesperrt"
        }
    }

    /// Darf die App lesen?
    var lesbar: Bool { self == .erlaubt || self == .auswahl }
}
