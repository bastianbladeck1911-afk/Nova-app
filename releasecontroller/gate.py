"""Fixed controller boundary. No live configuration in prepared repo."""
import base64, datetime as dt, hashlib, json, os, re, subprocess, sys
from pathlib import Path

HERE=Path(__file__).resolve().parent
ROOT=HERE.parent
SOURCE="9d4222e743f214fb9afdb87b6eaeffac88526df6"
TREE="1257d5ea5fd95b3827a0125f3edc441de88a3f7f"
OWNER=285071653
REPO="bastianbladeck1911-afk/Nova-app"
SOURCE_REPO="bastianbladeck1911-afk/Nova-app"
TARGET="de.ttsg.beta"
APP="6841322394"
BASE="202612232253"
RULE="lichtreflex-existing-repo-export-only-v3"
BRANCH="lichtreflex-request/"
CONTROL_REF="lichtreflex/release-controller"
DENIED_REF="lichtreflex/probe-denied-once"
WORKFLOW_PATH=".github/workflows/bauen.yml"
DEFAULT_BLOB="19ceb7ca625c3ecf37798db480532b9ab8b476d0"
PARENT="9d4222e743f214fb9afdb87b6eaeffac88526df6"
PARENT_TREE="b2f6baf1e38b4abd131a0d4f2744e8904b28237a"
ENV="lichtreflex-intern"
MAX_META=16384
class Stop(Exception):pass
def require(x):
    if not x:raise Stop("Release-Gate gesperrt")
def sha(x):return hashlib.sha256(x).hexdigest()
def canonical(x):return json.dumps(x,sort_keys=True,separators=(",",":"),ensure_ascii=True).encode("ascii")
def distinct(pairs):
    d=dict(pairs);require(len(d)==len(pairs));return d
def load(raw):
    require(type(raw) is bytes and 0<len(raw)<=MAX_META)
    try:out=json.loads(raw,object_pairs_hook=distinct)
    except Exception:raise Stop("Datenformat gesperrt") from None
    require(type(out) is dict and canonical(out)==raw);return out
def h40(x):return type(x) is str and bool(re.fullmatch("[0-9a-f]{40}",x))
def h64(x):return type(x) is str and bool(re.fullmatch("[0-9a-f]{64}",x))
def positive(x):return type(x) is int and x>0
def read_config(path=HERE/"config.json"):
    cfg=json.loads(path.read_bytes(),object_pairs_hook=distinct)
    require(set(cfg)=={"enabled","schema","repo","repo_id","owner_id","environment","source_repo","source_repo_id","source","game_tree","recipient_sha256","environment_id"})
    require(cfg["enabled"] is True and cfg["schema"]==1 and cfg["repo"]==REPO and cfg["repo_id"]==1495449950
            and cfg["owner_id"]==OWNER and cfg["environment"]==ENV and cfg["source_repo"]==SOURCE_REPO
            and cfg["source_repo_id"]==1495449950 and cfg["source"]==SOURCE and cfg["game_tree"]==TREE
            and h64(cfg["recipient_sha256"]) and positive(cfg["environment_id"]))
    return cfg
def request(raw,ref):
    req=load(raw)
    require(set(req)=={"schema","purpose","source","game_tree","target","build","nonce"})
    require(req["schema"]==1 and req["purpose"]=="export-only" and req["source"]==SOURCE and req["game_tree"]==TREE and req["target"]==TARGET)
    n=req["build"];require(type(n) is str and bool(re.fullmatch("[0-9]{12}",n)) and n>BASE)
    try:dt.datetime.strptime(n,"%Y%m%d%H%M")
    except ValueError:raise Stop("Buildnummer gesperrt") from None
    require(ref==BRANCH+n and h64(req["nonce"]))
    return req
def git(*args,cwd=None):
    try:return subprocess.run(["git",*args],cwd=cwd,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,check=True,timeout=60,env={**os.environ,"GIT_TERMINAL_PROMPT":"0"}).stdout
    except Exception:raise Stop("Git-Herkunft gesperrt") from None
