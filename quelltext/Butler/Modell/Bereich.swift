// Die vier Bereiche des Seitenmenüs (Auftrag 023). Reihenfolge und Wortlaut nach dem Wunsch vom 11.12.2026.
// Bewusst kein Chatverlauf im Menü. Nur Text und Namen von Symbolen, keine Logik.
import Foundation

enum Bereich: String, CaseIterable, Identifiable, Hashable {
    case projekte, dashboard, haus, einstellungen

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .projekte: return "Meine Projekte"
        case .dashboard: return "Dashboard"
        case .haus: return "Haussteuerung"
        case .einstellungen: return "Einstellungen"
        }
    }

    var untertitel: String {
        switch self {
        case .projekte: return "Was Nova für dich baut"
        case .dashboard: return "Termine, Erinnerungen und mehr auf einen Blick"
        case .haus: return "Licht, Heizung und mehr zu Hause"
        case .einstellungen: return "Aussehen und was Nova darf"
        }
    }

    /// Name eines Symbols aus der Symbolsammlung des iPhones.
    var symbol: String {
        switch self {
        case .projekte: return "folder"
        case .dashboard: return "square.grid.2x2"
        case .haus: return "house"
        case .einstellungen: return "slider.horizontal.3"
        }
    }

    /// Bereiche, die erst mit der Verbindung nach Hause Inhalt bekommen. Sie zeigen bis dahin nur diesen Satz.
    var nochNichtVerbunden: String? {
        switch self {
        case .projekte:
            return "Hier siehst du später, woran Nova für dich baut. Dafür muss die App erst sicher mit Nova zu Hause verbunden sein. Bis dahin steht hier nichts, auch keine Beispiele."
        case .haus:
            return "Hier schaltest du später Licht und mehr, nach Räumen sortiert. Dafür muss die App erst sicher mit Nova zu Hause verbunden sein. Bis dahin schaltet hier nichts."
        case .dashboard, .einstellungen:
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
