import os,sys,contextlib,io,unittest
from unittest.mock import patch
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import status as s
import tests as t

class Status(unittest.TestCase):
    def setUp(self):
        self.x=x=t.Test()
        x.setUp()
        x.db[x.group]=t.page(t.obj('betaGroups','G',isInternalGroup=True,hasAccessToAllBuilds=True),
                             t.obj('betaGroups','H',isInternalGroup=True,hasAccessToAllBuilds=False))
        x.db['/v1/betaGroups/H/betaTesters']=t.page()
        x.db['/v1/betaTesters']=x.db[x.members]
        self.b=t.obj('builds','BuildID',version='202612232246',uploadedDate='2026-12-23T23:45:00+01:00',
                     processingState='VALID',buildAudienceType='INTERNAL_ONLY',expired=False)
        self.detail=t.obj('buildBetaDetails','DetailID',internalBuildState='IN_BETA_TESTING')
        x.db['/v1/builds/BuildID/buildBetaDetail']=dict(data=self.detail)
        self.member=True
    def read(self,url):
        parsed=s.u.urlsplit(url)
        if parsed.path=='/v1/builds':
            q=s.u.parse_qs(parsed.query)
            self.assertEqual(q['filter[app]'],[s.APP])
            if 'filter[id]' in q:
                self.assertEqual(q['filter[betaGroups]'],['G'])
                self.assertEqual(q['filter[id]'],['BuildID'])
                if not self.member:return t.page()
            return t.page(self.b)
        return self.x.get(url)
    def probe(self,rc=0):
        x=self.x
        original=s.run
        env=dict(GITHUB_ACTIONS='true',EXPECTED=x.mail,TEAM=x.team,KEY='fake',KID='fake',ISSUER='fake')
        with patch.dict(os.environ,env,clear=True),patch.object(s,'make_signer'),patch.object(s,'transport',return_value=self.read),patch.object(s,'run',side_effect=lambda *args:original(*args,lambda _:x.p)):
            with contextlib.redirect_stdout(io.StringIO()) as out:self.assertEqual(s.main(),rc)
        result=out.getvalue()
        for value in (x.mail,x.team,'BuildID','DetailID','privat',s.APP):
            self.assertNotIn(value.lower(),result.lower())
        return result
    def test_erfolg(self):self.assertIn('über Gruppe bestätigt',self.probe())
    def test_bereit(self):
        self.assertIn('TestFlight bereit · nur intern · Testerzugriff über Gruppe bestätigt',self.probe())
    def test_kein_aktiver_test(self):
        for state in ('READY_FOR_BETA_TESTING','PROCESSING','PROCESSING_EXCEPTION',
                      'MISSING_EXPORT_COMPLIANCE','EXPIRED','IN_EXPORT_COMPLIANCE_REVIEW'):
            with patch.dict(self.detail['attributes'],internalBuildState=state):
                self.assertNotIn('TestFlight bereit',self.probe())
    def test_falsche_nummer(self):
        read=self.read
        self.read=lambda url:t.page(t.obj('builds','BuildID',version='1')) if 'filter%5Bid%5D' in url else read(url)
        self.assertNotIn('TestFlight bereit',self.probe(1))
    def test_frueher(self):
        self.b['attributes']['uploadedDate']='2026-12-23T22:44:59Z'
        self.assertIn('Verzögerung',self.probe())
    def test_zugriff(self):
        self.member=False
        self.assertIn('nicht bestätigt',self.probe())
    def test_kein_nachweis(self):
        for k,v in [('expired',True),('processingState','PROCESSING'),('buildAudienceType','APP_STORE_ELIGIBLE'),('buildAudienceType','privat')]:
            with patch.dict(self.b['attributes'],{k:v}):self.assertIn('nicht bestätigt',self.probe())
    def test_kein_leck(self):
        self.b['attributes']['version']='privat'
        self.probe(1)
    def test_detail(self):
        self.detail['attributes']['internalBuildState']='privat'
        self.assertIn('ungeklärt',self.probe(1))
    def test_tester(self):
        self.x.db['/v1/betaTesters']=t.page()
        self.assertNotIn('INTERNAL_ONLY',self.probe(1))
if __name__=='__main__':unittest.main()
