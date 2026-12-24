"""Nur synthetische Antworten. Keine Schlüssel oder Netzverbindungen."""
import contextlib
import copy
import datetime as dt
import io
import os
import sys
import unittest
from unittest.mock import patch
from urllib.parse import urlsplit, parse_qs

sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import apple as a
import freigabe as guard
import simulator as sim


def obj(kind,key,**attr):
    return dict(type=kind,id=key,attributes=attr)


def page(*items):
    return dict(data=list(items),links={},meta=dict(paging=dict(total=len(items))))


class Proof(unittest.TestCase):
    def setUp(self):
        self.mail='test'+chr(64)+'example.invalid'
        self.team='PROBETEAM1'
        self.p={'TeamIdentifier':[self.team],'ApplicationIdentifierPrefix':['PREFIX0001'],
                'ExpirationDate':dt.datetime(2099,1,1),
                'Entitlements':{'get-task-allow':False,'com.apple.developer.team-identifier':self.team,
                                'application-identifier':'PREFIX0001.'+a.BUNDLE}}
        self.groups=a.ROOT+'/betaGroups'
        self.auto='/v1/betaGroups/G/betaTesters'
        self.manual='/v1/betaGroups/H/betaTesters'
        self.all='/v1/betaTesters'
        self.builds='/v1/builds'
        self.queue=a.ROOT+'/buildUploads'
        self.version='/v1/builds/A/preReleaseVersion'
        self.detail='/v1/builds/A/buildBetaDetail'
        self.old='2026-12-16T10:00:00Z'
        self.seen='2026-12-23T22:55:30Z'
        self.person=obj('betaTesters','T',email=self.mail,state='INSTALLED')
        self.autoGroup=obj('betaGroups','G',isInternalGroup=True,hasAccessToAllBuilds=True,
                           publicLinkEnabled=False,createdDate=self.old)
        self.manualGroup=obj('betaGroups','H',isInternalGroup=True,hasAccessToAllBuilds=False,
                             publicLinkEnabled=False,createdDate=self.old)
        self.last=obj('builds','A',version=a.BASE,uploadedDate=self.seen,processingState='VALID',
                      buildAudienceType='INTERNAL_ONLY',expired=False)
        self.oldBuild=obj('builds','B',version='202612161000',uploadedDate=self.old,processingState='VALID')
        self.lastUpload=obj('buildUploads','U',cfBundleVersion=a.BASE,cfBundleShortVersionString='1.1.0',
                            platform='IOS',state={'state':'COMPLETE'},createdDate=self.seen)
        self.db={a.ROOT:dict(data=obj('apps',a.APP,bundleId=a.BUNDLE)),
          '/v1/bundleIds':page(obj('bundleIds','B',identifier=a.BUNDLE,platform='IOS')),
          '/v1/bundleIds/B/profiles':page(obj('profiles','P',profileType='IOS_APP_STORE',
                                              profileState='ACTIVE',profileContent='probe')),
          self.groups:page(self.autoGroup,self.manualGroup),self.manual:page(copy.deepcopy(self.person)),
          self.auto:page(copy.deepcopy(self.person)),self.all:page(self.person),
          self.builds:page(self.oldBuild,self.last),
          self.version:dict(data=obj('preReleaseVersions','V',platform='IOS',version='1.1.0')),
          self.detail:dict(data=obj('buildBetaDetails','D',internalBuildState='IN_BETA_TESTING')),
          'access':page(obj('builds','A',version=a.BASE)),self.queue:page(self.lastUpload)}
        self.wanted='A'
        self.calls=[]
        self.output=io.StringIO()
        cm=contextlib.redirect_stdout(self.output)
        cm.__enter__()
        self.addCleanup(cm.__exit__,None,None,None)

        self.when=a.date('2026-12-24T09:00:00Z')
        self.clock=patch.object(guard,'now',return_value=self.when)
        self.clock.start()
        self.addCleanup(self.clock.stop)
        self.record=dict(guard.FACTS,checkedUTC='2026-12-24T09:00:00Z')
        previous=[obj('buildUploads','old'+str(i),cfBundleVersion=str(i),
                      cfBundleShortVersionString='1.0.0',platform='IOS',
                      state=dict(state='FAILED' if i==5 else 'COMPLETE'),createdDate=self.old)
                  for i in range(1,10)]
        self.previous=previous
        self.db[self.queue]=page(*previous,self.lastUpload)
        a.http_status=None

    def get(self,url):
        parsed=urlsplit(url)
        path=parsed.path
        fields=parse_qs(parsed.query)
        self.calls.append(path)
        if path==self.builds:
            self.assertEqual(fields['filter[app]'],[a.APP])
            if 'filter[betaGroups]' in fields and 'filter[id]' not in fields:
                self.assertEqual(fields['filter[betaGroups]'],['H'])
                return self.db.get('manualBuilds',page())
            if 'filter[id]' in fields:
                self.assertEqual(fields['filter[id]'],[self.wanted])
                self.assertEqual(fields['filter[betaGroups]'],['G'])
                path='access'
        if path==self.all:
            self.assertEqual(fields['filter[apps]'],[a.APP])
        return copy.deepcopy(self.db[path])

    def probe(self,get=None,history=None):
        return guard.verify(get or self.get,self.team,self.mail,self.when,
                            [] if history is None else history,lambda _:self.p)

    def test_anchor(self):
        history=[]
        for _ in range(2):
            self.assertEqual(self.probe(history=history),a.TARGET)
        self.assertRaises(ValueError,self.probe,history=history)
        for key in [self.auto,self.manual,self.all,self.groups]:self.assertEqual(self.calls.count(key),4)
        self.assertNotIn(self.mail,self.output.getvalue())

    def test_observation(self):
        def read(created='2026-12-24T09:01:00Z'):
            return guard.observation(a.json.dumps(self.record),created)
        self.assertEqual(read(),self.when)
        for key,value in self.record.items():
            with patch.dict(self.record,{key:'wrong'}):
                self.assertRaises(ValueError,read)
        for created in ('2026-12-24T09:05:01Z','2026-12-24T08:59:59Z'):
            self.assertRaises(ValueError,read,created)
        for offset in (-1,901):
            with patch.object(guard,'now',return_value=self.when+dt.timedelta(seconds=offset)):
                self.assertRaises(ValueError,read)
                self.assertRaises(ValueError,self.probe)
        with patch.dict(self.record,checkedUTC='2026-12-24T08:46:00Z'):
            self.assertRaises(ValueError,read,'2026-12-24T08:47:00Z')

    def test_queue(self):
        self.reject(self.db,**{self.queue:page()})
        for state in ('AWAITING_UPLOAD','PROCESSING','UNKNOWN','FAILED'):
            self.reject(self.lastUpload['attributes'],state=dict(state=state))
        for state in ('COMPLETE','FAILED','PROCESSING'):
            new=obj('buildUploads','extra',cfBundleVersion=a.TARGET,platform='IOS',
                    state=dict(state=state),createdDate=self.seen)
            self.reject(self.db,**{self.queue:page(*self.previous,self.lastUpload,new)})
        self.reject(self.previous[4]['attributes'],cfBundleVersion='7')
        self.reject(self.lastUpload['attributes'],cfBundleShortVersionString='1.0.0')

    def test_denied(self):
        def denied(url):
            if urlsplit(url).path==path:
                a.http_status=status
                raise a.HTTPFailure(status)
            return self.get(url)
        status=403
        for path in (self.groups,self.manual,self.auto,self.all,self.builds,self.detail,a.ROOT):
            self.assertRaises(a.HTTPFailure,self.probe,denied)
        path=self.queue
        history=[]
        self.assertEqual(self.probe(denied,history),a.TARGET)
        self.assertIsNone(history[0][2])
        self.assertRaises(ValueError,self.probe,self.get,history)
        self.assertEqual(self.probe(denied,history),a.TARGET)
        with patch.dict(self.last['attributes'],processingState='PROCESSING'):
            self.assertRaises(ValueError,self.probe,denied)
        for status in (401,404,429,500):
            self.assertRaises(a.HTTPFailure,self.probe,denied)

    def test_second_page_denied(self):
        def partial(url):
            if urlsplit(url).path!=self.queue:return self.get(url)
            if 'cursor=' in url:
                a.http_status=403
                raise a.HTTPFailure(403)
            data=page(self.lastUpload)
            data['meta']['paging']['total']=10
            data['links']['next']='https://'+a.HOST+url+'&cursor=next'
            return data
        self.assertRaises(a.HTTPFailure,self.probe,partial)

    def test_between(self):
        history=[]
        self.probe(history=history)
        with patch.dict(self.oldBuild['attributes'],version='202612161001'):
            self.assertRaises(ValueError,self.probe,self.get,history)
        with patch.dict(self.autoGroup['attributes'],createdDate='2026-12-16T08:00:00Z'):
            self.assertRaises(ValueError,self.probe,self.get,history)

    def test_first_run(self):
        run=dict(id=10,head_sha='source',head_branch=guard.BRANCH,run_attempt=1,
                 event='push',status='in_progress',path='.github/workflows/landung-intern.yml',
                 actor=dict(id=285071653),repository=dict(id=1495449950),created_at=self.record['checkedUTC'])
        data=dict(total_count=1,workflow_runs=[run])
        def check():return guard.first_run(lambda _:data,'project','10','source')
        self.assertEqual(check(),self.record['checkedUTC'])
        for key in run:
            with patch.dict(run,{key:None}):
                self.assertRaises((ValueError,TypeError),check)
        with patch.dict(data,total_count=2):self.assertRaises(ValueError,check)

    def reject(self,record,**changes):
        with patch.dict(record,changes):
            self.assertRaises((ValueError,KeyError,TypeError),self.probe)

    def test_target(self):
        self.reject(self.db[a.ROOT]['data'],id='other')
        self.reject(self.db[a.ROOT]['data']['attributes'],bundleId='other')
        self.reject(self.p,TeamIdentifier=['OTHERTEAM1'])
        self.reject(self.p,ExpirationDate=dt.datetime(2001,1,1))
        self.reject(self.p['Entitlements'],**{'application-identifier':'wrong'})
        self.reject(self.db,**{'/v1/bundleIds/B/profiles':page()})

    def test_groups(self):
        for g in (self.autoGroup,self.manualGroup):
            for key,invalid in [('isInternalGroup',False),('isInternalGroup',None),
                                ('publicLinkEnabled',True),('publicLinkEnabled',None),
                                ('hasAccessToAllBuilds',None),('hasAccessToAllBuilds',1),
                                ('createdDate',self.seen)]:
                self.reject(g['attributes'],**{key:invalid})
        self.reject(self.manualGroup['attributes'],hasAccessToAllBuilds=True)
        self.reject(self.autoGroup['attributes'],hasAccessToAllBuilds=False)
        other=dict(self.manualGroup,id='other')
        self.reject(self.db,**{self.groups:page(self.autoGroup,self.manualGroup,other)})
        self.reject(self.db,**{self.groups:page(self.autoGroup)})
        self.reject(self.db,**{self.auto:page()})
        self.reject(self.db,**{self.manual:page()})
        self.reject(self.db,manualBuilds=page(self.last))

    def test_identity(self):
        for path in (self.auto,self.manual,self.all):
            for person in (dict(self.person,id='unknown'),
                           obj('betaTesters','T',email='other'+self.mail,state='INSTALLED'),
                           obj('betaTesters','T',email=None,state='INSTALLED')):
                self.reject(self.db,**{path:page(person)})
            for state in ('INVITED','NOT_INVITED','REVOKED','UNKNOWN',None):
                self.reject(self.db,**{path:page(obj('betaTesters','T',email=self.mail,state=state))})
            self.reject(self.db,**{path:page(self.person,dict(self.person,id='second'))})
        self.reject(self.db,**{self.all:page()})
        self.assertNotIn(self.builds,self.calls)

    def test_status(self):
        self.reject(self.db,access=page())
        self.reject(self.db,access=page(obj('builds','A',version='1')))
        self.reject(self.db[self.detail]['data']['attributes'],internalBuildState='READY_FOR_BETA_TESTING')
        self.reject(self.db[self.version]['data']['attributes'],platform='MAC_OS')
        self.reject(self.db[self.version]['data']['attributes'],version='1.0.0')
        self.reject(self.last['attributes'],buildAudienceType='APP_STORE_ELIGIBLE')
        self.reject(self.last['attributes'],expired=True)

    def test_unexpected(self):
        self.reject(self.db,**{self.builds:page(self.oldBuild)})
        self.reject(self.db,**{self.builds:page(self.last,dict(self.last,id='duplicate'))})
        for v in ('202612240001',None,'','1.2','202612232253'):
            self.reject(self.oldBuild['attributes'],version=v)
        for t in (self.seen,'2026-12-24T05:30:00Z','2026-12-16T10:00:00'):
            self.reject(self.oldBuild['attributes'],uploadedDate=t)
        for state in ('PROCESSING','UNKNOWN',None):
            self.reject(self.oldBuild['attributes'],processingState=state)

    def test_pagination(self):
        self.reject(self.db[self.groups]['meta']['paging'],total=3)
        self.reject(self.db[self.groups]['links'],next='wrong')
        self.reject(self.db[self.groups]['meta']['paging'],nextCursor='stale')
        self.reject(self.db,**{self.groups:page(self.autoGroup,self.autoGroup)})
        def paged(url):
            if urlsplit(url).path!=self.groups:
                return self.get(url)
            if 'cursor=' in url:
                data=page(self.manualGroup)
            else:
                data=page(self.autoGroup)
                data['links']['next']='https://'+a.HOST+url+'&cursor=second'
            data['meta']['paging']['total']=2
            return data
        self.probe(paged)


    def test_changed(self):
        def changed(url):
            data=self.get(url)
            if urlsplit(url).path==self.manual and self.calls.count(self.manual)==2:
                return page()
            return data
        self.assertRaises(ValueError,self.probe,changed)

    def test_other_routes(self):
        env=dict(GITHUB_ACTIONS='true',GITHUB_RUN_ATTEMPT='1',GITHUB_EVENT_NAME='push',
                 GITHUB_REPOSITORY_ID='1495449950',GITHUB_ACTOR_ID='285071653',
                 GITHUB_REPOSITORY_OWNER_ID='285071653',GITHUB_JOB='intern',SIMULATOR_SHA=sim.SOURCE)
        with patch.dict(os.environ,env,clear=True),patch.object(sys,'platform','darwin'):
            for ref in ('heads/main','heads/freigabe/lichtreflex-guard-2312','heads/pruefung/mond-landung-2412',
                        'heads/pruefung/lichtreflex-status-wiederholung-2312','tags/neu'):
                os.environ['GITHUB_REF']='refs/'+ref
                self.assertRaises(ValueError,a.context,guard.BRANCH,'intern')
            os.environ['GITHUB_REF']='refs/heads/'+guard.BRANCH
            a.context(guard.BRANCH,'intern')
            os.environ['GITHUB_RUN_ATTEMPT']='2'
            self.assertRaises(ValueError,a.context,guard.BRANCH,'intern')

