import Foundation

/// Lokales Lesezeichen. Speichert weder Seitentitel noch Parameter, Token oder Freigabelinks.
enum NotionSeite {
    static func kennung(aus text: String) -> String? {
        let link = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let teile = URLComponents(string: link), teile.scheme?.lowercased() == "https",
              let host = teile.host?.lowercased(),
              ["notion.so", "www.notion.so", "notion.com", "www.notion.com", "app.notion.com"].contains(host),
              teile.user == nil, teile.password == nil, teile.port == nil,
              let seite = teile.path.split(separator: "/").last else { return nil }
        if let id = UUID(uuidString: String(seite)) {
            return id.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        }
        guard let teil = seite.split(separator: "-").last else { return nil }
        return geprueft(String(teil))
    }

    private static func geprueft(_ id: String) -> String? {
        let hex = "0123456789abcdefABCDEF".utf8
        guard id.utf8.count == 32, id.utf8.allSatisfy({ hex.contains($0) }) else { return nil }
        return id.lowercased()
    }

    static func ziel(_ id: String?) -> URL? {
        guard let id, let wert = geprueft(id) else { return nil }
        return URL(string: "https://app.notion.com/p/" + wert)
    }
}
