from pathlib import Path
import importlib.util
import struct
import sys
import os
import unittest
import zlib

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"archivprobe"))
import test_pruefen as basis
spec=importlib.util.spec_from_file_location("iconcheck",Path(__file__).with_name("pruefen.py"))
c=importlib.util.module_from_spec(spec); spec.loader.exec_module(c)
Q=basis.Q

def chunk(t,data):
    return struct.pack(">I",len(data))+t+data+struct.pack(">I",zlib.crc32(t+data))
def png(w=152,h=152,cgbi=False,bad_filter=False,raw_override=None):
    raw=(bytes([5 if bad_filter else 0])+bytes(w*4))*h
    comp=zlib.compressobj(wbits=-15 if cgbi else 15)
    payload=comp.compress(raw)+comp.flush() if raw_override is None else raw_override
    return (c.SIGN+(chunk(b"CgBI",bytes(4)) if cgbi else b"")+
            chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,6,0,0,0))+
            chunk(b"IDAT",payload)+chunk(b"IEND",b""))

class Probe(unittest.TestCase):
    def setUp(self):
        self.b=basis.Probe("test_struktur"); self.b.setUp()
        self.addCleanup(self.b.doCleanups)
        self.root=self.b.root;self.app=self.b.app;self.extra=self.root/c.EXTRA
        self.extra.write_bytes(png())
    def stop(self,grund):
        with self.assertRaisesRegex(c.p.Halt,grund): c.pruefen(self.root,Q)
    def test_baseline_extra(self):
        self.assertEqual(len(c.pruefen(self.root,Q)),32)
        self.assertNotIn(c.EXTRA,c.p.ERLAUBT)
        with self.assertRaisesRegex(c.p.Halt,"unerwartete Datei"): c.p.pruefen(self.root,Q)
    def test_missing_extra(self):
        self.extra.unlink(); self.stop("zusätzliches Symbolbild fehlt")
    def test_unknown_second_file(self):
        (self.app/"AppIcon76x76@2x.png").write_bytes(png())
        self.stop("unerwartete Datei")
    def test_wrong_dimensions(self):
        self.extra.write_bytes(png(151,152));self.stop("Symbolbildmaße")
    def test_wrong_size(self):
        with self.extra.open("wb") as f:f.truncate(c.MAX+1)
        self.stop("Größe")
    def test_crc_and_trailing(self):
        for data in (png()[:-1]+b"x",png()+b"x"):
            self.extra.write_bytes(data);self.stop("Symbolbildstruktur")
    def test_wrong_compressed(self):
        self.extra.write_bytes(png(raw_override=b"bad"));self.stop("Symbolbilddaten")
        self.extra.write_bytes(png(bad_filter=True));self.stop("Symbolbilddaten")
    def test_symlink_hardlink(self):
        self.extra.unlink();self.extra.symlink_to(self.app/"index.html");self.stop("Link")
        self.extra.unlink();os.link(self.app/"index.html",self.extra);self.stop("Link")
    def test_original_mandatory(self):
        (self.app/"index.html").unlink();self.stop("Pflichtdatei fehlt")
    def test_original_metadata_still_checked(self):
        self.b.info["CFBundleIdentifier"]="fremd";self.b.plists();self.stop("Bundle")
    def test_optimized_synthetic_with_double_validation(self):
        self.extra.write_bytes(png(cgbi=True))
        def conv(roh):
            self.assertTrue(c.bild(roh))
            return png()
        self.assertEqual(len(c.pruefen(self.root,Q,converter=conv)),32)
        with self.assertRaisesRegex(c.p.Halt,"Normalisierte PNG erwartet"):
            c.pruefen(self.root,Q,converter=lambda _:png(cgbi=True))
        with self.assertRaisesRegex(c.p.Halt,"Symbolbildmaße"):
            c.pruefen(self.root,Q,converter=lambda _:png(151,152))
        # Deliberately do not claim native pngcrush tested on Linux.
    def test_optimized_corrupt(self):
        self.extra.write_bytes(png(cgbi=True,raw_override=b"bad"));self.stop("Symbolbilddaten")

if __name__=="__main__":unittest.main()
