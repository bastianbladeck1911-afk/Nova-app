import Foundation
import CryptoKit

/// Nur einseitige Vergleichswerte pro Kopplung. Kein Text und keine Zustimmung beim Weglegen.
struct Kartenstatus: Codable {
    private var beantwortet: Set<Data> = []
    private var verborgen: Set<Data> = []

    private static func wert(_ text: String) -> Data {
        Data(SHA256.hash(data: Data(text.utf8)))
    }

    private func marke(_ f: Frage) -> Data {
        Self.wert(f.kennung + "\u{0}" + f.pruefwert)
    }

    func offen(_ f: Frage) -> Bool {
        !f.kennung.hasPrefix("nova-") && !beantwortet.contains(Self.wert(f.kennung)) && !verborgen.contains(marke(f))
    }

    mutating func weglegen(_ f: Frage) {
        if offen(f) { verborgen.insert(marke(f)) }
    }

    mutating func erledigen(_ f: Frage) {
        beantwortet.insert(Self.wert(f.kennung))
        verborgen.remove(marke(f))
    }

    mutating func zurueckholen() { verborgen.removeAll() }

    func filtern(_ liste: [Frage]) -> (offen: [Frage], weg: [Frage]) {
        var gesehen = Set<String>()
        var aktuell: [Frage] = []
        var weg: [Frage] = []
        for f in liste {
            guard !f.kennung.hasPrefix("nova-"), !beantwortet.contains(Self.wert(f.kennung)),
                  gesehen.insert(f.kennung).inserted else { continue }
            if verborgen.contains(marke(f)) { weg.append(f) } else { aktuell.append(f) }
        }
        return (aktuell, weg)
    }

    private static func fach(_ geraet: String) -> String {
        "Nova.Karten." + wert(geraet).base64EncodedString()
    }

    static func lesen(_ geraet: String) -> Self {
        guard !geraet.isEmpty, let daten = UserDefaults.standard.data(forKey: fach(geraet)),
              let stand = try? JSONDecoder().decode(Self.self, from: daten) else { return Self() }
        return stand
    }

    func sichern(_ geraet: String?) {
        guard let geraet, !geraet.isEmpty, let daten = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(daten, forKey: Self.fach(geraet))
    }
}
