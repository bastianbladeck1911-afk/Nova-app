# Nova

Dieses Repository enthält die iOS-App und ein eigenständiges Spiel. Der Ausgangspunkt für neue Arbeiten ist `main`.

| Vorhaben | Quelltext | Tests | Build |
| --- | --- | --- | --- |
| App | [Butler](quelltext/Butler) | [Logik](quelltext/ButlerTests) · [Oberfläche](quelltext/ButlerUITests) | [Bauen](.github/workflows/bauen.yml) |
| Spiel | [Quellen](spiel/Quellen) | [Spieltests](spiel/SpielTests) · [Weitere Tests](spiel/Tests) | [Spiel](.github/workflows/spiel.yml) |

## Projekt öffnen

XcodeGen liest die jeweilige Projektdatei. Für die App im Ordner [quelltext](quelltext) und für das Spiel im Ordner [spiel](spiel) jeweils `xcodegen generate` ausführen. Änderungen an der Projektstruktur gehören in die entsprechende `project.yml`.

## Änderungen prüfen

1. Für ein Vorhaben einen Zweig von `main` abzweigen. App und Spiel getrennt halten.
2. Die gemeinsame Teststeuerung mit `python3 -B bauablauf/sperrtest.py` aus dem Stammverzeichnis prüfen. Die jeweiligen Simulatorprüfungen stehen im verlinkten Workflow.
3. Vor dem Zusammenführen die Änderungen mit `main` vergleichen. Änderungen an [bauablauf](bauablauf) können beide Produkte betreffen.

## Auslieferung

Die Workflows unterscheiden nach Zweig und Dateipfad. Änderungen auf `main` können nach den Tests einen Upload zu TestFlight auslösen. Vor einem erneuten Start den [letzten Lauf](https://github.com/bastianbladeck1911-afk/Nova-app/actions) prüfen.

Frühere Probe- und Prüfzweige können eigene Änderungen enthalten. Vor dem Entfernen immer mit dem vorgesehenen Zielzweig vergleichen.
