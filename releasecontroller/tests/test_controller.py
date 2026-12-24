import base64,datetime as dt,hashlib,io,json,os,plistlib,struct,subprocess,sys,tempfile,unittest,zipfile,zlib
from pathlib import Path
from unittest.mock import patch
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import gate as g
import handoff as h
import retrieve as r
import export as e
CFG=dict(enabled=True,schema=1,repo=g.REPO,repo_id=1495449950,owner_id=g.OWNER,environment=g.ENV,source_repo=g.SOURCE_REPO,source_repo_id=1495449950,
         source=g.SOURCE,game_tree=g.TREE,recipient_sha256="1"*64,environment_id=161088068)
REQ=dict(schema=1,purpose="export-only",source=g.SOURCE,game_tree=g.TREE,target=g.TARGET,build="202612241700",nonce="3"*64)
REF=g.BRANCH+REQ["build"]
HEAD="4"*40;MAIN="5"*40
REPO={"id":1495449950,"private":False,"fork":False}
def dispatch():
    return dict(ref=g.CONTROL_REF,workflow=g.WORKFLOW_PATH,inputs=dict(ziel="pruefen",pruefnummer=REQ["build"],version="0.3.0"),
                sender={"id":g.OWNER},repository=REPO)
def run():
    return dict(id=11,event="workflow_dispatch",status="in_progress",run_attempt=1,path=g.WORKFLOW_PATH,actor={"id":g.OWNER},
                triggering_actor={"id":g.OWNER},head_sha=MAIN,head_branch=g.CONTROL_REF,repository=REPO,head_repository=REPO,
                display_title=g.title(REQ["build"]))
def png():
    def chunk(t,x):return struct.pack(">I",len(x))+t+x+struct.pack(">I",zlib.crc32(t+x))
    return b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",152,152,8,6,0,0,0))+chunk(b"IDAT",zlib.compress(bytes(152*(152*4+1))))+chunk(b"IEND",b"")
def macho(typ):
    cmds=[struct.pack("<II",0x1b,24)+b"\x01"*16,struct.pack("<6I",0x32,24,2,0,0,0)]
    for name in ((b"__TEXT",b"__LINKEDIT") if typ==2 else (b"__DWARF",)):
        cmds.append(struct.pack("<II16sQQQQIIII",0x19,72,name,0,32,0,32,0,0,0,0))
    if typ==2:cmds.append(struct.pack("<IIQQ",0x80000028,24,16,0))
    raw=b"".join(cmds)
    return struct.pack("<8I",0xfeedfacf,0x0100000c,0,typ,len(cmds),len(raw),0,0)+raw
