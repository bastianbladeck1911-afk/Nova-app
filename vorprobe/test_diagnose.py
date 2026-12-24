import unittest,io,contextlib
from unittest.mock import patch
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import diagnose as d
import apple as a
class Cases(unittest.TestCase):
    def setUp(self):
        self.groups=[dict(isInternalGroup=True,hasAccessToAllBuilds=x,publicLinkEnabled=None,createdDate='2026-12-16T08:00:00Z') for x in (True,False)]
    def get(self,url):
        if a.u.urlsplit(url).path==a.ROOT:return {'data':dict(type='apps',id=a.APP,attributes=dict(bundleId=a.BUNDLE))}
        return dict(data=[dict(type='betaGroups',id='private-test-'+str(i),attributes=g) for i,g in enumerate(self.groups)],links={},meta=dict(paging=dict(total=len(self.groups))))
    def runprobe(self):
        out=io.StringIO()
        with contextlib.redirect_stdout(out):result=d.diagnose(self.get)
        self.assertNotIn('private-test',out.getvalue());self.assertNotIn('2026-',out.getvalue())
        return result,out.getvalue()
    def test_internal_null(self):
        ok,text=self.runprobe();self.assertTrue(ok);self.assertEqual(text.count('link=null'),2)
    def test_false(self):
        self.groups[0]['publicLinkEnabled']=False;self.assertTrue(self.runprobe()[0])
    def test_wrong(self):
        for key,value in [('isInternalGroup',False),('isInternalGroup',1),('hasAccessToAllBuilds',None),('publicLinkEnabled',True),('publicLinkEnabled',0),('createdDate',None),('createdDate','2026-12-16T08:00:00'),('createdDate','bad'),('createdDate','2026-12-23T22:45:00Z')]:
            with patch.dict(self.groups[0],{key:value}):self.assertFalse(self.runprobe()[0])
    def test_missing(self):
        for key in ('createdDate','publicLinkEnabled'):
            original=self.groups[0].pop(key)
            try:self.assertFalse(self.runprobe()[0])
            finally:self.groups[0][key]=original
    def test_scope(self):
        for path in ('/v1/betaTesters',a.ROOT+'/betaGroups?fields[betaGroups]=email&limit=50',a.ROOT+'/betaGroups?fields[betaGroups]='+d.FIELDS+'&limit=50&extra=1','https://other.invalid'+a.ROOT):
            with self.assertRaises(ValueError):d.scoped(self.get)(path)
    def test_target(self):
        with self.assertRaises(ValueError):d.diagnose(lambda _:dict(data=dict(type='apps',id='wrong',attributes=dict(bundleId=a.BUNDLE))))
if __name__=='__main__':unittest.main()
