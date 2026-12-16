import Foundation
import StoreKit

/// Käufe mit StoreKit 2, ohne Fremdbibliothek und ohne eigenen Server.
/// Prüfung nur lokal: StoreKit liefert signierte Transaktionen; gezählt werden nur verifizierte, nicht widerrufene.
/// Antwort an das Spiel: ["gekauft": [Kurzname], "preise": [Kurzname: Preistext von Apple], "meldung": Text?]
@MainActor
final class Laden {
    var melden: (([String: Any]) -> Void)?
    private var produkte: [String: Product] = [:]
    private var beobachter: Task<Void, Never>?

    /// Ohne Actor-Bindung, damit Bruecke ihn als Startwert anlegen kann (setzt nur Startwerte).
    nonisolated init() {}

    /// Hört auf Käufe, die außerhalb des Kaufknopfs fertig werden (Kaufanfrage in der Familie, Erstattung, anderes Gerät).
    func starten() {
        guard beobachter == nil else { return }
        beobachter = Task { [weak self] in
            for await ergebnis in StoreKit.Transaction.updates {
                if case .verified(let transaktion) = ergebnis {
                    await transaktion.finish()
                }
                await self?.standSenden(meldung: nil)
            }
        }
    }

    /// Auftrag aus dem Spiel: art = "stand" | "kaufen" | "wiederherstellen", was = Kurzname (nur beim Kaufen)
    func ausfuehren(art: String, was: String?) async {
        switch art {
        case "kaufen":
            guard let was = was, ProduktIDs.nachKurzname[was] != nil else { return }
            await kaufen(was)
        case "wiederherstellen":
            await wiederherstellen()
        default:
            if produkte.isEmpty { await produkteLaden() }
            await standSenden(meldung: nil)
        }
    }

    private func produkteLaden() async {
        do {
            let liste = try await Product.products(for: Array(ProduktIDs.nachKurzname.values))
            var neu: [String: Product] = [:]
            for produkt in liste {
                if let kurz = ProduktIDs.kurzname(fuer: produkt.id) { neu[kurz] = produkt }
            }
            produkte = neu
        } catch {
            // Ohne Netz: keine Preise, Kaufknöpfe bleiben gesperrt. Gekaufte Inhalte gelten trotzdem (currentEntitlements).
        }
    }

    private func gekaufte() async -> [String] {
        var menge = Set<String>()
        for await ergebnis in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaktion) = ergebnis, transaktion.revocationDate == nil else { continue }
            if let kurz = ProduktIDs.kurzname(fuer: transaktion.productID) { menge.insert(kurz) }
        }
        return menge.sorted()
    }

    private func kaufen(_ kurz: String) async {
        if produkte[kurz] == nil { await produkteLaden() }
        guard let produkt = produkte[kurz] else {
            await standSenden(meldung: "nichtErreichbar")
            return
        }
        do {
            let ergebnis = try await produkt.purchase()
            switch ergebnis {
            case .success(let pruefung):
                switch pruefung {
                case .verified(let transaktion):
                    await transaktion.finish()
                    await standSenden(meldung: "gekauft")
                case .unverified:
                    // Signatur nicht gültig: nichts freischalten
                    await standSenden(meldung: "fehler")
                }
            case .pending:
                await standSenden(meldung: "ausstehend")
            case .userCancelled:
                await standSenden(meldung: "abgebrochen")
            @unknown default:
                await standSenden(meldung: "fehler")
            }
        } catch {
            await standSenden(meldung: "fehler")
        }
    }

    /// „Käufe wiederherstellen“ (Pflicht bei Apple): gleicht mit dem App Store ab; fragt dabei evtl. nach der Apple-ID.
    private func wiederherstellen() async {
        do {
            try await AppStore.sync()
            let gekauft = await gekaufte()
            await standSenden(meldung: gekauft.isEmpty ? "nichtsGefunden" : "wiederhergestellt")
        } catch {
            await standSenden(meldung: "fehler")
        }
    }

    func standSenden(meldung: String?) async {
        let gekauft = await gekaufte()
        var preise: [String: String] = [:]
        for (kurz, produkt) in produkte {
            preise[kurz] = produkt.displayPrice
        }
        var daten: [String: Any] = ["gekauft": gekauft, "preise": preise]
        if let meldung = meldung { daten["meldung"] = meldung }
        melden?(daten)
    }
}
