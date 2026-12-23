"""Einmaliger direkter Xcode-Transfer, ohne Protokollierung privater Werte."""
import os
import sys
import plistlib
import tempfile
import subprocess
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import apple as a
from xcode_filter import diagnose_once

VERSION='1.1.0'
BASE='fbd23ff9ec6176659fbd37747586e61b3ddab13f'
XCODE='/usr/bin/xcodebuild'


def command(*args,read=False,timeout=900):
    if args[:2]==(XCODE,'-exportArchive'):
        ok,label=diagnose_once(lambda:subprocess.run(args,stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=timeout,check=False))
        if not ok:
            a.stage=label
            raise ValueError()
        return
    cwd=Path(os.environ['RUNNER_TEMP'])/'spiel' if args[:2]==(XCODE,'archive') else None
    return subprocess.run(args,cwd=cwd,stdin=subprocess.DEVNULL,
                          stdout=subprocess.PIPE if read else subprocess.DEVNULL,
                          stderr=subprocess.STDOUT if read else subprocess.DEVNULL,
                          timeout=timeout,check=True).stdout


def options(team):
    a.require(a.re.fullmatch('[A-Z0-9]{10}',team))
    return dict(method='app-store-connect',destination='upload',teamID=team,
                signingStyle='automatic',testFlightInternalTestingOnly=True,
                manageAppVersionAndBuildNumber=False,uploadSymbols=False)


def inspect(archive,number,entry):
    apps=list((archive/'Products'/'Applications').iterdir())
    a.require(len(apps)==1)
    app=apps[0]
    a.require(app.name=='Spiel.app' and not app.is_symlink())
    a.require(not any(p.is_symlink() or p.suffix in ('.app','.appex','.storekit')
                      for p in app.rglob('*')))
    info=plistlib.loads((app/'Info.plist').read_bytes())
    for k,v in dict(CFBundleIdentifier=a.BUNDLE,CFBundleDisplayName='Lichtreflex',
                    CFBundleVersion=number,CFBundleShortVersionString=VERSION,
                    CFBundleExecutable='Spiel',CFBundlePackageType='APPL',
                    DTPlatformName='iphoneos').items():
        a.require(info[k]==v)
    a.require((app/'Spiel').stat().st_size>0)
    a.require(entry and (app/'index.html').read_bytes()==entry)
    return app


def transfer(root,team,kid,issuer,key,check,call):
    a.stage='Xcode-Optionen'
    helptext=call(XCODE,'-help',read=True)
    for name in (b'testFlightInternalTestingOnly',b'manageAppVersionAndBuildNumber',
                 b'app-store-connect',b'-authenticationKeyPath'):
        a.require(name in helptext)
    entry=call('/usr/bin/git','show',BASE+':spiel/Quellen/index.html',read=True)
    a.require(entry==Path('spiel/Quellen/index.html').read_bytes())
    number=check()
    a.stage='Buildnummer'
    a.require(a.re.fullmatch('[1-9][0-9]{0,17}',number) and int(number)>202612161000)
    archive=root/'Spiel.xcarchive'
    opts=root/'Export.plist'
    opts.write_bytes(plistlib.dumps(options(team)))
    a.stage='Gerätearchiv'
    call(XCODE,'archive','-project','Spiel.xcodeproj','-scheme','Spiel',
         '-destination','generic/platform=iOS',
         '-archivePath',archive,'CODE_SIGNING_ALLOWED=NO','CODE_SIGNING_REQUIRED=NO',
         'CODE_SIGN_IDENTITY=','MARKETING_VERSION='+VERSION,
         'CURRENT_PROJECT_VERSION='+number)
    a.stage='Archivinhalt'
    app=inspect(archive,number,entry)
    a.stage='Vorläufige Signatur'
    call('/usr/bin/codesign','--force','--sign','-','--timestamp=none',app)
    call('/usr/bin/codesign','--verify','--strict',app)
    a.stage='Archivkontrolle'
    inspect(archive,number,entry)
    a.require(opts.read_bytes()==plistlib.dumps(options(team)))
    a.stage='Temporärer Schlüssel'
    path=root/'apple-schluessel.p8'
    core=''.join(key.replace('-----BEGIN PRIVATE KEY-----','').replace('-----END PRIVATE KEY-----','').split())
    with path.open('xb') as f:
        f.write(b'-----BEGIN PRIVATE KEY-----\n'+b''.join(core[i:i+64].encode('ascii')+b'\n' for i in range(0,len(core),64))+b'-----END PRIVATE KEY-----\n')
    try:
        a.require(path.stat().st_mode & 0o077==0)
        call(a.OPENSSL,'pkey','-in',path,'-passin','pass:','-noout')
        fresh=check()
        a.stage='Buildnummer zwischenzeitlich geändert'
        a.require(fresh==number)
        a.stage='Xcode-Übergabe unklar, vor erneutem Versuch Apple prüfen'
        call(XCODE,'-exportArchive','-archivePath',archive,'-exportPath',root/'Ausgabe',
             '-exportOptionsPlist',opts,'-allowProvisioningUpdates',
             '-authenticationKeyPath',path,'-authenticationKeyID',kid,
             '-authenticationKeyIssuerID',issuer,timeout=1200)
    finally:
        path.unlink(missing_ok=True)


def main():
    a.stage='Laufumgebung'
    a.http_status=None
    try:
        a.require(sys.platform=='darwin' and os.environ.get('GITHUB_ACTIONS')=='true'
                  and os.environ.get('RUNNER_DEBUG')!='1')
        os.umask(0o077)
        a.stage='API-Anmeldung'
        team,kid,issuer,key,expected=[os.environ.pop(k) for k in ('TEAM','KID','ISSUER','KEY','EXPECTED')]
        get=a.transport(a.make_signer(key,kid,issuer))
        history=[]
        with tempfile.TemporaryDirectory(dir=os.environ['RUNNER_TEMP']) as tmp:
            transfer(Path(tmp),team,kid,issuer,key,lambda:a.run(get,team,expected,history=history),command)
    except BaseException:
        status = (' · HTTP '+str(a.http_status)) if a.http_status is not None else ''
        print('Abbruch · '+a.stage+status)
        return 1
    print('Xcode-Übergabe abgeschlossen. Verarbeitung und interne Verfügbarkeit separat prüfen.')
    return 0


if __name__=='__main__':
    sys.exit(main())
