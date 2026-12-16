import Foundation
import EventKit

/// Nur die Auswahl aus Apples Systemdialog wird gemerkt. Keine Titel oder Inhalte.
struct Privatwahl: Codable, Equatable {
    var kalender: [String] = []
    var listen: [String] = []
    var anServer = false
    var kalenderBis = Date.distantPast
    var listenBis = Date.distantPast

    func geprueft(am tag: Date) -> Self {
        var neu = self
        if tag >= kalenderBis { neu.kalender = [] }
        if tag >= listenBis { neu.listen = [] }
        if !neu.aktiv { neu.anServer = false }
        return neu
    }
    var aktiv: Bool { !kalender.isEmpty || !listen.isEmpty }

    static let platz = "Nova.Privatwahl.1"
    static var aktuell: Self {
        guard let daten = UserDefaults.standard.data(forKey: platz),
              let wahl = try? JSONDecoder().decode(Self.self, from: daten) else { return Self() }
        return wahl.geprueft(am: Date())
    }

    func speichern() {
        guard let daten = try? JSONEncoder().encode(self) else { return }
        let vorher = Self.aktuell
        if !anServer || !Set(vorher.kalender).isSubset(of: kalender) || !Set(vorher.listen).isSubset(of: listen) {
            UserDefaults.standard.set(true, forKey: "Nova.LeerungOffen")
        }
        UserDefaults.standard.set(daten, forKey: Self.platz)
        NotificationCenter.default.post(name: .novaPrivatwahl, object: nil)
    }

    static func zulaessig(_ k: EKCalendar, art: EKEntityType) -> Bool {
        guard let quelle = k.source, quelle.sourceType == .calDAV,
              quelle.title.caseInsensitiveCompare("iCloud") == .orderedSame,
              !k.isSubscribed, !k.isImmutable, k.allowsContentModifications,
              k.type != .birthday && k.type != .subscription else { return false }
        return k.allowedEntityTypes.contains(art == .event ? .event : .reminder)
    }

    func erlaubt(_ art: EKEntityType, in store: EKEventStore) -> [EKCalendar] {
        guard EKEventStore.authorizationStatus(for: art) == .fullAccess else { return [] }
        let ids = art == .event ? kalender : listen
        return ids.compactMap { id in
            guard let k = store.calendar(withIdentifier: id), Self.zulaessig(k, art: art) else { return nil }
            return k
        }
    }

    var termineFreigegeben: Bool {
        !kalender.isEmpty && EKEventStore.authorizationStatus(for: .event) == .fullAccess
    }

    var listenFreigegeben: Bool {
        !listen.isEmpty && EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
    }
}

extension Notification.Name {
    static let novaPrivatwahl = Self("Nova.Privatwahl.geaendert")
}