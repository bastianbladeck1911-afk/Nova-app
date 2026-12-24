# Lichtreflex — vorhandenes Nova-app, geschützter Release-Ref, GESPERRT

Lokale, getrennte Kandidatenstruktur. Kein Push, kein neues Repository,
keine Einstellungen oder Secrets. config.json enabled:false,
recipient_sha256/environment_id null; kein echtes Zertifikat/Schlüssel.
Öffentlicher exakter Parent 9d4222e743f214fb9afdb87b6eaeffac88526df6,
Parent-Tree b2f6baf1e38b4abd131a0d4f2744e8904b28237a,
Spielbaum 1257d5ea5fd95b3827a0125f3edc441de88a3f7f.
Die bestehende Default-main-Workflow-Datei bauen.yml trägt den Blob
19ceb7ca625c3ecf37798db480532b9ab8b476d0 (Default-main 60144434effb22a682a124a88d3e949521265751,
Tree 44c790b2eb6c9bd1c8b8859876ee7df23d8a3158 bei Prüfung).
**Alle bisherigen Hauptzweig-Dateien und alten Workflows bleiben unverändert.**

## Warum dieser Einstieg?

GitHub workflow_dispatch benötigt die Workflow-Datei auf Default-main,
führt aber die gewählte Branch-Version aus. Der bestehende Pfad
.github/workflows/bauen.yml hat bereits den manuellen Einstieg:
ziel choice pruefen/testflight (default pruefen), pruefnummer string
(default leer), version string (default 0.3.0). Dieser Kandidat ersetzt
nur auf dem dedizierten Ref lichtreflex/release-controller diesen Pfad;
kein Main-Commit. Nur ziel=pruefen und version=0.3.0 akzeptiert,
Prüfnummer exakt 12 Ziffern / neue Buildnummer. Nie testflight wählen.
Falls versehentlich main ausgewählt wird, bewirkt pruefen beim tatsächlich
unveränderten alten Workflow nur Simulatorprüfung, nicht Apple. Controller
bricht bei verändertem Default-Bauen-Blob ab. Kein workflow_run nötig;
ein dispatch-Run enthält unprivilegierten Archivbau, getrennte Vorprüfung,
dann nach persönlicher Environment-Review einen frischen geschützten Mac.
Kein Upload-Weg. Keine weiteren Repos oder Kosten.

## Eine kontrollierte Eigentümer-Sitzung, erst wenn bereit

1. Basti meldet sich einmal sicher bei GitHub an (keine Zugangsdaten im Chat).
   Bestehendes öffentliches Nova-app bleibt. Tatsächliche Connector-
   App-/Token-Rechte prüfen: kein Deployments-write, keine Administration,
   keine Environment-/Ruleset-Änderung. get_repo.admin=true ist KEIN
   Nachweis unabhängiger Freigabe. Bloß fehlendes Tool reicht ebenfalls
   nicht. Wenn Connector diese Trennung nicht nachweislich ermöglicht,
   STOP statt eine menschliche Review zu simulieren; nicht stattdessen
   breite neue Credential-Berechtigung erteilen.
2. Exaktes Env lichtreflex-intern einmal anlegen, ID prüfen. Nach separater
   Einrichtungsfreigabe ausschließlich CMS-Empfänger-Schlüsselpaar
   erstellen (generischer Name), privater Schlüssel nur Environment;
   öffentlicher Empfänger controller/recipient.pem **hier im Ordner
   releasecontroller/recipient.pem**. Owner genehmigt finalen Pin und
   Environment-ID. Geprüfte finale Projektion als EIN direkter Commit
   auf exakt obigem Parent: geändert ausschließlich bauen.yml auf neuem
   Ref plus exakt aufgeführte releasecontroller-Dateien, öffentliche
   recipient.pem und aktivierte config. Erst dann branch protection.
   Diese lokale Fassung ist absichtlich noch deaktiviert und enthält
   recipient.pem nicht. Kein reales Geheimnis vor Schutzprobe.
