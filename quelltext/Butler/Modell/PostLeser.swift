import Foundation

enum PostQuelle: String, CaseIterable, Identifiable {
    case gmail = "Gmail"
    case outlook = "Outlook"
    var id: String { rawValue }
}

struct PostBrief: Equatable, Identifiable {
    let id: String
    let von: String
    let betreff: String
    let datum: Date?
    let ungelesen: Bool
    let vorschau: String
}

enum PostFehler: Error { case gesperrt, unlesbar, abgelaufen, zuGross }

/// Es gibt ausschließlich die drei Lesezugriffe auf den eigenen Posteingang.
enum PostAbfrage: Equatable {
    case eingang, kopf(String), inhalt(String)
    func teile(_ quelle: PostQuelle) throws -> (String, [URLQueryItem]) {
        func pruefen(_ id: String) throws -> String {
            guard !id.isEmpty, id.utf8.count < 768,
                  id.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) ||
                      (97...122).contains($0) || [45, 95, 61, 43].contains($0) }) else { throw PostFehler.gesperrt }
            return id
        }
        let gmail = "gmail/v1/users/me/messages"
        let outlook = "v1.0/me/mailFolders/inbox/messages"
        switch (quelle, self) {
        case (.gmail, .eingang):
            return (gmail, [.init(name: "labelIds", value: "INBOX"), .init(name: "maxResults", value: "20")])
        case (.gmail, .kopf(let id)):
            return (gmail + "/" + (try pruefen(id)), [.init(name: "format", value: "metadata"),
                .init(name: "metadataHeaders", value: "Subject"), .init(name: "metadataHeaders", value: "From")])
        case (.gmail, .inhalt(let id)):
            return (gmail + "/" + (try pruefen(id)), [.init(name: "format", value: "full"),
                .init(name: "fields", value: "id,labelIds,payload")])
        case (.outlook, .eingang):
            return (outlook, [.init(name: "$top", value: "20"), .init(name: "$orderby", value: "receivedDateTime desc"),
                .init(name: "$select", value: "id,subject,from,receivedDateTime,isRead,bodyPreview")])
        case (.outlook, .inhalt(let id)):
            return (outlook + "/" + (try pruefen(id)), [.init(name: "$select", value: "id,body")])
        default: throw PostFehler.gesperrt
        }
    }
}

struct PostLeser {
    let quelle: PostQuelle
    let holen: (PostAbfrage) async throws -> Data
    private typealias Objekt = [String: Any]

    private func daten(_ aufruf: PostAbfrage) async throws -> Objekt {
        try Task.checkCancellation()
        _ = try aufruf.teile(quelle)
        let daten = try await holen(aufruf)
        guard daten.count <= 4_000_000 else { throw PostFehler.zuGross }
        guard let json = try JSONSerialization.jsonObject(with: daten) as? Objekt else { throw PostFehler.unlesbar }
        return json
    }

    private func kurz(_ wert: Any?, _ ersatz: String) -> String {
        let s = (wert as? String ?? "").components(separatedBy: .controlCharacters.union(.newlines))
            .joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? ersatz : String(s.prefix(240))
    }

