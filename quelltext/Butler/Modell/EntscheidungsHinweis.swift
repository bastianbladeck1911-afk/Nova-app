import Foundation

// Die Mitteilung enthält nur einen Wegweiser. Alle Anzeigetexte kommen aus der offenen Karte.
struct EntscheidungsHinweis: Equatable, Identifiable {
    let id: String
    init?(_ info: [AnyHashable:Any], standardaktion: Bool) {
        guard standardaktion, Set(info.keys) == Set<AnyHashable>(["aps","nova"]),
              let aps = info["aps"] as? [String:Any], Set(aps.keys) == ["alert"],
              aps["alert"] as? String == "Nova wartet auf deine Entscheidung zu einem Auftrag.",
              let id = info["nova"] as? String, id.utf8.count == 16,
              id.allSatisfy({ "0123456789abcdef".contains($0) }) else { return nil }
        self.id = id
    }
    func finden(_ liste: Auftragsliste, jetzt: Date = Date()) -> AuftragKarte? {
        let passend = liste.offen.filter { $0.nummer == id }
        guard passend.count == 1, let k = passend.first, !liste.gesperrt(k), k.aktuell(jetzt) else { return nil }
        return k
    }
}

extension AuftragKarte {
    func aktuell(_ jetzt: Date) -> Bool {
        guard let bis, fassung == 1, laeuft_ab_in > 0, !was.isEmpty,
              !original.isEmpty, !pruefwert.isEmpty else { return false }
        let rest = Double(bis) - jetzt.timeIntervalSince1970
        return rest > 0 && rest <= 1800
    }
}