def check_request_git(repo,head,main,ref):
    require(h40(head) and h40(main))
    require(git("rev-list","--parents","-n","1",head,cwd=repo).decode().strip()==head+" "+main)
    require(git("diff","--name-status","--no-renames",main,head,cwd=repo).decode().strip()=="A\trequest.json")
    require(git("ls-tree",head,"request.json",cwd=repo).decode().startswith("100644 blob "))
    require(0<int(git("cat-file","-s",head+":request.json",cwd=repo))<=MAX_META)
    return request(git("show",head+":request.json",cwd=repo),ref)
def owner(v):return type(v) is dict and v.get("id")==OWNER
def dispatch_event(event,cfg,head,ref,attempt):
    # Existing default workflow dispatch schema preserved; never use testflight.
    require(attempt==1 and h40(head) and ref=="refs/heads/"+CONTROL_REF and owner(event.get("sender")))
    require(event.get("ref") in (CONTROL_REF,"refs/heads/"+CONTROL_REF) and event.get("workflow")==WORKFLOW_PATH)
    r=event.get("repository");require(type(r) is dict and r.get("id")==cfg["repo_id"] and r.get("private") is False and r.get("fork") is False)
    inputs=event.get("inputs")
    require(type(inputs) is dict and set(inputs)=={"ziel","pruefnummer","version"} and inputs["ziel"]=="pruefen" and inputs["version"]=="0.3.0")
    n=inputs["pruefnummer"];require(type(n) is str and bool(re.fullmatch("[0-9]{12}",n)) and n>BASE)
    return n

def title(build):
    return "Lichtreflex Export "+build

def check_controller_git(repo,head):
    require(h40(head))
    require(git("rev-list","--parents","-n","1",head,cwd=repo).decode().strip()==head+" "+PARENT)
    require(git("rev-parse",PARENT+"^{tree}",cwd=repo).decode().strip()==PARENT_TREE)
    require(git("rev-parse",head+":spiel",cwd=repo).decode().strip()==TREE)
    changes=git("diff","--name-status","--no-renames",PARENT,head,cwd=repo).decode().splitlines()
    expected={"M\t"+WORKFLOW_PATH}|{"A\treleasecontroller/"+name for name in (
        "README.md","REQUEST-VORLAGE.json","apple.py","archiviconpruefung/pruefen.py","archivprobe/pruefen.py",
        "build.py","config.json","export.py","freigabe.py","gate.py","handoff.py","prepare.py","retrieve.py",
        "tests/test_controller.py","recipient.pem")}
    # Real enabled projection must be one direct parent commit with exactly this list.
    require(len(changes)==len(expected) and set(changes)==expected)
    # Default entry must stay byte-identical; other unrelated main changes do not break this proof.
    require(git("rev-parse","refs/remotes/origin/main:"+WORKFLOW_PATH,cwd=repo).decode().strip()==DEFAULT_BLOB)

def get_request(repo,head,n):
    ref=BRANCH+n
    query=git("ls-remote","--heads","https://github.com/"+REPO+".git","refs/heads/"+ref,cwd=repo).decode().strip()
    parts=query.split("\t");require(len(parts)==2 and h40(parts[0]) and parts[1]=="refs/heads/"+ref)
    req_sha=parts[0]
    git("fetch","-q","--no-tags","--depth=2","https://github.com/"+REPO+".git",req_sha,cwd=repo)
    req=check_request_git(repo,req_sha,head,ref);require(req["build"]==n)
    return req_sha,req

def run_metadata(current,cfg,head,rid,n):
    require(current.get("id")==rid and current.get("head_sha")==head and current.get("head_branch")==CONTROL_REF
        and current.get("run_attempt")==1 and current.get("path")==WORKFLOW_PATH and current.get("event")=="workflow_dispatch"
        and current.get("status")=="in_progress" and owner(current.get("actor")) and owner(current.get("triggering_actor"))
        and current.get("display_title")==title(n))
    for repo in (current.get("repository"),current.get("head_repository")):
        require(type(repo) is dict and repo.get("id")==cfg["repo_id"] and repo.get("private") is False and repo.get("fork") is False)