    func eingang() async throws -> [PostBrief] {
        let eingang = try await daten(.eingang)
        if quelle == .gmail && eingang["messages"] == nil && (eingang["resultSizeEstimate"] as? Int) == 0 { return [] }
        guard let liste = eingang[quelle == .gmail ? "messages" : "value"] as? [Objekt] else { throw PostFehler.unlesbar }
        var ergebnis: [PostBrief] = []
        var gesehen = Set<String>()
        for teil in liste.prefix(20) {
            guard let id = teil["id"] as? String, gesehen.insert(id).inserted else { continue }
            guard (try? PostAbfrage.inhalt(id).teile(quelle)) != nil else { continue }
            switch quelle {
            case .gmail:
                let kopf = try await daten(.kopf(id))
                guard kopf["id"] as? String == id, let labels = kopf["labelIds"] as? [String],
                      labels.contains("INBOX"), let p = kopf["payload"] as? Objekt else { continue }
                let felder = p["headers"] as? [Objekt] ?? []
                func wert(_ name: String) -> String? {
                    felder.first { ($0["name"] as? String)?.lowercased() == name }?["value"] as? String
                }
                let zeit = (kopf["internalDate"] as? String).flatMap(Double.init).map { Date(timeIntervalSince1970: $0 / 1000) }
                ergebnis.append(PostBrief(id: id, von: kurz(wert("from"), "Unbekannt"),
                    betreff: kurz(wert("subject"), "Ohne Betreff"), datum: zeit, ungelesen: labels.contains("UNREAD"),
                    vorschau: kurz(kopf["snippet"], "")))
            case .outlook:
                let absender = (teil["from"] as? Objekt)?["emailAddress"] as? Objekt
                let zeit = (teil["receivedDateTime"] as? String).flatMap { ISO8601DateFormatter().date(from: $0) }
                ergebnis.append(PostBrief(id: id, von: kurz(absender?["name"], "Unbekannt"),
                    betreff: kurz(teil["subject"], "Ohne Betreff"), datum: zeit, ungelesen: teil["isRead"] as? Bool == false,
                    vorschau: kurz(teil["bodyPreview"], "")))
            }
        }
        return ergebnis
    }

    func lesen(_ brief: PostBrief) async throws -> String {
        let roh = try await daten(.inhalt(brief.id))
        guard roh["id"] as? String == brief.id else { throw PostFehler.unlesbar }
        var text: String?
        switch quelle {
        case .gmail:
            guard (roh["labelIds"] as? [String])?.contains("INBOX") == true else { throw PostFehler.gesperrt }
            if let p = roh["payload"] as? Objekt { text = Self.klartext(p, tiefe: 0) }
        case .outlook:
            if let p = roh["body"] as? Objekt, (p["contentType"] as? String)?.lowercased() == "text" {
                text = p["content"] as? String
            }
        }
        guard let text, !text.isEmpty else { return "Kein sicherer Klartext vorhanden. Öffne diese Nachricht in deiner Mail-App." }
        return String(text.prefix(32_000)) + (text.count > 32_000 ? "\nText gekürzt." : "")
    }

    private static func klartext(_ p: Objekt, tiefe: Int) -> String? {
        guard tiefe <= 8, (p["filename"] as? String ?? "").isEmpty else { return nil }
        if p["mimeType"] as? String == "text/plain", let body = p["body"] as? Objekt, body["attachmentId"] == nil,
           var wert = body["data"] as? String {
            wert = wert.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            wert += String(repeating: "=", count: (4 - wert.count % 4) % 4)
            return Data(base64Encoded: wert).flatMap { String(data: $0, encoding: .utf8) }
        }
        for kind in (p["parts"] as? [Objekt] ?? []).prefix(40) {
            if let text = klartext(kind, tiefe: tiefe + 1) { return text }
        }
        return nil
    }

    static func probe(_ quelle: PostQuelle) -> Self {
        Self(quelle: quelle) { anfrage in
            let id = "probe"
            let betreff = "Testpost zum Morgen"
            let satz = "Das Buch ist abholbereit. Dies ist eine erfundene Mail."
            let inhalt: [String: Any]
            switch (quelle, anfrage) {
            case (.gmail, .eingang): inhalt = ["messages": [["id": id]]]
            case (.gmail, .kopf):
                inhalt = ["id": id, "labelIds": ["INBOX", "UNREAD"], "snippet": satz, "payload": ["headers": [
                    ["name": "Subject", "value": betreff], ["name": "From", "value": "Testbibliothek"]]]]
            case (.gmail, .inhalt):
                inhalt = ["id": id, "labelIds": ["INBOX"], "payload": ["mimeType": "multipart/alternative", "parts": [
                    ["mimeType": "text/plain", "body": ["data": Data(satz.utf8).base64EncodedString()]]]]]
            case (.outlook, .eingang):
                inhalt = ["value": [["id": id, "isRead": false, "subject": betreff, "bodyPreview": satz,
                                      "from": ["emailAddress": ["name": "Testbibliothek"]]]] as [Any]]
            case (.outlook, .inhalt): inhalt = ["id": id, "body": ["contentType": "text", "content": satz]]
            default: throw PostFehler.gesperrt
            }
            return try JSONSerialization.data(withJSONObject: inhalt)
        }
    }
}