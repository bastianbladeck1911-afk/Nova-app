// Liest auf dem iPhone, was das Dashboard zeigt (Auftrag 023): Termine, offene Erinnerungen, Anzahl der Kontakte,
// Anzahl der Fotos. Nur lesend. Die Inhalte bleiben auf dem iPhone und leben nur, solange
// die App offen ist. Von Kontakten und Fotos wird nur gezählt: keine Namen, keine Nummern, kein Bild.
import SwiftUI
import EventKit
import Contacts
import Photos

/// Eine Anzahl, die erst gelesen werden muss.
enum Zaehlung: Equatable {
    case offen            // noch nicht gelesen
    case zahl(Int)
    case unlesbar         // das iPhone hat gerade keine Antwort gegeben
}

@MainActor
final class Geraetedaten: ObservableObject {
    // „nil“ heißt überall: noch nicht gelesen oder nicht erlaubt.
    @Published private(set) var termine: [Termin]?
    @Published private(set) var termineGesamt = 0
    @Published private(set) var aufgaben: [Aufgabe]?
    @Published private(set) var aufgabenGesamt = 0
    @Published private(set) var kontakte = Zaehlung.offen
    @Published private(set) var fotos = Zaehlung.offen

    private var lesefolge = 0

    func auswahlZuruecksetzen() {
        lesefolge += 1
        termine = nil
        termineGesamt = 0
        aufgaben = nil
        aufgabenGesamt = 0
    }

    /// Alte Rückmeldungen dürfen nach einem Widerruf keine Einträge zurückbringen.
    func laden(_ erlaubnisse: Erlaubnisse) async {
        auswahlZuruecksetzen()
        let folge = lesefolge
        let wahl = Privatwahl.aktuell
        let jetzt = Date()
        if erlaubnisse.stand(.kalender).lesbar {
            let gelesen = await Task.detached { Leser.termine(ab: jetzt) }.value
            guard folge == lesefolge, !Task.isCancelled, wahl == Privatwahl.aktuell else { return }
            if let gelesen, erlaubnisse.stand(.kalender).lesbar {
                let alle = Uebersicht.ohneDoppelte(gelesen, kalender: Calendar.current)
                termine = Uebersicht.naechste(alle)
                termineGesamt = alle.count
            }
        }

        if erlaubnisse.stand(.erinnerungen).lesbar {
            let alle = await Leser.aufgaben()
            guard folge == lesefolge, !Task.isCancelled, wahl == Privatwahl.aktuell else { return }
            if let alle, erlaubnisse.stand(.erinnerungen).lesbar {
                aufgaben = Uebersicht.offene(alle)
                aufgabenGesamt = alle.count
            }
        }

        if erlaubnisse.stand(.kontakte).lesbar {
            let zahl = await Task.detached { Leser.kontakteZaehlen() }.value
            kontakte = zahl.map { Zaehlung.zahl($0) } ?? .unlesbar
        } else {
            kontakte = .offen
        }

        if erlaubnisse.stand(.fotos).lesbar {
            let zahl = await Task.detached { Leser.fotosZaehlen() }.value
            fotos = .zahl(zahl)
        } else {
            fotos = .offen
        }
    }
}

/// Die eigentlichen Lesezugriffe. Sie laufen neben der Oberfläche, damit nichts ruckelt.
enum Leser {
    static func einzeilig(_ titel: String?) -> String {
        let text = Uebersicht.titel(titel)
        return text.components(separatedBy: .controlCharacters.union(.newlines))
            .joined(separator: " ").split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
    /// Termine von jetzt bis in sieben Tagen, auch laufende.
    static func termine(ab jetzt: Date) -> [Termin]? {
        let speicher = EKEventStore()
        let kalender = Calendar.current
        guard let ende = kalender.date(byAdding: .day, value: Uebersicht.tage, to: kalender.startOfDay(for: jetzt)) else {
            return nil
        }
        let wahl = Privatwahl.aktuell
        let freigabe = wahl.erlaubt(.event, in: speicher)
        guard !freigabe.isEmpty, freigabe.count == wahl.kalender.count else { return nil }
        let auswahl = speicher.predicateForEvents(withStart: jetzt, end: ende, calendars: freigabe)
        let treffer = speicher.events(matching: auswahl)
        guard wahl == Privatwahl.aktuell, wahl.termineFreigegeben else { return nil }
        return treffer.compactMap { eintrag in
            guard eintrag.status != .canceled, let k = eintrag.calendar,
                  wahl.kalender.contains(k.calendarIdentifier), Privatwahl.zulaessig(k, art: .event) else { return nil }
            let beginn: Date = eintrag.startDate ?? jetzt
            let kennung: String = eintrag.eventIdentifier ?? "ohne"
            return Termin(id: "\(kennung)-\(beginn.timeIntervalSince1970)", titel: einzeilig(eintrag.title),
                          beginn: beginn, ganztags: eintrag.isAllDay, ende: eintrag.endDate)
        }
    }

    /// Alle offenen Erinnerungen.
    static func aufgaben() async -> [Aufgabe]? {
        let speicher = EKEventStore()
        let wahl = Privatwahl.aktuell
        let freigabe = wahl.erlaubt(.reminder, in: speicher)
        guard !freigabe.isEmpty, freigabe.count == wahl.listen.count else { return nil }
        let auswahl = speicher.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: freigabe)
        return await withCheckedContinuation { (weiter: CheckedContinuation<[Aufgabe]?, Never>) in
            _ = speicher.fetchReminders(matching: auswahl) { gefunden in
                guard let gefunden, wahl == Privatwahl.aktuell, wahl.listenFreigegeben else {
                    weiter.resume(returning: nil)
                    return
                }
                let liste = gefunden.compactMap { eintrag -> Aufgabe? in
                    guard let k = eintrag.calendar, wahl.listen.contains(k.calendarIdentifier),
                          Privatwahl.zulaessig(k, art: .reminder) else { return nil }
                    guard !eintrag.isCompleted else { return nil }
                    let teile = eintrag.dueDateComponents
                    return Aufgabe(id: eintrag.calendarItemIdentifier, titel: einzeilig(eintrag.title),
                            faellig: teile.flatMap { Calendar.current.date(from: $0) },
                            mitUhrzeit: teile?.hour != nil || teile?.minute != nil || teile?.second != nil)
                }
                withExtendedLifetime(speicher) {}     // der Speicher muss leben, bis die Antwort da ist
                weiter.resume(returning: liste)
            }
        }
    }

    /// Anzahl der Kontakte. Gelesen wird nur die Kennung jedes Eintrags, kein Name und keine Nummer.
    static func kontakteZaehlen() -> Int? {
        let anfrage = CNContactFetchRequest(keysToFetch: [CNContactIdentifierKey as CNKeyDescriptor])
        var zahl = 0
        do {
            try CNContactStore().enumerateContacts(with: anfrage) { _, _ in
                zahl += 1
            }
            return zahl
        } catch {
            return nil
        }
    }

    /// Anzahl der Fotos, die der Nutzer freigegeben hat. Kein Bild wird geladen.
    static func fotosZaehlen() -> Int {
        PHAsset.fetchAssets(with: .image, options: nil).count
    }
}
