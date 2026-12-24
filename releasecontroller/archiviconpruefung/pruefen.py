"""One exact generated icon, checked before the unchanged structural validator."""
import importlib.util
import os
from pathlib import Path
import resource
import stat
import struct
import subprocess
import sys
import tempfile
import zlib

spec=importlib.util.spec_from_file_location("strict_archivprobe",Path(__file__).resolve().parents[1]/"archivprobe/pruefen.py")
p=importlib.util.module_from_spec(spec)
spec.loader.exec_module(p)
EXTRA=p.APP+"AppIcon76x76@2x~ipad.png"
MAX=p.MB
SIGN=b"\x89PNG\r\n\x1a\n"
DIM=152
INVALID="Symbolbildstruktur"
FEHLER=frozenset((
    "Ordner oder Link","unerwarteter Ordner","Link oder Sonderdatei","unerwartete Datei","Größe",
    "Sonderrechte","Dateiwechsel","Längenwechsel","Pflichtdatei fehlt","Programm nicht ausführbar",
    "Mach-O-Kopf","Mach-O-Typ","Mach-O-Grenze","Mach-O-Kommando","Mach-O-Länge","Signatur vorhanden",
    "Segmentkopf","Segmentgrenze","Startpunkt","UUID-Struktur","Plattformstruktur","Mach-O-UUID",
    "kein iOS-Geräteprodukt","Programmsegmente","Debugdaten","Plist unlesbar","Plist-Typ",
    "kein vollständiges App-Archiv","Architekturen","Signiermetadaten","Bundle oder Testversion",
    "App-Metadaten","Symbolpaket","Symbole passen nicht","Spielinhalt","Datenschutzdatei",
    "Assetkatalog","Symbolbild","Archiv verändert","zusätzliches Symbolbild fehlt",
    "Symbolbildgröße","Symbolbildstruktur","Symbolbildmaße","Symbolbilddaten","PNG-Normalisierung",
    "Normalisierte PNG erwartet"
))

def bild(data):
    """Parse CRC-protected PNG chunks and fully expand bounded noninterlaced RGB(A) scanlines."""
    p.fordere(0<len(data)<=MAX,"Symbolbildgröße")
    p.fordere(data.startswith(SIGN),INVALID)
    pos,count=8,0
    cgbi=False; header=False; idat=False; ended_idat=False; end=False
    bpp=0; raw=bytearray()
    while pos<len(data):
        count+=1
        p.fordere(count<=256 and pos+12<=len(data),INVALID)
        n,t=struct.unpack_from(">I4s",data,pos)
        p.fordere(n<=MAX and pos+12+n<=len(data),INVALID)
        c=data[pos+8:pos+8+n]
        p.fordere(zlib.crc32(t+c)==struct.unpack_from(">I",data,pos+8+n)[0],INVALID)
        p.fordere(all(65<=v<=90 or 97<=v<=122 for v in t),INVALID)
        if t==b"CgBI":
            p.fordere(count==1 and not cgbi and n==4,INVALID)
            cgbi=True
        elif t==b"IHDR":
            p.fordere(not header and count==(2 if cgbi else 1) and n==13,INVALID)
            w,h,bit,color,comp,filt,inter=struct.unpack(">IIBBBBB",c)
            p.fordere((w,h)==(DIM,DIM),"Symbolbildmaße")
            p.fordere(bit==8 and color in (2,6) and comp==filt==inter==0,INVALID)
            bpp=3 if color==2 else 4
            header=True
        elif t==b"IDAT":
            p.fordere(header and not ended_idat and n>0,INVALID)
            idat=True; raw.extend(c)
        elif t==b"IEND":
            p.fordere(header and idat and n==0 and pos+12==len(data),INVALID)
            end=True
        else:
            p.fordere(header and t[0]>=97 and t not in (b"acTL",b"fcTL",b"fdAT"),INVALID)
            if idat: ended_idat=True
        pos+=12+n
    p.fordere(header and idat and end,INVALID)
    stride=DIM*bpp+1
    expected=DIM*stride
    try:
        # A CgBI Xcode image has raw DEFLATE; normalized PNG has zlib wrapper.
        decoder=zlib.decompressobj(-15 if cgbi else 15)
        pixels=decoder.decompress(raw,expected+1)
        p.fordere(len(pixels)==expected and decoder.eof and
                  not decoder.unconsumed_tail and not decoder.unused_data,"Symbolbilddaten")
        p.fordere(all(pixels[i]<=4 for i in range(0,expected,stride)),"Symbolbilddaten")
    except zlib.error:
        raise p.Halt("Symbolbilddaten") from None
    return cgbi

