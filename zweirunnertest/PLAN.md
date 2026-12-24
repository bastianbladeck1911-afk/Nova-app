# TEST ONLY — Zwei-Runner CMS-Probe

Nur 72 künstliche Fixture-Bytes (keine Archive, keine Spiel-, Nutzer- oder Apple-Daten). Kein
Produktionsschlüssel. Der pro Run zufällig erzeugte synthetische RSA-Testschlüssel ist
absichtlich **öffentlich und nicht geheim**, nie wiederverwendbar. Er wird allein zusammen
mit dem nicht-sensiblen Testkontext übertragen, um die technische CMS-Kompatibilität zwischen
zwei Maschinen nachzuweisen. Das wäre für reale Daten **verboten**. Die beiden Jobs besitzen
keine Apple-Secrets, kein Environment und keine dauerhaften Zugangsdaten.

Erster standardmäßiger Linux-Runner: geprüftes Testskript aus exaktem neuen
Commit (nur Testordner), lokale Negativtests, feste künstliche CMS-Datei erstellen.
Ein einziges Artefakt aus genau zwei Dateien (CMS + ausdrücklich öffentlicher
synthetischer Kontext), 1 Tag Aufbewahrung, kein Überschreiben, unter 160 KiB.
Offizielle Upload-Action v6.0.0, fest
b7c566a772e6b6bfb58ed0dc250532a479d7789f (Node24).

Zweiter Standard-Mac (Intel): unabhängig genau derselbe Testcode, nur der
Abrufschritt erhält den automatisch auslaufenden GITHUB_TOKEN mit actions:read.
GitHub REST-Metadaten gegen übergebene unveränderliche Artefakt-ID, Digest,
Repo/Run/Ref/SHA prüfen. Offizielle temporäre Download-Weiterleitung nur HTTPS
zu erwarteter GitHub-/Azure-Storage-Domain ohne Weitergabe des Tokens.
Tatsächliche ZIP-Rohbytes gegen ursprünglichen Action-Digest prüfen; exakt
zwei feste reguläre ZIP-Mitglieder lesen, nicht extrahieren, harte Grenzen.
Anschließend Token-freier Mac CMS-Entschlüsselungs- und native Neuschlüsselungs-
Rundlauf; manipuliertes CMS muss abgewiesen werden. Kein Rohinhalt/Schlüssel
oder temporärer URL im Log. Der automatisch erzeugte Actions-Token ist nur
Lesezugriff für einen Run, keine persönliche GitHub-Admin-Anmeldung.

**Native Verfügbarkeit:** Aktuelle offizielle macOS-15-Runnerliste nennt nur
OpenSSL 1.1.1w, das offizielle Installationsskript auch optional @4. Daher
kein Versprechen, dass @3 verfügbar ist: explizite vorinstallierte @3 bevorzugt,
@4 als klar getrennt nachgewiesene verfügbare Alternative. Sonst STOP.
Keine Installation und keine automatische Kosteneskalation.

Dieser Test belegt ausschließlich Transport, native CMS-Kompatibilität und
lokale Metadaten-/Digest-Abweisungen. Weil künstlicher Entschlüsselungsschlüssel
öffentlich ist, belegt er keine echte Vertraulichkeit. Kein geschütztes
Environment, kein unabhängiger Freigabeaussteller, kein echtes Archiv,
kein Apple-Export, keine Signatur oder Distribution. Erst nach echter Probe
kann eine geschützte Einrichtung mit bedeutungslosem Testwert gesondert geplant
werden. Vor echten Daten gesonderte Aussteller-/Schlüssel-/Ziel-/Apple-Prüfung.

Quellen: [öffentliche Standardrunner](https://docs.github.com/en/actions/reference/runners/github-hosted-runners),
[Abrechnung](https://docs.github.com/en/billing/concepts/product-billing/github-actions),
[OpenSSL Runnerliste](https://github.com/actions/runner-images/blob/main/images/macos/macos-15-Readme.md),
[Runner-Installationsskript](https://github.com/actions/runner-images/blob/main/images/macos/scripts/build/install-openssl.sh),
[Artefakt REST API](https://docs.github.com/en/rest/actions/artifacts),
[offizielle Upload-Action](https://github.com/actions/upload-artifact/tree/b7c566a772e6b6bfb58ed0dc250532a479d7789f).
Öffentliche Standardrunner sind kostenfrei, keine größere Runnerklasse; kleine
1-Tages-Aufbewahrung nur für künstliche Probe. Reale Budget-/Sichtbarkeitsschutz-
Einrichtung wird hier nicht verändert.
