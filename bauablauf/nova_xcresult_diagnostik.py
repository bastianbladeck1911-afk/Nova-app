"""Entwurf für die nächste freigegebene Simulatorprojektion.
Nur lesen, zusammenfassen und mit festem Vokabular berichten. Keine Rohdaten.
"""
import json
from pathlib import Path
import re
import subprocess
from collections import Counter

TARGETS=("ButlerTests","ButlerUITests")
STATUS={"Passed","Failed","Skipped","Expected Failure","Not Run","Unknown"}
KATEGORIEN=(
    ("UI-Testläufer konnte nicht starten",r"test runner never began executing tests|test runner exited before starting test execution|failed to (?:launch|start) (?:the )?test runner|failed to launch test runner"),
    ("Kommunikation mit Testläufer abgebrochen",r"failed to establish communication with (?:the )?test runner|lost connection to (?:the )?(?:test runner|testmanagerd|test manager)|testmanagerd.*(?:disconnect|connection invalidated|failed)"),
    ("App konnte nicht installiert oder gestartet werden",r"failed to install (?:the )?(?:application|app)\b|failed to launch (?:the )?(?:application|app)\b|unable to launch (?:the )?(?:application|app)\b"),
    ("App oder Prozess unerwartet beendet",r"application .*? (?:crashed|exited unexpectedly)|app crashed|(?:process|application|test runner) .*? exited unexpectedly|early unexpected exit"),
    ("Simulator- oder Testdienst nicht verfügbar",r"simulator device failed to boot|simulator .*? failed to boot|coresimulatorservice.*(?:connection interrupted|not available)|could not attach to pid|failed to establish connection to (?:the )?simulator"),
    ("Testassertion fehlgeschlagen",r"\bXCTAssert[A-Za-z]*\s+failed\b|\bXCTFail\s+failed\b"),
    ("Ungefangene Ausnahme oder Precondition erkannt",r"terminating app due to uncaught exception|\bprecondition failed\b|\bfatal error:"),
    ("Test- oder Prozesszeitlimit gemeldet",r"test execution exceeded|exceeded execution time allowance|test runner timed out|timed out waiting for (?:app|application|test runner)|test timeout"),
)

def erwartete_pruefen(erwartet):
    if set(erwartet)!=set(TARGETS):
        raise ValueError("Unzulässige Testziele")
    alle=[]
    for namen in erwartet.values():
        if not namen or any(type(n) is not str or not re.fullmatch(r"test[A-Za-z0-9_]{1,80}",n) for n in namen):
            raise ValueError("Unzulässiger Prüfmethodenname")
        alle.extend(namen)
    if len(alle)!=len(set(alle)):
        raise ValueError("Doppelte Prüfmethoden")
    return set(alle)

def name_aus(wert,erlaubt):
    if type(wert) is not str or len(wert)>240:
        return None
    # Nur die letzte Methodenkennung aus den etablierten XCTest-Ausgabeformaten.
    m=re.search(r"(?:^|[./ ])(test[A-Za-z0-9_]{1,80})(?:\(\))?\]?$",wert)
    return m[1] if m and m[1] in erlaubt else None

def zahlen(summary,anzahl):
    if type(summary) is not dict:
        return ["XCResult-Zusammenfassung nicht lesbar."]
    status=summary.get("result")
    if type(status) is not str or status not in STATUS:
        status="nicht prüfbar"
    ergebnis=["XCResult-Gesamtstatus: "+status+"."]
    for feld,label in (("totalTestCount","Gesamtzahl"),("passedTests","Bestanden"),("failedTests","Fehlgeschlagen"),
                       ("skippedTests","Ausgelassen"),("expectedFailures","Erwartete Fehler")):
        v=summary.get(feld)
        if type(v) is int and 0<=v<=anzahl:
            ergebnis.append(f"{label}: {v}.")
        elif feld in summary:
            ergebnis.append(label+": außerhalb des Prüfplans oder nicht prüfbar.")
    return ergebnis

