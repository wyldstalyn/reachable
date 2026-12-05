#!/usr/bin/env python3
"""Derive assertions from recorded Preview data; never generate observations."""
import importlib.util,json,math
from pathlib import Path
p=Path(__file__).resolve().parents[3]/'docs/evidence/2026-12-04/lens-preview'
spec=importlib.util.spec_from_file_location('trace_check',Path(__file__).with_name('check-preview-trace.py'))
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
def read(name,kind='snapshot'):return json.loads((p/(name+'-'+kind+'.json')).read_text())
checks={f.name:m.validate(json.loads(f.read_text())) for f in sorted(p.glob('*-trace.json'))}
def eq(a,b,tol=1e-6):return len(a)==len(b) and all(abs(x-y)<tol for x,y in zip(a,b))
before=read('before-held-switch');switch=read('lamp-switch-held');hold=read('lamp-continued-hold');fresh=read('lamp-fresh-clutch')
cut=read('lamp-drive-cut','trace');ci=next(i for i,r in enumerate(cut) if r['inputCut']);si=next(i for i in range(ci,len(cut)) if not cut[i]['active'])
ack=read('reachy-ack','trace');lamp=read('lamp-ack','trace');stop=read('stop-held','trace');sti=next(i for i,r in enumerate(stop) if r['reason'].startswith('operator STOP'))
released=read('reachy-released');driven=read('reachy-held-displaced');edge=read('lamp-unreachable');restored=read('lamp-restored-held')
cases={
 'reachy_hand_displaces_target':driven['active'] and driven['targetId']=='exhibit-02' and driven['targetPoint'][0]>.5,
 'release_stops_and_holds_pose':not released['active'] and eq(released['pose'],driven['pose']),
 'held_switch_preserves_target':switch['device']=='lamp' and switch['targetId']==before['targetId'] and eq(switch['targetPoint'],before['targetPoint']),
 'continued_hold_after_switch_cannot_drive':not switch['active'] and not hold['active'] and not hold['ready'] and eq(switch['pose'],hold['pose']),
 'fresh_clutch_drives_lamp':fresh['active'] and fresh['device']=='lamp',
 'input_cut_watchdog_stops_without_ui_suppression':cut[ci]['active'] and not cut[si]['active'] and 'stale' in cut[si]['reason'] and not any(r['uiSuppressed'] for r in cut[ci:si+1]),
 'restore_held_does_not_restart':restored['inputHeld'] and not restored['active'] and not restored['inputCut'],
 'lamp_unreachable_not_silently_reached':not edge['reachable'] and abs(edge['pose'][0]-.523599)<1e-6 and edge['requestedAim']['yaw']>.6,
 'reachy_antenna_acknowledgement_rendered':any(r['device']=='reachy' and r['action']=='acknowledge' and r['active'] and abs(r['rendererJointAngles'][2])>.15 for r in ack),
 'lamp_ack_unsupported_explicit':any(r['device']=='lamp' and r['active'] and r['action']=='acknowledge' and any('unsupported' in s for s in r['ignoredCapabilities']) for r in lamp),
 'operator_stop_from_active':sti>0 and stop[sti-1]['active'] and not stop[sti]['active'],
 'held_after_stop_cannot_restart':all(not r['active'] for r in stop[sti:]) and stop[-1]['inputHeld'],
 'final_idle_motors_off':not read('final-idle')['active'] and not read('final-idle')['hardware'] and not read('final-idle')['inputCut']
}
result={'status':'partial','source':'real Lens Studio Preview 1 with synthetic IK hand input','assertions':cases,
 'assertions_passed':sum(cases.values()),'assertions_total':len(cases),'trace_checks':checks,
 'watchdog':{'configured_ms':200,'last_pre_cut_record_ms':cut[ci-1]['monotonicTimeMs'],'cut_ms':cut[ci]['monotonicTimeMs'],'first_stopped_ms':cut[si]['monotonicTimeMs'],'elapsed_since_last_pre_cut_record_ms':cut[si]['monotonicTimeMs']-cut[ci-1]['monotonicTimeMs'],'note':'Frame-sampled observation, not a hard real-time latency certification.'},
 'antenna_peak_rad':max(abs(r['rendererJointAngles'][2]) for r in ack if r['device']=='reachy'),
 'limitations':['Later held sequences contain frame gaps and stale stops; smooth continuous-control performance not established.','Reachy edge target classified reachable but late-run convergence interrupted; not counted as a convergence pass.','Native tracking-loss injection and pending old-packet delivery not exercised; offline coverage separate.','Four fixed Frame pinches subsequently completed with unchanged transforms; aggregate size checks remain incomplete.','Final UI audit found clipped instructions and limitations.','No physical sensors, SPECS hardware, networking or actuation verified.']}
# Read-only: validate saved observations without rewriting the evidence.
print(json.dumps({k:result[k] for k in ['status','assertions','watchdog','antenna_peak_rad']},indent=2))
print('trace failures',[(k,v['errors'][:2]) for k,v in checks.items() if not v['passed']])

raise SystemExit(0 if all(cases.values()) and all(v["passed"] for v in checks.values()) else 1)
