from pathlib import Path
import contextlib
import io
import os
import struct
import sys
import unittest
from unittest.mock import patch
import zlib

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"archivprobe"))
import test_pruefen as basis
sys.path.insert(0,str(Path(__file__).resolve().parent))
import diagnose as d
Q=basis.Q

def chunk(typ,data):
    return struct.pack(">I",len(data))+typ+data+struct.pack(">I",zlib.crc32(typ+data))
def png(w,h):
    return d.SIGNATUR+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+chunk(b"IDAT",zlib.compress((b"\x00"+bytes(w*3))*h))+chunk(b"IEND",b"")

class Icon(unittest.TestCase):
    def setUp(self):
        self.b=basis.Probe("test_struktur")
        self.b.setUp()
        self.addCleanup(self.b.doCleanups)
        self.app,self.root=self.b.app,self.b.root
    def run_diag(self):
        out=io.StringIO()
        with contextlib.redirect_stdout(out),patch.object(sys,"argv",["x",str(self.root),str(Q)]):
            code=d.haupt()
        return code,out.getvalue()
    def test_baseline(self):
        code,out=self.run_diag()
        self.assertEqual(code,0)
        self.assertIn("strikte Archivstruktur bestätigt",out)
    def test_known_not_accepted(self):
        (self.app/"AppIcon76x76@2x~ipad.png").write_bytes(png(152,152))
        code,out=self.run_diag()
        self.assertEqual(code,1)
        self.assertIn("iPad-76-zwei PNG-Struktur-und-Masse",out)
        self.assertNotIn("AppIcon76x76",out)
    def test_source_compare(self):
        (self.app/"AppIcon1024x1024.png").write_bytes((Q/d.QUELLE).read_bytes())
        code,out=self.run_diag()
        self.assertEqual(code,1)
        self.assertIn("Store-1024 PNG-Struktur-und-Masse bytegleich",out)
    def test_wrong_dimensions(self):
        (self.app/"AppIcon76x76@2x.png").write_bytes(png(150,152))
        self.assertIn("76-zwei Abmessungen",self.run_diag()[1])
    def test_broken_crc_suffix(self):
        self.assertEqual(d.png_status(png(152,152)[:-1]+b"x",152),"PNG-Struktur")
        self.assertEqual(d.png_status(png(152,152)+b"PRIVATE",152),"PNG-Struktur")
    def test_unknown_not_read(self):
        (self.app/"AppIcon123x123@2x.png").write_bytes(png(246,246))
        with patch.object(d.os,"open",side_effect=AssertionError):
            k=d.untersuche(self.root,Q)
        self.assertEqual(k,("unbekannt","nicht-geprueft","nicht-geprueft"))
        code,out=self.run_diag()
        self.assertEqual(code,1)
        self.assertNotIn("AppIcon123",out)
    def test_links(self):
        file=self.app/"AppIcon76x76@2x.png"
        file.symlink_to("/nonexistent")
        self.assertIn("nicht-regulaer",self.run_diag()[1])
        file.unlink()
        os.link(self.app/"index.html",file)
        self.assertIn("nicht-regulaer",self.run_diag()[1])
    def test_extra_count(self):
        for name in ("AppIcon76x76@2x.png","AppIcon1024x1024.png"):
            (self.app/name).write_bytes(b"x")
        code,out=self.run_diag()
        self.assertEqual(code,1)
        self.assertIn("Anzahl-nicht-eins",out)
    def test_extra_large(self):
        with (self.app/"AppIcon76x76@2x.png").open("wb") as f: f.truncate(d.MAX+1)
        self.assertIn("Groesse",self.run_diag()[1])

if __name__=="__main__": unittest.main()
