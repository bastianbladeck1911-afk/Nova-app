# Nova für iPhone

**[App öffnen](quelltext/Butler)** · [Letzte Änderungen](https://github.com/bastianbladeck1911-afk/Nova-app/commits/main/quelltext) · [Builds der App](https://github.com/bastianbladeck1911-afk/Nova-app/actions/workflows/bauen.yml)

Beginne auf `main`. Für eine Änderung an der App legst du von dort einen eigenen Zweig an.

| Was möchtest du ändern? | Hier anfangen |
| --- | --- |
| Startseite und Bedienung | [Ansichten](quelltext/Butler/Ansichten) |
| Aufgaben und Tagesplan | [Datenmodelle](quelltext/Butler/Modell) |
| Verbindung zum Server | [Dienste](quelltext/Butler/Dienste) |
| Verhalten prüfen | [Logiktests](quelltext/ButlerTests) · [Oberflächentests](quelltext/ButlerUITests) |

<details>
<summary>App in Xcode öffnen und testen</summary>

1. Im Ordner [quelltext](quelltext) mit `xcodegen generate` das Projekt erzeugen. Die Projektstruktur steht in [project.yml](quelltext/project.yml).
2. Im Stammverzeichnis mit `python3 -B bauablauf/sperrtest.py` die Testauswertung prüfen.
3. Vor dem Zusammenführen den Vergleich mit `main` und die [Simulatorprüfungen](.github/workflows/bauen.yml) ansehen.

</details>

<details>
<summary>Lichtreflex · separates Spiel</summary>

[Spiel öffnen](spiel/Quellen) · [Spieltests](spiel/SpielTests) · [Regeltests](spiel/Tests) · [Builds des Spiels](https://github.com/bastianbladeck1911-afk/Nova-app/actions/workflows/spiel.yml)

Im Ordner [spiel](spiel) erzeugt `xcodegen generate` aus [project.yml](spiel/project.yml) das Xcode-Projekt. Die Spiellogik lässt sich vom Stammverzeichnis mit `python3 -B spiel/Tests/regeln.py` prüfen.

</details>

## Vor dem Zusammenführen

Änderungen an App oder Spiel auf `main` können einen TestFlight-Upload auslösen. Die [gemeinsamen Prüfskripte](bauablauf) betreffen beide Projekte. Prüfe vor einem Neustart den letzten Lauf für die [App](https://github.com/bastianbladeck1911-afk/Nova-app/actions/workflows/bauen.yml) oder das [Spiel](https://github.com/bastianbladeck1911-afk/Nova-app/actions/workflows/spiel.yml).

In älteren Prüfzweigen kann Arbeit stecken, die auf `main` fehlt. Vor dem Löschen mit dem jeweiligen Folgezweig vergleichen.
