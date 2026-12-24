"""Protected export-only. No upload command, no artifact of signed output."""
import base64,datetime as dt,json,os,plistlib,stat,subprocess,sys,tempfile,time,zipfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import gate as g
import handoff as h
import apple as a
import freigabe as f
import build
def options(team):
    g.require(bool(g.re.fullmatch("[A-Z0-9]{10}",team)))
    return dict(method="app-store-connect",destination="export",teamID=team,signingStyle="automatic",
                testFlightInternalTestingOnly=True,manageAppVersionAndBuildNumber=False,uploadSymbols=False)
def check_ipa(ipa,where,req,team,quellen):
    """Fixed signed payload; no executable invocation, only codesign verification."""
    allowed={k.removeprefix(h.p.APP):n for k,n in h.ALLOWED.items() if k.startswith(h.p.APP)}
    allowed.update({"_CodeSignature/CodeResources":2*h.p.MB,"embedded.mobileprovision":2*h.p.MB})
    required={k.removeprefix(h.p.APP) for k in h.REQUIRED if k.startswith(h.p.APP)}
    required|={"_CodeSignature/CodeResources","embedded.mobileprovision"}
    prefix="Payload/Spiel.app/"
    dirs={"Payload","Payload/Spiel.app"}|{str(Path(prefix+k).parent) for k in allowed}
    data={}
    g.require(0<ipa.stat().st_size<=h.LIMIT)
    where.mkdir(mode=0o700)
    with zipfile.ZipFile(ipa) as z:
        infos=z.infolist();g.require(len(infos)<=64)
        for i in infos:
            mode=i.external_attr>>16
            name=i.filename
            g.require(not i.flag_bits&1 and i.compress_type in (zipfile.ZIP_STORED,zipfile.ZIP_DEFLATED))
            if i.is_dir():
                g.require(name.rstrip("/") in dirs and stat.S_IFMT(mode) in (0,stat.S_IFDIR));continue
            g.require(name.startswith(prefix) and stat.S_IFMT(mode) in (0,stat.S_IFREG))
            rel=name[len(prefix):];g.require(rel in allowed and rel not in data and 0<i.file_size<=allowed[rel] and i.compress_size<=allowed[rel])
            with z.open(i) as stream:b=stream.read(allowed[rel]+1)
            g.require(len(b)==i.file_size);data[rel]=b
        g.require(required<=data.keys())
    info=plistlib.loads(data["Info.plist"])
    g.require(info["CFBundleIdentifier"]==g.TARGET and info["CFBundleVersion"]==req["build"] and info["CFBundleShortVersionString"]=="1.1.0"
              and info["CFBundleExecutable"]=="Spiel" and info["CFBundleDisplayName"]=="Lichtreflex")
    g.require(data["index.html"]==(quellen/"index.html").read_bytes() and
              plistlib.loads(data["PrivacyInfo.xcprivacy"])==plistlib.loads((quellen/"PrivacyInfo.xcprivacy").read_bytes()))
    profile=a.profile(base64.b64encode(data["embedded.mobileprovision"]).decode())
    e=profile["Entitlements"]
    g.require(profile["TeamIdentifier"]==[team] and e["com.apple.developer.team-identifier"]==team and
              len(profile["ApplicationIdentifierPrefix"])==1 and
              e["application-identifier"]==profile["ApplicationIdentifierPrefix"][0]+"."+g.TARGET and e.get("get-task-allow") is False
              and profile["ExpirationDate"]>dt.datetime.now(dt.timezone.utc).replace(tzinfo=None))
    app=where/"Spiel.app";app.mkdir(mode=0o700)
    for k,b in data.items():
        dest=app/k;dest.parent.mkdir(mode=0o700,parents=True,exist_ok=True)
        fd=os.open(dest,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o700 if k=="Spiel" else 0o600)
        with os.fdopen(fd,"wb") as stream:stream.write(b)
    h.command(["/usr/bin/codesign","--verify","--strict",str(app)])
    detail=subprocess.run(["/usr/bin/codesign","-d","--verbose=4",str(app)],stdin=subprocess.DEVNULL,
          stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=30,check=True).stdout
    g.require(("TeamIdentifier="+team).encode() in detail.splitlines())
    ent=subprocess.run(["/usr/bin/codesign","-d","--entitlements",":-",str(app)],stdin=subprocess.DEVNULL,
         stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=30,check=True).stdout
    signed=plistlib.loads(ent)
    g.require(signed["application-identifier"]==e["application-identifier"] and
              signed["com.apple.developer.team-identifier"]==team and signed.get("get-task-allow") is False)
