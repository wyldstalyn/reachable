// Offline synthetic regression; does not start Lens Studio or access devices.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFileSync, writeFileSync, mkdirSync, existsSync} from 'node:fs';
import {dirname, join, resolve} from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';
import * as nodeModule from 'node:module';
import {execFileSync, spawnSync} from 'node:child_process';

const dir=dirname(fileURLToPath(import.meta.url));
const hash=path=>createHash('sha256').update(readFileSync(path)).digest('hex');
const fixtureDir=join(dir,'fixtures/canonical');
const provenance=JSON.parse(readFileSync(join(fixtureDir,'provenance.json'),'utf8'));
for(const file of provenance.files)assert.equal(hash(join(fixtureDir,file.path)),file.sha256,'vendored canonical fixture integrity');
// Overrides are explicit local dependencies resolved against the caller's cwd.
const corePath=process.env.REACHABLE_CORE_SOURCE ? resolve(process.env.REACHABLE_CORE_SOURCE) : resolve(dir,'../../src/intent.js');
assert(existsSync(corePath),'Expected <Reachable>/src/intent.js relative to <Reachable>/specs/core. For a standalone draft, set REACHABLE_CORE_SOURCE to a local canonical intent.js path.');
const handPath=process.env.REACHABLE_HAND_SOURCE ? resolve(process.env.REACHABLE_HAND_SOURCE) : join(fixtureDir,'hand-intent-session.js');
const handCorePath=corePath;
const canonical=await import(pathToFileURL(corePath).href);
mkdirSync(join(dir,'.test-build'),{recursive:true});
const handReference=readFileSync(handPath,'utf8');
assert(handReference.includes("from './intent.js'"),'Canonical hand reference must import its intent dependency explicitly');
// Only the generated test import is redirected; vendored source bytes stay intact.
writeFileSync(join(dir,'.test-build/CanonicalHandSession.mjs'),handReference.replace("from './intent.js'",'from '+JSON.stringify(pathToFileURL(corePath).href)));
const {HandIntentSession:CanonicalHand}=await import('./.test-build/CanonicalHandSession.mjs');
const compilerArgs=['--strict','--target','ES2021','--module','commonjs'];
let compiler=null;
if(process.env.REACHABLE_TSC){
  const compilerPath=resolve(process.env.REACHABLE_TSC);
  assert(existsSync(compilerPath),'REACHABLE_TSC must point to an already installed TypeScript compiler script');
  compiler={command:process.execPath,args:[compilerPath],origin:'caller supplied REACHABLE_TSC'};
}else{
  const probe=spawnSync('tsc',['--version'],{encoding:'utf8'});
  if(probe.status===0)compiler={command:'tsc',args:[],origin:'existing compiler on PATH'};
}
let typescript=null;
let typecheck='SKIPPED: no installed compiler supplied or found on PATH; runtime differential tests are not a typecheck';
if(compiler){
  typescript=execFileSync(compiler.command,[...compiler.args,'--version'],{encoding:'utf8'}).trim();
  execFileSync(compiler.command,[...compiler.args,...compilerArgs,'--noEmit',join(dir,'ReachableIntentCore.ts'),join(dir,'ReachableHandSession.ts')],{stdio:'inherit'});
  typecheck='PASS: strict ES2021 TypeScript check';
}
mkdirSync(join(dir,'.test-build'),{recursive:true});
let port,PortHand,runtimeLoader;
if(typeof nodeModule.stripTypeScriptTypes==='function'){
  for(const name of ['ReachableIntentCore','ReachableHandSession']){
    const stripped=nodeModule.stripTypeScriptTypes(readFileSync(join(dir,name+'.ts'),'utf8'),{mode:'strip'});
    writeFileSync(join(dir,'.test-build',name+'.mjs'),stripped.replaceAll("'./ReachableIntentCore'","'./ReachableIntentCore.mjs'"));
  }
  port=await import('./.test-build/ReachableIntentCore.mjs');
  ({HandIntentSession:PortHand}=await import('./.test-build/ReachableHandSession.mjs'));
  runtimeLoader='Node built-in stripTypeScriptTypes (no type validation)';
}else{
  assert(compiler,'This Node lacks stripTypeScriptTypes; supply an existing compiler with REACHABLE_TSC or use a newer Node. No tools are installed automatically.');
  writeFileSync(join(dir,'.test-build/package.json'),' {"type":"commonjs"}\n');
  execFileSync(compiler.command,[...compiler.args,...compilerArgs,'--outDir',join(dir,'.test-build'),join(dir,'ReachableIntentCore.ts'),join(dir,'ReachableHandSession.ts')],{stdio:'inherit'});
  const require=nodeModule.createRequire(import.meta.url);
  port=require('./.test-build/ReachableIntentCore.js');
  ({HandIntentSession:PortHand}=require('./.test-build/ReachableHandSession.js'));
  runtimeLoader='existing TypeScript compiler output';
}
const traces=[];
let comparisons=0;
const counts={mapping:0,controllerTransitions:0,handTransitions:0};
const same=(actual,expected,label)=>{assert.deepStrictEqual(actual,expected,label);comparisons++;};
const invoke=(obj,method,args)=>{
  try{return {value:obj[method](...args)};}catch(error){return {error:error.message};}
};
const controllerState=c=>({...c});
const handState=h=>({...h,control:controllerState(h.control)});
const pair=()=>({reference:new canonical.IntentController(),draft:new port.IntentController()});
const handPair=()=>({reference:new CanonicalHand(),draft:new PortHand()});
function apply(p,method,args,hand=false,label=method){
  const before=p.draft.snapshot();
  same(invoke(p.draft,method,args),invoke(p.reference,method,args),label+' return');
  same(hand?handState(p.draft):controllerState(p.draft),hand?handState(p.reference):controllerState(p.reference),label+' internal state');
  const after=p.draft.snapshot();
  same(after,p.reference.snapshot(),label+' snapshot');
  const definition=port.DEVICES[after.device];
  after.pose.forEach((v,i)=>assert(v>=definition.limits[i][0]&&v<=definition.limits[i][1],label+' joint limit'));
  assert.equal(after.hardware,false);assert.equal(after.remoteNetworking,false);assert.equal(after.aim.beamSupported,false);
  if(!hand&&method==='tick'&&!before.active)same(after.pose,before.pose,label+' stopped pose');
  counts[hand?'handTransitions':'controllerTransitions']++;
  return after;
}
function trace(label,p){traces.push({label,...p.draft.snapshot()});}
function packet(c,time,held,target=canonical.TARGETS.visitor,extra={}){
  return {epoch:c.epoch,seq:c.seq+1,time,source:'lens_preview_synthetic_hand',held,tracked:true,
    targetId:target.id,target:target.point.slice(),action:target.action,...extra};
}
function receive(p,time,held,target,extra){return apply(p,'receive',[packet(p.reference,time,held,target,extra),time]);}
const scenarios=[];
function scenario(name,fn){fn();scenarios.push(name);}

