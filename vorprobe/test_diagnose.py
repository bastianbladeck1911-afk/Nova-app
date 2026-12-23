import os,sys,unittest,contextlib,io
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import diagnose as d
import tests as t
from unittest.mock import patch

class Diagnose(unittest.TestCase):
    def setUp(self):
        self.x=x=t.Test()
        x.setUp()
        x.db['/v1/betaTesters']=x.db[x.members]
    def probe(self,success=False):
        x=self.x
        def get(url):
            if url.startswith('/v1/betaTesters?'):
                self.assertEqual(d.a.u.parse_qs(d.a.u.urlsplit(url).query)['filter[apps]'],[d.a.APP])
            return x.get(url)
        with patch.dict(os.environ,dict(GITHUB_ACTIONS='true',EXPECTED=x.mail,TEAM=x.team,KEY='fake',KID='fake',ISSUER='fake'),clear=True),patch.object(d.a,'make_signer',return_value=None),patch.object(d.a,'transport',return_value=get),patch.object(d.a,'run',side_effect=lambda g,team,mail,check:x.original(g,team,mail,lambda _:x.p,check)):
            with contextlib.redirect_stdout(io.StringIO()) as out:
                self.assertEqual(d.a.main(d.diagnose),0 if success else 1)
        s=out.getvalue()
        for v in [x.mail,d.a.BUILTIN,'Geheimgruppe','PersonID',d.a.APP]:
            self.assertNotIn(v.lower(),s.lower())
        return s
    def test_erfolg(self):
        self.assertIn('Appweit einschließlich extern gesamt 1 erwartet 1',self.probe(True))
    def test_fehlend(self):
        g=self.x.db[self.x.group]['data'][0]['attributes']
        g['name']='Geheimgruppe'
        self.assertIn('Standardname intern 0',self.probe())
        del g['hasAccessToAllBuilds']
        self.assertIn('Automatikangabe fehlt',self.probe())
    def test_mehrfach(self):
        x=self.x
        x.db[x.group]=t.page(x.db[x.group]['data'][0],t.obj('betaGroups','Z',name='Geheimgruppe',isInternalGroup=True,hasAccessToAllBuilds=True))
        x.db['/v1/betaGroups/Z/betaTesters']=x.db[x.members]
        self.assertIn('Intern eindeutig gezählt gesamt 1',self.probe(True))
        x.db['/v1/betaGroups/Z/betaTesters']=t.page(t.obj('betaTesters','PersonID',email='a'+x.mail,state='INVITED'))
        self.assertIn('andere 1 unbekannt 0 ausstehend oder inaktiv 1',self.probe())
    def test_leer(self):
        x=self.x
        x.db[x.members]=t.page()
        self.assertIn('Empfängerkreis leer',self.probe())
    def test_unbekannt(self):
        x=self.x
        x.db['/v1/betaTesters']=t.page()
        self.assertIn('widersprüchlich',self.probe())
if __name__=='__main__':unittest.main()
