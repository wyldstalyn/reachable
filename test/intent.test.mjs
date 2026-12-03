import test from 'node:test';
import assert from 'node:assert/strict';
import {IntentController,DEVICES,TARGETS,mapIntent,physicalActuation,RATE_RAD_S} from '../src/intent.js';
const packet=(c,seq,time,extra={})=>({epoch:c.epoch,seq,time,source:'replay_fixture',tracked:true,held:true,target:[.4,.2,1],action:'acknowledge',...extra});
function arm(c){c.tick(0);c.receive(packet(c,0,0,{held:false}),0);}
for(const device of Object.keys(DEVICES)){
 test(`${device}: angles and rate bounded across 4000 extreme targets`,()=>{
  const c=new IntentController(device);arm(c);let previous=c.pose.slice();
  for(let i=1;i<=4000;i++){
   const target=[9*Math.sin(i*17),9*Math.cos(i*31),.1];const norm=Math.hypot(...target);
   const bounded=target.map(v=>v*9/norm);
   c.receive(packet(c,i,i*16,{target:bounded}),i*16);const s=c.tick(i*16);
   s.pose.forEach((v,j)=>{assert.ok(v>=DEVICES[device].limits[j][0]&&v<=DEVICES[device].limits[j][1]);assert.ok(Math.abs(v-previous[j])<=RATE_RAD_S*.016+1e-12);});previous=s.pose;
  }
 });
 test(`${device}: release freezes current command, including unfinished acknowledgement`,()=>{
  const c=new IntentController(device);arm(c);c.receive(packet(c,1,20),20);c.tick(20);
  c.receive(packet(c,2,40,{held:false}),40);const stopped=c.pose.slice();
  for(let t=40;t<1200;t+=20) assert.deepEqual(c.tick(t).pose,stopped);
 });
 test(`${device}: stalled input stops and held packet cannot rearm`,()=>{
  const c=new IntentController(device);arm(c);c.receive(packet(c,1,20),20);c.tick(20);
  const before=c.pose.slice();c.tick(221);assert.equal(c.active,false);assert.deepEqual(c.pose,before);
  c.receive(packet(c,2,240),240);c.tick(240);assert.equal(c.active,false);
  c.receive(packet(c,3,260,{held:false}),260);c.receive(packet(c,4,280),280);assert.equal(c.active,true);
 });
 test(`${device}: tracking loss, malformed values, replay, future packets and voice fail closed`,()=>{
  for(const extra of [{tracked:false},{target:[NaN,0,1]},{target:[0,0,-1]},{time:99},{seq:0},{source:'muse'},{held:'true'}]){
   const c=new IntentController(device);arm(c);c.receive(packet(c,1,20),20);c.tick(20);
   c.receive(packet(c,2,40,extra),40);assert.equal(c.active,false,JSON.stringify(extra));
  }
 });
}
test('same intent switches adapters with an epoch change and fresh clutch',()=>{
 const c=new IntentController();arm(c);c.receive(packet(c,1,20),20);const old=packet(c,2,40);
 c.select('lamp');assert.equal(c.active,false);assert.deepEqual(c.intent.target,[.4,.2,1]);
 assert.equal(c.receive(old,40),false);c.receive(packet(c,0,60),60);assert.equal(c.active,false);
 c.receive(packet(c,1,80,{held:false}),80);c.receive(packet(c,2,100),100);c.tick(100);
 assert.equal(c.active,true);assert.match(c.ignored[0],/unsupported/);assert.equal(c.pose[4],0);
});
test('stale stream is detected even when receive precedes tick after suspension',()=>{
 const c=new IntentController();arm(c);c.receive(packet(c,1,20),20);c.tick(20);
 c.receive(packet(c,2,500),500);assert.equal(c.active,false);
});
test('switching away and back preserves stopped per-device pose',()=>{
 const c=new IntentController();arm(c);c.receive(packet(c,1,20),20);c.tick(20);
 const pose=c.pose.slice();c.select('lamp');c.select('reachy');assert.deepEqual(c.pose,pose);assert.equal(c.active,false);
});
test('no base capability, no physical transport',()=>{
 assert.throws(physicalActuation,/disabled/);
 for(const device of Object.keys(DEVICES)) assert.deepEqual(new IntentController(device).snapshot().base,{forward:0,yaw:0,reason:'optional hoverboard not enabled; never a lamp capability'});
});
test('direction mapping signs and unsupported motion are explicit',()=>{
 const r=mapIntent('reachy',[1,1,1],'direct');assert.ok(r.joints[0]>0);assert.ok(r.joints[1]<0);assert.equal(r.limited,true);
 const l=mapIntent('lamp',[1,1,1],'acknowledge');assert.ok(l.joints[0]>0);assert.ok(l.joints[1]>.2);assert.ok(l.joints[2]<0);assert.ok(l.joints[3]>0);assert.equal(l.joints[4],0);assert.ok(l.ignored.length);
});
for(const target of [TARGETS.visitor,TARGETS.exhibit]) {
 test(`${target.id}: identity survives switch with unfinished motion and delayed old packets`,()=>{
  const c=new IntentController();arm(c);
  const selected={targetId:target.id,target:target.point,action:target.action};
  c.receive(packet(c,1,20,selected),20);c.tick(20);
  assert.notDeepEqual(c.pose,c.goal); // The old command is still pending.
  const delayed=packet(c,2,40,selected), oldPose=c.pose.slice();
  c.select('lamp');const lampPose=c.pose.slice();
  assert.equal(c.snapshot().intent.targetId,target.id);assert.deepEqual(c.intent.target,target.point);
  assert.equal(c.receive(delayed,40),false);c.tick(40);assert.deepEqual(c.pose,lampPose);
  c.receive(packet(c,0,60,selected),60);c.tick(60);assert.equal(c.active,false);assert.deepEqual(c.pose,lampPose);
  c.receive(packet(c,1,80,{...selected,held:false}),80);c.receive(packet(c,2,100,selected),100);c.tick(100);
  assert.equal(c.active,true);assert.notDeepEqual(c.pose,lampPose);
  c.select('reachy');assert.deepEqual(c.pose,oldPose);assert.deepEqual(c.goal,oldPose);assert.equal(c.active,false);
  assert.equal(c.snapshot().intent.targetId,target.id);
 });
}
test('one shared edge target is reachable by Reachy but unreachable by Lamp, even at its limit',()=>{
 const t=TARGETS.edge;
 assert.equal(mapIntent('reachy',t.point,t.action).reachable,true);
 assert.equal(mapIntent('lamp',t.point,t.action).reachable,false);
 const c=new IntentController('lamp');arm(c);
 for(let time=20;time<=2000;time+=20){c.receive(packet(c,time,time,{targetId:t.id,target:t.point,action:t.action}),time);c.tick(time);}
 const s=c.snapshot();assert.equal(s.aim.status,'unreachable');assert.ok(s.aim.errorRad>.08);
 assert.ok(s.aim.observed.yaw<=.523599);assert.equal(s.aim.beamSupported,false);
 assert.notEqual(s.aim.requested.yaw,s.aim.observed.yaw);
});
test('target selection changes identity without moving or rearming an active command',()=>{
 const c=new IntentController();arm(c);c.receive(packet(c,1,20),20);c.tick(20);
 const stopped=c.pose.slice(),t=TARGETS.exhibit;c.selectTarget(t.id,t.point,t.action);
 assert.deepEqual(c.tick(40).pose,stopped);assert.equal(c.active,false);assert.equal(c.ready,false);
 assert.equal(c.snapshot().intent.targetId,t.id);
});
test('release and stale input freeze observed command aim while requested aim remains distinct',()=>{
 for(const stop of ['release','stale']){
  const c=new IntentController();arm(c);c.receive(packet(c,1,20,{targetId:TARGETS.edge.id,target:TARGETS.edge.point}),20);c.tick(20);
  const observed=c.snapshot().aim.observed;
  if(stop==='release')c.receive(packet(c,2,40,{held:false}),40);
  for(let time=40;time<=600;time+=20)c.tick(time);
  assert.equal(c.active,false);assert.ok(c.snapshot().aim.errorRad>.4);
  if(stop==='release')assert.deepEqual(c.snapshot().aim.observed,observed);
  const frozen=c.snapshot().aim.observed;c.tick(620);assert.deepEqual(c.snapshot().aim.observed,frozen);
 }
});
