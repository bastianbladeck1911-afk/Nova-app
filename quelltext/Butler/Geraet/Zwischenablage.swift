// Die Zwischenablage des iPhones (Auftrag 025). Die einzige Stelle der App, die sie anfasst, und sie kann nur eines:
// leeren. Gelesen wird die Zwischenablage hier nie. Den Koppeltext bekommt die App nur, wenn du selbst auf den
// Einfüge-Knopf des iPhones tippst (Ansichten/KoppelAnsicht.swift); danach wird hier geleert, damit der einmalige
// Text nicht liegen bleibt und in keine andere App gerät.
import UIKit

enum Zwischenablage {
    @MainActor static func leeren() {
        UIPasteboard.general.items = []
    }
}