def main():
    stage="Schutzgrenze"
    try:
        cfg=g.read_config()
        g.require(sys.platform=="darwin" and os.environ["GITHUB_JOB"]=="export" and os.environ.get("GITHUB_REF_PROTECTED")=="true"
                  and os.environ["GITHUB_REF"]=="refs/heads/"+g.CONTROL_REF and os.environ["GITHUB_EVENT_NAME"]=="workflow_dispatch"
                  and os.environ["GITHUB_RUN_ATTEMPT"]=="1" and int(os.environ["GITHUB_REPOSITORY_ID"])==cfg["repo_id"]
                  and int(os.environ["GITHUB_ACTOR_ID"])==g.OWNER and os.environ.get("RUNNER_DEBUG")!="1")
        # Pop all secrets before any subprocess; only private file passed to Xcode.
        vals={k:os.environ.pop(k) for k in ("ASC_TEAM_ID","ASC_KEY_ID","ASC_ISSUER_ID","ASC_PRIVATE_KEY","ASC_EXPECTED_TESTER","HANDOFF_DECRYPT_KEY")}
        g.require(all(vals.values()))
        stage="Owner-Review"
        folder=Path(sys.argv[1]);record=g.load((folder/"review.json").read_bytes());binding=record["binding"];req=binding["request"]
        g.require(binding["rule"]==g.RULE and binding["repo_id"]==cfg["repo_id"] and binding["release_run"]==int(os.environ["GITHUB_RUN_ID"])
                  and binding["release_attempt"]==1 and binding["context"]["controller"]==os.environ["GITHUB_SHA"])
        g.request(g.canonical(req),binding["context"]["request_ref"])
        cipher=(folder/"archive.cms").read_bytes();g.require(g.sha(cipher)==binding["cipher_sha256"])
        def fresh():
            return g.verify_challenge(record,binding,record["releaseCreatedUTC"],cfg["environment_id"],int(time.time()))
        when=fresh()
        cert=g.HERE/"recipient.pem";g.require(g.sha(cert.read_bytes())==cfg["recipient_sha256"])
        os.umask(0o077)
        with tempfile.TemporaryDirectory(prefix="lichtreflex-private-export-") as work:
            work=Path(work);key=work/"decrypt.pem";key.write_text(vals.pop("HANDOFF_DECRYPT_KEY"))
            stage="Archivherkunft"
            quellen=build.source(work/"source",only_data=True)/"Quellen"
            archive=work/"Spiel.xcarchive"
            clear=h.crypt(cipher,cert,key);key.unlink()
            h.unpack(clear,archive,quellen,req,binding["context"]);del clear
            print("Vertrauliches Archiv vollständig unverändert restauriert und strikt geprüft")
            stage="Apple-Zielprüfung"
            team,kid,issuer,p8,expected=(vals.pop(k) for k in ("ASC_TEAM_ID","ASC_KEY_ID","ASC_ISSUER_ID","ASC_PRIVATE_KEY","ASC_EXPECTED_TESTER"))
            g.require(not vals)
            a.TARGET=req["build"];a.OPENSSL=g.openssl_path();f.FACTS=g.facts(req)
            get=a.transport(a.make_signer(p8,kid,issuer));history=[]
            def allowed():
                fresh();g.require(f.verify(get,team,expected,when,history)==req["build"])
            allowed()
            stage="Xcode-Optionen"
            g.require(subprocess.check_output(["/usr/bin/xcodebuild","-version"],text=True).strip()=="Xcode 26.3\nBuild version 17C529")
            helptext=subprocess.run(["/usr/bin/xcodebuild","-help"],stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=30).stdout
            g.require(all(x in helptext for x in (b"testFlightInternalTestingOnly",b"manageAppVersionAndBuildNumber",b"app-store-connect",b"-authenticationKeyPath")))
            opts=work/"Export.plist";opts.write_bytes(plistlib.dumps(options(team)))
            # Same ad-hoc preparation as earlier successful path, only now inside protected job.
            stage="Ad-hoc-Vorbereitung";app=archive/"Products/Applications/Spiel.app"
            h.command(["/usr/bin/codesign","--force","--sign","-","--timestamp=none",str(app)])
            h.command(["/usr/bin/codesign","--verify","--strict",str(app)])
            g.require((app/"index.html").read_bytes()==(quellen/"index.html").read_bytes())
            keypath=work/"apple.p8";keypath.write_text(p8);del p8
            allowed()
            g.require(plistlib.loads(opts.read_bytes())==options(team))
            stage="Lokaler Export ohne Upload"
            result=work/"Ausgabe"
            h.command(["/usr/bin/xcodebuild","-exportArchive","-archivePath",str(archive),"-exportPath",str(result),
                       "-exportOptionsPlist",str(opts),"-allowProvisioningUpdates","-authenticationKeyPath",str(keypath),
                       "-authenticationKeyID",kid,"-authenticationKeyIssuerID",issuer],1200)
            keypath.unlink()
            stage="Signierte Ausgabe prüfen"
            ipas=list(result.glob("*.ipa"));g.require(len(ipas)==1)
            check_ipa(ipas[0],work/"check",req,team,quellen)
            print("Export-only bestanden: signiertes Spiel lokal, kein Upload, kein Artefakt")
        return 0
    except Exception:
        # Fixed stage and old guard fixed labels only, no Apple values or raw exceptions.
        print("Export-only gestoppt ·",stage)
        return 1
if __name__=="__main__":sys.exit(main())