class Gate(unittest.TestCase):
    def test_inactive(self):
        with self.assertRaises(g.Stop):g.read_config()
    def test_request(self):
        self.assertEqual(g.request(g.canonical(REQ),REF),REQ)
        for k,v in (("target","de.other"),("source","0"*40),("game_tree","0"*40),("purpose","upload"),("build","202613999999"),("nonce","short")):
            with self.assertRaises(g.Stop):g.request(g.canonical(dict(REQ,**{k:v})),REF)
        with self.assertRaises(g.Stop):g.request(g.canonical(REQ),"main")
        with self.assertRaises(g.Stop):g.request(g.canonical(dict(REQ,script="x")),REF)
    def test_dispatch_schema_and_wrong_ref(self):
        self.assertEqual(g.dispatch_event(dispatch(),CFG,MAIN,"refs/heads/"+g.CONTROL_REF,1),REQ["build"])
        for k,v in (("ref","main"),("workflow",".github/workflows/other.yml"),("sender",{"id":999})):
            with self.assertRaises(g.Stop):g.dispatch_event(dict(dispatch(),**{k:v}),CFG,MAIN,"refs/heads/"+g.CONTROL_REF,1)
        for k,v in (("ziel","testflight"),("pruefnummer","PROBE-ONLY"),("pruefnummer","bad"),("version","1.1.0")):
            obj=dispatch();obj["inputs"][k]=v
            with self.assertRaises(g.Stop):g.dispatch_event(obj,CFG,MAIN,"refs/heads/"+g.CONTROL_REF,1)
        with self.assertRaises(g.Stop):g.dispatch_event(dispatch(),CFG,MAIN,"refs/heads/main",1)
        with self.assertRaises(g.Stop):g.dispatch_event(dispatch(),CFG,MAIN,"refs/heads/"+g.CONTROL_REF,2)
    def test_run_metadata(self):
        g.run_metadata(run(),CFG,MAIN,11,REQ["build"])
        for k,v in (("status","completed"),("run_attempt",2),("actor",{"id":999}),("triggering_actor",{"id":999}),
                    ("head_branch","main"),("path",".github/workflows/other.yml"),("head_repository",dict(REPO,id=999)),("display_title","other")):
            with self.assertRaises(g.Stop):g.run_metadata(dict(run(),**{k:v}),CFG,MAIN,11,REQ["build"])
    def test_unique_dispatch(self):
        good={"total_count":1,"workflow_runs":[run()]}
        g.unique_dispatch(lambda _:good,CFG,11,REQ["build"])
        bad={"total_count":2,"workflow_runs":[run(),dict(run(),id=12)]}
        with self.assertRaises(g.Stop):g.unique_dispatch(lambda _:bad,CFG,11,REQ["build"])
        with self.assertRaises(g.Stop):g.unique_dispatch(lambda _:dict(good,total_count=1001),CFG,11,REQ["build"])
    def test_build_job_proof(self):
        names=("Statischen Controller laden","Gerätearchiv vollständig prüfen und verschlüsseln","Nur verschlüsseltes Archiv")
        job=dict(name="Unsigniertes Archiv verifizieren",run_id=11,head_sha=MAIN,status="completed",conclusion="success",
                 steps=[dict(name=n,status="completed",conclusion="success") for n in names])
        good=dict(total_count=1,jobs=[job]);g.build_job(good,11,MAIN)
        for k,v in (("conclusion","failure"),("head_sha","0"*40),("run_id",12),("steps",job["steps"][:2])):
            with self.assertRaises(g.Stop):g.build_job(dict(good,jobs=[dict(job,**{k:v})]),11,MAIN)
        wrong=dict(job,steps=[dict(job["steps"][0],conclusion="failure")]+job["steps"][1:])
        with self.assertRaises(g.Stop):g.build_job(dict(good,jobs=[wrong]),11,MAIN)
    def test_controller_exact_guard(self):
        files=("README.md","REQUEST-VORLAGE.json","apple.py","archiviconpruefung/pruefen.py","archivprobe/pruefen.py",
            "build.py","config.json","export.py","freigabe.py","gate.py","handoff.py","prepare.py","retrieve.py",
            "tests/test_controller.py","recipient.pem")
        base=["M\t"+g.WORKFLOW_PATH]+["A\treleasecontroller/"+name for name in files]
        def git(*args,cwd=None):
            if args[0]=="rev-list":return (MAIN+" "+g.PARENT+"\n").encode()
            if args[0]=="diff":return ("\n".join(base)+"\n").encode()
            if args[-1]==g.PARENT+"^{tree}":return g.PARENT_TREE.encode()
            if args[-1]==MAIN+":spiel":return g.TREE.encode()
            if args[-1]=="refs/remotes/origin/main:"+g.WORKFLOW_PATH:return g.DEFAULT_BLOB.encode()
            raise AssertionError(args)
        with patch.object(g,"git",side_effect=git):g.check_controller_git(Path("."),MAIN)
        base.append("M\tquelltext/Butler.swift")
        with patch.object(g,"git",side_effect=git):
            with self.assertRaises(g.Stop):g.check_controller_git(Path("."),MAIN)
    def test_data_only_git(self):
        with tempfile.TemporaryDirectory() as td:
            repo=Path(td);g.git("init","-q",cwd=repo)
            def commit():
                g.git("add",".",cwd=repo);g.git("-c","user.name=TEST","-c","user.email=test@invalid","commit","-qm","test",cwd=repo)
                return g.git("rev-parse","HEAD",cwd=repo).decode().strip()
            (repo/"controller").write_text("trusted");main=commit()
            (repo/"request.json").write_bytes(g.canonical(REQ));head=commit()
            self.assertEqual(g.check_request_git(repo,head,main,REF),REQ)
            (repo/"evil").write_text("bad");bad=commit()
            with self.assertRaises(g.Stop):g.check_request_git(repo,bad,head,REF)
    def record(self):
        binding=dict(rule=g.RULE,repo_id=1495449950,context=dict(controller=MAIN,request_sha=HEAD,request_ref=REF,build_run=11,build_attempt=1),
                     request=REQ,artifact_id=45,zip_sha256="1"*64,cipher_sha256="2"*64,release_run=23,release_attempt=1)
        return binding,g.challenge(binding,100,99,CFG["environment_id"])
    def official_review(self,record):
        # Official GET approvals response shape; unrelated public fields may exist.
        return [{"state":"approved","comment":g.review_comment(record),
                 "environments":[{"id":CFG["environment_id"],"name":g.ENV,"node_id":"fake-node","url":"https://api.github.com/example",
                                  "created_at":"2020-11-23T22:00:40Z","updated_at":"2020-11-23T22:00:40Z"}],
                 "user":{"login":"synthetic-owner","id":g.OWNER,"type":"User","site_admin":False}}]
    def test_real_review_shape(self):
        binding,record=self.record()
        self.assertEqual(len(record["challenge"]),24)
        self.assertEqual(g.verify_challenge(record,binding,99,CFG["environment_id"],102),dt.datetime.fromtimestamp(100,dt.timezone.utc))
        self.assertTrue(g.review_history(self.official_review(record),record,g.OWNER,CFG["environment_id"]))
    def test_review_actor_env_comment_state_and_partial(self):
        binding,record=self.record()
        good=self.official_review(record)
        for obj in ([],good+good,{},[{"state":"approved"}]):
            with self.assertRaises(g.Stop):g.review_history(obj,record,g.OWNER,CFG["environment_id"])
        for k,v in (("state","rejected"),("comment","Ship it!"),("comment","EXPORT "+record["challenge"]),
                    ("user",{"id":999,"type":"User"}),("user",{"id":g.OWNER,"type":"Bot"}),
                    ("environments",[]),("environments",good[0]["environments"]*2),("environments",[{"id":999,"name":g.ENV}]),
                    ("environments",[{"id":CFG["environment_id"],"name":"other"}])):
            obj=[dict(good[0],**{k:v})]
            with self.assertRaises(g.Stop):g.review_history(obj,record,g.OWNER,CFG["environment_id"])
    def test_challenge_replay_hash_wrong_target(self):
        binding,record=self.record()
        for changed in (dict(binding,release_run=24),dict(binding,release_attempt=2),dict(binding,artifact_id=46),
                        dict(binding,cipher_sha256="3"*64),dict(binding,zip_sha256="3"*64),
                        dict(binding,context=dict(binding["context"],build_run=99)),dict(binding,request=dict(REQ,build="202612241701")),dict(binding,request=dict(REQ,target="de.other"))):
            with self.assertRaises(g.Stop):g.verify_challenge(record,changed,99,CFG["environment_id"],102)
            other=g.challenge(changed,100,99,CFG["environment_id"])
            with self.assertRaises(g.Stop):g.review_history(self.official_review(record),other,g.OWNER,CFG["environment_id"])
    def test_expiry_tamper_owner_facts(self):
        binding,record=self.record()
        for now in (99,1001):
            with self.assertRaises(g.Stop):g.verify_challenge(record,binding,99,CFG["environment_id"],now)
        for altered in (dict(record,challenge="0"*24),dict(record,challengeUTC=101),dict(record,environmentId=999),
                        dict(record,ownerFacts=dict(record["ownerFacts"],pending=1))):
            with self.assertRaises(g.Stop):g.verify_challenge(altered,binding,99,CFG["environment_id"],102)
        with self.assertRaises(g.Stop):g.verify_challenge(record,binding,101,CFG["environment_id"],102)
    def test_artifact(self):
        buf=io.BytesIO()
        with zipfile.ZipFile(buf,"w") as z:z.writestr("archive.cms",b"fake")
        raw=buf.getvalue();digest=g.sha(raw)
        build=run()
        m={"total_count":1,"artifacts":[dict(id=12,name=r.NAME,expired=False,size_in_bytes=len(raw),digest="sha256:"+digest,
              workflow_run=dict(id=11,repository_id=1495449950,head_repository_id=1495449950,head_sha=MAIN,head_branch=g.CONTROL_REF))]}
        self.assertEqual(r.metadata(m,build,CFG),(12,digest,len(raw)))
        self.assertEqual(r.ciphertext(raw,digest,len(raw)),b"fake")
        with self.assertRaises(g.Stop):r.ciphertext(raw,"0"*64,len(raw))
        m["artifacts"][0]["workflow_run"]["head_sha"]="0"*40
        with self.assertRaises(g.Stop):r.metadata(m,build,CFG)
    def test_export_options(self):
        opts=e.options("A123456789")
        self.assertEqual(opts["destination"],"export")
        self.assertIs(opts["testFlightInternalTestingOnly"],True)
        self.assertIs(opts["manageAppVersionAndBuildNumber"],False)
