"""Nur lesende Vorprobe. Kein persistenter Zustand und keine dynamischen Ausgaben."""
import base64
import datetime as dt
import http.client
import json
import os
import plistlib
import re
import ssl
import subprocess
import sys
import time
import urllib.parse as u

APP = '6841322394'
BUNDLE = 'de.ttsg.beta'
ROOT = '/v1/apps/' + APP
HOST = 'api.appstoreconnect.apple.com'
OPENSSL = '/usr/local/opt/openssl@3/bin/openssl' if sys.platform=='darwin' else '/usr/bin/openssl'


stage='Start'
http_status=None


def scope(target):
    url=u.urlsplit(target)
    fields=[(k,v) for k,v in u.parse_qsl(url.query,strict_parsing=True) if k not in ('limit','cursor','sort')]
    return 'GET '+url.path+('?' + u.urlencode(fields,safe='[],') if fields else '')


def require(ok):
    if not ok:
        raise ValueError()


def ident(x):
    require(type(x) is str and re.fullmatch('[a-zA-Z0-9_-]{1,128}', x))
    return x


def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b'=').decode('ascii')


def raw_signature(der):
    require(8 <= len(der) <= 72 and der[:2] == bytes([48,len(der)-2]))
    pos=2
    raw=b''
    for _ in range(2):
        require(der[pos:pos+1]==b'\x02' and pos+1<len(der))
        n=der[pos+1]
        part=der[pos+2:pos+2+n]
        require(1<=n<=33 and len(part)==n and part[0]<128)
        require(n==1 or part[0] or part[1]>=128)
        value=int.from_bytes(part,'big')
        require(0<value<0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551)
        raw+=value.to_bytes(32,'big')
        pos+=2+n
    require(pos==len(der))
    return raw


def openssl(args,data,fds=()):
    return subprocess.run([OPENSSL,*args],input=data,pass_fds=fds,
                          stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,
                          check=True,timeout=10,env={}).stdout


def make_signer(key, kid, issuer):
    ident(kid)
    ident(issuer)
    core = ''.join(key.replace('-----BEGIN PRIVATE KEY-----', '').replace('-----END PRIVATE KEY-----', '').split())
    der=base64.b64decode(core,validate=True)
    require(0<len(der)<1024)
    pem=b'-----BEGIN PRIVATE KEY-----\n'+base64.encodebytes(der)+b'-----END PRIVATE KEY-----\n'
    pub=openssl(['pkey','-passin','pass:','-pubout','-outform','DER'],pem)
    require(len(pub)==91 and pub.startswith(bytes.fromhex('3059301306072a8648ce3d020106082a8648ce3d03010703420004')))

    def signer(target):
        now = int(time.time())
        head = dict(alg='ES256', kid=kid, typ='JWT')
        body = dict(iss=issuer,iat=now,exp=now+120,aud='appstoreconnect-v1',scope=[scope(target)])
        msg = '.'.join(b64(json.dumps(i,separators=(',',':')).encode()) for i in [head,body])
        read,write=os.pipe()
        try:
            with os.fdopen(write,'wb') as pipe:
                pipe.write(pem)
            sig=openssl(['dgst','-sha256','-sign',f'/dev/fd/{read}','-passin','pass:'],msg.encode(),(read,))
        finally:
            os.close(read)
        return msg+'.'+b64(raw_signature(sig))
    return signer


class HTTPFailure(ValueError):
    pass


def distinct(pairs):
    record=dict(pairs)
    require(len(record)==len(pairs))
    return record


def transport(signer):
    def get(target):
        global http_status
        con=http.client.HTTPSConnection(HOST,timeout=20,context=ssl.create_default_context())
        try:
            con.request('GET',target,headers={'Authorization':'Bearer '+signer(target),'Accept':'application/json'})
            response=con.getresponse()
            if response.status!=200:
                http_status=response.status if 100<=response.status<=599 else None
                raise HTTPFailure(http_status)
            require(response.headers.get_content_type()=='application/json')
            raw=response.read(8388609)
            require(len(raw)<=8388608)
            return json.loads(raw, object_pairs_hook=distinct)
        finally:
            con.close()
    return get


