import os,sys,unittest,contextlib,io
from pathlib import Path
from unittest.mock import patch,Mock
sys.path.insert(0,str(Path(__file__).resolve().parent))
import intern as i

class Transfer(unittest.TestCase):
    def probe(self,change=None,second='202612161001',fail=False,expect=0):
        entry=Path('spiel/Quellen/index.html').read_bytes()
        checks=Mock(side_effect=['202612161001',second])
        calls=[]
        def execute(tool,*args,**kw):
            if args[0]=='-help':
                return b'testFlightInternalTestingOnly manageAppVersionAndBuildNumber app-store-connect -authenticationKeyPath'
            if args[0]=='show':return entry
            if args[0]=='archive':
                root=args[args.index('-archivePath')+1]
                app=root/'Products/Applications/Spiel.app'
                app.mkdir(parents=True)
                info=dict(CFBundleIdentifier=i.a.BUNDLE,CFBundleDisplayName='Lichtreflex',
                          CFBundleVersion='202612161001',CFBundleShortVersionString='1.1.0',
                          CFBundleExecutable='Spiel',CFBundlePackageType='APPL',DTPlatformName='iphoneos')
                if change in info:info[change]='falsch'
                (app/'Info.plist').write_bytes(i.plistlib.dumps(info))
                (app/'Spiel').write_bytes(b'Probe')
                (app/'index.html').write_bytes(b'falsch' if change=='spiel' else entry)
                if change=='profil':(app/'Extra.appex').mkdir()
                if change=='export':(root.parent/'Export.plist').write_bytes(b'')
            if args[0]=='-exportArchive':
                calls.append((checks.call_count,i.plistlib.loads(args[args.index('-exportOptionsPlist')+1].read_bytes())))
                if fail:raise RuntimeError('privat')
        with i.tempfile.TemporaryDirectory() as tmp:
            env=dict(GITHUB_ACTIONS='true',RUNNER_TEMP=tmp,TEAM='PROBETEAM1',KID='probe',ISSUER='probe',KEY='ZmFrZQ==',EXPECTED='privat')
            old=os.umask(0o077)
            try:
                with patch.dict(os.environ,env,clear=True),patch.object(sys,'platform','darwin'),patch.object(i.a,'make_signer'),patch.object(i.a,'run',checks),patch.object(i,'command',execute),contextlib.redirect_stdout(io.StringIO()) as out:
                    self.assertEqual(i.main(),expect)
                    self.assertNotIn('privat',out.getvalue())
                self.assertEqual(list(Path(tmp).iterdir()),[])
            finally:os.umask(old)
        self.assertEqual(len(calls),int(not expect or fail))
        if calls:
            count,opts=calls[0]
            self.assertEqual(count,2)
            self.assertEqual(opts,dict(destination='upload',method='app-store-connect',signingStyle='automatic',teamID='PROBETEAM1',testFlightInternalTestingOnly=True,manageAppVersionAndBuildNumber=False,uploadSymbols=False))
    def test_erfolg(self):self.probe()
    def test_archiv(self):
        for k in ('CFBundleIdentifier','CFBundleVersion','CFBundleShortVersionString','DTPlatformName','spiel','profil','export'):
            with self.subTest(k=k):self.probe(change=k,expect=1)
    def test_kollision(self):self.probe(second='202612161002',expect=1)
    def test_gruppenaenderung(self):self.probe(second=ValueError('privat'),expect=1)
    def test_keine_wiederholung(self):self.probe(fail=True,expect=1)
if __name__=='__main__':unittest.main()
