"""Encrypted exact archive handoff; no upload, no untrusted extraction."""
import hashlib, json, os, stat, struct, subprocess, tempfile
from pathlib import Path
import importlib.util
import gate as g
spec=importlib.util.spec_from_file_location("iconcheck",Path(__file__).resolve().parent/"archiviconpruefung/pruefen.py")
check=importlib.util.module_from_spec(spec);spec.loader.exec_module(check)
p=check.p
LIMIT=180*p.MB
ALLOWED={**p.ERLAUBT,check.EXTRA:check.MAX}
REQUIRED=set(p.PFLICHT)|{check.EXTRA}
def inspect(root,quellen,req):
    p.BUILD=req["build"]
    return check.pruefen(root,quellen)
def pack(root,quellen,req,context):
    digest=inspect(root,quellen,req)
    old=p.ERLAUBT;p.ERLAUBT=ALLOWED
    try:data=p.inhalt(root)
    finally:p.ERLAUBT=old
    g.require(REQUIRED<=data.keys()<=ALLOWED.keys())
    g.require(hashlib.sha256(b"".join(k.encode()+b"\0"+hashlib.sha256(data[k]).digest() for k in sorted(data))).digest()==digest)
    rows=[dict(name=k,size=len(data[k]),sha256=g.sha(data[k])) for k in sorted(data)]
    payload=b"".join(data[k] for k in sorted(data))
    manifest=g.canonical(dict(context=context,request=req,files=rows,payload_sha256=g.sha(payload),archive_sha256=digest.hex()))
    g.require(len(manifest)<=g.MAX_META and len(payload)<=160*p.MB)
    return struct.pack(">I",len(manifest))+manifest+payload
def unpack(raw,output,quellen,req,context):
    g.require(type(raw) is bytes and 4<=len(raw)<=LIMIT)
    n=struct.unpack_from(">I",raw)[0];g.require(0<n<=g.MAX_META and 4+n<=len(raw))
    m=g.load(raw[4:4+n]);payload=raw[4+n:]
    g.require(set(m)=={"context","request","files","payload_sha256","archive_sha256"} and m["context"]==context and m["request"]==req)
    g.require(g.sha(payload)==m["payload_sha256"] and g.h64(m["archive_sha256"]))
    rows=m["files"];g.require(type(rows) is list and len(rows)<=len(ALLOWED))
    names=[];pos=0;data={}
    for row in rows:
        g.require(type(row) is dict and set(row)=={"name","size","sha256"})
        name=row["name"];size=row["size"]
        g.require(type(name) is str and name in ALLOWED and name not in data and type(size) is int and 0<size<=ALLOWED[name] and pos+size<=len(payload))
        part=payload[pos:pos+size];pos+=size;g.require(g.sha(part)==row["sha256"]);data[name]=part;names.append(name)
    g.require(names==sorted(names) and REQUIRED<=data.keys() and pos==len(payload))
    g.require(hashlib.sha256(b"".join(k.encode()+b"\0"+hashlib.sha256(data[k]).digest() for k in names)).hexdigest()==m["archive_sha256"])
    output.mkdir(mode=0o700,parents=False,exist_ok=False)
    for k in names:
        f=output/k;f.parent.mkdir(mode=0o700,parents=True,exist_ok=True)
        fd=os.open(f,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o700 if k==p.APP+"Spiel" else 0o600)
        with os.fdopen(fd,"wb") as stream:stream.write(data[k])
    g.require(inspect(output,quellen,req).hex()==m["archive_sha256"])
def command(args,timeout=60,env=None):
    r=subprocess.run(args,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=timeout,env=env)
    g.require(r.returncode==0)
def crypt(raw,cert,key=None):
    """If key None, encrypt; else decrypt. Public pin checked independently."""
    g.require(0<len(raw)<=LIMIT)
    with tempfile.TemporaryDirectory(prefix="lichtreflex-crypt-") as tmp:
        tmp=Path(tmp);i=tmp/"input";o=tmp/"output";i.write_bytes(raw)
        ssl=g.openssl_path()
        if key is None:
            args=[ssl,"cms","-encrypt","-aes-256-gcm","-binary","-in",str(i),"-out",str(o),"-outform","DER",
                  "-recip",str(cert),"-keyopt","rsa_padding_mode:oaep","-keyopt","rsa_oaep_md:sha256"]
        else:
            args=[ssl,"cms","-decrypt","-binary","-inform","DER","-in",str(i),"-out",str(o),"-recip",str(cert),"-inkey",str(key)]
        command(args,120)
        st=o.lstat();g.require(stat.S_ISREG(st.st_mode) and st.st_nlink==1 and 0<st.st_size<=LIMIT)
        return o.read_bytes()