def unique_dispatch(get,cfg,rid,n):
    # Exact title on immutable protected controller ref. Complete bounded pagination;
    # if the API limits/truncates the list, fail closed. No auto retry.
    import urllib.parse
    seen=set(); matches=[];total=None
    for page in range(1,11):
        data=get("/actions/runs?"+urllib.parse.urlencode({"branch":CONTROL_REF,"event":"workflow_dispatch","per_page":100,"page":page}))
        require(type(data) is dict and type(data.get("total_count")) is int and 0<data["total_count"]<=1000)
        if total is None:total=data["total_count"]
        require(data["total_count"]==total and type(data.get("workflow_runs")) is list)
        for run in data["workflow_runs"]:
            ident=run.get("id");require(positive(ident) and ident not in seen);seen.add(ident)
            require(run.get("head_branch")==CONTROL_REF and run.get("event")=="workflow_dispatch")
            if run.get("path")==WORKFLOW_PATH and run.get("display_title")==title(n):matches.append(ident)
        if len(seen)==total:break
        require(data["workflow_runs"] and len(seen)<total)
    require(len(seen)==total and matches==[rid])

def build_job(jobs,rid,head):
    require(type(jobs.get("jobs")) is list and jobs.get("total_count")==len(jobs["jobs"]) and len(jobs["jobs"])<=10)
    builders=[j for j in jobs["jobs"] if j.get("name")=="Unsigniertes Archiv verifizieren"]
    require(len(builders)==1 and builders[0].get("run_id")==rid and builders[0].get("head_sha")==head and
            builders[0].get("status")=="completed" and builders[0].get("conclusion")=="success")
    for stage in ("Statischen Controller laden","Gerätearchiv vollständig prüfen und verschlüsseln","Nur verschlüsseltes Archiv"):
        m=[s for s in builders[0].get("steps",[]) if s.get("name")==stage]
        require(len(m)==1 and m[0].get("status")=="completed" and m[0].get("conclusion")=="success")

def facts(req):
    # Same confirmed baseline and exact privately matched tester as previous guard.
    return dict(app=APP,bundle=TARGET,source=SOURCE,target=req["build"],version="1.1.0",latest=BASE,
                rows=10,complete=9,failed=["1.0.0/5"],pending=0,unknown=0,allStatuses=True,
                endOfList=True,otherTransfers=0,installed=1,automatic=1,manual=1,external=0,manualBuilds=0)
def challenge(binding,challenge_utc,release_created,environment_id):
    require(type(challenge_utc) is int and type(release_created) is int and positive(environment_id)
            and release_created<=challenge_utc)
    record={"binding":binding,"ownerFacts":facts(binding["request"]),"challengeUTC":challenge_utc,"releaseCreatedUTC":release_created,"environmentId":environment_id}
    code=sha(b"LICHTREFLEX-OWNER-REVIEW-v2\0"+canonical(record))[:24]
    return dict(record,challenge=code)

def review_comment(record):
    # Q0 confirms a real fresh ASC owner UI observation; not an API claim.
    return "EXPORT "+record["challenge"]+" Q0"

def verify_challenge(record,binding,release_created,environment_id,now):
    require(type(record) is dict and set(record)=={"binding","ownerFacts","challengeUTC","releaseCreatedUTC","environmentId","challenge"})
    require(record==challenge(binding,record["challengeUTC"],release_created,environment_id))
    require(type(now) is int and 0<=now-record["challengeUTC"]<=900)
    return dt.datetime.fromtimestamp(record["challengeUTC"],dt.timezone.utc)

def review_history(history,record,owner_id,environment_id):
    """Official GET /actions/runs/{id}/approvals JSON. Never infer from job status.
    Exactly one actual approved review, exact owner, env, challenge.
    API has no review timestamp: freshness anchored to preflight challenge.
    """
    require(type(history) is list and len(history)==1)
    item=history[0]
    require(type(item) is dict and item.get("state")=="approved" and item.get("comment")==review_comment(record))
    user=item.get("user");require(type(user) is dict and type(user.get("id")) is int and user["id"]==owner_id and user.get("type")=="User")
    envs=item.get("environments");require(type(envs) is list and len(envs)==1 and type(envs[0]) is dict)
    require(type(envs[0].get("id")) is int and envs[0]["id"]==environment_id and envs[0].get("name")==ENV)
    return True

def openssl_path():
    for path in (("/usr/bin/openssl",) if sys.platform=="linux" else ("/usr/local/opt/openssl@3/bin/openssl",)):
        if Path(path).is_file():
            r=subprocess.run([path,"version"],capture_output=True,timeout=10)
            if r.returncode==0 and re.match(rb"OpenSSL 3\.",r.stdout):return path
    raise Stop("Vorinstalliertes OpenSSL 3 fehlt")
