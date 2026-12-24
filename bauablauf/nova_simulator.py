"""Einweg-Simulatorprüfung des eingefrorenen Nova-Zuhause-Stands. Keine Freigabe."""
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

WURZEL = Path(__file__).resolve().parents[1]
QUELLE = WURZEL / "quelltext"
MANIFEST = Path(__file__).with_name("nova_simulator_manifest.json")
ZIELE = {"ButlerTests": 173, "ButlerUITests": 4}
PFLICHT = {
    "testNeustart",
    "testTrennenVerliertKeinenHaken",
    "testNetzRueckkehrSendetLokalNichts",
    "testNetzRueckkehrAbgleichNurNachAnmeldung",
    "testNetzRueckkehrOhneServerBleibtLokal",
    "testNetzRueckkehrSperreWaehrendAnmeldung",
    "testNetzRueckkehrKonfliktBleibtSichtbar",
    "testNetzRueckkehrOhneAenderung",
    "testEntscheidungNurBeiFrischemBeleg",
    "testZielGrenzenUndAltbestand",
    "testHeimwegOhneAusweichen",
    "testWLANOfflineNachAblehnung",
    "testNetzAngabeStehtImPaket",
    "testErlaubnisTexteStehenImAppPaket",
    "testKartenUndGedankenHabenEigenenPlatz",
    "testMenueUndVerbindung",
}

class PruefFehler(ValueError):
    """Nur feste, freigegebene Fehlermeldungen."""
def verlangen(gut, grund):
    if not gut:
        raise PruefFehler(grund)

def baum_pruefen(generiert=False):
    manifest = json.loads(MANIFEST.read_text())
    verlangen(manifest["basis"] == "bd6d6bf2548627bfa80d148c4a3ca19d2d92332c", "Unbekannte Basis")
    dateien = {}
    for p in QUELLE.rglob("*"):
        verlangen(not p.is_symlink(), "Verweis im Projektbaum")
        rel = p.relative_to(QUELLE)
        if generiert and rel.parts[0] == "Butler.xcodeproj":
            continue
        if p.is_file():
            dateien[p.relative_to(QUELLE).as_posix()] = hashlib.sha256(p.read_bytes()).hexdigest()
    verlangen(dateien == manifest["dateien"], "Projektbaum weicht vom geprüften Stand ab")
    methoden = set()
    for ordner, zahl in ZIELE.items():
        tests = []
        for quelle in (QUELLE/ordner).rglob("*.swift"):
            tests += re.findall(r"(?m)^\s*(?:@MainActor\s+)?func\s+(test\w+)\s*\(\s*\)", quelle.read_text())
        verlangen(len(tests) == zahl and len(set(tests)) == zahl, "Testumfang weicht ab")
        verlangen(not methoden.intersection(tests), "Doppelte Testnamen")
        methoden.update(tests)
    verlangen(methoden == set(manifest["tests"]) and PFLICHT <= methoden, "Pflichtfälle fehlen")
    return methoden

def kontrollieren(stand, baum, methoden):
    anzahl = stand.get("passedTests", 0)
    verlangen(stand.get("result") == "Passed" and anzahl == len(methoden) and anzahl > 0, "Testzahl oder Status unvollständig")
    verlangen(stand.get("totalTestCount") == anzahl, "Nicht alle Tests bestanden")
    for feld in ("failedTests", "skippedTests", "expectedFailures"):
        verlangen(stand.get(feld, 0) == 0, "Testfehlversuch oder Auslassung")
    offen = list(baum["testNodes"])
    erledigt = []
    while offen:
        knoten = offen.pop()
        offen.extend(knoten.get("children", []))
        if knoten.get("nodeType") == "Test Case":
            verlangen(knoten.get("result") == "Passed", "Einzeltest nicht bestanden")
            name = knoten["name"].split("(")[0].split(".")[-1]
            erledigt.append(name)
    verlangen(len(erledigt) == len(methoden) and set(erledigt) == methoden, "Pflichtfälle fehlen oder sind doppelt")
    return anzahl

def befehl(*args):
    return subprocess.check_output(args, stderr=subprocess.PIPE, text=True)

def geraete():
    daten = json.loads(befehl("xcrun","simctl","list","devices","available","-j"))
    for runtime,liste in sorted(daten["devices"].items(),reverse=True):
        if not re.search(r"\.iOS-(?:18|2[0-9])-",runtime):
            continue
        modelle = {g["name"]:g["udid"] for g in liste if g["name"].startswith("iPhone ") and g["isAvailable"]}
        klein = sorted(k for k in modelle if k.endswith(("16e","17e"," mini"," SE (3rd generation)")))
        gross = sorted(k for k in modelle if k.endswith(("Pro Max","Plus")))
        normal = sorted(k for k in modelle if k not in klein+gross)
        if gross and (klein or normal):
            gewaehlt = [modelle[(klein or normal)[0]],modelle[gross[0]]]
            verlangen(len(set(gewaehlt))==2,"Simulatoren nicht getrennt")
            return gewaehlt
    return []

