"""Unabhängige Negativproben für die Auswertung vor TestFlight."""
import unittest

from simulatortests import kontrollieren


class Sperre(unittest.TestCase):
    def setUp(self):
        self.stand = dict(result="Passed", passedTests=1, totalTestCount=1, failedTests=0, skippedTests=0)
        self.baum = {"testNodes": [{"nodeType": "Test Case", "name": "testProbe()", "result": "Passed"}]}

    def pruefen(self, **werte):
        return kontrollieren(dict(self.stand, **werte), self.baum, {"testProbe"})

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
