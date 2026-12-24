"""Nur Strukturprobe des lokal gebauten, unsignierten Gerätearchivs. Kein Export."""
import datetime
import hashlib
import os
from pathlib import Path
import plistlib
import stat
import struct
import sys

APP = "Products/Applications/Spiel.app/"
DSYM = "dSYMs/Spiel.app.dSYM/Contents/"
SPIEL = "4f334db907598eccd43d4d21e83b1713202680332f0b9cbf91c38c686a7d2e48"
BUNDLE = "de.ttsg.beta"
BUILD = "1"
MB = 1024 * 1024
PFLICHT = {
    "Info.plist": MB,
    APP + "Info.plist": MB,
    APP + "Spiel": 32 * MB,
    APP + "Assets.car": 32 * MB,
    APP + "index.html": MB,
    APP + "PrivacyInfo.xcprivacy": MB,
    DSYM + "Info.plist": MB,
    DSYM + "Resources/DWARF/Spiel": 96 * MB,
}
ERLAUBT = dict(PFLICHT)
ERLAUBT.update({
    APP + "PkgInfo": 8,
    APP + "AppIcon60x60@2x.png": MB,
    APP + "AppIcon60x60@3x.png": MB,
    DSYM + "Resources/Relocations/aarch64/Spiel.yml": 32 * MB,
    DSYM + "Resources/Relocations/arm64/Spiel.yml": 32 * MB,
})
ORDNER = {p.as_posix() for name in ERLAUBT for p in Path(name).parents}


class Halt(Exception):
    pass


def fordere(ok, grund):
    if not ok:
        raise Halt(grund)


def inhalt(wurzel):
    """Erst mit lstat prüfen, dann ausschließlich reguläre Dateien ohne Link lesen."""
    dateien = {}
    gesamt = 0

    def sammel(ort):
        nonlocal gesamt
        lage = ort.lstat()
        fordere(stat.S_ISDIR(lage.st_mode), "Ordner oder Link")
        for p in ort.iterdir():
            schluessel = p.relative_to(wurzel).as_posix()
            st = p.lstat()
            if stat.S_ISDIR(st.st_mode):
                fordere(schluessel in ORDNER, "unerwarteter Ordner")
                sammel(p)
                continue
            fordere(stat.S_ISREG(st.st_mode) and st.st_nlink == 1, "Link oder Sonderdatei")
            fordere(schluessel in ERLAUBT, "unerwartete Datei")
            gesamt += st.st_size
            fordere(0 < st.st_size <= ERLAUBT[schluessel] and gesamt <= 160 * MB, "Größe")
            fordere(not st.st_mode & (stat.S_ISUID | stat.S_ISGID), "Sonderrechte")
            fd = os.open(p, os.O_RDONLY | os.O_NOFOLLOW)
            with os.fdopen(fd, "rb") as f:
                ist = os.fstat(fd)
                fordere(os.path.samestat(st, ist) and ist.st_size == st.st_size, "Dateiwechsel")
                daten = f.read(st.st_size + 1)
            fordere(len(daten) == st.st_size, "Längenwechsel")
            dateien[schluessel] = daten

    sammel(wurzel)
    fordere(PFLICHT.keys() <= dateien.keys(), "Pflichtdatei fehlt")
    fordere((wurzel / (APP + "Spiel")).stat().st_mode & 0o111, "Programm nicht ausführbar")
    return dateien


def macho(roh, typ):
    """Einzelnes arm64-Image. Auf dem Host wird kein Programm aus dem Archiv gestartet."""
    fordere(len(roh) >= 32, "Mach-O-Kopf")
    magic, cpu, _, art, anzahl, umfang, _, _ = struct.unpack_from("<8I", roh)
    fordere((magic, cpu, art) == (0xfeedfacf, 0x0100000c, typ), "Mach-O-Typ")
    ende = 32 + umfang
    fordere(0 < anzahl < 4096 and ende <= len(roh), "Mach-O-Grenze")
    pos, uuid, plattform = 32, None, None
    segmente, start = set(), False
    for _ in range(anzahl):
        fordere(pos + 8 <= ende, "Mach-O-Kommando")
        cmd, n = struct.unpack_from("<II", roh, pos)
        fordere(n >= 8 and n % 8 == 0 and pos + n <= ende, "Mach-O-Länge")
        fordere(cmd != 0x1d, "Signatur vorhanden")
        if cmd == 0x19:  # LC_SEGMENT_64
            fordere(n >= 72, "Segmentkopf")
            name = roh[pos + 8:pos + 24].split(b"\0", 1)[0]
            offset, laenge = struct.unpack_from("<QQ", roh, pos + 40)
            fordere(offset + laenge <= len(roh), "Segmentgrenze")
            if laenge:
                segmente.add(name)
        if cmd == 0x80000028:  # LC_MAIN
            fordere(n == 24 and not start and struct.unpack_from("<Q", roh, pos + 8)[0] < len(roh), "Startpunkt")
            start = True
        if cmd == 0x1b:
            fordere(n == 24 and uuid is None, "UUID-Struktur")
            uuid = roh[pos + 8:pos + 24]
        if cmd == 0x32:
            fordere(n >= 24 and plattform is None, "Plattformstruktur")
            plattform = struct.unpack_from("<I", roh, pos + 8)[0]
        pos += n
    fordere(pos == ende and uuid and any(uuid), "Mach-O-UUID")
    fordere(plattform == 2 or (typ == 10 and plattform is None), "kein iOS-Geräteprodukt")
    if typ == 2:
        fordere(start and {b"__TEXT", b"__LINKEDIT"} <= segmente, "Programmsegmente")
    else:
        fordere(b"__DWARF" in segmente, "Debugdaten")
    return uuid


