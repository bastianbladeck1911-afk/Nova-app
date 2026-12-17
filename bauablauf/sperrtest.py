"""Unabhängige Negativproben für die Auswertung vor TestFlight."""
import unittest

from unittest.mock import patch
import subprocess
import simulatortests
from simulatortests import kontrollieren


class Sperre(unittest.TestCase):
    def setUp(self):
        self.stand = dict(result="Passed", passedTests=1, totalTestCount=1, failedTests=0, skippedTests=0)
        self.baum = {"testNodes": [{"nodeType": "Test Case", "name": "testProbe()", "result": "Passed"}]}

    def pruefen(self, **werte):
        return kontrollieren(dict(self.stand, **werte), self.baum, {"testProbe"})

    def testStartfehlerSperrtBau(self):
        for fehler in (False, True):
            with patch.object(simulatortests, "pruefplan", return_value={"testProbe"}), \
                 patch.object(simulatortests, "geraete", return_value=["klein","gross"]), \
                 patch.object(simulatortests, "pruefen") as pruefen, \
                 patch.object(subprocess, "run") as laufen:
                if fehler:
                    laufen.side_effect = subprocess.TimeoutExpired("probe", 1)
                else:
                    laufen.return_value.returncode = 1
                with self.assertRaises(ValueError):
                    simulatortests.main("Butler", 1)
                pruefen.assert_not_called()

    def testRichtigerBildschirm(self):
        with patch.object(simulatortests, "pruefplan", return_value={"testProbe"}), \
             patch.object(simulatortests, "geraete", return_value=["klein","gross"]), \
             patch.object(simulatortests, "pruefen") as pruefen, \
             patch.object(subprocess, "run") as laufen:
            laufen.return_value.returncode = 0
            simulatortests.main("Butler", 2)
            self.assertEqual(laufen.call_args[0][0], ["xcrun", "simctl", "bootstatus", "gross", "-b"])
            pruefen.assert_called_once_with("Butler", 2, "gross", {"testProbe"})

    def testVollstaendig(self):
        self.assertEqual(self.pruefen(), 1)

    def testSperre(self):
        for fall in [dict(result="Failed"), dict(result="Cancelled"), dict(failedTests=1),
                     dict(passedTests=0, totalTestCount=0), dict(skippedTests=1),
                     dict(expectedFailures=1), dict(totalTestCount=2)]:
            with self.subTest(fall=fall), self.assertRaises(ValueError):
                self.pruefen(**fall)

    def testFehlenderPflichttest(self):
        with self.assertRaises(ValueError):
            kontrollieren(self.stand, self.baum, {"testAnderer"})

    def testFehlerImEinzeltest(self):
        self.baum["testNodes"][0]["result"] = "Failed"
        with self.assertRaises(ValueError):
            self.pruefen()


if __name__ == "__main__":
    unittest.main()