same(port.WATCHDOG_MS,200,'exact watchdog');same(port.RATE_RAD_S,0.6,'exact rate');
same(port.DEVICES,canonical.DEVICES,'device declarations');same(port.TARGETS,canonical.TARGETS,'target identity');
assert(Object.isFrozen(port.DEVICES.lamp.limits[0]));assert(Object.isFrozen(port.TARGETS.visitor.point));

scenario('two targets, held switch, pending epoch, per-device pose restoration',()=>{
  const p=pair();const target=canonical.TARGETS.visitor;
  apply(p,'selectTarget',[target.id,target.point,target.action]);
  receive(p,0,false,target);apply(p,'tick',[0]);receive(p,1,true,target);apply(p,'tick',[100]);
  const oldPose=p.draft.pose.slice(),pending=packet(p.reference,101,true,target);
  trace('Reachy visitor before device switch',p);
  apply(p,'select',['lamp']);
  same(p.draft.intent,{targetId:target.id,target:target.point,action:target.action},'preserved target');
  apply(p,'receive',[pending,101]);assert.equal(p.draft.active,false);
  receive(p,102,true,target);assert.equal(p.draft.active,false);
  receive(p,103,false,target);receive(p,104,true,target);apply(p,'tick',[104]);
  assert.equal(p.draft.active,true);assert.match(p.draft.ignored[0],/unsupported/);
  trace('Lamp same visitor after fresh release and clutch',p);
  const lampPose=p.draft.pose.slice();
  const next=canonical.TARGETS.exhibit;
  apply(p,'selectTarget',[next.id,next.point,next.action]);
  receive(p,105,true,next);assert.equal(p.draft.active,false);
  receive(p,106,false,next);receive(p,107,true,next);apply(p,'tick',[120]);
  trace('Lamp second target',p);
  apply(p,'select',['reachy']);same(p.draft.pose,oldPose,'restored Reachy pose');
  assert.equal(p.draft.intent.targetId,'exhibit-02');
  apply(p,'select',['lamp']);assert.notDeepEqual(p.draft.pose,lampPose);
});

