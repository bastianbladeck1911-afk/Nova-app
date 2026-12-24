"""Auswertungs-Sperrproben mit rein synthetischem Ergebnis."""
import importlib.util
from pathlib import Path
import unittest
from unittest.mock import patch
import shutil
import tempfile

pfad=Path(__file__).with_name("nova_simulator.py")
spec=importlib.util.spec_from_file_location("nova_simulator",pfad)
sim=importlib.util.module_from_spec(spec)
spec.loader.exec_module(sim)

class Sperre(unittest.TestCase):
    def setUp(self):
        self.stand=dict(result="Passed",passedTests=1,totalTestCount=1,failedTests=0,skippedTests=0,expectedFailures=0)
        self.baum={"testNodes":[{"nodeType":"Test Case","name":"testProbe()","result":"Passed"}]}
    def pruefe(self, **kw):
        return sim.kontrollieren(dict(self.stand,**kw),self.baum,{"testProbe"})
    def test_vollstaendig(self):
        self.assertEqual(self.pruefe(),1)
    def test_fehlt(self):
        for fall in [dict(result="Failed"),dict(result="Cancelled"),dict(failedTests=1),dict(passedTests=0,totalTestCount=0),
                     dict(skippedTests=1),dict(expectedFailures=1),dict(totalTestCount=2),dict(passedTests=2,totalTestCount=2)]:
            with self.subTest(fall=fall),self.assertRaises(ValueError):
                self.pruefe(**fall)
    def test_falscher_name(self):
        self.baum["testNodes"][0]["name"]="testAnderer()"
        with self.assertRaises(ValueError):self.pruefe()
    def test_doppelt(self):
        self.baum["testNodes"]*=2
        with self.assertRaises(ValueError):self.pruefe()
    def test_einzelergebnis(self):
        self.baum["testNodes"][0]["result"]="Failed"
        with self.assertRaises(ValueError):self.pruefe()
    def test_manifest_stopp_bei_veraenderung(self):
        with tempfile.TemporaryDirectory() as tmp:
            kopie=Path(tmp)/"quelle"
            shutil.copytree(sim.QUELLE,kopie)
            with patch.object(sim,"QUELLE",kopie):
                self.assertEqual(len(sim.baum_pruefen()),177)
                fremd=kopie/"fremd.txt"
                fremd.write_text("Test")
                with self.assertRaises(ValueError):sim.baum_pruefen()
                fremd.unlink()
                fremd.symlink_to(kopie/"project.yml")
                with self.assertRaises(ValueError):sim.baum_pruefen()
                fremd.unlink()
                (kopie/"project.yml").write_text("falsch")
                with self.assertRaises(ValueError):sim.baum_pruefen()

    def test_sichere_typpruefdiagnose(self):
        text = "/privater/pfad/FundamentAnsicht.swift:196:31: error: the compiler is unable to type-check this expression in reasonable time; try breaking up the expression into distinct sub-expressions; TOKEN=sk-proj-test"
        self.assertEqual(sim.diagnosen(text, {"FundamentAnsicht.swift"}, {"View"}), [
            ("FundamentAnsicht.swift:196:31", "the compiler is unable to type-check this expression in reasonable time")
        ])
    def test_bekannte_typen_und_ausgelassene_geheimtexte(self):
        n = {"String","View","Array"}
        erlaubter = "cannot convert value of type 'Array<String>' to expected argument type 'View'"
        self.assertEqual(sim.compilertext(erlaubter,n), "cannot convert value of type Array<String> to expected argument type View")
        for fremd in ("sk-proj-fiktiv", "/home/testkonto/private.txt", "x@example.invalid", "PrivaterText123", "String\nprivat", "String%0A"):
            with self.subTest(fremd=fremd):
                s=sim.compilertext("cannot convert value of type '"+fremd+"' to expected argument type 'View'", n)
                self.assertNotIn(fremd,s)
        self.assertEqual(sim.compilertext("cannot find 'String' in scope /irgendwas",n),"cannot find String in scope")
    def test_nur_bekannte_quellpositionen(self):
        text = "\n".join([
            "/fremder/pfad/NichtOeffentlich.swift:3:4: error: cannot find 'geheim' in scope",
            "/privat/pfad/FundamentAnsicht.swift:2:1: error: irgendein fremder Satz mit Token und Quelltext",
            '          print("source-fiktiv")',
            "/noch/ein/pfad/FundamentAnsicht.swift:2:1: error: irgendein anderer unbekannter Satz"
        ])
        self.assertEqual(sim.diagnosen(text,{"FundamentAnsicht.swift"},set()),[
            ("FundamentAnsicht.swift:2:1","Compilerfehler (unbekannte Diagnose sicher ausgelassen)")
        ])
    def test_oeffentliche_bezeichner_und_feste_diagnosen(self):
        sym=sim.quell_symbole()
        self.assertIn("aufgaben",sym)
        self.assertIn("FundamentAnsicht",sym)
        self.assertEqual(sim.compilertext("value of type 'FundamentAnsicht' has no member 'aufgaben'",sym),
                         "value of type FundamentAnsicht has no member aufgaben")
        self.assertEqual(sim.compilertext("call to main actor-isolated member /privat",sym),"main actor isolation violation")

if __name__=="__main__":
    unittest.main()
