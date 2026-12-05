"""Evaluate this pass's saved Lens observations; never uses historical traces."""
import datetime, hashlib, json, math
from pathlib import Path
REPO=Path(__file__).resolve().parents[3]
R=REPO/'docs/evidence/2026-12-05/lens-preview'
def read(n): return json.loads((R/(n+'.json')).read_text())
def close(a,b,tol=1e-6): return len(a)==len(b) and all(abs(x-y)<=tol for x,y in zip(a,b))
checks=[]
def check(name,ok,evidence,details=None):
 checks.append(dict(name=name,status='pass' if ok else 'fail',evidence=evidence,details=details))
direct=read('final-reachy-direct-release-trace')
active=[x for x in direct if x['active']]
last=active[-1]; released=[x for x in direct if x['monotonicTimeMs']>last['monotonicTimeMs']]
check('Reachy native right-hand aim and tracked displacement',bool(active) and abs(last['targetPoint'][0]+.22)<1e-4 and abs(last['pose'][0])>.1,'final-reachy-direct-release-trace.json')
check('Release freezes output',len(released)>10 and all(not x['active'] and close(x['pose'],last['pose']) for x in released),'final-reachy-direct-release-trace.json',{'releasedRows':len(released)})
ack=read('final-reachy-ack-trace'); antenna=max(abs(x['pose'][2]) for x in ack)
check('Reachy acknowledgement rendered',antenna>.15 and all(abs(x['rendererJointAngles'][2]-x['pose'][2])<1e-5 for x in ack),'final-reachy-ack-trace.json',{'peakAntennaRad':antenna})
rh=read('final-reachy-ack-held'); ls=read('final-lamp-held-switch'); lf=read('final-lamp-fresh-ack')
check('Held device switch preserves target ID and exact point',rh['targetId']==ls['targetId'] and rh['targetPoint']==ls['targetPoint'],'final-reachy-ack-held.json; final-lamp-held-switch.json')
switch=read('final-lamp-held-switch-trace'); lamp=[x for x in switch if x['device']=='lamp']
check('Held device switch cannot restart',lamp and all(not x['active'] and close(x['pose'],lamp[0]['pose']) for x in lamp),'final-lamp-held-switch-trace.json')
check('Lamp fresh release and pinch enables aim',lf['active'] and lf['device']=='lamp' and abs(lf['pose'][0])>.1 and close(lf['targetPoint'],ls['targetPoint']),'final-lamp-fresh-ack.json')
check('Lamp acknowledgement explicitly unsupported',lf['action']=='acknowledge' and bool(lf['ignoredCapabilities']) and not lf['beamSupported'],'final-lamp-fresh-ack.json; final-lamp-ack-preview.png',lf['ignoredCapabilities'])
for prefix in ['action','target']:
 s=read('final-'+prefix+'-held-switch')
 check('Held '+prefix+' switch requires fresh clutch',not s['active'] and not s['ready'] and s['inputHeld'],'final-'+prefix+'-held-switch.json')
