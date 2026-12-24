"""Ausschließlich erfundene Resultatstrukturen und Fehlermeldungen."""
import unittest
from unittest.mock import patch
from pathlib import Path
import tempfile
import subprocess

import importlib.util
pfad=Path(__file__).with_name("nova_xcresult_diagnostik.py")
spec=importlib.util.spec_from_file_location("nova_xcresult_diagnostik",pfad)
diag=importlib.util.module_from_spec(spec)
spec.loader.exec_module(diag)
diagnose,lesen,deckung,erwartete_pruefen=diag.diagnose,diag.lesen,diag.deckung,diag.erwartete_pruefen

ERW={"ButlerTests":{"testWeiter","testA"},"ButlerUITests":{"testNeustart","testMenue"}}
def baum(*knoten):
    return {"testNodes":[{"nodeType":"Test Suite","children":[{"nodeType":"Test Case","name":name+"()","result":stand} for name,stand in knoten]}]}

class SichereDiagnose(unittest.TestCase):
    def test_nur_feste_synthetische_pruefmarken(self):
        summary={"result":"Failed","testFailures":[{"testIdentifier":"ButlerTests/Probe/testA()",
                 "failureText":"XCTAssertEqual failed R12-READONLY-VALID IST-KEINE SOLL-VERFALLEN /privat/BEISPIEL-GEHEIM-ABC"}]}
        r=diagnose(summary,baum(("testA","Failed")),"R12-UNBEKANNT IST-TOKEN SOLL-FREMD\nR12-CORRUPT-COLD-FOO\nR12-UI-REPAIRED-BUTTON /secret/",ERW)
        s="\n".join(r)
        self.assertIn("Synthetische Prüfmarke: R12-READONLY-VALID; Ist KEINE, Soll VERFALLEN.",s)
        self.assertIn("Synthetische Prüfmarke: R12-UI-REPAIRED-BUTTON.",s)
        for fremd in ("BEISPIEL-GEHEIM-ABC","/privat/","/secret/","R12-UNBEKANNT","R12-CORRUPT-COLD-FOO","IST-TOKEN"):
            self.assertNotIn(fremd,s)

    def test_ui_nicht_dokumentiert(self):
        r=diagnose({"result":"Failed","totalTestCount":2,"passedTests":2},baum(("testA","Passed"),("testWeiter","Passed")),"",ERW)
        s="\n".join(r)
        self.assertIn("ButlerTests: 2/2 Methoden mit Ergebnisknoten; 2 genau einmal bestanden.",s)
        self.assertIn("ButlerUITests: 0/2 Methoden mit Ergebnisknoten",s)
        self.assertIn("testMenue, testNeustart",s)
        self.assertNotIn("übersprungen",s)

    def test_uebergebener_fehler_nur_sicher(self):
        summary={"result":"Failed","totalTestCount":4,"passedTests":3,"failedTests":1,
                 "testFailures":[{"testIdentifier":"ButlerUITests/Probe/testNeustart()",
                     "failureText":"XCTAssertTrue failed. private /home/testkonto/x.txt BEISPIEL-GEHEIM-ABC x@example.invalid"}]}
        r=diagnose(summary,baum(("testA","Passed"),("testWeiter","Passed"),("testMenue","Passed"),("testNeustart","Failed")),
                   "failed to establish communication with the test runner; /var/private/x.txt",ERW)
        s="\n".join(r)
        self.assertIn("testNeustart: Failed.",s)
        self.assertIn("XCResult gemeldete Fehler in testNeustart.",s)
        self.assertIn("Testassertion fehlgeschlagen",s)
        self.assertIn("Kommunikation mit Testläufer abgebrochen",s)
        for fremd in ("BEISPIEL-GEHEIM-ABC","/home","/var/private","x@example.invalid"):
            self.assertNotIn(fremd,s)

    def test_nicht_bekannter_fall_und_resultat(self):
        r=diagnose({"result":"BEISPIEL-GEHEIM-ABC","totalTestCount":500,"passedTests":True},baum(("testFremd","private code"),("testA","Passed"),("testA","Failed")),"",ERW)
        s="\n".join(r)
        self.assertIn("mehrfach/abweichend",s)
        self.assertIn("Nicht zuordenbare Testknoten",s)
        self.assertIn("außerhalb des Prüfplans",s)
        self.assertNotIn("testFremd",s)
        self.assertNotIn("private code",s)
        self.assertNotIn("BEISPIEL-GEHEIM-ABC",s)

    def test_kein_resultat(self):
        s="\n".join(diagnose(None,None,"test runner never began executing tests. /privat/...",ERW))
        self.assertIn("nicht lesbar",s)
        self.assertIn("UI-Testläufer konnte nicht starten",s)
        self.assertIn("fehlende Methoden nicht als übersprungen werten",s)
        self.assertNotIn("/privat",s)
    def test_ungueltiger_statuswert(self):
        r=diagnose({"result":["unbekannt"]},baum(("testA",{"privat":"Text"})),"",ERW)
        self.assertIn("XCResult-Gesamtstatus: nicht prüfbar.","\n".join(r))
        self.assertIn("testA: nicht prüfbar.","\n".join(r))
    def test_doppelte_erwartete_sperren(self):
        with self.assertRaises(ValueError):
            erwartete_pruefen({"ButlerTests":{"testA"},"ButlerUITests":{"testA"}})
    def test_leser_bleibt_read_only(self):
        with tempfile.TemporaryDirectory() as tmp:
            pfad=Path(tmp)/"Probe.xcresult";pfad.mkdir()
            with patch.object(diag.subprocess,"run",return_value=subprocess.CompletedProcess([],0,b'{"result":"Failed"}',b'')) as r:
                self.assertEqual(lesen(pfad,"summary"),{"result":"Failed"})
                self.assertEqual(r.call_args.args[0][:5],["xcrun","xcresulttool","get","test-results","summary"])
                self.assertEqual(r.call_args.kwargs["timeout"],75)
                self.assertIsNone(lesen(pfad,"attachments"))
                self.assertEqual(r.call_count,1)
            with patch.object(diag.subprocess,"run",side_effect=subprocess.TimeoutExpired("probe",75)):
                self.assertIsNone(lesen(pfad,"tests"))

if __name__=="__main__":
    unittest.main()
