import sys,os
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import unittest,subprocess
from unittest.mock import Mock
from xcode_filter import diagnose_once,classify

class Filter(unittest.TestCase):
    def test_domain(self):
        self.assertEqual(classify(b'private Error Domain=NSURLErrorDomain Code=-1001 private'),'NSURLErrorDomain -1001')
    def test_fremd(self):
        self.assertEqual(classify(b'::error::private Domain=Unknown Code=999 ITMS-99999'),'Ursache unbekannt')
        self.assertEqual(classify(b'Domain=IDEDistributionErrorDomain Code=999999 private'),'IDEDistributionErrorDomain · Code unbekannt')
    def test_klasse(self):
        self.assertEqual(classify(b'private ITMS-90189 redundant binary private'),'Buildkonflikt · ITMS-90189')
    def test_einmal(self):
        for error in (ValueError('private'),subprocess.TimeoutExpired('private',10)):
            invoke=Mock(side_effect=error)
            ok,label=diagnose_once(invoke)
            self.assertFalse(ok)
            self.assertNotIn('private',label)
            invoke.assert_called_once()
    def test_status(self):
        for rc in (0,1):
            invoke=Mock(return_value=subprocess.CompletedProcess(['private'],rc,b'private upload failed'))
            ok,label=diagnose_once(invoke)
            self.assertEqual(ok,rc==0)
            self.assertNotIn('private',label)
            invoke.assert_called_once()
if __name__=='__main__':unittest.main()