def rows(get,path,kind,fields,extra=None):
    global stage
    origin=stage
    query={'fields['+kind+']':fields,'limit':'50',**(extra or {})}
    seen=set()
    ids=set()
    total=None
    for _ in range(500):
        stage="Pagination"
        url=path+'?'+u.urlencode(query)
        require(url not in seen)
        seen.add(url)
        stage=origin
        page=get(url)
        stage="Pagination"
        require('errors' not in page and type(page['data']) is list and type(page['links']) is dict)
        paging=page['meta']['paging']
        count=paging['total']
        require(type(count) is int and count>=0 and (total is None or total==count))
        total=count
        for item in page['data']:
            k=ident(item['id'])
            require(item['type']==kind and k not in ids and type(item['attributes']) is dict)
            ids.add(k)
            stage=origin
            yield k,item['attributes']
            stage='Pagination'
        nxt=page['links'].get('next')
        if nxt is None:
            require(len(ids)==total and not paging.get('nextCursor'))
            stage=origin
            return
        require(page['data'] and len(ids)<total)
        parts=u.urlsplit(nxt)
        require(parts.scheme=='https' and parts.netloc==HOST and parts.path==path and not parts.fragment)
        pairs=u.parse_qsl(parts.query,keep_blank_values=True,strict_parsing=True)
        args=dict(pairs)
        require(len(args)==len(pairs))
        cursor=args.pop('cursor')
        require(cursor and len(cursor)<=4096 and args=={k:v for k,v in query.items() if k!='cursor'})
        require(not paging.get('nextCursor') or paging['nextCursor']==cursor)
        query['cursor']=cursor
    raise ValueError()


def profile(content):
    # Quelle ist die TLS-authentifizierte Apple-API. CMS-Signatur zusätzlich
    # prüfen, ohne hier eine lokale Apple-Zertifikatskette zu behaupten.
    raw=base64.b64decode(content,validate=True)
    parsed=subprocess.run([OPENSSL,'cms','-verify','-binary','-inform','DER','-noverify'],
                          input=raw,capture_output=True,env={},timeout=8,check=True)
    return plistlib.loads(parsed.stdout)


def check_team(get,team,decode):
    require(re.fullmatch('[A-Z0-9]{10}',team))
    bundles=list(rows(get,'/v1/bundleIds','bundleIds','identifier,platform',{'filter[identifier]':BUNDLE}))
    require(len(bundles)==1)
    bid,b=bundles[0]
    require(b['identifier']==BUNDLE and b['platform'] in ('IOS','UNIVERSAL'))
    found=False
    for _,a in rows(get,'/v1/bundleIds/'+bid+'/profiles','profiles','profileType,profileState,profileContent'):
        if a['profileType']!='IOS_APP_STORE' or a['profileState']!='ACTIVE':
            continue
        p=decode(a['profileContent'])
        e=p['Entitlements']
        require(p['TeamIdentifier']==[team] and e['com.apple.developer.team-identifier']==team)
        require(p['ExpirationDate']>dt.datetime.now(dt.timezone.utc).replace(tzinfo=None))
        require(e.get('get-task-allow') is False)
        require(len(p['ApplicationIdentifierPrefix'])==1)
        prefix=p['ApplicationIdentifierPrefix'][0]
        require(re.fullmatch('[A-Z0-9]{10}',prefix) and e['application-identifier']==prefix+'.'+BUNDLE)
        found=True
    require(found)


def email(x):
    require(type(x) is str and x.isascii() and len(x)<=254 and re.fullmatch(r"[a-zA-Z0-9._+%-]+@[a-zA-Z0-9.-]+[.][a-zA-Z]{2,}",x))
    return x.lower()


def audience(get,expected):
    global stage
    expected=email(expected)
    stage='Gruppenumfang'
    groups=list(rows(get,ROOT+'/betaGroups','betaGroups','isInternalGroup,hasAccessToAllBuilds,publicLinkEnabled,createdDate'))
    require(len(groups)==2)
    require(all(g.get('isInternalGroup') is True and type(g.get('hasAccessToAllBuilds')) is bool
                for _,g in groups))
    require(sum(g['hasAccessToAllBuilds'] for _,g in groups)==1)

    stage='Gruppentyp und Entstehung'
    for _,g in groups:
        require(g['publicLinkEnabled'] is False and date(g['createdDate']) < EARLIEST)

    def members(path,extra=None):
        global stage
        result=set()
        for tid,t in rows(get,path,'betaTesters','email,state',extra):
            stage='Testeridentität'
            require(email(t['email'])==expected and t['state']=='INSTALLED')
            result.add((tid,t['state']))
        return frozenset(result)

    snapshot={}
    for gid,g in groups:
        stage='Interne Mitglieder'
        snapshot[gid]=(g['hasAccessToAllBuilds'],members('/v1/betaGroups/'+gid+'/betaTesters'),g['createdDate'])
    stage='Appweite Tester'
    app=members('/v1/betaTesters',{'filter[apps]':APP})
    require(len(app)==1)
    stage='Abgleich aller Gruppen'
    for automatic,people,_ in snapshot.values():
        require(people==app)
    stage='Manuelle Gruppe'
    for gid,(auto,_,_) in snapshot.items():
        if not auto:
            require(not list(rows(get,'/v1/builds','builds','version',
                        {'filter[app]':APP,'filter[betaGroups]':gid})))
    return snapshot


