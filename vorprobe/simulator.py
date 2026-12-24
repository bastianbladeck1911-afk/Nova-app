"""Anonyme Metadatenprüfung. Keine Schlüssel, Logs, Artefakte oder Weiterleitungen."""
import http.client
import json
import os
import ssl
import sys

RUN=51521773405
SOURCE='03cedb32f867c7d0182a9eed8f80fafb94c23d56'
BRANCH='pruefung/mond-landung-2412'
PATH='.github/workflows/mond-landung.yml'
STEP='App und neun Pflichtfälle im Simulator prüfen'


def require(valid):
    if not valid:
        raise ValueError()


def read(path):
    c=http.client.HTTPSConnection('api.github.com',timeout=15,context=ssl.create_default_context())
    try:
        c.request('GET',path,headers={'Accept':'application/vnd.github+json','User-Agent':'Landung-Status'})
        r=c.getresponse()
        require(r.status==200 and r.headers.get_content_type()=='application/json')
        data=r.read(2097153)
        require(len(data)<=2097152)
        return json.loads(data)
    finally:
        c.close()


def check(get,repo):
    path='/repos/'+repo+'/actions/runs/'+str(RUN)
    run=get(path)
    require(run['id']==RUN and run['event']=='push' and run['run_attempt']==1)
    require(run['head_sha']==SOURCE and run['head_branch']==BRANCH and run['path']==PATH)
    for k in ('repository','head_repository'):
        require(run[k]['id']==1495449950 and run[k]['full_name']==repo and run[k]['private'] is False)
    require(run['status']=='completed' and run['conclusion']=='success')
    data=get(path+'/attempts/1/jobs?per_page=100')
    require(data['total_count']==1 and len(data['jobs'])==1)
    job=data['jobs'][0]
    require(job['id']==159227033955 and job['run_id']==RUN and job['head_sha']==SOURCE and job['name']=='simulator')
    require(job['status']=='completed' and job['conclusion']=='success' and job['labels']==['macos-15-intel'])
    for name in ('Exakten öffentlichen Spielbaum ohne Anmeldung laden','Simulatorprojekt erzeugen',STEP):
        matches=[s for s in job['steps'] if s['name']==name]
        require(len(matches)==1 and matches[0]['status']=='completed' and matches[0]['conclusion']=='success')


if __name__=='__main__':
    try:
        check(read,os.environ['GITHUB_REPOSITORY'])
    except BaseException:
        sys.exit('Gesperrt · Simulatornachweis fehlt oder stimmt nicht überein')
    print('Simulatornachweis für den exakten öffentlichen Parent bestätigt')
