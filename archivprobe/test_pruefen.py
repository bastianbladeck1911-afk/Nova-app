"""Synthetische Strukturproben, ohne Xcode oder Netzwerk ausführbar."""
from pathlib import Path
import datetime
import os
import plistlib
import struct
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pruefen as p

Q = Path(__file__).resolve().parents[1] / "spiel/Quellen"


def muster(typ=2, plattform=2, signatur=False, kennung=1, cpu=0x0100000c, segmente=True):
    befehle = [struct.pack("<II", 0x1b, 24) + bytes([kennung])*16,
               struct.pack("<6I", 0x32, 24, plattform, 0, 0, 0)]
    if segmente:
        for name in ((b"__TEXT", b"__LINKEDIT") if typ == 2 else (b"__DWARF",)):
            befehle.append(struct.pack("<II16sQQQQIIII", 0x19, 72, name, 0, 32, 0, 32, 0, 0, 0, 0))
    if typ == 2:
        befehle.append(struct.pack("<IIQQ", 0x80000028, 24, 16, 0))
    if signatur:
        befehle.append(struct.pack("<4I", 0x1d, 16, 0, 0))
    roh = b"".join(befehle)
    return struct.pack("<8I", 0xfeedfacf, cpu, 0, typ, len(befehle), len(roh), 0, 0) + roh


class Probe(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name) / "Probe.xcarchive"
        self.app = self.root / p.APP
        self.dsym = self.root / p.DSYM
        self.app.mkdir(parents=True)
        (self.dsym / "Resources/DWARF").mkdir(parents=True)
        basis = dict(CFBundleIdentifier=p.BUNDLE, CFBundleShortVersionString="1.1.0", CFBundleVersion="1")
        self.eig = dict(basis, ApplicationPath="Applications/Spiel.app", Architectures=["arm64"])
        self.meta = dict(SchemeName="Spiel", CreationDate=datetime.datetime(2020, 1, 1),
                         ArchiveVersion=2, ApplicationProperties=self.eig)
        self.info = dict(basis, CFBundleExecutable="Spiel", CFBundlePackageType="APPL",
                         CFBundleDisplayName="Lichtreflex", DTPlatformName="iphoneos", UIDeviceFamily=[1],
                         MinimumOSVersion="17.0", CFBundleSupportedPlatforms=["iPhoneOS"])
        self.plists()
        (self.dsym / "Info.plist").write_bytes(plistlib.dumps(dict(CFBundlePackageType="dSYM")))
        (self.dsym / "Resources/DWARF/Spiel").write_bytes(muster(10))
        for name in ("index.html", "PrivacyInfo.xcprivacy"):
            (self.app / name).write_bytes((Q / name).read_bytes())
        (self.app / "Assets.car").write_bytes(b"BOMStore" + bytes(8))
        (self.app / "Spiel").write_bytes(muster())
        (self.app / "Spiel").chmod(0o700)

    def plists(self):
        (self.root / "Info.plist").write_bytes(plistlib.dumps(self.meta))
        (self.app / "Info.plist").write_bytes(plistlib.dumps(self.info, fmt=plistlib.FMT_BINARY))

    def stop(self, grund):
        with self.assertRaisesRegex(p.Halt, grund):
            p.pruefen(self.root, Q)

    def test_struktur(self):
        self.assertEqual(len(p.pruefen(self.root, Q)), 32)

    def test_generisch(self):
        del self.meta["ApplicationProperties"]
        self.plists()
        self.stop("vollständiges")

    def test_andere_app(self):
        self.eig["ApplicationPath"] = "../Spiel.app"
        self.plists()
        self.stop("vollständiges")

    def test_unerwartete_metadaten(self):
        for key in ("Team", "SigningIdentity", "ProvisioningProfile"):
            self.eig[key] = "probe"
            self.plists()
            self.stop("Signiermetadaten")
            del self.eig[key]
        for key in ("CFBundleIdentifier", "CFBundleShortVersionString", "CFBundleVersion"):
            self.info[key] = "fremd"
            self.plists()
            self.stop("Bundle")
            self.info[key] = self.eig[key]

    def test_zweites_produkt(self):
        (self.app.parent / "Test.app").mkdir()
        self.stop("Ordner")

    def test_fremddateien(self):
        for name in ("embedded.mobileprovision", "Test.storekit", ".env", "Probe.swift"):
            (self.app / name).touch()
            self.stop("unerwartete Datei")
            (self.app / name).unlink()

    def test_symbolischer_link(self):
        pfad = self.app / "index.html"
        pfad.unlink()
        pfad.symlink_to(Q / "index.html")
        self.stop("Link")

    def test_ordnerlink(self):
        (self.root / "fremd").symlink_to(self.app, target_is_directory=True)
        self.stop("Link")

    def test_harter_link(self):
        os.link(self.app / "index.html", self.root.parent / "kopie")
        self.stop("Link")

    def test_sonderdatei(self):
        os.mkfifo(self.app / "PkgInfo")
        self.stop("Sonderdatei")

    def test_fehlende_datei(self):
        (self.app / "Assets.car").unlink()
        self.stop("Pflichtdatei")

    def test_groesse(self):
        with (self.app / "Assets.car").open("wb") as f:
            f.truncate(32*p.MB + 1)
        self.stop("Größe")

    def test_ausfuehrbar(self):
        (self.app / "Spiel").chmod(0o600)
        self.stop("ausführbar")

    def test_html(self):
        (self.app / "index.html").write_bytes(b"fremd")
        self.stop("Spielinhalt")

    def test_datenschutz(self):
        (self.app / "PrivacyInfo.xcprivacy").write_bytes(plistlib.dumps({}))
        self.stop("Datenschutzdatei")

    def test_macho(self):
        for werte, grund in ((dict(plattform=7), "Geräteprodukt"), (dict(signatur=True), "Signatur"),
                             (dict(cpu=0x01000007), "Mach-O-Typ"), (dict(typ=6), "Mach-O-Typ"),
                             (dict(kennung=2), "Symbole passen nicht")):
            (self.app / "Spiel").write_bytes(muster(**werte))
            self.stop(grund)

    def test_leere_programmsegmente(self):
        (self.app / "Spiel").write_bytes(muster(segmente=False))
        self.stop("Programmsegmente")

    def test_fehlende_debugdaten(self):
        (self.dsym / "Resources/DWARF/Spiel").write_bytes(muster(10, segmente=False))
        self.stop("Debugdaten")

    def test_beschaedigt(self):
        (self.app / "Spiel").write_bytes(muster()[:-1])
        self.stop("Grenze")

    def test_unlesbar(self):
        (self.root / "Info.plist").write_bytes(b"x")
        self.stop("Plist unlesbar")


if __name__ == "__main__":
    unittest.main()
