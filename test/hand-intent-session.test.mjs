import test from 'node:test';
import assert from 'node:assert/strict';
import {HandIntentSession} from '../src/hand-intent-session.js';
import {TARGETS} from '../src/intent.js';
const frame=(s,t,pinching,extra={})=>s.step(t,{tracked:true,pinching,...extra});
const start=()=>{const s=new HandIntentSession();frame(s,0,false);assert.equal(s.beginPinch(10,true),true);return s;};

test('hand adapter: a held sample without a pinch event never activates',()=>{
  const s=new HandIntentSession();frame(s,0,false);
  const home=s.snapshot().pose;assert.equal(frame(s,20,true).active,false);
  assert.deepEqual(s.snapshot().pose,home);assert.equal(s.beginPinch(21,true),false);
  frame(s,40,false);assert.equal(s.beginPinch(50,true),true);assert.equal(frame(s,60,true).active,true);
});
test('hand adapter: cancel followed by held samples freezes unfinished acknowledgement',()=>{
  const s=start();const moving=frame(s,20,true);assert.equal(moving.active,true);
  s.stop('pinch cancelled');
  for(const t of [40,60,80,100]) assert.deepEqual(frame(s,t,true).pose,moving.pose);
  frame(s,120,false);assert.equal(s.beginPinch(130,true),true);assert.equal(frame(s,140,true).active,true);
});
for(const key of ['visitor','exhibit']) test(`hand adapter: ${key} identity and displaced point survive device switch`,()=>{
  const s=new HandIntentSession();s.selectTarget(key);frame(s,0,false);s.beginPinch(10,true);
  const a=frame(s,20,true,{offset:[.03,-.02,.05]});assert.equal(a.intent.targetId,TARGETS[key].id);
  s.selectDevice('lamp');const home=s.snapshot().pose;
  assert.deepEqual(frame(s,40,true).pose,home);assert.equal(s.beginPinch(45,true),false);
  frame(s,60,false);assert.equal(s.beginPinch(70,true),true);
  const b=frame(s,80,true);assert.equal(b.intent.targetId,a.intent.targetId);
  assert.deepEqual(b.intent.target,a.intent.target);assert.equal(b.epoch,a.epoch+1);
  assert.equal(b.hardware,false);assert.equal(b.remoteNetworking,false);
});
test('hand adapter: stall and tracking loss require release and a fresh event',()=>{
  for(const kind of ['stall','tracking']) {
    const s=start();const before=frame(s,20,true).pose;
    const time=kind==='stall'?240:40;
    frame(s,time,true,{tracked:kind!=='tracking'});
    assert.deepEqual(frame(s,time+20,true).pose,before);assert.equal(s.beginPinch(time+30,true),false);
    frame(s,time+40,false);frame(s,time+60,false);
    assert.equal(s.beginPinch(time+70,true),true);assert.equal(frame(s,time+80,true).active,true);
  }
});
test('hand adapter: target selection stops and lamp edge remains unreachable',()=>{
  const s=start();frame(s,20,true);s.selectTarget('edge');s.selectDevice('lamp');
  assert.equal(frame(s,40,true).active,false);frame(s,60,false);s.beginPinch(70,true);
  for(let t=80;t<=1200;t+=20)frame(s,t,true);
  const state=s.snapshot();assert.equal(state.intent.targetId,TARGETS.edge.id);
  assert.equal(state.aim.status,'unreachable');assert.equal(state.aim.beamSupported,false);
  assert.ok(state.aim.errorRad>.08);
});
test('hand adapter: duplicate down does not reset anchor and invalid coordinates stop',()=>{
  const s=start();frame(s,20,true,{offset:[.1,0,0]});assert.equal(s.beginPinch(25,true),false);
  const same=frame(s,40,true,{offset:[.1,0,0]});
  assert.equal(same.intent.target[0],TARGETS.visitor.point[0]+.1);
  for(const offset of [[NaN,0,0],[0,0,-5]]) {
    const before=s.snapshot().pose;assert.equal(frame(s,60,true,{offset}).active,false);
    assert.deepEqual(s.snapshot().pose,before);
  }
  assert.throws(()=>new HandIntentSession('muse'),/Invalid hand source/);
});