def deckung(tree, erwartet):
    alle=erwartete_pruefen(erwartet)
    if type(tree) is not dict or type(tree.get("testNodes")) is not list:
        return ["XCResult-Testbaum nicht lesbar; fehlende Methoden nicht als übersprungen werten."]
    offen=list(tree["testNodes"])
    erhalten={}
    unklar=0
    schritte=0
    while offen:
        n=offen.pop()
        schritte+=1
        if schritte>8000:
            return ["XCResult-Testbaum überschreitet Diagnosegrenze; keine verlässliche Abdeckungsaussage."]
        if type(n) is not dict:
            continue
        kind=n.get("children")
        if type(kind) is list:
            offen.extend(kind)
        if n.get("nodeType")!="Test Case":
            continue
        name=name_aus(n.get("name"),alle)
        if name is None:
            unklar+=1
            continue
        status=n.get("result")
        if type(status) is not str or status not in STATUS:
            status="nicht prüfbar"
        erhalten.setdefault(name,[]).append(status)
    ergebnis=[]
    for ziel in TARGETS:
        namen=set(erwartet[ziel])
        belegt=namen&set(erhalten)
        bestanden={n for n in belegt if erhalten[n]==["Passed"]}
        ergebnis.append(f"{ziel}: {len(belegt)}/{len(namen)} Methoden mit Ergebnisknoten; {len(bestanden)} genau einmal bestanden.")
        fehlt=sorted(namen-belegt)
        if fehlt:
            ergebnis.append("Fehlender Ergebnisbeleg ("+str(len(fehlt))+"): "+", ".join(fehlt[:12])+(" …" if len(fehlt)>12 else "")+".")
        for name in sorted(belegt-bestanden)[:12]:
            werte=erhalten[name]
            meldung="mehrfach/abweichend" if len(werte)>1 else werte[0]
            ergebnis.append(f"{name}: {meldung}.")
    if unklar:
        ergebnis.append("Nicht zuordenbare Testknoten vorhanden; Namen nicht ausgegeben.")
    return ergebnis

# Nur bekannte feste Marken aus synthetischen Testquellen. Keine unbekannte Nachricht, kein Pfad, keine Werte.
PRUEFMARKEN = {
    "R12-READPATH-PURE", "R12-READPATH-TYPE", "R12-BACKUP-BEFORE-WRITE",
    "R12-READONLY-VALID", "R12-READONLY-ABSENT", "R12-READONLY-ACK", "R12-READONLY-COLD", "R12-READONLY-RETRY",
    "R12-CORRUPT-VALID", "R12-CORRUPT-ACK", "R12-CORRUPT-COLD", "R12-CORRUPT-RETRY", "R12-UI-REPAIRED-BUTTON",
}
ZUSTAENDE = "KEINE|UNKLAR|VERFALLEN"

def lebenszyklus(logtext,summary,erwartet):
    alle=erwartete_pruefen(erwartet)
    # Nur feste, bekannte Kategorien. Originaltexte/Suffixe nie ausgeben.
    kategorien=set()
    marken=set()
    def suchen(text):
        if type(text) is not str:
            return
        beschraenkt = text[:8000]
        for label,pat in KATEGORIEN:
            if re.search(pat,beschraenkt,re.I):
                kategorien.add(label)
        for marke in PRUEFMARKEN:
            match = re.search(r"(?<![A-Z0-9_-])"+re.escape(marke)+r"(?![A-Z0-9_-])(?: IST-("+ZUSTAENDE+r") SOLL-("+ZUSTAENDE+r")(?![A-Z0-9_-]))?",beschraenkt)
            if match:
                # Die beiden Werte stammen ausschließlich aus der dreiwertigen Testenum, nicht aus ungefilterten Logs.
                marken.add((marke,match.group(1) or "",match.group(2) or ""))
    for zeile in logtext.splitlines():
        suchen(zeile)
    if type(summary) is dict:
        probleme=summary.get("testFailures")
        if type(probleme) is list:
            namen=set()
            for eintrag in probleme[:100]:
                if type(eintrag) is not dict:
                    continue
                for feld in ("failureText","message"):
                    suchen(eintrag.get(feld))
                for feld in ("testIdentifier","testName"):
                    n=name_aus(eintrag.get(feld),alle)
                    if n:
                        namen.add(n)
            ergebnis=["XCResult gemeldete Fehler in "+n+"." for n in sorted(namen)[:12]]
        else:
            ergebnis=[]
    else:
        ergebnis=[]
    ergebnis.extend("Mögliche Kategorie erkannt: "+label+"." for label in sorted(kategorien))
    for marke,ist,soll in sorted(marken):
        ergebnis.append("Synthetische Prüfmarke: "+marke+("; Ist "+ist+", Soll "+soll if ist and soll else "")+".")
    if not kategorien:
        ergebnis.append("Keine eindeutig klassifizierbare Lifecycle- oder Assertion-Meldung.")
    return ergebnis

def lesen(ort,art,timeout=75):
    """Ergebnisbündel eines tatsächlich gerade ausgeführten Mac-Laufs lesen;
    kein Artefakt, keine nicht unterstützten Legacy-Objekt-/Anhangsexporte."""
    if art not in ("summary","tests") or not Path(ort).is_dir():
        return None
    try:
        r=subprocess.run(["xcrun","xcresulttool","get","test-results",art,"--path",str(ort)],
                         capture_output=True,timeout=timeout,check=False)
        if r.returncode or len(r.stdout)>4_000_000:
            return None
        return json.loads(r.stdout)
    except (ValueError,OSError,subprocess.SubprocessError):
        return None

def diagnose(summary,tree,logtext,erwartet):
    alle=erwartete_pruefen(erwartet)
    return zahlen(summary,len(alle))+deckung(tree,erwartet)+lebenszyklus(logtext,summary,erwartet)
