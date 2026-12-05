// Behavioral TypeScript port of private-teleop/src/hand-intent-session.js.
// See port-evidence.json for exact source provenance and differential results.
import {IntentController, TARGETS, WATCHDOG_MS} from './ReachableIntentCore';
import type {DeviceId, TargetKey, IntentAction, HandSource, IntentSnapshot, HandFrame} from './ReachableIntentCore';

// Portable state behind the native hand adapter. No Lens, browser or motor APIs.
// Only beginPinch() authorizes a gesture; a polled held hand cannot start motion.
export class HandIntentSession {
  source: HandSource;
  control: IntentController;
  sequence: number;
  lastFrame: number | null;
  engaged: boolean;
  anchor: number[] | null;
  constructor(source: HandSource='lens_preview_synthetic_hand') {
    if(!['lens_preview_synthetic_hand','specs_hand_tracking'].includes(source)) throw Error('Invalid hand source');
    this.source=source; this.control=new IntentController(); this.sequence=0;
    this.lastFrame=null; this.engaged=false; this.anchor=null;
    this.selectTarget('visitor');
  }
  snapshot(): IntentSnapshot {return this.control.snapshot();}
  stop(reason='released'): IntentSnapshot {this.engaged=false;this.anchor=null;this.control.stop(reason);return this.snapshot();}
  selectTarget(key: TargetKey): IntentSnapshot {
    this.stop('target changed');
    const t=TARGETS[key];
    if(!t) throw Error('Unknown scene target');
    this.control.selectTarget(t.id,t.point,t.action);
    return this.snapshot();
  }
  selectDevice(device: DeviceId): IntentSnapshot {
    this.stop('device switched');this.control.select(device);this.sequence=0;
    return this.snapshot();
  }
  // Additive UI helper. Equivalent to the canonical stop + selectTarget calls;
  // an action change must invalidate the clutch while preserving target identity.
  selectAction(action: IntentAction): IntentSnapshot {
    this.stop('action changed');
    const intent = this.control.intent;
    this.control.selectTarget(intent.targetId, intent.target, action);
    return this.snapshot();
  }
  beginPinch(now: number,tracked: boolean): boolean {
    if(this.engaged) return false; // Duplicate event must not reset the frozen frame.
    if(!tracked || !Number.isFinite(now) || this.lastFrame===null ||
      now<this.lastFrame || now-this.lastFrame>WATCHDOG_MS || !this.control.ready) {
      this.stop('release then pinch to arm');return false;
    }
    this.engaged=true;this.anchor=this.control.intent.target.slice();return true;
  }
  step(now: number,{tracked,pinching,offset=[0,0,0]}: HandFrame): IntentSnapshot {
    if(!Number.isFinite(now) || (this.lastFrame!==null &&
      (now<this.lastFrame || now-this.lastFrame>WATCHDOG_MS))) {
      this.stop('frame gap · release to arm');
    }
    this.lastFrame=Number.isFinite(now)?now:null;
    if(!tracked) this.stop('tracking lost');
    if(!pinching) this.engaged=false;
    // Stop BEFORE receive/tick: a held sample must never briefly activate without
    // a fresh native pinch event and its captured coordinate frame.
    if(pinching && !this.engaged) return this.stop('release then pinch to arm');
    const validOffset=Array.isArray(offset)&&offset.length===3&&offset.every(Number.isFinite);
    if(pinching && !validOffset) return this.stop('invalid hand displacement');
    const intent=this.control.intent;
    const target=pinching ? this.anchor!.map((v,i)=>v+offset[i]) : intent.target;
    this.control.receive({epoch:this.control.epoch,seq:this.sequence++,time:now,
      source:this.source,held:pinching,tracked,targetId:intent.targetId,
      target,action:intent.action},now);
    const state=this.control.tick(now);
    if(!state.active && pinching) {this.engaged=false;this.anchor=null;}
    return state;
  }
}
