"""Einweg-Simulatorprüfung des eingefrorenen Nova-Zuhause-Stands. Keine Freigabe."""
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import subprocess
import sys

WURZEL = Path(__file__).resolve().parents[1]
QUELLE = WURZEL / "quelltext"
MANIFEST = Path(__file__).with_name("nova_simulator_manifest.json")
ZIELE = {"ButlerTests": 237, "ButlerUITests": 10}
VARIANTEN = {"normal": 1, "heim": 2}
LISTE_LIMIT = 60
BOOT_LIMIT = 600
BAUTEST_LIMIT = 1500
ERGEBNIS_LIMIT = 90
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
    "testStartblattHakenNachrueckenUndRueckgaengig",
    "testNaechsteAufgabeUndReihenfolge",
    "testHoechstensDreiUndOhneTerminZuletzt",
    "testMitternachtGehoertZuMorgen",
    "testPausiertErledigtArchiviertStehenNicht",
    "testNurSpaeteresIstNichtLeer",
    "testLeererPlan",
    "testUnlesbarerPlanBehauptetNichts",
    "testEntscheidungGehtVorUndUnbekanntSchweigt",
    "testZustandszeile",
    "testOhneNetzBleibtDerLokalePlanStehen",
    "testKeinAufgabentitelInHinweisenUndHoechstensEineAktion",
    "testAbhakenRuecktNach",
    "testFernbedienungTipptKeinenText",
    "testFernbedienungBehaeltBedienung",
    "testFernbedienungSagtWarum",
    "testTrennenMeldetMitteilungenAb",
    "testTrennenOhneServerBleibtEhrlich",
    "testAbgewiesenesGeraetHoltKeineKennung",
    "testTrennwarnungKommtVorDerAbmeldung",
    "testAbhakenGenauEinmal",
    "testAbhakenAlltagsformen",
    "testAbhakenFrageUndVerneinungSchreibenNicht",
    "testAbhakenFremdeSaetzeBleibenBeimChat",
    "testAbhakenRueckfrage",
    "testAbhakenStatusSagtWoDerHakenSteht",
    "testAbhakenVerbindungsverlustUndNeustart",
    "testAbgleichWegFuehrtZuAufgaben",
    "testAbgleichstandAusDemAufgabenbuch",
    "testAbgleichstandIstNieEineErfolgsaussage",
    "testAllgemeinesWortTrifftKeineAufgabe",
    "testGanztageskarteMitAbgleichweg",
    "testLokaleOeffnungOhneNovaServer",
    "testRueckfrageAntworten",
    "testRueckfrageUnterbrechungUeberNova",
    "testRueckgaengigWirdEhrlichAbgelehnt",
    "testTagesblattAnEchtenZustaenden",
    "testTagesblattBelegUndAblage",
    "testTagesblattKaltstartLokal",
    "testTitelsucheWieAmServer",
    "testZugangZuJederUhrzeitUndLokal",
    "testAblageOhneInhalteUndUnlesbarIstNieLeer",
    "testFruehereKarteVerschwindetOhneErfolgsmeldungUndOhneAntwort",
    "testHinweisNachNeustartOfflineUndEinmaligeBestaetigung",
    "testHoechstensEinHinweisWiederholungUndKonflikte",
    "testKartenlisteRaeumtNurBestaetigtUndNieEineLaufendeAntwort",
    "testNeustartInGetrenntenProzessen",
    "testNurEinVollstaendigerVermerkDieserFassungGilt",
    "testTexteSindKlarUndBehauptenNichts",
    "testUnlesbaresFeldIstUnklarUndFehlendesFeldKeineAussage",
    "testAlteKarteNachBestaetigtemHinweisUndSpaetereWiedereinblendung",
    "testBeschaedigterStandBleibtBeiFehlendemUndUngueltigemFeld",
    "testBeschaedigterStandImModellWirdNieLeerUndNieGeschrieben",
    "testBeschaedigterStandInGetrenntenProzessen",
    "testBestaetigterHinweisBeiAeltererUndWiederholterMeldung",
    "testEntfernenNimmtNurDieEineKleineHinweisdatei",
    "testFalscheIPhoneUhrUnterdruecktKeinenUnbestaetigtenHinweis",
    "testGueltigerVermerkStelltBeschaedigtenStandSichtbarWiederHer",
    "testHintergrundSperrtUndZeigtNichts",
    "testKartenlisteSperrtGefuehrteAlteKarteUndSagtEinenSatzOhneHinweis",
    "testKopplungszeitMitSpielraumUndStrengerForm",
    "testNeuGekoppeltesGeraetBehauptetKeineAlteKarte",
    "testSchreibgeschuetzteAblageWirdBeimNaechstenAbrufNachgeholt",
    "testSpeicherfehlerBehauptetNieBestaetigtUndWirdNachgeholt",
    "testTrennenEntferntNurDenHinweisDerGetrenntenKopplung",
    "testTrennenInGetrenntenProzessen",
    "testUnterbrocheneSpeicherungLaesstBeschaedigtesOriginalLiegen",
    "testWurzelwegZeigtHinweisErstNachLokalerOeffnung",
    "testBackupAusschlussVorSchreibenUndFalscherDateityp",
    "testLeseortBleibtReinUndSchreibschutzVerdecktNichts",
}

