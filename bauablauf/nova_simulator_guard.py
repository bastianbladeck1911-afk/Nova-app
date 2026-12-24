"""Auswertungs-Sperrproben mit rein synthetischem Ergebnis."""
import importlib.util
from pathlib import Path
import unittest
from unittest.mock import patch
import shutil
import tempfile
import subprocess
import os
import contextlib
import io

pfad=Path(__file__).with_name("nova_simulator.py")
spec=importlib.util.spec_from_file_location("nova_simulator",pfad)
sim=importlib.util.module_from_spec(spec)
spec.loader.exec_module(sim)

class Sperre(unittest.TestCase):
    def setUp(self):
        # Die nachgebildeten Phasen und Ergebniszeilen sind keine echten Mac-Tests.
        ausgabe=contextlib.redirect_stdout(io.StringIO())
        ausgabe.__enter__()
        self.addCleanup(ausgabe.__exit__,None,None,None)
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
                self.assertEqual(len(sim.baum_pruefen()),204)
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

    def test_matrixstart_waehlt_genau_ein_geraet(self):
        for variante, nummer, geraet in (("normal",1,"klein"),("heim",2,"gross")):
            with self.subTest(variante=variante), patch.object(sim,"baum_pruefen",return_value={"testProbe"}), \
                 patch.object(sim.sys,"argv",["nova_simulator.py","--variant",variante]), \
                 patch.object(sim.Path,"cwd",return_value=sim.QUELLE), patch.object(sim.Path,"is_file",return_value=True), \
                 patch.object(sim,"geraete",return_value=["klein","gross"]), patch.object(sim,"probe") as probe:
                sim.main()
                probe.assert_called_once_with(nummer,geraet,{"testProbe"})
        with patch.object(sim,"baum_pruefen",return_value={"testProbe"}), \
             patch.object(sim.sys,"argv",["nova_simulator.py","--variant","fremd"]), \
             patch.object(sim,"geraete") as liste, patch.object(sim,"probe") as probe:
            with self.assertRaisesRegex(sim.PruefFehler,"Genau eine Matrixvariante"):
                sim.main()
            liste.assert_not_called()
            probe.assert_not_called()
    def test_beide_variantenschalter_und_gleicher_umfang(self):
        for nr in (1,2):
            with self.subTest(nr=nr), tempfile.TemporaryDirectory() as tmp, \
                 patch.dict(os.environ,{"RUNNER_TEMP":tmp,"GITHUB_STEP_SUMMARY":str(Path(tmp)/"bericht")}), \
                 patch.object(sim.subprocess,"run",return_value=subprocess.CompletedProcess([],0)) as run, \
                 patch.object(sim,"ergebnis_lesen",side_effect=[self.stand,self.baum]) as lesen:
                sim.probe(nr,"probe-geraet",{"testProbe"})
                self.assertEqual(run.call_count,2)
                boot,bau=run.call_args_list
                self.assertEqual(boot.args[0],["xcrun","simctl","bootstatus","probe-geraet","-b"])
                self.assertEqual(boot.kwargs["timeout"],sim.BOOT_LIMIT)
                self.assertEqual(bau.kwargs["timeout"],sim.BAUTEST_LIMIT)
                self.assertEqual(bau.args[0][:2],["xcodebuild","test"])
                flags=[x for x in bau.args[0] if x.startswith("SWIFT_ACTIVE_COMPILATION_CONDITIONS=")]
                self.assertEqual(len(flags),1)
                self.assertEqual("HEIMWLAN_PROBE" in flags[0],nr==2)
                self.assertNotIn("-only-testing",bau.args[0])
                self.assertNotIn("-skip-testing",bau.args[0])
                self.assertIn("CODE_SIGNING_ALLOWED=NO",bau.args[0])
                self.assertIn("DEVELOPMENT_TEAM=",bau.args[0])
                self.assertEqual([x.args[1] for x in lesen.call_args_list],["summary","tests"])
                self.assertIn("1 Pflichtfälle bestanden",(Path(tmp)/"bericht").read_text())
    def test_startzeitlimit_baut_nicht(self):
        with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ,{"RUNNER_TEMP":tmp}), \
             patch.object(sim.subprocess,"run",side_effect=subprocess.TimeoutExpired("probe",sim.BOOT_LIMIT)) as run:
            with self.assertRaisesRegex(sim.PruefFehler,"Zeitlimit beim Starten.*App-Bau wurde nicht begonnen"):
                sim.probe(2,"probe-geraet",{"testProbe"})
            self.assertEqual(run.call_count,1)
    def test_bautestzeitlimit_ist_eindeutig(self):
        with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ,{"RUNNER_TEMP":tmp}), \
             patch.object(sim.subprocess,"run",side_effect=[subprocess.CompletedProcess([],0),subprocess.TimeoutExpired("probe",sim.BAUTEST_LIMIT)]) as run, \
             patch.object(sim,"fehler_ausgabe",return_value="") as diagnose, patch.object(sim,"ergebnis_lesen") as lesen, \
             patch.object(sim,"diagnose_unvollstaendig") as teil:
            with self.assertRaisesRegex(sim.PruefFehler,"Zeitlimit bei App-Bau oder Tests"):
                sim.probe(2,"probe-geraet",{"testProbe"})
            self.assertEqual(run.call_count,2)
            diagnose.assert_called_once()
            teil.assert_called_once()
            lesen.assert_not_called()
    def test_nonzero_untersucht_nur_teilresultat_und_bleibt_rot(self):
        with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ,{"RUNNER_TEMP":tmp}), \
             patch.object(sim.subprocess,"run",side_effect=[subprocess.CompletedProcess([],0),subprocess.CompletedProcess([],65)]) as run, \
             patch.object(sim,"fehler_ausgabe",return_value="Test Case '-[ButlerTests.Pruefung testProbe]' passed.") as diagnose, \
             patch.object(sim,"ergebnis_lesen") as lesen, patch.object(sim,"diagnose_unvollstaendig") as teil:
            with self.assertRaisesRegex(sim.PruefFehler,"App-Bau, Typprüfung oder Simulator-Test fehlgeschlagen"):
                sim.probe(1,"probe-geraet",{"testProbe"})
            self.assertEqual(run.call_count,2)
            diagnose.assert_called_once()
            teil.assert_called_once()
            lesen.assert_not_called()
    def test_ergebnis_und_listenzeitlimit(self):
        with patch.object(sim,"befehl",side_effect=subprocess.TimeoutExpired("probe",sim.ERGEBNIS_LIMIT)) as befehl:
            with self.assertRaisesRegex(sim.PruefFehler,"Zeitlimit beim Lesen der Ergebnisart tests"):
                sim.ergebnis_lesen(2,"tests",Path("probe.xcresult"))
            self.assertEqual(befehl.call_args.kwargs["timeout"],sim.ERGEBNIS_LIMIT)
        with patch.object(sim,"befehl",side_effect=subprocess.TimeoutExpired("probe",sim.LISTE_LIMIT)) as befehl:
            with self.assertRaisesRegex(sim.PruefFehler,"Zeitlimit der Simulatorliste"):
                sim.geraete()
            self.assertEqual(befehl.call_args.kwargs["timeout"],sim.LISTE_LIMIT)
    def test_letzter_testmarker_nur_bekannter_name_und_zustand(self):
        text="\n".join([
            "Test Case '-[ButlerUITests.Probe testNeustart]' started.",
            "Test Case '-[ButlerUITests.Probe testNeustart]' passed (1.0 seconds).",
            "Test Case 'ButlerTests.Probe.testProbe()' started.",
            "Test Case '-[FremdModul.Fremd testFremd]' failed. /home/testkonto/private.txt",
            "sk-proj-fiktiv; kein Testmarker"
        ])
        self.assertEqual(sim.letzter_testmarker(text,{"testNeustart","testProbe"}),"Letzter bekannter Testmarker: testProbe gestartet.")
        self.assertEqual(sim.letzter_testmarker(text,set()),"Kein eindeutiger Testmarker protokolliert.")
    def test_zeitbudget_bleibt_unter_jobgrenze(self):
        # 2 Ergebnisabrufe, 90 Sekunden XcodeGen-Download und 60 s Inventur.
        # 45 Minuten sind die feste Workflow-Obergrenze; übrige Zeit für Setup.
        self.assertLessEqual(sim.BOOT_LIMIT+sim.BAUTEST_LIMIT+2*sim.ERGEBNIS_LIMIT+sim.LISTE_LIMIT+90,45*60-180)

if __name__=="__main__":
    unittest.main()