class Archive(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup);self.root=Path(self.tmp.name)
        self.arc=self.root/"archive";self.q=self.root/"source";self.q.mkdir()
        (self.q/"index.html").write_bytes(b"synthetic-web");(self.q/"PrivacyInfo.xcprivacy").write_bytes(plistlib.dumps({"test":True}))
        self.addCleanup(patch.stopall);patch.object(h.p,"SPIEL",g.sha(b"synthetic-web")).start()
        app=self.arc/h.p.APP;dsym=self.arc/h.p.DSYM;app.mkdir(parents=True);(dsym/"Resources/DWARF").mkdir(parents=True)
        meta=dict(CFBundleIdentifier=g.TARGET,CFBundleShortVersionString="1.1.0",CFBundleVersion=REQ["build"])
        (self.arc/"Info.plist").write_bytes(plistlib.dumps(dict(SchemeName="Spiel",CreationDate=dt.datetime(2020,1,1),ArchiveVersion=2,
                   ApplicationProperties=dict(meta,ApplicationPath="Applications/Spiel.app",Architectures=["arm64"]))))
        (app/"Info.plist").write_bytes(plistlib.dumps(dict(meta,CFBundleExecutable="Spiel",CFBundlePackageType="APPL",CFBundleDisplayName="Lichtreflex",
                   DTPlatformName="iphoneos",UIDeviceFamily=[1],MinimumOSVersion="17.0",CFBundleSupportedPlatforms=["iPhoneOS"])))
        (dsym/"Info.plist").write_bytes(plistlib.dumps({"CFBundlePackageType":"dSYM"}));(dsym/"Resources/DWARF/Spiel").write_bytes(macho(10))
        for k in ("index.html","PrivacyInfo.xcprivacy"):(app/k).write_bytes((self.q/k).read_bytes())
        (app/"Assets.car").write_bytes(b"BOMStore"+bytes(8));(app/"Spiel").write_bytes(macho(2));(app/"Spiel").chmod(0o700)
        (self.arc/h.check.EXTRA).write_bytes(png())
        self.ctx=dict(controller=MAIN,request_sha=HEAD,request_ref=REF,build_run=11,build_attempt=1)
    def test_exact_reconstruction(self):
        raw=h.pack(self.arc,self.q,REQ,self.ctx)
        h.unpack(raw,self.root/"restored",self.q,REQ,self.ctx)
        self.assertEqual(h.inspect(self.arc,self.q,REQ),h.inspect(self.root/"restored",self.q,REQ))
    def test_wrong_archive(self):
        with self.assertRaises(h.p.Halt):h.pack(self.arc,self.q,dict(REQ,build="202612241701"),self.ctx)
        (self.arc/h.p.APP/"unbekannt").write_bytes(b"x")
        with self.assertRaises(h.p.Halt):h.pack(self.arc,self.q,REQ,self.ctx)
    def test_tamper_and_context(self):
        raw=h.pack(self.arc,self.q,REQ,self.ctx)
        with self.assertRaises(g.Stop):h.unpack(raw[:-1]+bytes([raw[-1]^1]),self.root/"bad",self.q,REQ,self.ctx)
        with self.assertRaises(g.Stop):h.unpack(raw,self.root/"bad",self.q,REQ,dict(self.ctx,build_run=99))
    def test_cms_real_crypto(self):
        key=self.root/"SYNTHETIC.pem";cert=self.root/"SYNTHETIC-cert.pem"
        h.command([g.openssl_path(),"req","-x509","-newkey","rsa:2048","-nodes","-days","1","-subj","/CN=SYNTHETIC-ONLY","-keyout",str(key),"-out",str(cert)])
        raw=h.pack(self.arc,self.q,REQ,self.ctx);cipher=h.crypt(raw,cert);self.assertEqual(h.crypt(cipher,cert,key),raw)
        with self.assertRaises(g.Stop):h.crypt(cipher[:-1]+bytes([cipher[-1]^1]),cert,key)
if __name__=="__main__":unittest.main()
