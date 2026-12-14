// Liest auf dem iPhone, was das Dashboard zeigt (Auftrag 023): Termine, offene Erinnerungen, Anzahl der Kontakte,
// Anzahl der Fotos. Nur lesend. Nichts davon wird gespeichert oder protokolliert (Senden: nur KalenderText.swift); es lebt nur, solange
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

    /// Liest alles neu, wofür es eine Erlaubnis gibt. Ohne Erlaubnis bleibt der Teil leer.
    func laden(_ erlaubnisse: Erlaubnisse) async {
        let jetzt = Date()

        if erlaubnisse.stand(.kalender).lesbar {
            let gelesen = await Task.detached { Leser.termine(ab: jetzt) }.value
            let alle = Uebersicht.ohneDoppelte(gelesen, kalender: Calendar.current)     // Geburtstage nicht doppelt
            termine = Uebersicht.naechste(alle)
            termineGesamt = alle.count
        } else {
            termine = nil
            termineGesamt = 0
        }

        if erlaubnisse.stand(.erinnerungen).lesbar {
            let alle = await Leser.aufgaben()
            aufgaben = Uebersicht.offene(alle)
            aufgabenGesamt = alle.count
        } else {
            aufgaben = nil
            aufgabenGesamt = 0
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
    /// Termine von jetzt bis in sieben Tagen, auch laufende.
    static func termine(ab jetzt: Date) -> [Termin] {
        let speicher = EKEventStore()
        let kalender = Calendar.current
        guard let ende = kalender.date(byAdding: .day, value: Uebersicht.tage, to: kalender.startOfDay(for: jetzt)) else {
            return []
        }
        let auswahl = speicher.predicateForEvents(withStart: jetzt, end: ende, calendars: nil)
        return speicher.events(matching: auswahl).map { eintrag in
            let beginn: Date = eintrag.startDate ?? jetzt
            let kennung: String = eintrag.eventIdentifier ?? "ohne"
            return Termin(id: "\(kennung)-\(beginn.timeIntervalSince1970)", titel: Uebersicht.titel(eintrag.title),
                          beginn: beginn, ganztags: eintrag.isAllDay)
        }
    }

    /// Alle offenen Erinnerungen.
    static func aufgaben() async -> [Aufgabe] {
        let speicher = EKEventStore()
        let auswahl = speicher.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        return await withCheckedContinuation { (weiter: CheckedContinuation<[Aufgabe], Never>) in
            _ = speicher.fetchReminders(matching: auswahl) { gefunden in
                let liste = (gefunden ?? []).map { eintrag in
                    Aufgabe(id: eintrag.calendarItemIdentifier, titel: Uebersicht.titel(eintrag.title),
                            faellig: eintrag.dueDateComponents.flatMap { Calendar.current.date(from: $0) })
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