class Simulator(unittest.TestCase):
    def test_run(self):
        repo='synthetic'
        project=dict(id=1495449950,full_name=repo,private=False)
        passed=dict(status='completed',conclusion='success')
        run=dict(id=sim.RUN,head_sha=sim.SOURCE,head_branch=sim.BRANCH,path=sim.PATH,event='push',
                 run_attempt=1,repository=project,head_repository=project,**passed)
        steps=[dict(name=n,**passed) for n in ('Exakten öffentlichen Spielbaum ohne Anmeldung laden',
                                               'Simulatorprojekt erzeugen',sim.STEP)]
        job=dict(id=159227033955,name='simulator',run_id=sim.RUN,head_sha=sim.SOURCE,labels=['macos-15-intel'],steps=steps,**passed)
        jobs=dict(total_count=1,jobs=[job])
        def get(path):
            return jobs if '/jobs?' in path else run
        sim.check(get,repo)
        for obj_,k,v in [(run,'status','queued'),(run,'conclusion','failure'),(run,'run_attempt',2),
                         (run,'head_sha','other'),(run,'path','old'),(run,'event','workflow_dispatch'),
                         (run,'head_branch','pruefung/mond-kepler-b1b37fb'),(run,'id',51502571166),
                         (job,'id',0),(job,'conclusion','skipped'),(job,'labels',['self-hosted']),(jobs,'total_count',2),
                         (job,'steps',steps[:-1]),(steps[2],'conclusion','skipped'),(project,'id',0)]:
            with patch.dict(obj_,{k:v}):
                self.assertRaises(ValueError,sim.check,get,repo)


if __name__=='__main__':
    unittest.main()
