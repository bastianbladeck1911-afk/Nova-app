import Foundation

/// Die frühere Kalenderwahl belegt weder eine Ablage noch eine Leerung.
/// Nur eine bestätigte Bereinigung dieser Kopplung gilt über einen Neustart hinaus.
struct KalenderText {
    static let wartet = "Bereinigung ausstehend"
    private let fach: String

    init(geraet: String, fingerabdruck: String) {
        let wert = Sha256.abdruck("Uebersicht-v2\u{0}" + fingerabdruck + "\u{0}" + geraet)
        fach = "Nova.Bereinigt.2." + Data(wert).base64EncodedString()
    }

    var offen: Bool { !UserDefaults.standard.bool(forKey: fach) }

    func vormerken() { UserDefaults.standard.set(false, forKey: fach) }

    func quittieren(_ beleg: TagesblickAblage?, fuer anfrage: TagesblickSenden) -> Bool {
        guard beleg?.gespeichert == true, beleg?.geleert == true,
              beleg?.probe == anfrage.probe else { return false }
        UserDefaults.standard.set(true, forKey: fach)
        return true
    }
}
