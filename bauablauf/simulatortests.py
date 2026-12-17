"""Nur auf frischen GitHub-Rechnern. Keine Geräteliste oder Testdaten ins Protokoll."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ZIELE = {
    "Butler": {"ButlerTests": 64, "ButlerUITests": 1},
    "Spiel": {"SpielTests": 3},
}


def verlangen(gut, grund):
    if not gut:
        raise ValueError(grund)


def kontrollieren(stand, baum, methoden):
    anzahl = stand.get("passedTests", 0)
    verlangen(stand.get("result") == "Passed" and anzahl > 0, "Kein erfolgreicher Testlauf")
    verlangen(stand.get("totalTestCount") == anzahl, "Nicht alle Tests bestanden")
    for feld in ("failedTests", "skippedTests", "expectedFailures"):
        verlangen(stand.get(feld, 0) == 0, "Fehlgeschlagene oder ausgelassene Tests")
    offen = list(baum["testNodes"])
    erledigt = set()
    while offen:
        knoten = offen.pop()
        offen.extend(knoten.get("children", []))
        if knoten.get("nodeType") == "Test Case":
            verlangen(knoten.get("result") == "Passed", "Einzeltest nicht bestanden")
            name = knoten["name"].split("(")[0].split(".")[-1]
            erledigt.add(name)
    fehlen = methoden - erledigt
    verlangen(not fehlen, f"{len(fehlen)} erwartete Tests fehlen im Ergebnis")
    verlangen(anzahl >= len(methoden), "Unvollständiger Testlauf")
    return anzahl


def pruefplan(ziel):
    methoden = set()
    for ordner, minimum in ZIELE[ziel].items():
        tests = []
        for quelle in Path(ordner).rglob("*.swift"):
            tests += re.findall(r"(?m)^\s*(?:@MainActor\s+)?func\s+(test\w+)\s*\(\s*\)", quelle.read_text())
        verlangen(len(tests) >= minimum, "Testumfang zu klein für " + ordner)
        verlangen(not methoden.intersection(tests) and len(tests) == len(set(tests)),
                  "Testnamen müssen eindeutig sein")
        methoden.update(tests)
    return methoden


def befehl(*args):
    return subprocess.check_output(args, stderr=subprocess.PIPE, text=True)


def geraete():
    daten = json.loads(befehl("xcrun", "simctl", "list", "devices", "available", "-j"))
    for runtime, liste in sorted(daten["devices"].items(), reverse=True):
        if not re.search(r"\.iOS-(?:18|2[0-9])-", runtime):
            continue
        modelle = {g["name"]: g["udid"] for g in liste if g["name"].startswith("iPhone ") and g["isAvailable"]}
        klein = [k for k in modelle if k.endswith(("16e", "17e", " mini", " SE (3rd generation)"))]
        gross = [k for k in modelle if k.endswith(("Pro Max", "Plus"))]
        normal = [k for k in modelle if k not in klein + gross]
        if gross and (klein or normal):
            return [modelle[(klein or normal)[0]], modelle[gross[0]]]
    return []


def hochfahren(geraet):
    # Die Zeit für die Ersteinrichtung gehört nicht zum Start der App im Bedienungstest.
    try:
        ergebnis = subprocess.run(["xcrun", "simctl", "bootstatus", geraet, "-b"],
                                 stdin=subprocess.DEVNULL, capture_output=True, timeout=420)
    except subprocess.TimeoutExpired:
        raise ValueError("Simulator nach sieben Minuten noch nicht bereit") from None
    verlangen(ergebnis.returncode == 0, "Simulator konnte nicht vollständig starten")
    print("Simulator ist bereit", flush=True)


def pruefen(ziel, nummer, geraet, erwartet):
    print(f"{ziel} · Bildschirm {nummer} · {len(erwartet)} Pflichtprüfungen", flush=True)
    ausgabe = Path(os.environ["RUNNER_TEMP"]) / f"{ziel}-{nummer}.xcresult"
    protokoll = ausgabe.with_suffix(".log")
    with protokoll.open("w") as log:
        lauf = subprocess.run([
            "xcodebuild", "test", "-scheme", ziel, "-destination", "platform=iOS Simulator,id=" + geraet,
            "-resultBundlePath", str(ausgabe), "-parallel-testing-enabled", "NO",
            "-test-timeouts-enabled", "YES", "-maximum-test-execution-time-allowance", "300",
            "CODE_SIGNING_ALLOWED=NO", "SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) APP_TESTS",
        ], stdout=log, stderr=subprocess.STDOUT)
    if lauf.returncode:
        # Keine Rohdaten aus App, Simulator oder Assertions veröffentlichen.
        fehler = protokoll.read_text(errors="replace")
        namen = sorted({t for z in fehler.splitlines() if "failed" in z or "error:" in z
                        for t in erwartet if t in z})
        stellen = set(re.findall(r"([A-Za-z0-9_]+\.swift:\d+(?::\d+)?): (?:fatal )?error:", fehler))
        for stelle in sorted(stellen)[:12]:
            print("::error::Fehler in " + stelle)
        for t in namen[:12]:
            print("::error::Fehlgeschlagen – " + t)
        for muster, text in [
            ("Unable to find a destination", "Simulator fehlt"),
            ("required module", "Modul fehlt"), ("Cannot find", "Symbol fehlt"),
            ("could not be found", "Datei oder Ziel fehlt"), ("timed out", "Zeitüberschreitung"),
            ("Failed to install", "Installation im Simulator fehlgeschlagen"),
            ("requires a development team", "Signierung im Simulator unerwartet angefordert"),
            ("does not have a test", "Testplan fehlt"), ("not currently configured", "Tests im Schema fehlen"),
            ("cannot be converted", "Typfehler"), ("not allowed", "Unzulässige Operation"),
        ]:
            if muster.lower() in fehler.lower():
                print("::error::" + text)
        raise ValueError(f"{ziel} · Bildschirm {nummer} · App-Bau oder Test fehlgeschlagen")

    def lesen(art):
        return json.loads(befehl("xcrun", "xcresulttool", "get", "test-results", art, "--path", str(ausgabe)))

    bestanden = kontrollieren(lesen("summary"), lesen("tests"), erwartet)
    zeile = f"{ziel} · Bildschirm {nummer} · {bestanden} Tests bestanden"
    print(zeile)
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as bericht:
        print("- " + zeile, file=bericht)


def main(ziel, nummer):
    erwartet = pruefplan(ziel)
    auswahl = geraete()
    if not auswahl:
        befehl("xcodebuild", "-downloadPlatform", "iOS")
        auswahl = geraete()
    verlangen(len(auswahl) == 2, "Zwei unterschiedliche iPhone-Größen benötigt")
    verlangen(nummer in (1, 2), "Ungültige Bildschirmwahl")
    hochfahren(auswahl[nummer - 1])
    pruefen(ziel, nummer, auswahl[nummer - 1], erwartet)


if __name__ == "__main__":
    try:
        main(sys.argv[1], int(sys.argv[2]))
    except subprocess.CalledProcessError:
        sys.exit("Simulator oder Testergebnis konnte nicht gelesen werden")
