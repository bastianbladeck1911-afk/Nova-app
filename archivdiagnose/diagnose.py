"""Bounded metadata-only diagnosis; original archive validator remains mandatory."""
from pathlib import Path
import os
import stat
import sys
import re
from collections import Counter

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "archivprobe"))
import pruefen as p

# Fixed public categories. Unknown names never appear in output.
BEREICHE = ("Archiv", "Produkte", "App", "Symbole", "Sonst")
ARTEN = ("Datei", "Ordner", "Link", "Mehrfachlink", "Sonderdatei")
KATEGORIEN = (
    "bekannte-Pflichtdatei", "bekannte-optionale-Datei", "bekannter-Ordner",
    "AppIntents-Metadaten", "Symbolbild-Variante", "Lokalisierung",
    "Xcode-Symbolmetadaten", "Swift-Unterstuetzung", "Signierartefakt",
    "weiteres-Programmprodukt", "Xcode-Archivmetadaten", "unbekannt"
)
MAX_EINTRAEGE = 256
MAX_TIEFE = 16
MAX_NAME = 1024
MAX_GESAMT = 160*p.MB
FEHLER = frozenset((
    "Ordner oder Link", "unerwarteter Ordner", "Link oder Sonderdatei",
    "unerwartete Datei", "Größe", "Sonderrechte", "Dateiwechsel",
    "Längenwechsel", "Pflichtdatei fehlt", "Programm nicht ausführbar",
    "Mach-O-Kopf", "Mach-O-Typ", "Mach-O-Grenze", "Mach-O-Kommando",
    "Mach-O-Länge", "Signatur vorhanden", "Segmentkopf", "Segmentgrenze",
    "Startpunkt", "UUID-Struktur", "Plattformstruktur", "Mach-O-UUID",
    "kein iOS-Geräteprodukt", "Programmsegmente", "Debugdaten", "Plist unlesbar",
    "Plist-Typ", "kein vollständiges App-Archiv", "Architekturen", "Signiermetadaten",
    "Bundle oder Testversion", "App-Metadaten", "Symbolpaket", "Symbole passen nicht",
    "Spielinhalt", "Datenschutzdatei", "Assetkatalog", "Symbolbild", "Archiv verändert"
))

class Grenze(Exception):
    pass

def bereich(parts):
    if not parts or len(parts) == 1: return "Archiv"
    if parts[:3] == ("Products", "Applications", "Spiel.app"): return "App"
    if parts[0] == "Products": return "Produkte"
    if parts[0] == "dSYMs": return "Symbole"
    return "Sonst"

def art(st):
    if stat.S_ISLNK(st.st_mode): return "Link"
    if stat.S_ISDIR(st.st_mode): return "Ordner"
    if stat.S_ISREG(st.st_mode): return "Datei" if st.st_nlink == 1 else "Mehrfachlink"
    return "Sonderdatei"

def klasse(parts, typ):
    rel = "/".join(parts)
    name = parts[-1]
    if rel in p.PFLICHT: return "bekannte-Pflichtdatei"
    if rel in p.ERLAUBT: return "bekannte-optionale-Datei"
    if typ == "Ordner" and rel in p.ORDNER: return "bekannter-Ordner"
    if name in ("_CodeSignature", "CodeResources", "SC_Info", "embedded.mobileprovision",
                "embedded.provisionprofile", "archived-expanded-entitlements.xcent") or name.endswith((".xcent", ".mobileprovision", ".provisionprofile")):
        return "Signierartefakt"
    if typ == "Ordner" and name.endswith((".app", ".appex", ".framework", ".xctest")):
        return "weiteres-Programmprodukt"
    if name in ("Metadata.appintents", "metadata.appintents") or name.endswith(".appintents"):
        return "AppIntents-Metadaten"
    if re.fullmatch(r"AppIcon[0-9]+x[0-9]+(?:@[123]x)?(?:~ipad|~iphone)?\.png", name):
        return "Symbolbild-Variante"
    if name.endswith(".lproj") or name in ("InfoPlist.strings", "Localizable.strings"):
        return "Lokalisierung"
    if name in ("Relocations","DWARF","BCSymbolMaps") or name.endswith((".yml",".bcsymbolmap")):
        return "Xcode-Symbolmetadaten"
    if name in ("SwiftSupport", "Frameworks", "libswiftCore.dylib") or name.startswith("libswift") and name.endswith(".dylib"):
        return "Swift-Unterstuetzung"
    if name in ("Info.plist", ".DS_Store", "DistributionSummary.plist", "ArchiveInfo.plist",
                "ExportOptions.plist", "SwiftVersion", "AppStoreMetadata.plist", "InfoPlist.stringsdata"):
        return "Xcode-Archivmetadaten"
    return "unbekannt"