3. Ruleset nur exakter Branch lichtreflex/release-controller:
   Restrict updates, restrict deletions, Block force pushes, kein Bypass.
   Existing default main/alte Workflows/Code nicht verändern oder
   umstellen. Exakte Environment Branch-Policy nur
   lichtreflex/release-controller, keine Tags/Wildcards, **Required Reviewer
   nur Basti**, Prevent self-review aus (Actor Basti), Admin-Bypass aus.
   GitHub Free unterstützt dies im öffentlichen Repo. Keine anderen
   geschützten Jobs mit diesen Secrets.
4. Einmalig ausschließlich synthetischer Dummy-Wert im Env:
   PROBE_ONLY=LIGHTREFLEX-SYNTHETIC-DUMMY-ONLY. Im bestehenden Actions
   „Bauen“-Workflow Branch lichtreflex/release-controller auswählen,
   ziel=pruefen, pruefnummer=PROBE-ONLY, version=0.3.0. Dieser Run darf
   nur im Dummy-Job auf persönliche Review warten; erst Basti persönlich
   approve, dann fester Marker. Einmal identischen Branch
   lichtreflex/probe-denied-once anlegen: separater push-Dummy muss
   vor jedem Schritt durch Environment blockiert werden. Tatsächliche
   Connectorrechte kontrollieren, keine Testfreigabe über Connector.
   Dummy entfernen. Keine Apple-Daten, kein Mac-Bau für Dummy.
5. Erst nach realem Schutzbeweis: Owner trägt über sichere UI im
   Environment ein: ASC_TEAM_ID, ASC_KEY_ID, ASC_ISSUER_ID,
   ASC_PRIVATE_KEY, ASC_EXPECTED_TESTER (privater Vergleich allein Basti),
   HANDOFF_DECRYPT_KEY. Keine Repository-Secrets, kein Kopieren im Chat.
   Wenn bestehende sichere Original-.p8 verfügbar, gibt sie Basti
   selbst ein. GitHub Secret-Werte nicht auslesen. Apple-Key nur einmal
   herunterladbar; fehlt Original, braucht Basti einmal ASC-Login für
   minimal erforderlichen Team-Key, keine pauschale Admin-Rolle,
   Individual-Key kann Provisioning nicht. Apple Cloud Signing mit
   Key-ID/Issuer-ID/Team danach ohne wiederholtes Apple-ID-Login.
   Bestehende alte Repository-Secrets: vor Übernahme ausschließlich
   Metadaten/Abhängigkeiten durch Eigentümer prüfen. Gleichwertige
   aktive ungeschützte Team-Keys in alten Wegen verhindern echten
   End-to-End-Schutz; STOP, falls diese nicht nach gesonderter
   Freigabe sauber migriert werden können. Keine alte Key-Revokation
   oder heimliche Änderung der Nova/TTSG-Bauwege.

## Pro beauftragtem lokalen Export

Connector legt lichtreflex-request/<12-Ziffern-Buildnummer UTC> als genau
einen Commit direkt auf der statischen Release-Controller-SHA an, einzig
request.json (kanonische Daten, Vorlage absichtlich ungültige Nonce).
Keine Skripte oder anderen Dateien. Basti öffnet existing „Bauen“ → Run
workflow → Branch lichtreflex/release-controller, ziel=pruefen,
pruefnummer=<diese Nummer>, version=0.3.0, startet. Der Connector bietet
keinen workflow_dispatch-Aufruf, daher ehrliche zwei bewusste UI-Aktionen:
Start und später Review, normalerweise kein neuer Gerätelogin. Keine
Alternative mit breitem neuerem Token.

Im gleichen dispatch-Run baut ein unprivilegierter Mac 15 Intel/Xcode26.3
den exakt gepinnten öffentlichen Spieltree mit neuer Nummer, ohne
Signierung. XcodeGen gepinnt, keine Projekt-Skriptphase. Vollständige
bisherige Archivprüfung inklusive 152er optimiertem PNG; CMS AES256-GCM/
RSA-OAEP an den gepinnten Empfänger. Öffentlich ausschließlich
archive.cms, 1 Tag; keine Roharchive/dSYMs/IPA/privaten Manifestdaten.
Standardrunner öffentlich kostenfrei, tatsächlichen Speicher-/Budget-
Rahmen vor erstem echten Transfer kontrollieren.