ex=read('final-lamp-exhibit'); edge=read('final-lamp-unreachable')
check('Two distinct front-facing target IDs',lf['targetId']!=ex['targetId'] and lf['renderer']['fpvTargetInFront'] and ex['renderer']['fpvTargetInFront'] and ex['active'],'final-lamp-fresh-ack.json; final-lamp-exhibit.json',{'ids':[lf['targetId'],ex['targetId']],'forwardDots':[lf['renderer']['targetForwardDot'],ex['renderer']['targetForwardDot']]})
check('Lamp out-of-range target is marked and bounded',not edge['reachable'] and edge['requestedAim']['yaw']>.60 and abs(edge['pose'][0]-.523599)<1e-6,'final-lamp-unreachable.json; final-lamp-limit-clear-preview.png',{'requestedYawRad':edge['requestedAim']['yaw'],'boundedYawRad':edge['pose'][0]})
cut=read('final-continuous-cut-trace'); ci=next(i for i,x in enumerate(cut) if x['inputCut']); si=next(i for i in range(ci,len(cut)) if not cut[i]['active']); ri=next(i for i in range(si,len(cut)) if not cut[i]['inputCut']); lastInput=cut[ci-1]['monotonicTimeMs']; delay=cut[si]['monotonicTimeMs']-lastInput
check('200ms stale watchdog stops active input stream',cut[ci]['active'] and 'stale input' in cut[si]['reason'] and 200<=delay<=280,'final-continuous-cut-trace.json',{'stopAfterLastObservedDeliveredFrameMs':delay,'stopAfterCutMs':cut[si]['monotonicTimeMs']-cut[ci]['monotonicTimeMs']})
check('Restored input cannot restart while held',all(not x['active'] and close(x['pose'],cut[si]['pose']) for x in cut[si:]) and any(x['inputHeld'] for x in cut[ri:]),'final-continuous-cut-trace.json')
st=read('final-stop-held-trace'); stopi=next(i for i,x in enumerate(st) if x['reason'].startswith('operator STOP'))
check('STOP freezes active controller without held restart',st[stopi-1]['active'] and all(not x['active'] and close(x['pose'],st[stopi]['pose']) for x in st[stopi:]),'final-stop-held-trace.json')
traceNames=['final-reachy-direct-release-trace','final-reachy-ack-trace','final-lamp-held-switch-trace','final-lamp-fresh-ack-trace','final-action-held-switch-trace','final-target-held-switch-trace','final-lamp-exhibit-trace','final-lamp-unreachable-trace','final-continuous-cut-trace','final-stop-held-trace']
limits={'reachy':[[-.65,.65],[-.3,.3],[-.6,.6],[-.6,.6]],'lamp':[[-.523599,.523599],[.174533,.235],[-.105,.105],[-.035,.035],[0,0]]}
metrics=[]; bounds=True; safe=True; readback=0; rate=0
for name in traceNames:
 d=read(name);gaps=[];rates=[]
 for x in d:
  safe &= not x['hardware'] and not x['remoteNetworking'] and x['base']['forward']==0 and x['base']['yaw']==0
  bounds &= all(lo-1e-8<=v<=hi+1e-8 for v,(lo,hi) in zip(x['pose'],limits[x['device']]))
  readback=max(readback,max(abs(a-b) for a,b in zip(x['pose'],x['rendererJointAngles'])))
 for a,b in zip(d,d[1:]):
  dt=(b['monotonicTimeMs']-a['monotonicTimeMs'])/1000;gaps.append(dt*1000)
  if dt>1e-7 and a['epoch']==b['epoch'] and a['device']==b['device']:
   rates.append(max(abs(x-y)/dt for x,y in zip(a['pose'],b['pose'])))
 rate=max(rate,max(rates,default=0));metrics.append({'file':name+'.json','rows':len(d),'activeRows':sum(x['active'] for x in d),'maxFrameGapMs':max(gaps),'maxJointRateRadS':max(rates,default=0)})
check('Joint limits and 0.6 rad/s rate bound',bounds and rate<=.60001,traceNames,{'maxRateRadS':rate})
check('Requested versus rendered transform readback retained',readback<1e-5,traceNames,{'maxJointReadbackErrorRad':readback})
check('Physical output and remote networking remain off',safe,traceNames)
check('Primary captured control traces stay below stale frame-gap threshold',all(m['maxFrameGapMs']<=200 for m in metrics),traceNames)
audits=list(R.glob('final-*-audit.json'))+list(R.glob('saved-*-audit.json'));textFailures=[]
for f in audits:
 for t in json.loads(f.read_text())['texts']:
  if t['lastGlyph'].get('error') or t['box']['height']>t['rect']['height']+.01 or t['box']['width']>t['rect']['width']+.01 or t['verticalOverflow']!=1 or t['sizeToFit']:
   textFailures.append({'file':f.name,'name':t['name'],'text':t['text']})
check('All 23 text elements fit in sampled device/action/safety states',not textFailures,[f.name for f in audits],{'stateAudits':len(audits),'failures':textFailures})
layout=read('saved-layout-audit');fixed=read('saved-fixed-panels-audit')
check('Nine stock controls remain Direct|Indirect pinch only',len(fixed['buttons'])==9 and all(x['targetingMode']==3 for x in fixed['buttons']),'saved-fixed-panels-audit.json')
records=read('interaction-records'); pressed=set()
for key,record in records.items():
 if not key.startswith('final'):continue
 if record['result'].get('isError'):continue
 for action in record['args']['actions']:
  if action['action']=='Pinch' and action.get('uniqueId'):pressed.add(action['uniqueId'])