def erfasse(root):
    """No file contents, no following symlinks, no descent into unknown directories."""
    anzahl, gesamt = 0, 0
    ergebnis = Counter()
    seen = set()
    grenzen = Counter()
    def scan(ort, parts):
        nonlocal anzahl, gesamt
        if len(parts) > MAX_TIEFE: raise Grenze()
        st = ort.lstat()
        if not stat.S_ISDIR(st.st_mode): raise Grenze()
        for item in ort.iterdir():
            anzahl += 1
            if anzahl > MAX_EINTRAEGE: raise Grenze()
            if len(os.fsencode(item.name)) > MAX_NAME: raise Grenze()
            teil = parts + (item.name,)
            st = item.lstat()
            typ = art(st)
            k = klasse(teil, typ)
            b = bereich(teil)
            assert b in BEREICHE and typ in ARTEN and k in KATEGORIEN
            ergebnis[(b,k,typ)] += 1
            rel = "/".join(teil)
            if rel in p.PFLICHT and typ == "Datei": seen.add(rel)
            if typ in ("Datei", "Mehrfachlink"):
                gesamt += st.st_size
                if gesamt > MAX_GESAMT: raise Grenze()
                if rel in p.ERLAUBT and not 0 < st.st_size <= p.ERLAUBT[rel]:
                    grenzen["bekannte-Dateigroesse"] += 1
            if st.st_mode & (stat.S_ISUID | stat.S_ISGID): grenzen["Sonderrechte"] += 1
            if typ == "Ordner" and k == "bekannter-Ordner":
                scan(item, teil)
            elif typ == "Ordner":
                grenzen["nicht-betretene-Ordner"] += 1
    try:
        scan(root, ())
    except (OSError, ValueError, Grenze):
        return None
    return ergebnis, grenzen, len(p.PFLICHT.keys() - seen)

def ausgabe(report):
    if report is None:
        print("DIAGNOSE · Grenze oder Lesefehler")
        return
    ergebnis, grenzen, fehlend = report
    print("DIAGNOSE · feste Kategorien; keine Dateipfade oder Inhalte")
    for (b,k,t),n in sorted(ergebnis.items()):
        assert b in BEREICHE and k in KATEGORIEN and t in ARTEN and 0 < n <= MAX_EINTRAEGE
        print("DIAGNOSE ·", b, k, t, n)
    for k in ("bekannte-Dateigroesse", "Sonderrechte", "nicht-betretene-Ordner"):
        print("DIAGNOSE ·", k, grenzen[k])
    print("DIAGNOSE · fehlende-regulaere-Pflichtdateien", fehlend)

def haupt():
    try:
        root, quellen = map(Path, sys.argv[1:])
        report = erfasse(root)
        ausgabe(report)
        if report is None: return 1
        # Original validator unmodified, still rejects all unfamiliar files.
        p.fordere(p.pruefen(root, quellen) == p.pruefen(root, quellen), "Archiv verändert")
    except p.Halt as e:
        grund = str(e)
        print("DIAGNOSE · strikte Prüfung gestoppt ·", grund if grund in FEHLER else "sonstiger Fehler")
        return 1
    except Exception:
        print("DIAGNOSE · strikte Prüfung gestoppt · Lesefehler")
        return 1
    print("TEST ONLY · strikte Archivstruktur bestätigt · keine Übertragung")
    return 0

if __name__ == "__main__":
    sys.exit(haupt())