class PruefFehler(ValueError):
    """Nur feste, freigegebene Fehlermeldungen."""
def verlangen(gut, grund):
    if not gut:
        raise PruefFehler(grund)

def baum_pruefen(generiert=False):
    manifest = json.loads(MANIFEST.read_text())
    verlangen(manifest["basis"] == "83a128d091cfadca1944b9d05a9750c0f0cfe641", "Unbekannte Basis")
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

def befehl(*args, timeout):
    return subprocess.check_output(args, stderr=subprocess.PIPE, text=True, timeout=timeout)

def geraete():
    try:
        daten = json.loads(befehl("xcrun","simctl","list","devices","available","-j",timeout=LISTE_LIMIT))
    except subprocess.TimeoutExpired:
        raise PruefFehler(f"Zeitlimit der Simulatorliste ({LISTE_LIMIT} Sekunden)") from None
    except (subprocess.CalledProcessError, ValueError):
        raise PruefFehler("Simulatorliste nicht prüfbar") from None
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

# Keine Protokollzeile wird gedruckt. Nur fest zugelassene Fehlerphrasen; bei
# Typparametern höchstens Bezeichner aus dem bereits veröffentlichten Quellbaum
# oder aus der festen SDK-Liste. Unbekannte Bezeichner und freie Texte entfallen.
SDK_SYMBOLE = set("""
Any AnyObject Void String Int UInt Double Float CGFloat Bool Character Data Date URL
Optional Array Dictionary Set Result Error Never View some any TupleView Group Section
ForEach Text Button Label TextField Binding State StateObject ObservedObject Environment
NavigationLink NavigationStack List VStack HStack ZStack ViewBuilder EmptyView
Swift SwiftUI Foundation UIKit Combine XCTest Codable Decodable Encodable Identifiable
Equatable Hashable ObservableObject Task MainActor Sendable T U V R Content Element
Key Value SelectionValue Header Footer GeometryProxy KeyPath WritableKeyPath
LocalizedStringKey LocalizedStringResource True False
""".split())

def quell_symbole():
    symbole=set(SDK_SYMBOLE)
    # Nur Deklarationen in bereits exakt verifizierten und öffentlichen Swift-Dateien.
    for p in QUELLE.rglob("*.swift"):
        if not p.is_file() or p.is_symlink() or "Butler.xcodeproj" in p.parts:
            continue
        symbole.update(re.findall(r"\b(?:struct|enum|class|protocol|typealias|func|let|var)\s+([A-Za-z_][A-Za-z0-9_]{0,40})\b",p.read_text()))
    return symbole

def typtext(wert, symbole):
    # Kein /, @, Backslash, %, Gleichheitszeichen, Klartext-Literal oder Zahlentoken.
    # Auch ein formal passender, nicht allowlistbarer Bezeichner wird verworfen.
    if len(wert)>80 or not re.fullmatch(r"[A-Za-z0-9_?!.<>,:\[\]() &-]+",wert):
        return "<ausgelassen>"
    teile=re.findall(r"[A-Za-z_][A-Za-z0-9_]*|\d+",wert)
    if not teile or len(teile)>10 or any(t not in symbole for t in teile):
        return "<ausgelassen>"
    return wert

