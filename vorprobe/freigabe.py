"""Nur Leseprüfungen. Kein Freigabeschalter und keine Fortsetzung bei unklarer Antwort."""
import json
import os
import datetime as dt
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import apple as a

BRANCH='freigabe/lichtreflex-landung-202612240849'
# Zweite, unmittelbar vor der Zweiganlage erhobene Eigentümerbeobachtung.
# Privater Datensatz mit fester Bedeutung, keine frei wählbare Zielkonfiguration.
FACTS=dict(app=a.APP,bundle=a.BUNDLE,source=a.SOURCE,target=a.TARGET,version=a.VERSION,
           latest=a.BASE,rows=10,complete=9,failed=['1.0.0/5'],pending=0,unknown=0,
           allStatuses=True,endOfList=True,otherTransfers=0,installed=1,
           automatic=1,manual=1,external=0,manualBuilds=0)


def now():
    return dt.datetime.now(dt.timezone.utc)


def observation(text,created):
    a.stage='Eigentümerprüfung · Umfang'
    obj=json.loads(text,object_pairs_hook=a.distinct)
    stamp=obj.pop('checkedUTC')
    a.require(json.dumps(obj,sort_keys=True)==json.dumps(FACTS,sort_keys=True))
    a.stage='Eigentümerprüfung · Zeitpunkt'
    a.require(a.re.fullmatch(r'2026-12-24T[0-9]{2}:[0-9]{2}:[0-9]{2}Z',stamp))
    when=a.date(stamp)
    a.require(when>=a.SINCE and 0<=(a.date(created)-when).total_seconds()<=300)
    fresh(when)
    return when


def fresh(when):
    a.stage='Eigentümerprüfung · abgelaufen'
    a.require(0<=(now()-when).total_seconds()<=900)


def queue(get,when):
    a.stage='BuildUploads · App'
    path=a.ROOT+'/buildUploads'
    calls=0
    def read(url):
        nonlocal calls
        calls+=1
        a.require(a.u.urlsplit(url).path==path)
        return get(url)
    try:
        items=dict(a.rows(read,path,'buildUploads',
                   'cfBundleShortVersionString,cfBundleVersion,platform,state,createdDate'))
    except a.HTTPFailure as error:
        if calls!=1 or error.args!=(403,) or a.http_status!=403:
            raise
        a.http_status=None
        fresh(when)
        print('BuildUploads HTTP 403 · API-Warteschlange unbekannt · separate Eigentümerprüfung',flush=True)
        return None
    a.stage='BuildUploads · Abgleich mit Eigentümeransicht'
    a.require(len(items)==10)
    latest=failed=0
    for b in items.values():
        state=b['state']['state']
        a.require(b['platform']=='IOS' and state in ('COMPLETE','FAILED'))
        n=a.number(b['cfBundleVersion'])
        created=a.date(b['createdDate'])
        if n==int(a.BASE):
            a.require(b['cfBundleShortVersionString']==a.VERSION and
                      a.EARLIEST<=created<a.END and state=='COMPLETE')
            latest+=1
        else:
            a.require(n<int(a.BASE) and created<a.EARLIEST)
        if state=='FAILED':
            a.require(n==5 and b['cfBundleShortVersionString']=='1.0.0')
            failed+=1
    a.require(latest==failed==1)
    return items


def verify(get,team,expected,when,history,decode=a.profile):
    fresh(when)
    a.require(len(history)<2)
    groups=a.identify(get,team,expected,decode)
    builds=a.build_list(get)
    bid=a.baseline(builds)
    a.access(get,bid,groups,a.BASE)
    uploads=queue(get,when)
    # Letzte unabhängige Vollabfrage auch bei 403. Keine Nummer neu berechnen.
    again=a.audience(get,expected)
    final=a.build_list(get)
    a.baseline(final)
    a.stage='Empfänger oder Builds zwischenzeitlich geändert'
    a.require(groups==again and builds==final and a.number(a.TARGET)>a.number(a.BASE))
    current=(groups,builds,uploads)
    a.require(not history or history[0]==current)
    fresh(when)
    history.append(current)
    return a.TARGET


def first_run(get,repo,rid,sha):
    # Auch ein gelöschter und neu angelegter Zweig darf keinen zweiten Transfer starten.
    a.require(a.re.fullmatch('[1-9][0-9]+',rid))
    data=get('/repos/'+repo+'/actions/runs?'+a.u.urlencode({'branch':BRANCH,'per_page':'2'}))
    a.require(data['total_count']==1 and len(data['workflow_runs'])==1)
    run=data['workflow_runs'][0]
    a.require(run['id']==int(rid) and run['head_sha']==sha and run['head_branch']==BRANCH
              and run['run_attempt']==1 and run['event']=='push' and run['status']=='in_progress'
              and run['path']=='.github/workflows/landung-intern.yml' and run['actor']['id']==285071653
              and run['repository']['id']==1495449950)
    stamp=run['created_at']
    a.require(a.re.fullmatch(r'2026-12-24T[0-9]{2}:[0-9]{2}:[0-9]{2}Z',stamp))
    return stamp


if __name__=='__main__':
    import simulator
    import sys
    try:
        stamp=first_run(simulator.read,os.environ['GITHUB_REPOSITORY'],os.environ['GITHUB_RUN_ID'],os.environ['GITHUB_SHA'])
        observation(os.environ.pop('OWNER_RECORD'),stamp)
        with open(os.environ['GITHUB_OUTPUT'],'a') as out:
            print('created='+stamp,file=out)
    except BaseException:
        sys.exit('Gesperrt · Erstlauf oder frische Eigentümerprüfung nicht bestätigt')