scenario('release freezes antenna acknowledgement and all joints',()=>{
  const p=pair();receive(p,0,false);apply(p,'tick',[0]);receive(p,1,true);
  receive(p,100,true);apply(p,'tick',[100]);assert.notEqual(p.draft.pose[2],0);
  receive(p,101,false);const frozen=p.draft.pose.slice();
  for(let t=120;t<=1000;t+=20){apply(p,'tick',[t]);same(p.draft.pose,frozen,'release frozen');}
  trace('Release freezes acknowledgement',p);
});

scenario('watchdog exact 200ms inclusive, 201ms freeze, held cannot revive',()=>{
  const p=pair();receive(p,0,false);apply(p,'tick',[0]);receive(p,1,true);
  apply(p,'tick',[101]);apply(p,'tick',[201]);assert.equal(p.draft.active,true);
  const frozen=p.draft.pose.slice();apply(p,'tick',[202]);assert.equal(p.draft.active,false);
  same(p.draft.pose,frozen,'watchdog frozen');receive(p,203,true);assert.equal(p.draft.active,false);
  receive(p,204,false);receive(p,205,true);assert.equal(p.draft.active,true);
  trace('Fresh release and clutch after watchdog',p);
});

scenario('outsideLampRange identity preserved and explicitly unreachable',()=>{
  const p=pair();const target=canonical.TARGETS.edge;
  apply(p,'selectTarget',[target.id,target.point,target.action]);
  assert.equal(p.draft.snapshot().aim.reachable,true);
  trace('outsideLampRange target is within Reachy range',p);
  apply(p,'select',['lamp']);assert.equal(p.draft.snapshot().aim.reachable,false);
  assert.equal(p.draft.snapshot().aim.status,'unreachable');
  receive(p,0,false,target);apply(p,'tick',[0]);
  for(let t=20;t<=1500;t+=20){receive(p,t,true,target);apply(p,'tick',[t]);}
  assert.equal(p.draft.pose[0],0.523599);
  assert(p.draft.snapshot().aim.errorRad>0.08);
  same(p.draft.intent.target,target.point,'unreachable request never rewritten');
  trace('outsideLampRange request remains unreachable at bounded Lamp pose',p);
});

