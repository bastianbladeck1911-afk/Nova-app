"""Read-only official Actions API; no auth to signed artifact storage."""
import io,json,os,stat,urllib.parse,urllib.request,urllib.error,zipfile
import gate as g
import handoff as h
NAME="lichtreflex-archive-cms"
MAX=h.LIMIT+1024*1024
class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,*args,**kwargs):return None
def api(repo,token):
    g.require(repo==g.REPO and token)
    base="https://api.github.com/repos/"+repo
    op=urllib.request.build_opener(NoRedirect())
    headers={"Authorization":"Bearer "+token,"Accept":"application/vnd.github+json","X-GitHub-Api-Version":"2022-11-28","User-Agent":"lichtreflex-export-only"}
    def get(path):
        g.require(path.startswith("/actions/") and not any(x in path for x in ("..","\n","#")))
        with op.open(urllib.request.Request(base+path,headers=headers),timeout=30) as r:
            g.require(r.status==200);raw=r.read(1024*1024+1);g.require(len(raw)<=1024*1024)
            return json.loads(raw,object_pairs_hook=g.distinct)
    def download(artifact):
        url=base+"/actions/artifacts/"+str(artifact)+"/zip"
        try:
            op.open(urllib.request.Request(url,headers=headers),timeout=30).close()
            raise g.Stop("Artifact-Redirect fehlt")
        except urllib.error.HTTPError as e:
            try:g.require(e.code==302);loc=e.headers.get("Location","")
            finally:e.close()
        u=urllib.parse.urlsplit(loc);host=u.hostname or ""
        g.require(u.scheme=="https" and not u.username and not u.password and u.port in (None,443) and not u.fragment)
        g.require(host.endswith(".blob.core.windows.net") or host.endswith(".actions.githubusercontent.com") or host.endswith(".githubusercontent.com"))
        with op.open(urllib.request.Request(loc,headers={"User-Agent":"lichtreflex-export-only"}),timeout=60) as r:
            g.require(r.status==200);raw=r.read(MAX+1);g.require(len(raw)<=MAX)
            return raw
    return get,download
def metadata(m,build,cfg):
    g.require(type(m) is dict and m.get("total_count")==1 and type(m.get("artifacts")) is list and len(m["artifacts"])==1)
    item=m["artifacts"][0]
    g.require(g.positive(item.get("id")) and item.get("name")==NAME and item.get("expired") is False
              and g.positive(item.get("size_in_bytes")) and item["size_in_bytes"]<=MAX)
    digest=item.get("digest");g.require(type(digest) is str and digest.startswith("sha256:") and g.h64(digest[7:]))
    r=item.get("workflow_run");g.require(type(r) is dict and r.get("id")==build["id"] and
      r.get("repository_id")==cfg["repo_id"] and r.get("head_repository_id")==cfg["repo_id"] and
      r.get("head_sha")==build["head_sha"] and r.get("head_branch")==build["head_branch"])
    return item["id"],digest[7:],item["size_in_bytes"]
def ciphertext(raw,digest,size):
    g.require(len(raw)==size and 0<len(raw)<=MAX and g.sha(raw)==digest)
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        infos=z.infolist();g.require(len(infos)==1)
        i=infos[0];mode=i.external_attr>>16
        g.require(i.filename=="archive.cms" and stat.S_IFMT(mode) in (0,stat.S_IFREG) and not i.is_dir()
                  and not i.flag_bits&1 and i.compress_type in (zipfile.ZIP_STORED,zipfile.ZIP_DEFLATED)
                  and 0<i.file_size<=h.LIMIT and i.compress_size<=MAX)
        with z.open(i) as s: cipher=s.read(h.LIMIT+1)
        g.require(len(cipher)==i.file_size)
        return cipher