Separater Linux prüft den echten Owner/Ref/Dispatch/Ereignis/Attempt1,
exakte Controller-Parent/Tree/Dateiliste, Default-Bauen-Blob,
Request-Commit/Tree, vollständige begrenzte Run-Historie mit eindeutigem
run-name „Lichtreflex Export <Build>“ (kein zweiter Run derselben Nummer;
Truncation STOP), tatsächlich erfolgreichen Baujob und drei Pflicht-
Schritte, originale Build-Request/Cipher/Artifact-ID/Digest-Ausgaben,
einziges Artefakt, API-ID/ZIP+Cipher-Digest, TLS-Abruf nur
Actions-read. Öffentliche Run-Summary zeigt konkrete Buildnummer,
ausschließlich lokalen Export, ausklappbare SHA-/Artifact-Bindung und
einmaligen Challenge-Code. Basti prüft die frisch angezeigte ASC
Besitzersicht (oder bestätigt die direkt gezeigte autorisierte
Beobachtung); einziges Q0-Review heißt Review deployments →
lichtreflex-intern → Kommentar EXPORT <Challenge> Q0 → persönlich
Approve and deploy. Kein Login-Code außer wenn eigene Sitzung abgelaufen.

Geschützter Mac wiederholt Herkunft, Run-Historie, ZIP/CMS-Digest,
überprüft tatsächliches GET /actions/runs/{id}/approvals: exakt ein
approved Owner/Env-ID/Name/Kommentar für genau diese Challenge. Keine
Review-History-Timestamp behauptet; 900s Grenze ab angezeigter
Vorprüfung (bei Wartezeit STOP). Erst danach werden geschützte Secrets
im letzten Schritt verwendet. Keine Nova/Codex-automatisierte Review.
Anschließend tatsächliches Archiv vollständig rekonstruiert und
identisch strikt validiert. Zweimal unveränderte vorherige Apple-
API-Ziel-/Team-/Basti-only-/Baseline-/Queue-Lesekontrolle. Alte Queue
403 nicht leer: nur Q0 mit frischer vollständiger realer ASC-UI-Sicht
(10 Zeilen, 9 abgeschlossen, 1 alter Fehler, kein pending/unknown,
bestätigter Vergleichsbuild und zwei rein interne Gruppen / allein Basti)
deckt bisherigen konservativen Guard. Queue leer ist für lokalen
Export an sich nicht technisch erforderlich, aber hier bleibt
vorheriger Guard erhalten; Q0 ist menschliche Bestätigung, kein
programmatisches UI-Beweisstück. Bei Abweichung nie bestätigen.

Xcode Cloud-Signatur nur destination=export,
testFlightInternalTestingOnly=true/manageAppVersionAndBuildNumber=false.
IPA lokal prüfen (Bundle/Version/HTML/Privacy/Profil/Team/Entitlements/
Codesign), temporäre Daten löschen. Kein Upload-Befehl, keine signierte
Artefaktübertragung. Nur signierter Export Proof. Später tatsächlicher
Upload erfordert eigene neue Freigabe, fresh vollständige Queue/Tester/
Ziel/Build-Prüfung, keine Wiederverwendung des Export-Reviews.
Keine automatische Wiederholung, keine zweite Übertragung bei
unklarem Status.

## Prüfungen und offene echte Voraussetzungen

python3 -IB releasecontroller/tests/test_controller.py:
Default-Input-/Ref-/Workflow-/Actor-/Attempt-Guard, unique dispatch
History, exact data-only commit, echte Review-History Shape, falscher
Run/Hash/Target/Env/Kommentar/no approve/partial/replay/expiry,
Archive/CMS Negativfälle. Nur synthetische temporäre Testschlüssel.
Kein echter neuer Mac-Lauf, kein echtes Repo-/Branch-Setup, keine
Signatur. Erst die konkret nachgewiesene Dummy-Review-Grenze und
Connector-Berechtigungstrennung; sichere Original-.p8/Team/Tester
und Empfänger-Schlüssel ausschließlich vom Eigentümer.

Offizielle Grundlagen:
https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow
https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows
https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments
https://docs.github.com/en/rest/actions/workflow-runs#get-the-review-history-for-a-workflow-run
https://docs.github.com/en/rest/actions/workflow-runs#review-pending-deployments-for-a-workflow-run
https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets
https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api
https://developer.apple.com/videos/play/wwdc2021/10204/
https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/
