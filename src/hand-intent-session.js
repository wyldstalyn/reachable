import {IntentController, TARGETS, WATCHDOG_MS} from './intent.js';

// Portable state behind the native hand adapter. No Lens, browser or motor APIs.
// Only beginPinch() authorizes a gesture; a polled held hand cannot start motion.
export class HandIntentSession {
  constructor(source='lens_preview_synthetic_hand') {
    if(!['lens_preview_synthetic_hand','specs_hand_tracking'].includes(source)) throw Error('Invalid hand source');
    this.source=source; this.control=new IntentController(); this.sequence=0;
    this.lastFrame=null; this.engaged=false; this.anchor=null;
    this.selectTarget('visitor');
  }
  snapshot() {return this.control.snapshot();}
  stop(reason='released') {this.engaged=false;this.anchor=null;this.control.stop(reason);return this.snapshot();}
  selectTarget(key) {
    this.stop('target changed');
    const t=TARGETS[key];
    if(!t) throw Error('Unknown scene target');
    this.control.selectTarget(t.id,t.point,t.action);
    return this.snapshot();
  }
  selectDevice(device) {
    this.stop('device switched');this.control.select(device);this.sequence=0;
    return this.snapshot();
  }
  beginPinch(now,tracked) {
    if(this.engaged) return false; // Duplicate event must not reset the frozen frame.
    if(!tracked || !Number.isFinite(now) || this.lastFrame===null ||
      now<this.lastFrame || now-this.lastFrame>WATCHDOG_MS || !this.control.ready) {
      this.stop('release then pinch to arm');return false;
    }
    this.engaged=true;this.anchor=this.control.intent.target.slice();return true;
  }
  step(now,{tracked,pinching,offset=[0,0,0]}) {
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
    const target=pinching ? this.anchor.map((v,i)=>v+offset[i]) : intent.target;
    this.control.receive({epoch:this.control.epoch,seq:this.sequence++,time:now,
      source:this.source,held:pinching,tracked,targetId:intent.targetId,
      target,action:intent.action},now);
    const state=this.control.tick(now);
    if(!state.active && pinching) {this.engaged=false;this.anchor=null;}
    return state;
  }
}
