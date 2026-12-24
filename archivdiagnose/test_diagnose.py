from pathlib import Path
import contextlib
import io
import os
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "archivprobe"))
import test_pruefen as basis
Q = basis.Q
sys.path.insert(0, str(Path(__file__).resolve().parent))
import diagnose as d

class Diagnose(unittest.TestCase):
    def setUp(self):
        self.probe = basis.Probe("test_struktur")
        self.probe.setUp()
        self.addCleanup(self.probe.doCleanups)
        self.root, self.app = self.probe.root, self.probe.app
    def run_diag(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out), patch.object(sys, "argv", ["x", str(self.root), str(Q)]):
            status = d.haupt()
        return status, out.getvalue()
    def test_strict_valid(self):
        code, out = self.run_diag()
        self.assertEqual(code,0)
        self.assertIn("strikte Archivstruktur bestätigt",out)
    def test_unknown_filename_content_and_parent_not_reported(self):
        secret = "PRIVATE-NAME-DO-NOT-LOG"
        (self.app / secret).write_text("PRIVATE-CONTENT-DO-NOT-LOG")
        code, out = self.run_diag()
        self.assertEqual(code,1)
        self.assertIn("App unbekannt Datei 1",out)
        self.assertIn("unerwartete Datei",out)
        self.assertNotIn(secret,out)
        self.assertNotIn("PRIVATE-CONTENT",out)
        self.assertNotIn(str(self.root),out)
    def test_fixed_generated_candidates_still_rejected(self):
        for name, cat in [
            ("AppIcon76x76@2x~ipad.png","Symbolbild-Variante"),
            ("archived-expanded-entitlements.xcent","Signierartefakt"),
            ("InfoPlist.stringsdata","Xcode-Archivmetadaten"),
            ("libswiftCore.dylib","Swift-Unterstuetzung"),
        ]:
            with self.subTest(cat=cat):
                file=self.app/name
                file.write_bytes(b"x")
                code,out=self.run_diag()
                self.assertEqual(code,1)
                self.assertIn("App "+cat+" Datei 1",out)
                self.assertNotIn(name,out)
                file.unlink()
    def test_unexpected_dir_not_descended(self):
        folder=self.app/"Metadata.appintents"
        folder.mkdir()
        (folder/"PRIVATE-NAME").write_bytes(b"x")
        code,out=self.run_diag()
        self.assertEqual(code,1)
        self.assertIn("App AppIntents-Metadaten Ordner 1",out)
        self.assertIn("nicht-betretene-Ordner 1",out)
        self.assertNotIn("PRIVATE-NAME",out)
    def test_link_and_fifo_never_read(self):
        (self.app/"PRIVATE-LINK").symlink_to("/nonexistent")
        os.mkfifo(self.app/"PRIVATE-FIFO")
        code,out=self.run_diag()
        self.assertEqual(code,1)
        self.assertIn("App unbekannt Link 1",out)
        self.assertIn("App unbekannt Sonderdatei 1",out)
        self.assertNotIn("PRIVATE-",out)
    def test_limit_no_partial_output(self):
        with patch.object(d,"MAX_EINTRAEGE",2):
            code,out=self.run_diag()
        self.assertEqual(code,1)
        self.assertEqual(out,"DIAGNOSE · Grenze oder Lesefehler\n")
    def test_missing_and_wrong_size_fixed_counts(self):
        (self.app/"Assets.car").unlink()
        (self.app/"PkgInfo").write_bytes(b"")
        code,out=self.run_diag()
        self.assertEqual(code,1)
        self.assertIn("fehlende-regulaere-Pflichtdateien 1",out)
        self.assertIn("bekannte-Dateigroesse 1",out)
    def test_untrusted_exception_no_log(self):
        with patch.object(d.p,"pruefen",side_effect=d.p.Halt("PRIVATE-ERROR")):
            code,out=self.run_diag()
        self.assertEqual(code,1)
        self.assertNotIn("PRIVATE-ERROR",out)
        self.assertIn("sonstiger Fehler",out)

if __name__=="__main__":
    unittest.main()