def plist(daten):
    try:
        ergebnis = plistlib.loads(daten)
    except Exception:
        raise Halt("Plist unlesbar") from None
    fordere(type(ergebnis) is dict, "Plist-Typ")
    return ergebnis


def pruefen(wurzel, quellen):
    d = inhalt(wurzel)
    meta = plist(d["Info.plist"])
    eig = meta.get("ApplicationProperties")
    fordere(meta.get("ArchiveVersion") == 2 and meta.get("SchemeName") == "Spiel"
            and isinstance(meta.get("CreationDate"), datetime.datetime)
            and type(eig) is dict and eig.get("ApplicationPath") == "Applications/Spiel.app",
            "kein vollständiges App-Archiv")
    fordere(eig.get("Architectures") == ["arm64"], "Architekturen")
    for k in ("Team", "TeamIdentifier", "SigningIdentity", "ProvisioningProfile"):
        fordere(eig.get(k, "") == "", "Signiermetadaten")
    app = plist(d[APP + "Info.plist"])
    for werte in (eig, app):
        fordere(werte.get("CFBundleIdentifier") == BUNDLE and werte.get("CFBundleVersion") == BUILD
                and werte.get("CFBundleShortVersionString") == "1.1.0", "Bundle oder Testversion")
    fordere(app.get("CFBundleExecutable") == "Spiel" and app.get("CFBundlePackageType") == "APPL"
            and app.get("CFBundleDisplayName") == "Lichtreflex" and app.get("DTPlatformName") == "iphoneos"
            and app.get("CFBundleSupportedPlatforms") == ["iPhoneOS"] and app.get("UIDeviceFamily") == [1]
            and app.get("MinimumOSVersion") == "17.0", "App-Metadaten")
    fordere(plist(d[DSYM + "Info.plist"]).get("CFBundlePackageType") == "dSYM", "Symbolpaket")
    fordere(macho(d[APP + "Spiel"], 2) == macho(d[DSYM + "Resources/DWARF/Spiel"], 10), "Symbole passen nicht")
    fordere(hashlib.sha256(d[APP + "index.html"]).hexdigest() == SPIEL
            and d[APP + "index.html"] == (quellen / "index.html").read_bytes(), "Spielinhalt")
    datenschutz = "PrivacyInfo.xcprivacy"
    def normal(roh):
        return plistlib.dumps(plist(roh), fmt=plistlib.FMT_BINARY, sort_keys=True)
    fordere(normal(d[APP + datenschutz]) == normal((quellen / datenschutz).read_bytes()), "Datenschutzdatei")
    fordere(d[APP + "Assets.car"].startswith(b"BOMStore"), "Assetkatalog")
    for name in d:
        if name.endswith(".png"):
            fordere(d[name].startswith(b"\x89PNG\r\n\x1a\n"), "Symbolbild")
    # Nur für lokale Stabilitätskontrolle. Kein öffentlicher Fingerabdruck des Archivs.
    return hashlib.sha256(b"".join(k.encode() + b"\0" + hashlib.sha256(d[k]).digest()
                                  for k in sorted(d))).digest()


def haupt():
    try:
        ziel, quellen = map(Path, sys.argv[1:])
        fordere(pruefen(ziel, quellen) == pruefen(ziel, quellen), "Archiv verändert")
    except Halt as e:
        print("Archivprobe gestoppt ·", e)
        return 1
    except Exception:
        print("Archivprobe gestoppt · Lesefehler")
        return 1
    print("TEST ONLY · Unsigniertes iOS-App-Archiv strukturell bestätigt · keine Übertragung")
    return 0


if __name__ == "__main__":
    sys.exit(haupt())