scenario('fresh pinch event, duplicate pinch, target/action/switch changes, tracking loss',()=>{
  const p=handPair();const step=(t,pinching,tracked=true,offset=[0,0,0])=>apply(p,'step',[t,{tracked,pinching,offset}],true);
  step(0,true);assert.equal(p.draft.engaged,false);
  step(1,false);apply(p,'beginPinch',[2,true],true);step(3,true,true,[0.1,0,0]);
  same(p.draft.control.intent.target,[-0.18000000000000002,.1,1],'hand displacement uses captured target');
  const anchor=p.draft.anchor.slice();apply(p,'beginPinch',[4,true],true);same(p.draft.anchor,anchor,'duplicate keeps anchor');
  const retainedIntent=structuredClone(p.draft.control.intent);
  apply(p,'selectDevice',['lamp'],true);
  same(p.draft.control.intent,retainedIntent,'hand target ID and displaced point survive switch');
  step(5,true);assert.equal(p.draft.engaged,false);
  step(6,false);apply(p,'beginPinch',[7,true],true);step(8,true);
  apply(p,'selectTarget',['exhibit'],true);step(9,true);assert.equal(p.draft.control.active,false);
  step(10,false);apply(p,'beginPinch',[11,true],true);step(12,true);
  // Additive helper is compared to its exact canonical composition.
  const expected=(()=>{p.reference.stop('action changed');const i=p.reference.control.intent;
    p.reference.control.selectTarget(i.targetId,i.target,'acknowledge');return p.reference.snapshot();})();
  same(p.draft.selectAction('acknowledge'),expected,'action selection canonical composition');
  same(handState(p.draft),handState(p.reference),'action selection state');
  step(13,true);assert.equal(p.draft.control.active,false);
  step(14,false);apply(p,'beginPinch',[15,true],true);step(16,true);
  step(17,true,false);assert.equal(p.draft.control.active,false);
  step(18,true,true);assert.equal(p.draft.control.active,false);
  step(19,false);apply(p,'beginPinch',[20,true],true);step(21,true,true,[NaN,0,0]);
  assert.equal(p.draft.control.active,false);
  trace('Hand tracking/displacement failure remains stopped',p);
});

scenario('hand watchdog restore needs open observation and a new pinch event',()=>{
  const p=handPair();
  apply(p,'step',[0,{tracked:true,pinching:false}],true);
  apply(p,'beginPinch',[1,true],true);
  apply(p,'step',[1,{tracked:true,pinching:true,offset:[.1,0,0]}],true);
  apply(p,'step',[201,{tracked:true,pinching:true,offset:[.2,0,0]}],true);
  assert.equal(p.draft.control.active,true);
  const frozen=p.draft.control.pose.slice();
  apply(p,'step',[402,{tracked:true,pinching:true,offset:[.3,0,0]}],true);
  same(p.draft.control.pose,frozen,'hand stale freeze');
  apply(p,'beginPinch',[403,true],true);assert.equal(p.draft.engaged,false);
  apply(p,'step',[404,{tracked:true,pinching:true}],true);assert.equal(p.draft.control.active,false);
  apply(p,'step',[405,{tracked:true,pinching:false}],true);
  apply(p,'step',[406,{tracked:true,pinching:true}],true);assert.equal(p.draft.control.active,false);
  apply(p,'step',[407,{tracked:true,pinching:false}],true);
  apply(p,'beginPinch',[408,true],true);
  apply(p,'step',[409,{tracked:true,pinching:true}],true);assert.equal(p.draft.control.active,true);
  trace('Hand resumes only after fresh release and pinch event',p);
});

let seed=0x52454143;
function random(){seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296;}
const choose=a=>a[Math.floor(random()*a.length)];
scenario('deterministic mapping differential: 2000 poses/targets and invalid values',()=>{
  for(let i=0;i<2000;i++){
    const args=[choose(['reachy','lamp']),[(random()-.5)*8,(random()-.5)*8,random()*3],choose(['direct','acknowledge']),random()*1200-100];
    same(invoke(port,'mapIntent',args),invoke(canonical,'mapIntent',args),'mapping '+i);counts.mapping++;
    const pose=port.DEVICES[args[0]].home.map(()=>random()*2-1);
    same(port.commandedAim(args[0],pose),canonical.commandedAim(args[0],pose),'inverse '+i);
  }
  for(const target of [null,[],[0,0,-1],[0,0,.049],[0,0,11],[NaN,0,1],[Infinity,0,1]]){
    same(invoke(port,'mapIntent',['lamp',target,'direct']),invoke(canonical,'mapIntent',['lamp',target,'direct']),'invalid mapping');counts.mapping++;
  }
  same(invoke(port,'physicalActuation',[]),invoke(canonical,'physicalActuation',[]),'physical transport disabled');
});

