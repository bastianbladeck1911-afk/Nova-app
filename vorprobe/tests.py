import os,sys,io,unittest,contextlib,copy
from unittest.mock import patch
from urllib.parse import urlsplit
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import apple as a

def obj(kind,key,**attr):
    return dict(type=kind,id=key,attributes=attr)

def page(*items):
    return dict(data=list(items),links={},meta=dict(paging=dict(total=len(items))))

class Test(unittest.TestCase):
    def setUp(self):
        self.original=a.run
        self.mail='test' + chr(64) + 'example.invalid'
        self.team='PROBETEAM1'
        self.p={'TeamIdentifier':[self.team],'ApplicationIdentifierPrefix':['PREFIX0001'],
                'ExpirationDate':a.dt.datetime(2099,1,1),
                'Entitlements':{'get-task-allow':False,'com.apple.developer.team-identifier':self.team,
                                'application-identifier':'PREFIX0001.'+a.BUNDLE}}
        self.group=a.ROOT+'/betaGroups'
        self.members='/v1/betaGroups/G/betaTesters'
        self.db={a.ROOT:dict(data=obj('apps',a.APP,bundleId=a.BUNDLE)),
         '/v1/bundleIds':page(obj('bundleIds','B',identifier=a.BUNDLE,platform='IOS')),
         '/v1/bundleIds/B/profiles':page(obj('profiles','P',profileType='IOS_APP_STORE',profileState='ACTIVE',profileContent='probe')),
         self.group:page(obj('betaGroups','G',isInternalGroup=True,hasAccessToAllBuilds=True),
                         obj('betaGroups','H',isInternalGroup=True,hasAccessToAllBuilds=False)),
         '/v1/betaGroups/H/betaTesters':page(),
         '/v1/betaTesters':page(obj('betaTesters','T',email=self.mail,state='INSTALLED')),
         self.members:page(obj('betaTesters','T',email=self.mail.upper(),state='INSTALLED')),
         '/v1/builds':page(obj('builds','A',version='20',processingState='VALID',uploadedDate='2026-12-16T10:00:00Z')),
         a.ROOT+'/buildUploads':page(obj('buildUploads','U',cfBundleVersion='22',platform='IOS',state=dict(state='FAILED')))}
    def get(self,path):
        if urlsplit(path).path=='/v1/builds':
            self.assertEqual(a.u.parse_qs(urlsplit(path).query)['filter[app]'],[a.APP])
        if urlsplit(path).path=='/v1/betaTesters':
            self.assertEqual(a.u.parse_qs(urlsplit(path).query)['filter[apps]'],[a.APP])
        return self.db[urlsplit(path).path]
    def runprobe(self):
        return self.original(self.get,self.team,self.mail,lambda _:self.p)
    def test_erfolg(self):
        self.assertEqual(self.runprobe(),'23')
    def test_einstieg(self):
        with patch.dict(os.environ,dict(GITHUB_ACTIONS='true',EXPECTED=self.mail,TEAM=self.team,KEY='fake',KID='fake',ISSUER='fake'),clear=True),patch.object(a,'make_signer',return_value=None),patch.object(a,'transport',return_value=self.get),patch.object(a,'run',side_effect=lambda *args:self.runprobe()):
            with contextlib.redirect_stdout(io.StringIO()) as out:self.assertEqual(a.main(),0)
            self.assertEqual(out.getvalue(),'Vorprüfung bestanden. Kein Upload.\n')
    def test_kein_protokoll(self):
        with patch.dict(os.environ,dict(GITHUB_ACTIONS='true',EXPECTED=self.mail,TEAM=self.team,KEY='fake',KID='fake',ISSUER='fake'),clear=True),patch.object(a,'make_signer',side_effect=ValueError(self.mail)):
            with contextlib.redirect_stdout(io.StringIO()) as out:self.assertEqual(a.main(),1)
            self.assertEqual(out.getvalue(),'Gesperrt · API-Anmeldung · Kein Upload\n')
    def test_ziel(self):
        for k,v in [('id','6477374027'),('attributes',{'bundleId':'falsch'})]:
            with patch.dict(self.db[a.ROOT]['data'],{k:v}):self.assertRaises(ValueError,self.runprobe)
    def test_team(self):
        for k,v in [('TeamIdentifier',['FREMDTEAM1']),('ExpirationDate',a.dt.datetime(2001,1,1))]:
            with patch.dict(self.p,{k:v}):self.assertRaises(ValueError,self.runprobe)
        with patch.dict(self.p['Entitlements'],{'application-identifier':'falsch'}):self.assertRaises(ValueError,self.runprobe)
        self.db['/v1/bundleIds/B/profiles']=page()
        self.assertRaises(ValueError,self.runprobe)
    def test_person(self):
        for k,v in [('email','x'+self.mail),('email',None),('state','INVITED')]:
            with patch.dict(self.db[self.members]['data'][0]['attributes'],{k:v}):self.assertRaises(ValueError,self.runprobe)
        self.db[self.members]=page()
        self.assertRaises(ValueError,self.runprobe)
    def test_gruppen(self):
        for k,v in [('isInternalGroup',False),('isInternalGroup',None),('hasAccessToAllBuilds',None),('hasAccessToAllBuilds',False)]:
            with patch.dict(self.db[self.group]['data'][0]['attributes'],{k:v}):self.assertRaises(ValueError,self.runprobe)
        first=self.db[self.group]['data'][0]
        self.db[self.group]=page(first)
        self.assertRaises(ValueError,self.runprobe)
    def test_manuell(self):
        k='/v1/betaGroups/H/betaTesters'
        self.db[k]=self.db[self.members]
        self.assertEqual(self.runprobe(),'23')
        for tid,mail,state in [('X',self.mail,'INSTALLED'),('T',self.mail,'ACCEPTED'),('X','x'+self.mail,'INSTALLED'),('T',self.mail,'INVITED')]:
            self.db[k]=page(obj('betaTesters',tid,email=mail,state=state))
            self.assertRaises(ValueError,self.runprobe)
    def test_appweit(self):
        person=self.db[self.members]['data'][0]
        for group in [page(),page(person,obj('betaTesters','X',email=self.mail,state='INSTALLED')),
                      page(obj('betaTesters','X',email=self.mail,state='INSTALLED'))]:
            self.db['/v1/betaTesters']=group
            self.assertRaises(ValueError,self.runprobe)
    def test_nur_manuell(self):
        self.db['/v1/betaGroups/H/betaTesters']=self.db[self.members]
        self.db[self.members]=page()
        self.assertRaises(ValueError,self.runprobe)
    def test_verlauf(self):
        history=[]
        check=lambda:a.run(self.get,self.team,self.mail,lambda _:self.p,history)
        self.assertEqual(check(),check())
        self.db['/v1/betaGroups/H/betaTesters']=self.db[self.members]
        self.assertRaises(ValueError,check)
    def test_app_pagination(self):
        p=self.db['/v1/betaTesters']
        p['meta']['paging']['total']=2
        self.assertRaises(ValueError,self.runprobe)
    def test_build(self):
        for k,v in [('state',dict(state='PROCESSING')),('cfBundleVersion','1.2.3'),('platform','TV_OS')]:
            with patch.dict(self.db[a.ROOT+'/buildUploads']['data'][0]['attributes'],{k:v}):self.assertRaises(ValueError,self.runprobe)
    def blocked(self,path,code=403):
        def read(url):
            if urlsplit(url).path==path:
                a.http_status=code
                raise a.HTTPFailure(code)
            return self.get(url)
        return read
    def test_utc(self):
        history=[]
        read=self.blocked(a.ROOT+'/buildUploads')
        check=lambda:a.run(read,self.team,self.mail,lambda _:self.p,history)
        with patch.object(a,'utc_number',return_value='202612231007') as now,contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(check(),'202612231007')
            now.return_value='202612231008'
            self.assertEqual(check(),'202612231007')
            self.assertIsNone(a.http_status)
            now.assert_called_once()
            self.assertEqual(out.getvalue(),'BuildUploads · HTTP 403 · UTC-Prüfung\n'*2)
            self.db['/v1/builds']['data'][0]['attributes']['version']='202612231007'
            self.assertRaises(ValueError,check)
    def test_utc_verboten(self):
        path=a.ROOT+'/buildUploads'
        for target,code in [('/v1/builds',403),(path,401),(path,404),(path,429),(path,500)]:
            with patch.object(a,'utc_number') as now:
                self.assertRaises(a.HTTPFailure,a.next_number,self.blocked(target,code))
                now.assert_not_called()
        for state in ('PROCESSING','UNKNOWN',None):
            with patch.dict(self.db['/v1/builds']['data'][0]['attributes'],processingState=state):
                self.assertRaises(ValueError,a.next_number,self.blocked(path))
        with patch.object(a,'utc_number',return_value='202612161000'),contextlib.redirect_stdout(io.StringIO()):
            self.assertRaises(ValueError,a.next_number,self.blocked(path))
            self.assertRaises(ValueError,a.next_number,self.blocked(path),('202612231010',False))
        self.db['/v1/builds']=page()
        self.assertRaises(ValueError,a.next_number,self.blocked(path))
    def test_utc_seite_zwei(self):
        path=a.ROOT+'/buildUploads'
        first=self.db[path]
        first['meta']['paging']['total']=2
        def read(url):
            if 'cursor=' in url:
                a.http_status=403
                raise a.HTTPFailure(403)
            if urlsplit(url).path==path:
                first['links']['next']='https://'+a.HOST+url+'&cursor=two'
            return self.get(url)
        self.assertRaises(a.HTTPFailure,a.next_number,read)
    def test_utc_gruppe(self):
        history=[]
        get=self.blocked(a.ROOT+'/buildUploads')
        with patch.object(a,'utc_number',return_value='202612231007'),contextlib.redirect_stdout(io.StringIO()):
            a.run(get,self.team,self.mail,lambda _:self.p,history)
            self.db[self.members]=page()
            self.assertRaises(ValueError,a.run,get,self.team,self.mail,lambda _:self.p,history)
    def test_sichtbar(self):
        for stamp in ('2026-12-23T23:45:00+01:00','2026-12-23T22:46:00Z','ungültig'):
            with patch.dict(self.db['/v1/builds']['data'][0]['attributes'],uploadedDate=stamp),contextlib.redirect_stdout(io.StringIO()):
                self.assertRaises(ValueError,self.runprobe)
    def test_spaete_sichtbarkeit(self):
        history=[]
        calls=0
        def read(url):
            nonlocal calls
            if urlsplit(url).path=='/v1/builds':
                calls+=1
                if calls==3:
                    return page(obj('builds','N',version='202612232246',processingState='PROCESSING',uploadedDate='2026-12-23T22:46:00Z'))
            return self.get(url)
        check=lambda:a.run(read,self.team,self.mail,lambda _:self.p,history)
        check()
        with contextlib.redirect_stdout(io.StringIO()) as out:self.assertRaises(ValueError,check)
        self.assertIn('PROCESSING',out.getvalue())
        self.assertEqual(calls,3)
    def test_pagination(self):
        first=self.db[self.members]
        first['meta']['paging']['total']=2
        nxt='https://'+a.HOST+self.members+'?fields%5BbetaTesters%5D=email%2Cstate&limit=50&cursor=two'
        first['links']['next']=nxt
        second=page(obj('betaTesters','Z',email='x'+self.mail,state='ACCEPTED'))
        second['meta']['paging']['total']=2
        def read(url):return second if 'cursor=two' in url else first
        self.assertEqual(len(list(a.rows(read,self.members,'betaTesters','email,state'))),2)
        old=self.get
        self.get=lambda url:read(url) if url.startswith(self.members) else old(url)
        self.assertRaises(ValueError,self.runprobe)
        for link in [None,nxt.replace(a.HOST,'fremd.invalid'),nxt.replace('G/','Y/'),nxt+'&cursor=x',nxt.replace('email','id')]:
            first['links']['next']=link
            self.assertRaises(ValueError,lambda:list(a.rows(read,self.members,'betaTesters','email,state')))
    def test_debug(self):
        with patch.dict(os.environ,dict(GITHUB_ACTIONS='true',RUNNER_DEBUG='1'),clear=True),contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(a.main(),1)
    def test_scope(self):
        self.assertEqual(a.scope('/v1/apps?filter%5Bplatform%5D=IOS&limit=2&cursor=x&sort=test'),'GET /v1/apps?filter[platform]=IOS')
        self.assertEqual(a.scope('/v1/bundleIds?fields%5BbundleIds%5D=identifier%2Cplatform&filter%5Bidentifier%5D=a.b'),'GET /v1/bundleIds?fields[bundleIds]=identifier,platform&filter[identifier]=a.b')
    def test_http(self):
        with patch.dict(os.environ,dict(GITHUB_ACTIONS='true',EXPECTED=self.mail,TEAM=self.team,KEY='fake',KID='fake',ISSUER='fake'),clear=True),patch.object(a,'make_signer',return_value=lambda _: 'fake'),patch.object(a.http.client,'HTTPSConnection') as conn:
            response=conn.return_value.getresponse.return_value
            response.status=403
            with contextlib.redirect_stdout(io.StringIO()) as out:self.assertEqual(a.main(),1)
            self.assertEqual(out.getvalue(),'Gesperrt · App-Zuordnung · HTTP 403 · Kein Upload\n')
            response.read.assert_not_called()
    def test_signatur_auf_runner(self):
        import tempfile
        key=a.openssl(['genpkey','-algorithm','EC','-pkeyopt','ec_paramgen_curve:P-256'],b'')
        pub=a.openssl(['pkey','-pubout'],key)
        t=a.make_signer(key.decode(),'probe','probe')('/v1/probe')
        msg,s=t.rsplit('.',1)
        raw=a.base64.urlsafe_b64decode(s+'==')
        self.assertEqual(len(raw),64)
        def integer(part):
            v=part.lstrip(bytes(1))
            if v[0]>=128:v=bytes(1)+v
            return bytes([2,len(v)])+v
        seq=integer(raw[:32])+integer(raw[32:])
        with tempfile.TemporaryDirectory() as d:
            from pathlib import Path
            pk,sg=Path(d)/'pub',Path(d)/'sig'
            pk.write_bytes(pub)
            sg.write_bytes(bytes([48,len(seq)])+seq)
            a.openssl(['dgst','-sha256','-verify',pk,'-signature',sg],msg.encode())
        bad=a.openssl(['genpkey','-algorithm','EC','-pkeyopt','ec_paramgen_curve:P-384'],b'')
        with self.assertRaises(ValueError):a.make_signer(bad.decode(),'probe','probe')
    def test_der(self):
        for x in ['','3006020100020101','3006020180020101','300702020001020101',
                  '300602010102010100','3006020101020201','3006020101020100']:
            with self.assertRaises(ValueError):a.raw_signature(bytes.fromhex(x))
        self.assertEqual(a.raw_signature(bytes.fromhex('300702020080020101')),bytes(31)+bytes([128])+bytes(31)+bytes([1]))
if __name__=='__main__':unittest.main()