def compilertext(text, symbole):
    # Muster/Ersetzungen statt Klartext-Filter: auch ein eingeschleuster Suffix
    # kann niemals in die Ausgabe gelangen. Unbekannte Diagnose bleibt unbekannt.
    kurz=text[:800]
    if re.search(r"the compiler is unable to type-check this expression in reasonable time",kurz,re.I):
        return "the compiler is unable to type-check this expression in reasonable time"
    feste = [
        (r"unable to type-check this expression","unable to type-check this expression"),
        (r"expression was too complex to be solved","expression was too complex to be solved"),
        (r"no exact matches in call to","no exact matches in call"),
        (r"cannot find a destination|unable to find a destination","Simulator destination unavailable"),
        (r"requires a development team","unexpected code-signing requirement"),
        (r"main actor-isolated|main actor isolation","main actor isolation violation"),
        (r"captur(?:e|ed) var.*concurrently-executing code","unsafe concurrent capture"),
        (r"non-sendable|non-Sendable","non-Sendable value crossing isolation"),
        (r"cannot use explicit 'return' statement in body of result builder","explicit return in result builder"),
        (r"cannot convert return expression of type","return expression type mismatch"),
        (r"result builder .* does not implement","result builder does not implement required operation"),
        (r"no such module","required module missing"),
        (r"does not conform to protocol","protocol conformance missing"),
        (r"initializer for conditional binding must have Optional type","conditional binding requires Optional type"),
    ]
    muster = [
        (r"cannot convert value of type '([^'\n]{1,100})' to expected argument type '([^'\n]{1,100})'",
         "cannot convert value of type {0} to expected argument type {1}"),
        (r"value of type '([^'\n]{1,100})' has no member '([^'\n]{1,100})'","value of type {0} has no member {1}"),
        (r"cannot find type '([^'\n]{1,100})' in scope","cannot find type {0} in scope"),
        (r"cannot find '([^'\n]{1,100})' in scope","cannot find {0} in scope"),
        (r"generic parameter '([^'\n]{1,100})' could not be inferred","generic parameter {0} could not be inferred"),
        (r"missing argument for parameter '([^'\n]{1,100})' in call","missing argument for parameter {0} in call"),
        (r"extra argument '([^'\n]{1,100})' in call","extra argument {0} in call"),
        (r"ambiguous use of '([^'\n]{1,100})'","ambiguous use of {0}"),
        (r"type '([^'\n]{1,100})' does not conform to protocol '([^'\n]{1,100})'","type {0} does not conform to protocol {1}"),
        (r"'([^'\n]{1,100})' is unavailable in iOS","{0} is unavailable in iOS"),
    ]
    for pat,vorlage in muster:
        m=re.search(pat,kurz,re.I)
        if m:
            fertig=vorlage.format(*(typtext(w,symbole) for w in m.groups()))
            # Lange Diagnosen mit zwei Typen behalten einen sicheren festen Satz.
            if len(fertig)>180:
                return "Compiler type or symbol mismatch (long arguments omitted)"
            return fertig
    for pat,meldung in feste:
        if re.search(pat,kurz,re.I):
            return meldung
    return "Compilerfehler (unbekannte Diagnose sicher ausgelassen)"

def diagnosen(protokoll, dateinamen, symbole):
    ergebnis=set()
    # Es werden nur die Dateinamen aus dem Manifest akzeptiert; niemals der
    # Pfad des Buildrechners, die Source-Zeile oder weitere Compiler-Notizen.
    pat=re.compile(r"(?:^|[/\\])([A-Za-z0-9_]+\.swift):(\d{1,5})(?::(\d{1,5}))?: (?:fatal )?error: ([^\r\n]*)$")
    for zeile in protokoll.splitlines():
        m=pat.search(zeile)
        if not m or m[1] not in dateinamen:
            continue
        stelle=m[1]+":"+m[2]+(":"+m[3] if m[3] else "")
        ergebnis.add((stelle,compilertext(m[4],symbole)))
    return sorted(ergebnis)[:12]

