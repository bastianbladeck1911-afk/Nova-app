"""Read-only scoped diagnosis; no private fields printed."""
import datetime as dt
import os,sys
from collections import Counter
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import apple as a
FIELDS='isInternalGroup,hasAccessToAllBuilds,publicLinkEnabled,createdDate'
CUTOFF=dt.datetime(2026,12,23,22,45,tzinfo=dt.timezone.utc)
BRANCH='pruefung/lichtreflex-gruppendiagnose-20261224'
def scoped(get):
    def read(target):
        url=a.u.urlsplit(target)
        a.require(not url.scheme and not url.netloc and not url.fragment)
        pairs=a.u.parse_qsl(url.query,strict_parsing=True)
        args=dict(pairs)
        a.require(len(args)==len(pairs))
        if url.path==a.ROOT:
            a.require(args=={'fields[apps]':'bundleId'})
        else:
            a.require(url.path==a.ROOT+'/betaGroups')
            a.require(set(args) in ({'fields[betaGroups]','limit'},{'fields[betaGroups]','limit','cursor'}))
            a.require(args['fields[betaGroups]']==FIELDS and args['limit']=='50')
            if 'cursor' in args: a.require(0<len(args['cursor'])<=4096)
        return get(target)
    return read
def boolean(g,k):
    if k not in g:return 'missing'
    v=g[k]
    if v is False:return 'false'
    if v is True:return 'true'
    if v is None:return 'null'
    return 'other'
def creation(g):
    if 'createdDate' not in g:return 'missing'
    v=g['createdDate']
    if type(v) is not str:return 'not-string'
    try:
        if 'T' not in v:return 'invalid'
        d=dt.datetime.fromisoformat(v.replace('Z','+00:00'))
        if d.tzinfo is None:return 'invalid'
        return 'before-cutoff' if d<CUTOFF else 'at-or-after-cutoff'
    except (ValueError,TypeError,OverflowError):return 'invalid'
def diagnose(get):
    get=scoped(get)
    response=get(a.ROOT+'?'+a.u.urlencode({'fields[apps]':'bundleId'}))
    a.require('errors' not in response)
    app=response['data']
    a.require(app['type']=='apps' and app['id']==a.APP and app['attributes']['bundleId']==a.BUNDLE)
    groups=list(a.rows(get,a.ROOT+'/betaGroups','betaGroups',FIELDS))
    counts=Counter()
    for _,g in groups:
        counts[(boolean(g,'isInternalGroup'),boolean(g,'hasAccessToAllBuilds'),boolean(g,'publicLinkEnabled'),creation(g))]+=1
    for (internal,auto,link,date),n in sorted(counts.items()):
        print('internal='+internal,'automatic='+auto,'link='+link,'date='+date,'count='+str(n))
    ok=(len(groups)==2 and sum(g.get('hasAccessToAllBuilds') is True for _,g in groups)==1
        and all(g.get('isInternalGroup') is True and type(g.get('hasAccessToAllBuilds')) is bool
                and boolean(g,'publicLinkEnabled') in ('false','null') and creation(g)=='before-cutoff' for _,g in groups))
    print('Gruppenfelder geprüft' if ok else 'Gruppenfelder gesperrt')
    return ok
def main():
    try:
        a.require(sys.platform=='darwin' and os.environ.get('GITHUB_ACTIONS')=='true'
                 and os.environ.get('RUNNER_DEBUG')!='1' and os.environ.get('GITHUB_EVENT_NAME')=='push'
                 and os.environ.get('GITHUB_REF')=='refs/heads/'+BRANCH and os.environ.get('GITHUB_JOB')=='diagnose'
                 and os.environ.get('GITHUB_REPOSITORY_ID')=='1495449950'
                 and os.environ.get('GITHUB_ACTOR_ID')=='285071653'
                 and os.environ.get('GITHUB_REPOSITORY_OWNER_ID')=='285071653'
                 and os.environ.get('GITHUB_RUN_ATTEMPT')=='1')
        signer=a.make_signer(os.environ.pop('KEY'),os.environ.pop('KID'),os.environ.pop('ISSUER'))
        return 0 if diagnose(a.transport(signer)) else 1
    except BaseException:
        print('GET-Diagnose gesperrt')
        return 1
if __name__=='__main__':sys.exit(main())
