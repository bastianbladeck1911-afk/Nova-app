"""Read-only Actions token used only for official artifact metadata/download."""
import json
import os
from pathlib import Path
import sys
import urllib.parse
import urllib.request
import urllib.error
sys.path.insert(0,str(Path(__file__).resolve().parent))
import transport as t

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,*args,**kwargs): return None
def get(opener,url,headers,limit):
    with opener.open(urllib.request.Request(url,headers=headers),timeout=30) as r:
        t.require(r.status==200)
        data=r.read(limit+1);t.require(len(data)<=limit)
        return data
def redirect(opener,url,headers):
    try:
        opener.open(urllib.request.Request(url,headers=headers),timeout=30).close()
    except urllib.error.HTTPError as e:
        try:
            t.require(e.code==302);loc=e.headers.get("Location","")
        finally:e.close()
        u=urllib.parse.urlsplit(loc);host=u.hostname or ""
        t.require(u.scheme=="https" and not u.username and not u.password and u.port in (None,443) and not u.fragment)
        t.require(host.endswith(".blob.core.windows.net") or host.endswith(".actions.githubusercontent.com") or host.endswith(".githubusercontent.com"))
        return loc
    raise t.Stop("TEST ONLY · Weiterleitung gesperrt")
def main():
    try:
        dest=Path(sys.argv[1]);c=t.context();artifact=t.ident(os.environ["EXPECTED_ARTIFACT_ID"])
        digest=t.expected_digest(os.environ["EXPECTED_DIGEST"])
        # Fixed public repository path; no credentials outside this step.
        t.require(os.environ["GITHUB_REPOSITORY"]=="bastianbladeck1911-afk/Nova-app")
        api="https://api.github.com/repos/bastianbladeck1911-afk/Nova-app/actions/artifacts/"+str(artifact)
        token=os.environ["GH_TOKEN"]
        t.require(bool(token))
        head={"Authorization":"Bearer "+token,"Accept":"application/vnd.github+json","X-GitHub-Api-Version":"2022-11-28","User-Agent":"synthetic-handoff-test"}
        op=urllib.request.build_opener(NoRedirect())
        m=json.loads(get(op,api,head,t.MAX_FILE));t.validate_metadata(m,artifact,digest,c)
        loc=redirect(op,api+"/zip",head)
        # No auth header at redirected storage host. No signed URL output.
        raw=get(op,loc,{"User-Agent":"synthetic-handoff-test"},t.MAX_ZIP)
        t.require(len(raw)==m["size_in_bytes"])
        t.bounded_zip(raw,digest)
        with dest.open("xb") as f:f.write(raw)
        print("TEST ONLY · unveränderliche Artefakt-ID, Run, Quell-SHA und tatsächlicher ZIP-SHA256 bestätigt")
        return 0
    except Exception:
        print("TEST ONLY · Artefaktabruf gesperrt")
        return 1
if __name__=="__main__":sys.exit(main())
