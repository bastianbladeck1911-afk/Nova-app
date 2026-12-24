import io
import json
from pathlib import Path
import tempfile
import unittest
import sys
import zipfile
import stat
sys.path.insert(0,str(Path(__file__).resolve().parent))
import transport as t

C={"repo_id":t.REPO_ID,"run_id":123,"attempt":1,"source":"1"*40,"branch":"refs/heads/"+t.BRANCH}
class Probe(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.openssl=t.openssl_path()
        cls.tmp=tempfile.TemporaryDirectory();cls.addClassCleanup(cls.tmp.cleanup)
        cls.out=Path(cls.tmp.name)/"fixture"
        t.produce(cls.out,C,cls.openssl)
        cls.files={f.name:f.read_bytes() for f in cls.out.iterdir()}
        cls.raw=cls.zip(cls.files);cls.digest=t.sha(cls.raw)
        cls.meta=dict(id=456,name=t.NAME,expired=False,digest="sha256:"+cls.digest,size_in_bytes=len(cls.raw),
                      workflow_run=dict(id=123,repository_id=t.REPO_ID,head_repository_id=t.REPO_ID,head_sha=C["source"],head_branch=t.BRANCH))
    @staticmethod
    def zip(files):
        buf=io.BytesIO()
        with zipfile.ZipFile(buf,"w") as z:
            for n,data in files.items():z.writestr(n,data)
        return buf.getvalue()
    def test_roundtrip(self):
        t.validate_metadata(self.meta,456,self.digest,C)
        t.consume(t.bounded_zip(self.raw,self.digest),C,self.openssl)
    def test_digest(self):
        with self.assertRaises(t.Stop):t.bounded_zip(self.raw,"0"*64)
    def test_wrong_metadata(self):
        for key,value in (("id",99),("name","other"),("expired",True),("digest","sha256:"+"0"*64),("size_in_bytes",t.MAX_ZIP+1)):
            altered=dict(self.meta);altered[key]=value
            with self.assertRaises(t.Stop):t.validate_metadata(altered,456,self.digest,C)
        for key,value in (("id",999),("repository_id",999),("head_repository_id",999),("head_sha","0"*40),("head_branch","different")):
            altered=json.loads(json.dumps(self.meta));altered["workflow_run"][key]=value
            with self.assertRaises(t.Stop):t.validate_metadata(altered,456,self.digest,C)
    def test_unknown_zip_member(self):
        for n in ("../not-allowed","actual-archive.xcarchive","private.txt"):
            raw=self.zip({**self.files,n:b"x"})
            with self.assertRaises(t.Stop):t.bounded_zip(raw,t.sha(raw))
    def test_zip_link_and_duplicate(self):
        buf=io.BytesIO()
        with zipfile.ZipFile(buf,"w") as z:
            i=zipfile.ZipInfo("payload.cms");i.create_system=3;i.external_attr=(stat.S_IFLNK|0o777)<<16;z.writestr(i,b"x")
            z.writestr("synthetic-context.json",b"x")
        raw=buf.getvalue()
        with self.assertRaises(t.Stop):t.bounded_zip(raw,t.sha(raw))
        raw=self.zip({"payload.cms":b"x"})
        with self.assertRaises(t.Stop):t.bounded_zip(raw,t.sha(raw))
    def test_context_mismatch(self):
        with self.assertRaises(t.Stop):t.consume(self.files,dict(C,source="2"*40),self.openssl)
        m=json.loads(self.files["synthetic-context.json"]);m["test"]="real-data"
        with self.assertRaises(t.Stop):t.consume(dict(self.files,**{"synthetic-context.json":t.canonical(m)}),C,self.openssl)
    def test_payload_hash(self):
        with self.assertRaises(t.Stop):t.consume(dict(self.files,**{"payload.cms":b"x"}),C,self.openssl)
    def test_limit(self):
        raw=self.zip({"payload.cms":b"x"*(t.MAX_FILE+1),"synthetic-context.json":b"x"})
        with self.assertRaises(t.Stop):t.bounded_zip(raw,t.sha(raw))
if __name__=="__main__":unittest.main()
