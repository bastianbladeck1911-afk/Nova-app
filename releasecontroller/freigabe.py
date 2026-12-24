"""Nur Leseprüfungen. Kein Freigabeschalter und keine Fortsetzung bei unklarer Antwort."""
import json
import os
import datetime as dt
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import apple as a

# Zweite, unmittelbar vor der Zweiganlage erhobene Eigentümerbeobachtung.
# Privater Datensatz mit fester Bedeutung, keine frei wählbare Zielkonfiguration.
FACTS=dict(app=a.APP,bundle=a.BUNDLE,source=a.SOURCE,target=a.TARGET,version=a.VERSION,
           latest=a.BASE,rows=10,complete=9,failed=['1.0.0/5'],pending=0,unknown=0,
           allStatuses=True,endOfList=True,otherTransfers=0,installed=1,
           automatic=1,manual=1,external=0,manualBuilds=0)


def now():
    return dt.datetime.now(dt.timezone.utc)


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
