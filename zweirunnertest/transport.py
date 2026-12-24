"""TEST ONLY. Fixed synthetic bytes; no archive input, no deployment."""
import base64
import hashlib
import io
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile
import zipfile

FIXTURE=b"LIGHTREFLEX-SYNTHETIC-TRANSPORT-ONLY-v1\n" + bytes(range(32))
NAME="lichtreflex-synthetic-cms-only-v1"
BRANCH="pruefung/lichtreflex-zweirunner-test-2412"
REPO_ID=1495449950
MAX_FILE=64*1024
MAX_ZIP=160*1024
KEYS={"payload.cms","synthetic-context.json"}
TEST="SYNTHETIC-NONSECRET-EPHEMERAL-NEVER-REUSE"
class Stop(Exception): pass
def require(x):
    if not x: raise Stop("TEST ONLY · Transport gesperrt")
def sha(x): return hashlib.sha256(x).hexdigest()
def canonical(x): return json.dumps(x,sort_keys=True,separators=(",",":"),ensure_ascii=True).encode("ascii")
def parse(raw):
    require(len(raw)<=MAX_FILE)
    try: value=json.loads(raw)
    except Exception: raise Stop("TEST ONLY · Metadaten gesperrt") from None
    require(type(value) is dict and canonical(value)==raw)
    return value
def hex64(s): return type(s) is str and bool(re.fullmatch("[0-9a-f]{64}",s))
def hex40(s): return type(s) is str and bool(re.fullmatch("[0-9a-f]{40}",s))
def ident(s): require(type(s) is str and bool(re.fullmatch("[1-9][0-9]{0,20}",s)));return int(s)
def context():
    c=dict(repo_id=ident(os.environ["GITHUB_REPOSITORY_ID"]),run_id=ident(os.environ["GITHUB_RUN_ID"]),
           attempt=ident(os.environ["GITHUB_RUN_ATTEMPT"]),source=os.environ["GITHUB_SHA"],branch=os.environ["GITHUB_REF"])
    require(c["repo_id"]==REPO_ID and c["attempt"]==1 and hex40(c["source"]) and c["branch"]=="refs/heads/"+BRANCH)
    return c
def openssl_path():
    # No installation, no arbitrary environment-provided executable.
    paths=("/usr/bin/openssl",) if sys.platform=="linux" else ("/usr/local/opt/openssl@3/bin/openssl","/usr/local/opt/openssl@4/bin/openssl")
    for path in paths:
        if not Path(path).is_file(): continue
        r=subprocess.run([path,"version"],capture_output=True,timeout=10)
        m=re.match(rb"OpenSSL ([34])\.",r.stdout)
        if r.returncode==0 and m:
            print("TEST ONLY · preinstalled OpenSSL major",m.group(1).decode(),flush=True)
            return path
    raise Stop("TEST ONLY · benötigtes vorinstalliertes OpenSSL fehlt")
def run(path,args,out=None):
    r=subprocess.run([path]+args,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=30)
    require(r.returncode==0)
    if out is not None: require(out.is_file() and 0<out.stat().st_size<=MAX_FILE)
def enc(path,src,cert,out):
    run(path,["cms","-encrypt","-aes-256-gcm","-binary","-in",str(src),"-out",str(out),"-outform","DER",
              "-recip",str(cert),"-keyopt","rsa_padding_mode:oaep","-keyopt","rsa_oaep_md:sha256"],out)
def dec(path,src,cert,key,out):
    run(path,["cms","-decrypt","-binary","-inform","DER","-in",str(src),"-out",str(out),"-recip",str(cert),"-inkey",str(key)],out)
def produce(out,c,path):
    require(out.parent.is_dir() and not out.exists())
    out.mkdir(mode=0o700)
    with tempfile.TemporaryDirectory(prefix="synthetic-cms-") as t:
        temp=Path(t); key=temp/"synthetic-nonsecret.pem"; cert=temp/"synthetic-cert.pem"; src=temp/"fixture"
        src.write_bytes(FIXTURE)
        run(path,["req","-x509","-newkey","rsa:2048","-nodes","-days","1","-subj","/CN=SYNTHETIC-NONSECRET-NEVER-REUSE",
                  "-keyout",str(key),"-out",str(cert)])
        target=out/"payload.cms"; enc(path,src,cert,target)
        # This ephemeral TEST key is intentionally public for this two-runner
        # transport-only proof. It must NEVER protect real data or be reused.
        manifest=dict(test=TEST,context=c,payload_sha256=sha(target.read_bytes()),fixture_sha256=sha(FIXTURE),
                      SYNTHETIC_NONSECRET_KEY_PEM_BASE64=base64.b64encode(key.read_bytes()).decode(),
                      synthetic_certificate_pem_base64=base64.b64encode(cert.read_bytes()).decode())
        (out/"synthetic-context.json").write_bytes(canonical(manifest))
    require({x.name for x in out.iterdir()}==KEYS and all(0<x.stat().st_size<=MAX_FILE for x in out.iterdir()))