def fehler_ausgabe(protokoll, erwartet):
    # Keine Rohdaten. Quellbasenamen/Compilerphrasen/Testnamen sind auf den
    # manifestgeprüften öffentlichen Quellbaum und feste Texte beschränkt.
    fehler = protokoll.read_text(errors="replace") if protokoll.is_file() else ""
    dateinamen={Path(p).name for p in json.loads(MANIFEST.read_text())["dateien"] if p.endswith(".swift")}
    for stelle, meldung in diagnosen(fehler,dateinamen,quell_symbole()):
        print("::error::Fehler in " + stelle + " – " + meldung,flush=True)
    namen = sorted({t for z in fehler.splitlines() if "failed" in z or "error:" in z for t in erwartet if t in z})
    for name in namen[:12]:
        print("::error::Fehlgeschlagen – " + name,flush=True)
    return fehler

def letzter_testmarker(protokoll, erwartet):
    # Kein Rohtext, keine Testdaten. Ein Statusmarker bedeutet nicht, dass
    # dieser Test den Timeout verursacht hat; er ist nur das letzte Lebenszeichen.
    pat=re.compile(r"Test Case '(?:-\[[A-Za-z0-9_.]+ (test[A-Za-z0-9_]+)\]|[A-Za-z0-9_.]+\.(test[A-Za-z0-9_]+)\(\))' (started|passed|failed)\b")
    letzter=None
    for zeile in protokoll.splitlines():
        m=pat.search(zeile)
        if not m:
            continue
        name=m[1] or m[2]
        if name in erwartet:
            letzter=(name,{"started":"gestartet","passed":"bestanden","failed":"fehlgeschlagen"}[m[3]])
    return "Letzter bekannter Testmarker: " + letzter[0] + " " + letzter[1] + "." if letzter else "Kein eindeutiger Testmarker protokolliert."

def ergebnis_lesen(nr, art, ausgabe):
    verlangen(art in ("summary","tests"),"Unzulässige Ergebnisart")
    try:
        return json.loads(befehl("xcrun","xcresulttool","get","test-results",art,"--path",str(ausgabe),timeout=ERGEBNIS_LIMIT))
    except subprocess.TimeoutExpired:
        raise PruefFehler(f"Simulator {nr}: Zeitlimit beim Lesen der Ergebnisart {art} ({ERGEBNIS_LIMIT} Sekunden)") from None
    except (subprocess.CalledProcessError, ValueError):
        raise PruefFehler(f"Simulator {nr}: Ergebnisart {art} nicht prüfbar") from None

def diagnose_unvollstaendig(ausgabe,fehler,erwartet):
    """Erst im Fehlerpfad: denselben XCResult-Baum lokal, nur beschränkt lesen.
    Die Diagnose ist kein Testabschluss und darf niemals zu Erfolg führen."""
    print("Teilresultat untersuchen (keine Abnahme).",flush=True)
    try:
        spec=importlib.util.spec_from_file_location("nova_xcresult_diagnostik",Path(__file__).with_name("nova_xcresult_diagnostik.py"))
        diag=importlib.util.module_from_spec(spec)
        spec.loader.exec_module(diag)
        gruppen={}
        for ordner,zahl in ZIELE.items():
            namen={n for p in (QUELLE/ordner).rglob("*.swift")
                   for n in re.findall(r"(?m)^\s*(?:@MainActor\s+)?func\s+(test\w+)\s*\(\s*\)",p.read_text())}
            verlangen(len(namen)==zahl,"Testgruppen für Teilresultat stimmen nicht")
            gruppen[ordner]=namen
        verlangen(diag.erwartete_pruefen(gruppen)==erwartet,"Testgruppen für Teilresultat stimmen nicht")
        summary=diag.lesen(ausgabe,"summary")
        baum=diag.lesen(ausgabe,"tests")
        for zeile in diag.diagnose(summary,baum,fehler,gruppen):
            print(zeile,flush=True)
    except Exception:
        print("Teilresultat nicht sicher auswertbar. Der Lauf bleibt fehlgeschlagen.",flush=True)


