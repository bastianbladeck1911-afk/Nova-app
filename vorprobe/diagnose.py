"""Nur Aggregatzahlen. Keine Freigabe aus der Diagnose ableiten."""
import os
import sys
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import apple as a


def classify(attrs,expected):
    try:
        match=a.email(attrs.get('email'))==expected
    except ValueError:
        match=None
    return match,attrs.get('state') in ('ACCEPTED','INSTALLED')


def report(label,data):
    print(label,'gesamt',len(data),'erwartet',sum(m is True for m,_ in data.values()),
          'andere',sum(m is False for m,_ in data.values()),
          'unbekannt',sum(m is None for m,_ in data.values()),
          'ausstehend oder inaktiv',sum(not active for _,active in data.values()),flush=True)


def diagnose(get,expected):
    expected=a.email(expected)
    a.stage='Gruppenliste'
    groups=list(a.rows(get,a.ROOT+'/betaGroups','betaGroups','name,isInternalGroup,hasAccessToAllBuilds'))
    inside=[(gid,g) for gid,g in groups if g.get('isInternalGroup') is True]
    unknown=sum(type(g.get('isInternalGroup')) is not bool for _,g in groups)
    builtin=sum(g.get('name')==a.BUILTIN for _,g in inside)
    auto=[g.get('hasAccessToAllBuilds') for _,g in inside]
    missing=sum(type(v) is not bool for v in auto)
    print('Gruppen gesamt',len(groups),'intern',len(inside),'Typ unbekannt',unknown,
          'automatisch ja',sum(v is True for v in auto),'nein',sum(v is False for v in auto),
          'fehlend oder ungültig',missing,'Standardname intern',builtin,flush=True)
    members={}
    delivery={}
    conflict=False
    for gid,g in inside:
        a.stage='Interne Mitglieder'
        for tid,t in a.rows(get,'/v1/betaGroups/'+gid+'/betaTesters','betaTesters','email,state'):
            info=classify(t,expected)
            conflict |= tid in members and members[tid]!=info
            members[tid]=info
            if g.get('name')==a.BUILTIN or g.get('hasAccessToAllBuilds') is True:
                delivery[tid]=info
    report('Intern eindeutig gezählt',members)
    report('Standard oder automatisch',delivery)
    a.stage='Appweite Tester'
    alltest={tid:classify(t,expected) for tid,t in a.rows(get,'/v1/betaTesters','betaTesters',
                                                         'email,state',{'filter[apps]':a.APP})}
    report('Appweit einschließlich extern',alltest)
    a.stage='Gruppentyp fehlt'
    a.require(not unknown)
    a.stage='Automatikangabe fehlt'
    a.require(not missing)
    a.stage='Standardname fehlt oder mehrfach'
    a.require(builtin==1)
    a.stage='Empfängerkreis leer oder mehrfach'
    a.require(len(delivery)==1)
    a.stage='Tester abweichend oder ausstehend'
    a.require(list(delivery.values())==[(True,True)])
    a.stage='Interne Mitglieder widersprüchlich'
    a.require(not conflict and all(alltest.get(k)==v for k,v in members.items()))
    a.stage='Gruppenumfang'
    a.audience(get,expected)


if __name__=='__main__':
    sys.exit(a.main(diagnose))