# Vergleich mit dem bestätigten früheren iOS-Build. Keine Nummer reservieren.
BASE='202612232253'
VERSION='1.1.0'
EARLIEST=dt.datetime(2026,12,23,22,45,tzinfo=dt.timezone.utc)
END=dt.datetime(2026,12,23,22,58,tzinfo=dt.timezone.utc)
FIELDS='version,uploadedDate,processingState,buildAudienceType,expired'


def date(value):
    require(type(value) is str and 'T' in value)
    value=dt.datetime.fromisoformat(value.replace('Z','+00:00'))
    require(value.tzinfo is not None)
    return value.astimezone(dt.timezone.utc)


def number(n):
    require(type(n) is str and re.fullmatch('[1-9][0-9]{0,17}',n))
    return int(n)


def one(get,path,kind,fields):
    response=get(path+'?'+u.urlencode({'fields['+kind+']':fields}))
    require('errors' not in response and response['data']['type']==kind)
    item=response['data']
    return ident(item['id']),item['attributes']



TARGET='202612240849'
SOURCE='03cedb32f867c7d0182a9eed8f80fafb94c23d56'
SINCE=dt.datetime(2026,12,24,8,49,tzinfo=dt.timezone.utc)


def context(branch,job,repeat=False):
    global stage
    stage='Laufumgebung'
    require(sys.platform=='darwin' and os.environ.get('GITHUB_ACTIONS')=='true'
            and os.environ.get('RUNNER_DEBUG')!='1' and os.environ.get('GITHUB_EVENT_NAME')=='push'
            and os.environ.get('GITHUB_REF')=='refs/heads/'+branch and os.environ.get('GITHUB_JOB')==job
            and os.environ.get('GITHUB_REPOSITORY_ID')=='1495449950'
            and os.environ.get('GITHUB_ACTOR_ID')=='285071653'
            and os.environ.get('GITHUB_REPOSITORY_OWNER_ID')=='285071653'
            and os.environ.get('SIMULATOR_SHA')==SOURCE)
    require(repeat or os.environ.get('GITHUB_RUN_ATTEMPT')=='1')


def identify(get,team,expected,decode):
    global stage
    stage='App-Zuordnung'
    app,attr=one(get,ROOT,'apps','bundleId')
    require(app==APP and attr['bundleId']==BUNDLE)
    stage='Team/Profil'
    check_team(get,team,decode)
    return audience(get,expected)


def access(get,bid,groups,number):
    global stage
    stage='Version und Plattform'
    _,v=one(get,'/v1/builds/'+bid+'/preReleaseVersion','preReleaseVersions','version,platform')
    require(v['version']==VERSION and v['platform']=='IOS')
    stage='Interner Teststatus'
    _,detail=one(get,'/v1/builds/'+bid+'/buildBetaDetail','buildBetaDetails','internalBuildState')
    require(detail['internalBuildState']=='IN_BETA_TESTING')
    stage='Automatischer Gruppenzugriff'
    for gid,(auto,people,_) in groups.items():
        if auto:
            match=list(rows(get,'/v1/builds','builds','version',
                       {'filter[app]':APP,'filter[betaGroups]':gid,'filter[id]':bid}))
            require(people and len(match)==1 and match[0][0]==bid and match[0][1]['version']==number)


def build_list(get):
    global stage
    stage='Builds · App-Filter'
    return dict(rows(get,'/v1/builds','builds',FIELDS,{'filter[app]':APP}))


def baseline(builds):
    global stage
    anchor=None
    for bid,b in builds.items():
        stage='Builds · Verarbeitung'
        require(b['processingState'] in ('VALID','INVALID','FAILED'))
        stage='Builds · unerwartete Nummer oder Zeit'
        stamp=date(b['uploadedDate'])
        if b['version']==BASE:
            require(anchor is None and EARLIEST<=stamp<END)
            stage='Vergleichsbuild · interner Marker'
            require(b['processingState']=='VALID' and b['buildAudienceType']=='INTERNAL_ONLY'
                    and b['expired'] is False)
            anchor=bid
        else:
            require(number(b['version'])<number(BASE) and stamp<EARLIEST)
    stage='Vergleichsbuild fehlt'
    require(anchor)
    return anchor


def failure():
    status=(' · HTTP '+str(http_status)) if http_status is not None else ''
    print('Gesperrt · '+stage+status,flush=True)
    return 1