def probe(nr, geraet, erwartet):
    verlangen(nr in VARIANTEN.values(),"Unzulässige Simulatorvariante")
    art = "Heim-WLAN-Schalter (nur synthetisch)" if nr==2 else "normaler Schalterstand"
    flags = "$(inherited) DEBUG APP_TESTS" + (" HEIMWLAN_PROBE" if nr==2 else "")
    temp = Path(os.environ["RUNNER_TEMP"])
    # Ein frisches Gerät je Matrixjob. Keine UID oder Pfade der Umgebung offenlegen.
    print(f"Simulator {nr} ({art}): Starten, Limit {BOOT_LIMIT} Sekunden.",flush=True)
    try:
        start = subprocess.run(["xcrun","simctl","bootstatus",geraet,"-b"],capture_output=True,timeout=BOOT_LIMIT)
    except subprocess.TimeoutExpired:
        raise PruefFehler(f"Simulator {nr}: Zeitlimit beim Starten ({BOOT_LIMIT} Sekunden), App-Bau wurde nicht begonnen") from None
    verlangen(start.returncode==0,f"Simulator {nr}: Start fehlgeschlagen, App-Bau wurde nicht begonnen")
    print(f"Simulator {nr}: bereit. App-Bau und {len(erwartet)} Tests starten, Limit {BAUTEST_LIMIT} Sekunden.",flush=True)
    ausgabe = temp/f"nova-{nr}.xcresult"
    protokoll = temp/f"nova-{nr}.log"
    try:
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
            ],stdout=log,stderr=subprocess.STDOUT,timeout=BAUTEST_LIMIT)
    except subprocess.TimeoutExpired:
        fehler=fehler_ausgabe(protokoll,erwartet)
        print(letzter_testmarker(fehler,erwartet),flush=True)
        diagnose_unvollstaendig(ausgabe,fehler,erwartet)
        raise PruefFehler(f"Simulator {nr}: Zeitlimit bei App-Bau oder Tests ({BAUTEST_LIMIT} Sekunden)") from None
    if lauf.returncode:
        fehler=fehler_ausgabe(protokoll,erwartet)
        print(letzter_testmarker(fehler,erwartet),flush=True)
        diagnose_unvollstaendig(ausgabe,fehler,erwartet)
        raise PruefFehler(f"Simulator {nr}: App-Bau, Typprüfung oder Simulator-Test fehlgeschlagen")
    print(f"Simulator {nr}: xcodebuild beendet. Ergebnis lesen und Vollständigkeit prüfen.",flush=True)
    bestanden=kontrollieren(ergebnis_lesen(nr,"summary",ausgabe),ergebnis_lesen(nr,"tests",ausgabe),erwartet)
    zeile=f"Simulator {nr} ({art}): {bestanden} Pflichtfälle bestanden."
    print(zeile,flush=True)
    with open(os.environ["GITHUB_STEP_SUMMARY"],"a") as bericht:
        print("- "+zeile,file=bericht)
        print("- Nur unsignierter Simulator; keine reale Biometrie, Hardware, Verbindung oder Verteilung.",file=bericht)

def main():
    nur_pruefen = sys.argv[1:]==["--check"]
    erwartet=baum_pruefen(generiert=not nur_pruefen)
    if nur_pruefen:
        print(f"Geprüfter Projektbaum und {len(erwartet)} Pflichtfälle.")
        return
    argumente=sys.argv[1:]
    verlangen(len(argumente)==2 and argumente[0]=="--variant" and argumente[1] in VARIANTEN
              and Path.cwd().resolve()==QUELLE.resolve(),"Genau eine Matrixvariante aus dem Projektstamm ausführen")
    verlangen((QUELLE/"Butler.xcodeproj"/"project.pbxproj").is_file(),"XcodeGen-Projekt fehlt")
    nr=VARIANTEN[argumente[1]]
    print(f"Matrixvariante {nr}: verfügbare iPhone-Simulatoren prüfen.",flush=True)
    wahl=geraete()
    verlangen(len(wahl)==2,"Zwei passende iPhone-Größen fehlen im Simulatorangebot")
    probe(nr,wahl[nr-1],erwartet)
    print("Genau diese Matrixvariante vollständig geprüft. Keine Aussage über die andere Variante.",flush=True)

if __name__=="__main__":
    try:
        main()
    except PruefFehler as e:
        raise SystemExit("Prüfung gestoppt – " + str(e) + ".") from None
    except subprocess.TimeoutExpired:
        raise SystemExit("Prüfung gestoppt – Zeitlimit eines nicht zugeordneten Werkzeugs erreicht.") from None
    except Exception:
        raise SystemExit("Prüfung gestoppt – Werkzeug oder Ergebnis nicht prüfbar.") from None