def expected_digest(s):
    s=s.removeprefix("sha256:");require(hex64(s));return s
def bounded_zip(raw,digest):
    require(0<len(raw)<=MAX_ZIP and sha(raw)==digest)
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        infos=z.infolist();require(len(infos)==2 and {i.filename for i in infos}==KEYS)
        result={}
        for i in infos:
            mode=(i.external_attr>>16)&0xffff
            require(stat.S_IFMT(mode) in (0,stat.S_IFREG) and not i.is_dir() and not i.flag_bits&1)
            require(i.compress_type in (zipfile.ZIP_STORED,zipfile.ZIP_DEFLATED) and 0<i.file_size<=MAX_FILE and i.compress_size<=MAX_FILE)
            with z.open(i) as h: data=h.read(MAX_FILE+1)
            require(len(data)==i.file_size)
            result[i.filename]=data
        return result
def validate_metadata(m,artifact,digest,c):
    require(type(m) is dict and type(m.get("id")) is int and m["id"]==artifact)
    require(m.get("name")==NAME and m.get("expired") is False and expected_digest(m["digest"])==digest)
    require(type(m.get("size_in_bytes")) is int and 0<m["size_in_bytes"]<=MAX_ZIP)
    r=m.get("workflow_run");require(type(r) is dict and r.get("id")==c["run_id"] and
        r.get("repository_id")==c["repo_id"] and r.get("head_repository_id")==c["repo_id"] and
        r.get("head_sha")==c["source"] and r.get("head_branch")==BRANCH)
def consume(files,c,path):
    require(set(files)==KEYS)
    cipher=files["payload.cms"]; m=parse(files["synthetic-context.json"])
    require(set(m)=={"test","context","payload_sha256","fixture_sha256","SYNTHETIC_NONSECRET_KEY_PEM_BASE64","synthetic_certificate_pem_base64"})
    require(m["test"]==TEST and m["context"]==c and m["payload_sha256"]==sha(cipher) and m["fixture_sha256"]==sha(FIXTURE))
    with tempfile.TemporaryDirectory(prefix="synthetic-cms-check-") as t:
        temp=Path(t);key=temp/"synthetic-nonsecret.pem";cert=temp/"synthetic-cert.pem";i=temp/"fixture.cms";o=temp/"fixture";again=temp/"again.cms";roundtrip=temp/"roundtrip"
        for label,f in (("SYNTHETIC_NONSECRET_KEY_PEM_BASE64",key),("synthetic_certificate_pem_base64",cert)):
            data=base64.b64decode(m[label],validate=True)
            require(0<len(data)<=8192);f.write_bytes(data)
        i.write_bytes(cipher)
        dec(path,i,cert,key,o);require(o.read_bytes()==FIXTURE)
        # Actual Mac native encryption as well as decryption.
        enc(path,o,cert,again);dec(path,again,cert,key,roundtrip);require(roundtrip.read_bytes()==FIXTURE)
        # Authenticated ciphertext must fail if a bit changes.
        bad=temp/"tampered.cms";bad.write_bytes(cipher[:-1]+bytes([cipher[-1]^1]));rejected=False
        try: dec(path,bad,cert,key,temp/"tampered-output")
        except Stop: rejected=True
        require(rejected)
def main():
    try:
        mode,dest=sys.argv[1:]
        path=openssl_path();c=context()
        if mode=="produce":
            produce(Path(dest),c,path)
            print("TEST ONLY · künstliche CMS-Datei und deklarierter öffentlicher Einmalschlüssel erstellt")
        elif mode=="consume":
            digest=expected_digest(os.environ["EXPECTED_DIGEST"])
            files=bounded_zip(Path(dest).read_bytes(),digest);consume(files,c,path)
            print("TEST ONLY · anderer Runner: exakter ZIP-Digest, CMS entschlüsselt, nativ neu verschlüsselt, Manipulation abgewiesen")
        else: raise Stop("TEST ONLY · Modus gesperrt")
    except Exception:
        print("TEST ONLY · Kryptotransport gestoppt")
        return 1
    return 0
if __name__=="__main__":sys.exit(main())