scenario('deterministic controller differential: 10000 transitions including replays and malformed input',()=>{
  const p=pair();let t=0;
  for(let i=0;i<10000;i++){
    t+=choose([0,1,16,20,100,200,201,500]);
    const op=Math.floor(random()*10),target=choose(Object.values(canonical.TARGETS));
    if(op<4){
      const extra=choose([{}, {}, {epoch:p.reference.epoch-1}, {seq:p.reference.seq}, {time:t+1}, {time:t-201}, {tracked:false}, {source:'invalid'}, {target:[0,0,-1]}, {targetId:''}]);
      receive(p,t,random()>.25,target,extra);
    } else if(op<7){
      const previous=p.draft.pose.slice(),last=p.draft.lastTick;
      apply(p,'tick',[t]);
      if(last!==null&&t-last<=200)p.draft.pose.forEach((v,j)=>assert(Math.abs(v-previous[j])<=.6*(t-last)/1000+1e-12,'rate bound'));
    }else if(op===7)apply(p,'select',[choose(['reachy','lamp'])]);
    else if(op===8)apply(p,'selectTarget',[target.id,target.point,target.action]);
    else apply(p,'stop',['synthetic lifecycle stop']);
  }
  for(const value of [NaN,Infinity,-Infinity])apply(p,'tick',[value]);
  for(const value of [null,undefined,{},true,'bad packet'])apply(p,'receive',[value,t]);
});

scenario('deterministic hand differential: 6000 frames/events with stale input and identity changes',()=>{
  const p=handPair();let t=0;
  for(let i=0;i<6000;i++){
    t+=choose([0,1,16,20,200,201]);
    const op=Math.floor(random()*10);
    if(op<6)apply(p,'step',[t,{tracked:random()>.1,pinching:random()>.3,offset:choose([[0,0,0],[.2,-.1,0],[-.2,.3,.1],[NaN,0,0],[0,0,-2]])}],true);
    else if(op<8)apply(p,'beginPinch',[t,random()>.1],true);
    else if(op===8)apply(p,'selectDevice',[choose(['reachy','lamp'])],true);
    else apply(p,'selectTarget',[choose(['visitor','exhibit','edge'])],true);
  }
  apply(p,'step',[NaN,{tracked:true,pinching:false}],true);
  apply(p,'step',[0,{tracked:true,pinching:false}],true);
});

const sources=[
  {path:process.env.REACHABLE_CORE_SOURCE?'configured:REACHABLE_CORE_SOURCE':'../../src/intent.js',sha256:hash(corePath)},
  {path:'canonical hand dependency redirected to selected core',sha256:hash(handCorePath)},
  {path:process.env.REACHABLE_HAND_SOURCE?'configured:REACHABLE_HAND_SOURCE':'fixtures/canonical/hand-intent-session.js',sha256:hash(handPath)}
];
same(sources[0].sha256,sources[1].sha256,'hand canonical imports identical control core');
const evidence={generatedAt:new Date().toISOString(),status:'PASS',scope:'Offline typed behavioral drafts only',
  node:process.version,typescript,typecheck,runtimeLoader,compilerSource:compiler?.origin??null,
  command:'node test-differential.mjs',
  sources,drafts:['ReachableIntentCore.ts','ReachableHandSession.ts'].map(path=>({path,sha256:hash(join(dir,path))})),
  comparisons,counts,seed:'0x52454143',scenarios,
  limitations:['No Lens Studio script compile or runtime test yet','No actual InteractionKit hand or Preview input tested',
    'No rendered joints, FPV camera or closed-loop scene observation tested','Synthetic metadata only; no physical movement, networking or camera access'],
  additiveAPI:'HandIntentSession.selectAction(action) composes canonical stop and selectTarget while preserving target identity'};
writeFileSync(join(dir,'port-evidence.json'),JSON.stringify(evidence,null,2)+'\n');
writeFileSync(join(dir,'synthetic-command-trace.json'),JSON.stringify({source:'offline deterministic synthetic fixture',hardware:false,rows:traces},null,2)+'\n');
console.log(JSON.stringify({status:evidence.status,comparisons,counts,scenarios:scenarios.length,typecheck:evidence.typecheck},null,2));