def probe(nr, geraet, erwartet):
    flags = "$(inherited) DEBUG APP_TESTS" + (" HEIMWLAN_PROBE" if nr==2 else "")
    temp = Path(os.environ["RUNNER_TEMP"])
    # Ein frisches Gerät je Lauf; keine UID/Protokolle der Umgebung offenlegen.
    start = subprocess.run(["xcrun","simctl","bootstatus",geraet,"-b"],capture_output=True,timeout=420)
    verlangen(start.returncode==0,"Simulator nicht bereit")
    ausgabe = temp/f"nova-{nr}.xcresult"
    protokoll = temp/f"nova-{nr}.log"
    with protokoll.open("w") as log:
        lauf = subprocess.run([
            "xcodebuild","test","-project","Butler.xcodeproj","-scheme","Butler",
            "-configuration","Debug","-destination","platform=iOS Simulator,id="+geraet,
            "-resultBundlePath",str(ausgabe),"-derivedDataPath",str(temp/f"nova-bau-{nr}"),
            "-parallel-testing-enabled","NO","-maximum-concurrent-test-simulator-destinations","1",
            "-test-timeouts-enabled","YES","-maximum-test-execution-time-allowance","300",
            "-disableAutomaticPackageResolution","-skipPackageUpdates",
            "CODE_SIGNING_ALLOWED=NO","CODE_SIGNING_REQUIRED=NO","CODE_SIGN_IDENTITY=",
            "DEVELOPMENT_TEAM=","CODE_SIGN_ENTITLEMENTS=","SWIFT_ACTIVE_COMPILATION_CONDITIONS="+flags,
        ],stdout=log,stderr=subprocess.STDOUT,timeout=1200)
    if lauf.returncode:
        # Ausschließlich feste Meldungen, Testnamen und Quellpositionen. Keine Rohdaten.
        fehler = protokoll.read_text(errors="replace")
        for stelle in sorted(set(re.findall(r"([A-Za-z0-9_]+\.swift:\d+(?::\d+)?): (?:fatal )?error:",fehler)))[:12]:
            print("::error::Fehler in " + stelle)
        namen = sorted({t for z in fehler.splitlines() if "failed" in z or "error:" in z for t in erwartet if t in z})
        for name in namen[:12]:
            print("::error::Fehlgeschlagen – " + name)
        raise PruefFehler("App-Bau, Typprüfung oder Simulator-Test fehlgeschlagen")
    def lesen(art):
        return json.loads(befehl("xcrun","xcresulttool","get","test-results",art,"--path",str(ausgabe)))
    bestanden=kontrollieren(lesen("summary"),lesen("tests"),erwartet)
    art = "Heim-WLAN-Schalter (nur synthetisch)" if nr==2 else "normaler Schalterstand"
    zeile=f"Simulator {nr} ({art}): {bestanden} Pflichtfälle bestanden."
    print(zeile,flush=True)
    with open(os.environ["GITHUB_STEP_SUMMARY"],"a") as bericht:
        print("- "+zeile,file=bericht)

def main():
    nur_pruefen = sys.argv[1:]==["--check"]
    erwartet=baum_pruefen(generiert=not nur_pruefen)
    if nur_pruefen:
        print(f"Geprüfter Projektbaum und {len(erwartet)} Pflichtfälle.")
        return
    verlangen(not sys.argv[1:] and Path.cwd().resolve()==QUELLE.resolve(),"Nur im Projektstamm ausführen")
    verlangen((QUELLE/"Butler.xcodeproj"/"project.pbxproj").is_file(),"XcodeGen-Projekt fehlt")
    wahl=geraete()
    verlangen(len(wahl)==2,"Zwei passende iPhone-Simulatoren fehlen")
    for nr,geraet in enumerate(wahl,1):
        probe(nr,geraet,erwartet)
    print("Zwei abgeschlossene unsignierte Simulatorläufe. Keine reale Biometrie, Hardware, Verbindung oder Verteilung.")

if __name__=="__main__":
    try:
        main()
    except PruefFehler as e:
        raise SystemExit("Prüfung gestoppt – " + str(e) + ".") from None
    except subprocess.TimeoutExpired:
        raise SystemExit("Prüfung gestoppt – Zeitlimit beim Simulator oder App-Bau erreicht.") from None
    except Exception:
        raise SystemExit("Prüfung gestoppt – Werkzeug oder Ergebnis nicht prüfbar.") from None
