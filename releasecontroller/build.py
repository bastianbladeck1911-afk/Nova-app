"""Unprivileged only: exact public source, unsigned archive, encrypted payload."""
import json,os,sys,subprocess,tempfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import gate as g
import handoff as h
def source(dest,only_data=False):
    dest.mkdir(mode=0o700)
    g.git("init","-q",cwd=dest)
    g.git("fetch","-q","--no-tags","--depth=1","https://github.com/"+g.SOURCE_REPO+".git",g.SOURCE,cwd=dest)
    g.require(g.git("rev-parse","FETCH_HEAD",cwd=dest).decode().strip()==g.SOURCE)
    g.require(g.git("rev-parse","FETCH_HEAD:spiel",cwd=dest).decode().strip()==g.TREE)
    paths=["spiel/Quellen/index.html","spiel/Quellen/PrivacyInfo.xcprivacy"] if only_data else ["spiel"]
    g.git("restore","--source=FETCH_HEAD","--staged","--worktree","--",*paths,cwd=dest)
    return dest/"spiel"
def build(req,config,context,out):
    g.require(sys.platform=="darwin" and os.environ.get("GITHUB_JOB")=="build" and os.environ.get("RUNNER_ARCH")=="X64")
    cert=g.HERE/"recipient.pem";g.require(g.sha(cert.read_bytes())==config["recipient_sha256"])
    g.require(subprocess.check_output(["/usr/bin/xcodebuild","-version"],text=True).strip()=="Xcode 26.3\nBuild version 17C529")
    with tempfile.TemporaryDirectory(prefix="lichtreflex-build-") as tmp:
        tmp=Path(tmp);spiel=source(tmp/"source")
        h.command([sys.executable,"-B",str(spiel/"Tests/regeln.py")],120)
        gen=tmp/"gen.zip"
        h.command(["/usr/bin/curl","--proto","=https","--proto-redir","=https","-fsSL","-o",str(gen),
                   "https://github.com/yonaskolb/XcodeGen/releases/download/2.49.0/xcodegen.zip"])
        g.require(g.sha(gen.read_bytes())=="ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53")
        h.command(["/usr/bin/unzip","-q",str(gen),"-d",str(tmp)])
        r=subprocess.run([str(tmp/"xcodegen/bin/xcodegen"),"generate"],cwd=spiel,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=60);g.require(r.returncode==0)
        g.require(b"PBXShellScriptBuildPhase" not in (spiel/"Spiel.xcodeproj/project.pbxproj").read_bytes())
        archive=tmp/"Spiel.xcarchive"
        args=["/usr/bin/xcodebuild","archive","-project","Spiel.xcodeproj","-scheme","Spiel","-configuration","Release",
              "-sdk","iphoneos","-destination","generic/platform=iOS","-archivePath",str(archive),
              "-derivedDataPath",str(tmp/"Derived"),"-disableAutomaticPackageResolution","CODE_SIGNING_ALLOWED=NO",
              "CODE_SIGNING_REQUIRED=NO","CODE_SIGN_IDENTITY=","AD_HOC_CODE_SIGNING_ALLOWED=NO","DEVELOPMENT_TEAM=",
              "PROVISIONING_PROFILE_SPECIFIER=","ARCHS=arm64","ONLY_ACTIVE_ARCH=NO","DEBUG_INFORMATION_FORMAT=dwarf-with-dsym",
              "MARKETING_VERSION=1.1.0","CURRENT_PROJECT_VERSION="+req["build"]]
        r=subprocess.run(args,cwd=spiel,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=1200);g.require(r.returncode==0)
        raw=h.pack(archive,spiel/"Quellen",req,context)
        cipher=h.crypt(raw,cert)
        g.require(not out.exists());out.mkdir(mode=0o700)
        (out/"archive.cms").write_bytes(cipher)
        print("Unsigniertes Archiv vollständig geprüft und ausschließlich verschlüsselt bereit",flush=True)
def main():
    try:
        config=g.read_config()
        head=os.environ["GITHUB_SHA"];ref=os.environ["GITHUB_REF"]
        repo=Path.cwd()
        event=json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_bytes())
        n=g.dispatch_event(event,config,head,ref,int(os.environ["GITHUB_RUN_ATTEMPT"]))
        g.require(os.environ["GITHUB_EVENT_NAME"]=="workflow_dispatch" and os.environ.get("GITHUB_REF_PROTECTED")=="true"
                  and int(os.environ["GITHUB_ACTOR_ID"])==g.OWNER and int(os.environ["GITHUB_REPOSITORY_ID"])==config["repo_id"])
        g.check_controller_git(repo,head)
        request_sha,req=g.get_request(repo,head,n)
        context={"controller":head,"request_sha":request_sha,"request_ref":g.BRANCH+n,"build_run":int(os.environ["GITHUB_RUN_ID"]),"build_attempt":1}
        dest=Path(sys.argv[1])
        build(req,config,context,dest)
        with open(os.environ["GITHUB_OUTPUT"],"a") as out:
            out.write("request_sha="+request_sha+"\n")
            out.write("request_hash="+g.sha(g.canonical(req))+"\n")
            out.write("cipher_hash="+g.sha((dest/"archive.cms").read_bytes())+"\n")
        return 0
    except Exception:
        print("Unsignierter Bau gesperrt: Herkunft, Archiv oder Werkzeug",flush=True);return 1
if __name__=="__main__":sys.exit(main())
