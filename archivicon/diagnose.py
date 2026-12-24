"""Finite diagnosis of one unexpected icon candidate; never modifies acceptance."""
import hashlib
import os
from pathlib import Path
import stat
import struct
import sys
import zlib

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "archivprobe"))
import pruefen as p
# Explicit known public spellings derived from project AppIcon and documented
# Apple point-size / scale combinations. This is NOT an archive allowlist.
VARIANTEN = {
    "AppIcon1024x1024.png": ("Store-1024", 1024),
    "AppIcon1024x1024@1x.png": ("Store-1024-eins", 1024),
    "AppIcon60x60@2x~iphone.png": ("iPhone-60-zwei", 120),
    "AppIcon60x60@3x~iphone.png": ("iPhone-60-drei", 180),
    "AppIcon76x76@2x~ipad.png": ("iPad-76-zwei", 152),
    "AppIcon76x76@2x.png": ("76-zwei", 152),
    "AppIcon76x76~ipad.png": ("iPad-76-eins", 76),
    "AppIcon76x76.png": ("76-eins", 76),
}
# Further finite candidates for documented notification/settings/spotlight icons.
for size, scales in ((20,(1,2,3)),(29,(1,2,3)),(40,(1,2,3))):
    for scale in scales:
        for suffix, family in (("", "ohne"), ("~iphone","iPhone"),("~ipad","iPad")):
            s = "" if scale == 1 else f"@{scale}x"
            VARIANTEN[f"AppIcon{size}x{size}{s}{suffix}.png"] = (f"{family}-{size}-{scale}", size*scale)

MAX = p.MB
SIGNATUR = b"\x89PNG\r\n\x1a\n"
FIXED = ("nicht-regulaer", "Sonderrechte", "Groesse", "Lesefehler",
         "PNG-Struktur", "Abmessungen", "PNG-Struktur-und-Masse")
QUELLE = "Assets.xcassets/AppIcon.appiconset/symbol.png"

def png_status(data, erwartet):
    # Bound size/chunk count; verify CRCs, ordering of IHDR/IDAT/IEND,
    # image dimensions and no appended payload. Does not execute decoder.
    if not data.startswith(SIGNATUR): return "PNG-Struktur"
    pos, count, ihdr, idat, ende, dimensionen = 8, 0, False, False, False, False
    while pos < len(data):
        count += 1
        if count > 256 or pos+12 > len(data): return "PNG-Struktur"
        n,typ = struct.unpack_from(">I4s",data,pos)
        if n>MAX or pos+12+n>len(data): return "PNG-Struktur"
        chunk = data[pos+8:pos+8+n]
        if zlib.crc32(typ+chunk) != struct.unpack_from(">I",data,pos+8+n)[0]:
            return "PNG-Struktur"
        if count==1 and typ!=b"IHDR": return "PNG-Struktur"
        if typ==b"IHDR":
            if ihdr or n!=13 or count!=1: return "PNG-Struktur"
            w,h,bit,color,comp,filt,interlace=struct.unpack(">IIBBBBB",chunk)
            if bit not in (8,16) or color not in (0,2,3,4,6) or comp or filt or interlace not in (0,1):
                return "PNG-Struktur"
            dimensionen = (w,h)==(erwartet,erwartet)
            ihdr=True
        elif typ==b"IDAT":
            if not ihdr or not n: return "PNG-Struktur"
            idat=True
        elif typ==b"IEND":
            if n or not idat or pos+12!=len(data): return "PNG-Struktur"
            ende=True
        pos+=12+n
    if not (ihdr and idat and ende): return "PNG-Struktur"
    return "PNG-Struktur-und-Masse" if dimensionen else "Abmessungen"

def liste(app):
    # No descent, no unknown filename logged, bounded direct listing.
    if not stat.S_ISDIR(app.lstat().st_mode): return None
    extras=[]
    for i, f in enumerate(app.iterdir(),1):
        if i>32: return None
        if p.APP+f.name not in p.ERLAUBT and p.APP+f.name not in p.ORDNER:
            extras.append(f)
    return extras

def untersuche(root, quellen):
    # Validate known path components before even opening a file.
    try:
        for path in (root, root/"Products", root/"Products/Applications", root/p.APP):
            if not stat.S_ISDIR(path.lstat().st_mode): return ("Pfadgrenze","Lesefehler","nicht-geprueft")
        extras=liste(root/p.APP)
        if extras is None or len(extras)!=1: return ("Anzahl-nicht-eins","nicht-geprueft","nicht-geprueft")
        f=extras[0]
        if f.name not in VARIANTEN: return ("unbekannt","nicht-geprueft","nicht-geprueft")
        k,groesse=VARIANTEN[f.name]
        st=f.lstat()
        if not stat.S_ISREG(st.st_mode) or st.st_nlink!=1: return (k,"nicht-regulaer","nicht-geprueft")
        if st.st_mode & (stat.S_ISUID | stat.S_ISGID): return(k,"Sonderrechte","nicht-geprueft")
        if not 0<st.st_size<=MAX: return(k,"Groesse","nicht-geprueft")
        fd=os.open(f,os.O_RDONLY|os.O_NOFOLLOW)
        with os.fdopen(fd,"rb") as h:
            ist=os.fstat(h.fileno())
            if not os.path.samestat(st,ist) or ist.st_size!=st.st_size or ist.st_nlink!=1:
                return(k,"Lesefehler","nicht-geprueft")
            data=h.read(st.st_size+1)
        if len(data)!=st.st_size: return(k,"Lesefehler","nicht-geprueft")
        result=png_status(data,groesse)
        quelle="nicht-geprueft"
        if groesse==1024 and result=="PNG-Struktur-und-Masse":
            # Byte equivalence is only an informative stronger proof, never acceptance.
            roh=(quellen/QUELLE).read_bytes()
            quelle="bytegleich" if hashlib.sha256(roh).digest()==hashlib.sha256(data).digest() else "verschieden"
        return(k,result,quelle)
    except Exception:
        return("Pfadgrenze","Lesefehler","nicht-geprueft")

def haupt():
    try:
        root,quellen=map(Path,sys.argv[1:])
        k,status,quelle=untersuche(root,quellen)
        assert k in {v[0] for v in VARIANTEN.values()} | {"Pfadgrenze","Anzahl-nicht-eins","unbekannt"}
        assert status in FIXED+("nicht-geprueft",)
        assert quelle in ("nicht-geprueft","bytegleich","verschieden")
        print("ICON-DIAGNOSE ·",k,status,quelle)
        p.fordere(p.pruefen(root,quellen)==p.pruefen(root,quellen),"Archiv verändert")
    except p.Halt:
        print("ICON-DIAGNOSE · strikte Prüfung gestoppt")
        return 1
    except Exception:
        print("ICON-DIAGNOSE · Lesefehler")
        return 1
    print("TEST ONLY · strikte Archivstruktur bestätigt · keine Übertragung")
    return 0
if __name__=="__main__": sys.exit(haupt())
