// Offline wrapper regression: real controller/session/core, mocked IK event/state
// timing and camera only. No Lens connection, motor API, or runtime injection.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import vm from 'node:vm';
import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../',import.meta.url));
const context=vm.createContext({console,BaseScriptComponent:class{},clock:0,getTime:()=>context.clock/1000,
  IK:{InteractionManager:{getInteractorsByType:()=>[]}},InteractorInputType:{RightHand:1,Mouse:2},isNull:x=>x==null});
for(const file of ['ReachableIntentCore','ReachableHandSession','ReachableHandController']){
  const source=readFileSync(root+'Assets/Scripts/'+file+'.ts','utf8')
    .replace(/^import .*;\n/gm,'').replace(/@component\s*/g,'').replace(/@input\s*/g,'').replace(/\bexport\s+/g,'');
  vm.runInContext(stripTypeScriptTypes(source,{mode:'strip'}),context,{filename:file+'.ts'});
}
const Vec=class {constructor(x=0,y=0,z=0){Object.assign(this,{x,y,z});}sub(v){return new Vec(this.x-v.x,this.y-v.y,this.z-v.z);}};
const traces=[];
function fixture(){
  context.clock=0;
  const h=vm.runInContext('new ReachableHandController()',context),s=vm.runInContext('new HandIntentSession()',context);
  const hand={tracked:true,held:false,isTracked(){return this.tracked;},isPinching(){return this.held;},wrist:{position:new Vec()}};
  h.hand=hand;h.worldCamera={getTransform:()=>({getWorldTransform:()=>({inverse:()=>({multiplyPoint:v=>v})})})};
  h.initialize(s);
  const sample=(t,held=hand.held,tracked=hand.tracked)=>{
    context.clock=t;hand.held=held;hand.tracked=tracked;const o=h.sample(t),state=s.snapshot();
    traces.push({t,...o,active:state.active,ready:state.ready,reason:state.reason,device:state.device,targetId:state.intent.targetId});return state;
  };
  const down=t=>{context.clock=t;h.pinchDown();};
  sample(0,false);return {h,s,hand,sample,down};
}
const cases=[];
function test(name,fn){fn();cases.push({name,result:'PASS'});}
test('IK event before held state survives one frame',()=>{
 const f=fixture();f.down(10);assert.equal(f.sample(10,false).active,false);
 assert.equal(f.h.pendingDownAt,10);assert.equal(f.sample(43,true).active,true);
 assert.equal(f.h.pendingDownAt,null);
});
test('event and held in same frame engage once',()=>{
 const f=fixture();f.down(10);assert.equal(f.sample(10,true).active,true);
 f.down(20);assert.equal(f.sample(20,true).active,true);
});
test('150 ms edge boundary accepted; 151 ms edge rejected',()=>{
 for(const [age,expected] of [[150,true],[151,false]]){const f=fixture();f.down(10);
 f.sample(80,false);assert.equal(f.sample(10+age,true).active,expected);}
});
test('device switch while edge pending rejects continued hold',()=>{
 const f=fixture();f.down(10);f.sample(10,false);f.h.invalidate('device switch');f.s.selectDevice('lamp');
 assert.equal(f.sample(43,true).active,false);f.down(50);assert.equal(f.sample(50,true).active,false);
 f.sample(70,false);f.down(80);assert.equal(f.sample(80,true).active,true);
 assert.equal(f.s.snapshot().intent.targetId,'visitor-01');
});
test('tracking loss cancels pending edge; held recovery cannot arm',()=>{
 const f=fixture();f.down(10);f.sample(10,false);f.sample(20,false,false);
 assert.equal(f.h.pendingDownAt,null);assert.equal(f.sample(40,true,true).active,false);
});
test('explicit release/cancel clears early edge and engaged gesture',()=>{
 for(const reason of ['pinch released','pinch cancelled']){const f=fixture();f.down(10);f.sample(10,false);
 f.h.pinchUp(reason);assert.equal(f.sample(40,true).active,false);
 f.sample(50,false);f.down(60);assert.equal(f.sample(60,true).active,true);
 f.h.pinchUp(reason);assert.equal(f.s.snapshot().active,false);assert.equal(f.sample(70,true).active,false);}
});
test('UI suppression cancels pending edge',()=>{
 const f=fixture();f.down(10);f.sample(10,false);f.h.uiTargeted=()=>true;f.sample(20,false);
 f.h.uiTargeted=()=>false;assert.equal(f.sample(40,true).active,false);assert.equal(f.h.pendingDownAt,null);
});
test('delivery cut clears edge and restoration requires open hand',()=>{
 const f=fixture();f.down(10);f.sample(10,false);f.h.setInputCut(true);f.sample(30,true);
 f.h.setInputCut(false);assert.equal(f.sample(40,true).active,false);
});
test('polled hold and backward clock never authorize gesture',()=>{
 const f=fixture();assert.equal(f.sample(10,true).active,false);f.sample(20,false);
 f.down(30);assert.equal(f.sample(25,true).active,false);
});
test('duplicate edge during engagement cannot linger past polled release',()=>{
 const f=fixture();f.down(10);assert.equal(f.sample(10,true).active,true);
 f.down(20);f.sample(20,false);assert.equal(f.h.pendingDownAt,null);
 assert.equal(f.sample(30,true).active,false);
});
const result={status:'PASS',kind:'offline synthetic IK wrapper event-order regression',cases,trace:traces,
 limitations:['Mocks IK state/event delivery and camera; no native Preview proof','Node type stripping is not Lens TypeScript compilation']};
// Evidence is reported to stdout; no local project dependency or camera access.
console.log(JSON.stringify({status:result.status,cases,traceRows:traces.length},null,2));
