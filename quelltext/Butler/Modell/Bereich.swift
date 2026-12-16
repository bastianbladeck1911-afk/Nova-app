// Die Bereiche des Seitenmenüs (Auftrag 023). Reihenfolge und Wortlaut nach dem Wunsch vom 11.12.2026.
// Bewusst kein Chatverlauf im Menü. Nur Text und Namen von Symbolen, keine Logik.
import Foundation

enum Bereich: String, CaseIterable, Identifiable, Hashable {
    case projekte, dashboard, haus, browser, labor, hintergrund, einstellungen

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .projekte: return "Stand"
        case .dashboard: return "Dashboard"
        case .haus: return "Haussteuerung"
        case .browser: return "Browser"
        case .labor: return "Trading-Lab"
        case .hintergrund: return "Hintergrundaufgaben"
        case .einstellungen: return "Einstellungen"
        }
    }

    var untertitel: String {
        switch self {
        case .projekte: return "Was gerade läuft und was auf dich wartet"
        case .dashboard: return "Termine, Erinnerungen und mehr auf einen Blick"
        case .haus: return "Licht, Szenen, Temperatur und Wetter"
        case .browser: return "Beim Mini-PC anmelden und tippen"
        case .labor: return "Nur Spielgeld, nur zum Ansehen"
        case .hintergrund: return "Was Nova im Hintergrund prüft"
        case .einstellungen: return "Verbindung, Aussehen und was Nova darf"
        }
    }

    /// Name eines Symbols aus der Symbolsammlung des iPhones.
    var symbol: String {
        switch self {
        case .projekte: return "folder"
        case .dashboard: return "square.grid.2x2"
        case .haus: return "house"
        case .browser: return "safari"
        case .labor: return "chart.xyaxis.line"
        case .hintergrund: return "gearshape.2"
        case .einstellungen: return "slider.horizontal.3"
        }
    }

    /// Bereiche, die erst mit der Verbindung nach Hause Inhalt bekommen. Sie zeigen bis dahin nur diesen Satz.
    var nochNichtVerbunden: String? {
        switch self {
        case .projekte:
            return "Hier siehst du später, woran Nova für dich baut. Diese Seite ist noch nicht fertig. Bis dahin steht hier nichts, auch keine Beispiele."
        case .dashboard, .haus, .browser, .labor, .hintergrund, .einstellungen:
            return nil
        }
    }
}

/// Die Wahl „Aussehen“ in den Einstellungen. Das Einzige, was die App dauerhaft speichert.
enum Aussehen: String, CaseIterable, Identifiable {
    case automatisch, hell, dunkel

    static let merkname = "aussehen"

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .automatisch: return "Automatisch"
        case .hell: return "Hell"
        case .dunkel: return "Dunkel"
        }
    }
}