buttonIds={x['summary']['uniqueId'] for x in read('saved-interaction-geometry')['data']['sceneObjects']['matches'] if 'Button' in x['summary']['componentTypes']}
check('All nine controls exercised through native IK pinch',len(buttonIds)==9 and buttonIds.issubset(pressed),'interaction-records.json',{'controlsExercised':len(buttonIds & pressed)})
check('Four fixed panels reject synthetic drag and rotation',layout['panels']==fixed['panels'] and len(fixed['manipulations'])==4 and all(not x['enabled'] and not x['translate'] and not x['rotate'] and not x['scale'] for x in fixed['manipulations']),'saved-layout-audit.json; saved-fixed-panels-audit.json; additional-interaction-records.json')
expected={'ReachableServiceHeader':([0,31,-110],[50,10,42]),'ReachableControlPanel':([-23,-15,-130],[32,42,42]),'ReachableFPVPanel':([21,-1,-132],[28,27,42]),'ReachableAimStatus':([21,-27,-134],[28,22,42])}
geometry=read('saved-interaction-geometry')['data']['sceneObjects']['matches'];frameResults=[]
for obj in geometry:
 n=obj['summary']['name']
 if n not in expected:continue
 center,extent=expected[n]; mi=obj['bounds']['min'];ma=obj['bounds']['max'];expectedMin=[p-e/2 for p,e in zip(center,extent)];expectedMax=[p+e/2 for p,e in zip(center,extent)]; actualMin=[mi[k] for k in 'xyz'];actualMax=[ma[k] for k in 'xyz']
 frameResults.append({'name':n,'expectedMin':expectedMin,'expectedMax':expectedMax,'actualMin':actualMin,'actualMax':actualMax,'pass':close(expectedMin,actualMin,1e-4) and close(expectedMax,actualMax,1e-4)})
check('Four panel aggregate XYZ bounds match independent expected dimensions',len(frameResults)==4 and all(x['pass'] for x in frameResults),'saved-interaction-geometry.json',{'panels':frameResults,'zDerivation':'Disabled IK plane volume still included by aggregate query: 2*(FrameConstants.nearFieldInteractionZoneDistance 15 + IK hysteresis 6)=42 cm. Actual Frame collider depth is 1 cm, independently checked below.'})
disjoint=all(any(a['actualMax'][axis]<b['actualMin'][axis] or b['actualMax'][axis]<a['actualMin'][axis] for axis in [0,1]) for i,a in enumerate(frameResults) for b in frameResults[i+1:])
check('Four panel XY envelopes remain disjoint',disjoint,'saved-interaction-geometry.json')
colliderChecks=[]
for c in fixed['colliders']:
 if c['name'] in expected:
  e=expected[c['name']][1];colliderChecks.append(close([c['size'][k] for k in 'xyz'],[e[0],e[1],1],1e-4))
check('Actual Frame collider depth is 1cm; interaction planes disabled',len(colliderChecks)==4 and all(colliderChecks) and all(not p['enabled'] for p in fixed['planes']),'saved-fixed-panels-audit.json')
end=read('final-state');check('Final controls released, stopped and input restored',not end['active'] and not end['inputHeld'] and not end['inputCut'] and not end['hardware'],'final-state.json')
check('Debugger daemon cleaned up',read('debugger-cleanup')['daemon']=='stopped','debugger-cleanup.json')
check('Saved visible preview startup clean',read('saved-startup')['status']=='success' and not read('saved-startup')['errors'],'saved-startup.json')

recorded=read('results')
for name,digest in recorded['hashes'].items():
 if name.startswith('Assets/Scripts/'):
  path=REPO/'specs/lens'/name
  check('Source hash: '+name,hashlib.sha256(path.read_bytes()).hexdigest()==digest,'results.json')
summary={'status':'pass' if all(c['status']=='pass' for c in checks) else 'fail','passed':sum(c['status']=='pass' for c in checks),'total':len(checks),'failed':[c for c in checks if c['status']!='pass'],'scope':'Revalidates recorded Dec 5 observations and public authored-source hashes; does not run Lens Preview or validate the undistributed inherited scene'}
print(json.dumps(summary,indent=2))
raise SystemExit(0 if summary['status']=='pass' else 1)
