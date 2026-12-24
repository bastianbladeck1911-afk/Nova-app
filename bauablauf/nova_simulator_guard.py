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

if __name__=="__main__":
    unittest.main()