def normalisieren(data):
    """Apple QA1681: pinned Xcode via DEVELOPER_DIR, no raw output or archive access."""
    p.fordere(sys.platform=="darwin","PNG-Normalisierung")
    with tempfile.TemporaryDirectory(prefix="icon-test-") as tmp:
        src=Path(tmp)/"quelle.png"; dst=Path(tmp)/"standard.png"
        src.write_bytes(data)
        def limit():
            resource.setrlimit(resource.RLIMIT_FSIZE,(MAX,MAX))
        try:
            r=subprocess.run(["/usr/bin/xcrun","-sdk","iphoneos","pngcrush",
                              "-revert-iphone-optimizations","-q",str(src),str(dst)],
                             stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,
                             timeout=20,check=False,preexec_fn=limit)
            p.fordere(r.returncode==0,"PNG-Normalisierung")
            st=dst.lstat()
            p.fordere(stat.S_ISREG(st.st_mode) and st.st_nlink==1 and 0<st.st_size<=MAX,"PNG-Normalisierung")
            return dst.read_bytes()
        except (OSError,subprocess.SubprocessError):
            raise p.Halt("PNG-Normalisierung") from None

def icon(data, converter=normalisieren):
    cgbi=bild(data)
    if cgbi:
        normal=converter(data)
        p.fordere(not bild(normal),"Normalisierte PNG erwartet")
    return "optimiert-vollstaendig-normalisiert" if cgbi else "standard-vollstaendig"

def pruefen(wurzel,quellen,converter=normalisieren,marker=None):
    """Original validator body unchanged; validate extra from exactly its checked byte read."""
    inhalt=p.inhalt
    erlaubt=p.ERLAUBT
    p.fordere(EXTRA not in erlaubt,"Symbolbildstruktur")
    def inhalt_mit_icon(root):
        data=inhalt(root)
        p.fordere(EXTRA in data,"zusätzliches Symbolbild fehlt")
        kategorie=icon(data[EXTRA],converter)
        if marker is not None: marker(kategorie)
        return data
    p.ERLAUBT=dict(erlaubt,**{EXTRA:MAX})
    p.inhalt=inhalt_mit_icon
    try:
        return p.pruefen(wurzel,quellen)
    finally:
        p.ERLAUBT=erlaubt
        p.inhalt=inhalt

def haupt():
    try:
        root,quellen=map(Path,sys.argv[1:])
        def marker(k):
            p.fordere(k in ("optimiert-vollstaendig-normalisiert","standard-vollstaendig"),INVALID)
            print("ICON-PRUEFUNG ·",k,flush=True)
        a=pruefen(root,quellen,marker=marker)
        b=pruefen(root,quellen)
        p.fordere(a==b,"Archiv verändert")
    except p.Halt as e:
        print("Archivprobe gestoppt ·",str(e) if str(e) in FEHLER else "sonstiger Fehler")
        return 1
    except Exception:
        print("Archivprobe gestoppt · Lesefehler")
        return 1
    print("TEST ONLY · Unsigniertes iOS-App-Archiv strukturell bestätigt · keine Übertragung")
    return 0
if __name__=="__main__": sys.exit(haupt())
