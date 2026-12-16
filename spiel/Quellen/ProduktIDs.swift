import Foundation

/// Einzige Stelle mit den Produkt-IDs der In-App-Käufe.
/// Genau diese IDs muss Basti in App Store Connect anlegen (siehe store/APPLE-ANGABEN.md),
/// sonst findet StoreKit die Produkte im echten Laden nicht. Im Test liefert sie StoreKit/Lichterdorf.storekit.
enum ProduktIDs {
    /// Vollversion: nicht verbrauchbar, einmalig 4,99 € (Dörfer 4–12, Rätsel-Archiv)
    static let vollversion = "lichterdorf.vollversion"
    /// Kosmetik: nicht verbrauchbar, je 1,99 €, nur Optik
    static let lichtfarbe = "lichterdorf.kosmetik.lichtfarbe"
    static let kabelstil = "lichterdorf.kosmetik.kabelstil"
    static let hausschmuck = "lichterdorf.kosmetik.hausschmuck"

    /// Kurzname im Spiel (index.html: 'voll', 'lichtfarbe', …) -> Produkt-ID bei Apple
    static let nachKurzname: [String: String] = [
        "voll": vollversion,
        "lichtfarbe": lichtfarbe,
        "kabelstil": kabelstil,
        "hausschmuck": hausschmuck,
    ]

    static func kurzname(fuer produktID: String) -> String? {
        nachKurzname.first(where: { $0.value == produktID })?.key
    }
}
