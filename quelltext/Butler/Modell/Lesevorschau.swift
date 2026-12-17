import Foundation

/// Nur die Werte für die Anzeige. Eine Verbindung zu einem Anbieter gibt es hier nicht.
struct Lesevorschau: Equatable {
    enum Dienst: String, CaseIterable, Identifiable {
        case bank = "Bank · Enable Banking"
        case auto = "Mercedes"
        var id: String { rawValue }
        var bild: String { self == .bank ? "building.columns" : "car" }
    }
    private(set) var beispiel: Dienst?
    private(set) var sichtbar = false
    private(set) var pausiert = false

    mutating func oeffnen(_ dienst: Dienst) {
        self = Self()
        beispiel = dienst
    }

    mutating func umschalten() {
        guard beispiel != nil, !pausiert else { return }
        sichtbar.toggle()
    }

    mutating func pause() {
        guard beispiel != nil else { return }
        pausiert.toggle()
        sichtbar = false
    }

    mutating func trennen() { self = Self() }

    var zeilen: [Zeile] {
        guard sichtbar, !pausiert else { return [] }
        switch beispiel {
        case .bank:
            return [Zeile("Verfügbar", "1.240,50 €")]
        case .auto:
            return [Zeile("Reichweite", "265 km"), Zeile("Ladestand", "72 %")]
        case nil:
            return []
        }
    }

    struct Zeile: Identifiable {
        let id: String
        let wert: String
        init(_ text: String, _ wert: String) { self.id = text; self.wert = wert }
    }
}
