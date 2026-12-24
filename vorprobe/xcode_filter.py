"""Nur fest definierte Merkmale aus flüchtigen Xcode-Ausgaben übernehmen."""
import re
import subprocess

DOMAINS=(b'IDEDistributionErrorDomain',b'IDEProvisioningErrorDomain',
         b'IDEProfileQualificationErrorDomain',b'DVTDeveloperAccountManagerErrorDomain',
         b'DVTServicesErrorDomain',b'ITunesSoftwareServiceErrorDomain',
         b'NSURLErrorDomain',b'NSCocoaErrorDomain',b'IXUserPresentableErrorDomain',
         b'IDEFoundationErrorDomain',b'AppStoreConnectAPIErrorDomain')
CODES={-1200,-1009,-1005,-1004,-1003,-1001,-999,-19232,-19208,-19000,
       -1,0,1,2,3,4,5,6,7,8,9,10,14,35,65,70,401,403,409,429,500,502,503,504}
RULES=(
 (b'already been used|redundant binary|must be higher|duplicate build|bundle version must', 'Buildkonflikt'),
 (b'invalid private key|failed to load.*?key|unable to read.*?key|invalid api key|authentication key', 'Schlüsselformat'),
 (b'not authorized|unauthorized|authentication failed|failed to authenticate|forbidden|insufficient permissions', 'Anmeldung oder Rechte'),
 (b'no profiles for|provisioning profile|requires a provisioning profile', 'Profil'),
 (b'signing certificate|cloud signing|code signing|codesign|signing identity', 'Signierung'),
 (b'no suitable application|bundle identifier|bundle id mismatch', 'App-Zuordnung'),
 (b'asset validation|validation failed|invalid bundle|invalid icon', 'Paketprüfung'),
 (b'timed out|connection lost|network connection|could not connect', 'Verbindung'),
 (b'export options|exportoptionsplist|invalid export', 'Exportoptionen'),
 (b'upload failed|failed to upload', 'Übertragung'))
ITMS=(b'ITMS-90189',b'ITMS-90062',b'ITMS-90161',b'ITMS-90717',b'ITMS-90809',b'ITMS-91061')


def classify(data):
    labels=set()
    for line in data.splitlines():
        line=line[:8192]
        for domain in DOMAINS:
            hit=re.search(rb'\bDomain='+domain+rb'\s+Code=(-?[0-9]{1,6})\b',line)
            if hit:
                n=int(hit[1])
                labels.add(domain.decode()+(' '+str(n) if n in CODES else ' · Code unbekannt'))
        for code in ITMS:
            if re.search(rb'\b'+code+rb'\b',line):
                labels.add(code.decode())
        for pattern,label in RULES:
            if re.search(pattern,line,re.I):
                labels.add(label)
    return ' · '.join(sorted(labels)) or 'Ursache unbekannt'


def diagnose_once(invoke):
    """invoke ist genau ein vom Aufrufer vorgegebener Prozess mit PIPE und STDERR=STDOUT."""
    try:
        result=invoke()
        if result.returncode==0:
            return True,'Xcode beendet · Apple-Status prüfen'
        return False,'Übergabe unklar · '+classify(result.stdout or b'')
    except subprocess.TimeoutExpired:
        return False,'Übergabe unklar · Zeitlimit'
    except Exception:
        return False,'Übergabe unklar · Prozessfehler'
