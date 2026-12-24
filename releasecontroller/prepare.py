"""Dedicated protected release-ref only. Repeated independently; no Apple access."""
import datetime as dt,json,os,sys,time,urllib.parse
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import gate as g
import retrieve as r
def release_created(run):
    v=dt.datetime.fromisoformat(run["created_at"].replace("Z","+00:00"))
    g.require(v.tzinfo is not None);return int(v.timestamp())
def main():
    try:
        cfg=g.read_config()
        main=os.environ["GITHUB_SHA"];attempt=int(os.environ["GITHUB_RUN_ATTEMPT"]);rid=int(os.environ["GITHUB_RUN_ID"])
        g.require(os.environ["GITHUB_EVENT_NAME"]=="workflow_dispatch" and os.environ["GITHUB_REF"]=="refs/heads/"+g.CONTROL_REF
                  and os.environ.get("GITHUB_REF_PROTECTED")=="true" and int(os.environ["GITHUB_REPOSITORY_ID"])==cfg["repo_id"]
                  and int(os.environ["GITHUB_ACTOR_ID"])==g.OWNER and attempt==1 and g.positive(rid))
        event=json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_bytes())
        n=g.dispatch_event(event,cfg,main,os.environ["GITHUB_REF"],attempt)
        get,download=r.api(cfg["repo"],os.environ.pop("GH_TOKEN"))
        current=get("/actions/runs/"+str(rid))
        g.run_metadata(current,cfg,main,rid,n)
        g.unique_dispatch(get,cfg,rid,n)
        created=release_created(current)
        repo=Path.cwd()
        g.check_controller_git(repo,main)
        request_sha,req=g.get_request(repo,main,n)
        context={"controller":main,"request_sha":request_sha,"request_ref":g.BRANCH+n,"build_run":rid,"build_attempt":1}
        # Actual successful build job in this same first-attempt dispatch, not a mere input.
        jobs=get("/actions/runs/"+str(rid)+"/jobs?filter=latest&per_page=100")
        g.build_job(jobs,rid,main)
        # Bind the actual successful producer to the unchanged public request BEFORE review.
        g.require(os.environ["BUILT_REQUEST_SHA"]==request_sha and
                  os.environ["BUILT_REQUEST_HASH"]==g.sha(g.canonical(req)))
        build=dict(id=rid,head_sha=main,head_branch=g.CONTROL_REF)
        item,digest,size=r.metadata(get("/actions/runs/"+str(rid)+"/artifacts?per_page=2"),build,cfg)
        g.require(os.environ["BUILT_ARTIFACT_ID"]==str(item) and
                  os.environ["BUILT_ARTIFACT_DIGEST"].removeprefix("sha256:")==digest)
        single=get("/actions/artifacts/"+str(item))
        g.require(r.metadata({"total_count":1,"artifacts":[single]},build,cfg)==(item,digest,size))
        cipher=r.ciphertext(download(item),digest,size)
        g.require(os.environ["BUILT_CIPHER_HASH"]==g.sha(cipher))
        binding=dict(rule=g.RULE,repo_id=cfg["repo_id"],context=context,request=req,artifact_id=item,zip_sha256=digest,cipher_sha256=g.sha(cipher),release_run=rid,release_attempt=1)
        mode,dest=sys.argv[1:]
        if mode=="validate":
            # Never unlock a run that is already stale or already reviewed.
            g.require(get("/actions/runs/"+str(rid)+"/approvals")==[])
            record=g.challenge(binding,int(time.time()),created,cfg["environment_id"])
            with open(os.environ["GITHUB_OUTPUT"],"a") as out:
                out.write("review_record="+g.canonical(record).decode()+"\n")
            # All details here are public technical references, no private ASC identity.
            with open(os.environ["GITHUB_STEP_SUMMARY"],"a") as out:
                out.write("# Lichtreflex: nur lokaler Export, kein Upload\n\n")
                out.write("**Build:** "+req["build"]+" · **Ziel:** de.ttsg.beta\n\n")
                out.write("Prüfe jetzt in App Store Connect die vollständige Uploadliste dieser App: ")
                out.write("genau 10 Zeilen bis Listenende, 9 abgeschlossen, eine ältere fehlgeschlagene 1.0.0/5, ")
                out.write("neuester verarbeiteter Build "+g.BASE+", keine laufenden/ungeklärten oder zusätzlichen Übertragungen. ")
                out.write("Zwei bestehende interne Gruppen (eine automatisch, eine manuell ohne Builds), nur du als aktiver Tester, keine externen.\n\n")
                out.write("Nur wenn keine laufende/unbekannte Übertragung vorhanden ist: **Review deployments** öffnen, ")
                out.write("lichtreflex-intern auswählen und folgenden Kommentar kopieren. Dann persönlich **Approve and deploy**.\n\n")
                out.write("    "+g.review_comment(record)+"\n\n")
                out.write("Die Freigabe gilt höchstens 15 Minuten ab dieser Vorprüfung. Sie lädt nichts hoch.\n\n")
                out.write("<details><summary>Exakte geprüfte Herkunft</summary>\n\n")
                out.write("- Quelle: "+req["source"]+"\n- Spielbaum: "+req["game_tree"]+"\n")
                out.write("- Build-Lauf: "+str(context["build_run"])+" · Export-Lauf: "+str(rid)+" · Versuch 1\n")
                out.write("- Artefakt-ID: "+str(item)+"\n- ZIP-Digest: "+digest+"\n- CMS-Digest: "+binding["cipher_sha256"]+"\n")
                out.write("- Controller: "+main+"\n\n</details>\n")
            print("Herkunft und Artefakt bestätigt; warte auf persönliche Environment-Freigabe")
        elif mode=="review":
            record=g.load(os.environ.pop("EXPECTED_REVIEW_RECORD").encode("ascii"))
            g.verify_challenge(record,binding,created,cfg["environment_id"],int(time.time()))
            history=get("/actions/runs/"+str(rid)+"/approvals")
            g.review_history(history,record,g.OWNER,cfg["environment_id"])
            out=Path(dest);g.require(not out.exists());out.mkdir(mode=0o700)
            (out/"archive.cms").write_bytes(cipher);(out/"review.json").write_bytes(g.canonical(record))
            print("Echte GitHub Environment Review geprüft · exakter Owner, Run, Artefakt und Challenge")
        else:raise g.Stop("Freigabemodus gesperrt")
        return 0
    except Exception:
        print("Export-Vorprüfung gesperrt: Herkunft, Frist, Artefakt oder Freigabevermerk");return 1
if __name__=="__main__":sys.exit(main())
