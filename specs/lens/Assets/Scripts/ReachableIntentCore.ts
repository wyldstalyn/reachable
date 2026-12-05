// Behavioral TypeScript port of Reachable/src/intent.js.
// Original source and SHA-256 provenance are recorded in port-evidence.json.
// Shared portable types. All positions are semantic metres; angles are radians.
export type DeviceId = 'reachy' | 'lamp';
export type TargetKey = 'visitor' | 'exhibit' | 'edge';
export type IntentAction = 'acknowledge' | 'direct';
export type HandSource = 'lens_preview_synthetic_hand' | 'specs_hand_tracking';
export type InputSource = 'browser_fixture' | 'replay_fixture' | HandSource |
  'native_mac_clutch' | 'native_touch_clutch' | 'native_camera_hand' |
  'ios_lidar_target' | 'vision_hand_tracking';
export interface DeviceDefinition {
  name: string;
  home: number[];
  joints: string[];
  limits: [number, number][];
  capabilities: string[];
  unsupported: string[];
  provenance: string;
}
export interface SceneTarget { id: string; point: number[]; action: IntentAction; }
export interface AttentionIntent { targetId: string; target: number[]; action: IntentAction; }
export interface InputPacket {
  epoch: number; seq: number; time: number; source: InputSource;
  held: boolean; tracked: boolean; targetId?: string;
  target: number[]; action: IntentAction;
}
export interface Aim { yaw: number; tilt: number; }
export interface MappedIntent {
  joints: number[]; requested: Aim; limited: boolean; reachable: boolean; ignored: string[];
}
export interface IntentSnapshot {
  device: DeviceId; epoch: number; seq: number; active: boolean; ready: boolean;
  reason: string; pose: number[]; goal: number[]; intent: AttentionIntent;
  source: InputSource | null; limited: boolean;
  aim: {
    requested: Aim; observed: Aim; errorRad: number; reachable: boolean;
    status: string; observation: string; beamSupported: boolean;
  };
  ignored: string[]; hardware: boolean; remoteNetworking: boolean;
  base: {forward: number; yaw: number; reason: string};
}
export interface HandFrame {
  tracked: boolean; pinching: boolean; offset?: number[];
}

// Portable ES2021 control core: no network, microphone, camera or motor APIs.
// Target frame: x right, y up, z forward; metres. Clock: receiver-local ms.
export const WATCHDOG_MS = 200;
export const RATE_RAD_S = 0.6;
const clamp = (x: number, lo: number, hi: number) => Math.max(lo, Math.min(hi, x));
const finite3 = (p: unknown): p is number[] => Array.isArray(p) && p.length === 3 && p.every(Number.isFinite);
const freeze = <T extends object>(x: T): Readonly<T> => { Object.values(x).forEach(v => { if(v && typeof v === 'object') freeze(v); }); return Object.freeze(x); };
export const DEVICES = freeze<Record<DeviceId, DeviceDefinition>>({
  reachy: {name:'Reachy Mini · existing Playground proxy',
    home:[0,0,0,0], joints:['body_yaw','head_pitch','left_antenna','right_antenna'],
    limits:[[-.65,.65],[-.3,.3],[-.6,.6],[-.6,.6]],
    capabilities:['aim','acknowledge'], unsupported:['locomotion','roll','full Stewart neck'],
    provenance:'Robot Playground reachy-party-physics.js; original four-hinge proxy, not official Reachy dynamics'},
  lamp: {name:'Autonomous Lamp · official URDF kinematic fixture',
    home:[0,.2,0,0,0], joints:['base_yaw','base_pitch','elbow_pitch','wrist_pitch','wrist_roll'],
    // Intent yaw ±30°, tilt ±10°. These narrower bounds are prototype choices.
    // Vendor URDF bounds are ±1.570796 on all five joints, NOT calibrated travel.
    limits:[[-.523599,.523599],[.174533,.235],[-.105,.105],[-.035,.035],[0,0]],
    capabilities:['aim'], unsupported:['antennae acknowledgement','locomotion','wrist roll'],
    provenance:'autonomous-ai/lampOS robots/lamp/urdf/lamp.urdf; 20/-60/20 pitch split from vision-tracking.md. Optical aim and calibration unverified'}
});
const SOURCES = ['browser_fixture','replay_fixture','lens_preview_synthetic_hand','specs_hand_tracking','native_mac_clutch','native_touch_clutch','native_camera_hand','ios_lidar_target','vision_hand_tracking'];
export const TARGETS = freeze<Record<TargetKey, SceneTarget>>({
  visitor:{id:'visitor-01',point:[-.28,.10,1],action:'acknowledge'},
  exhibit:{id:'exhibit-02',point:[.45,.12,1],action:'direct'},
  edge:{id:'exhibit-edge-03',point:[.7,.05,1],action:'direct'}
});
// Inverse of this fixture's semantic joint mapping, NOT sensed optical aim.
export function commandedAim(device: DeviceId, pose: number[]): Aim {
  return {yaw:pose[0],tilt:device==='reachy' ? -pose[1] :
    (.2*(pose[1]-.2)-.6*pose[2]+.2*pose[3])/.44};
}

export function mapIntent(device: DeviceId, target: number[], action: IntentAction, elapsedMs=0): MappedIntent {
  if(!DEVICES[device] || !finite3(target) || target[2] < .05 || Math.hypot(...target)>10)
    throw Error('Invalid device or forward target');
  if(!['acknowledge','direct'].includes(action)) throw Error('Unsupported intent');
  const yaw=Math.atan2(target[0],target[2]);
  const tilt=Math.atan2(target[1],Math.hypot(target[0],target[2]));
  let raw: number[], ignored: string[]=[];
  if(device==='reachy') {
    // Positive Three pitch looks down; positive target elevation looks up.
    const pulse=action==='acknowledge' ? .22*Math.sin(Math.PI*clamp(elapsedMs/700,0,1)):0;
    raw=[yaw,-tilt,pulse,-pulse];
  } else {
    // Same attention direction; distinct servo semantics, not copied Reachy joints.
    const y=clamp(yaw,-.523599,.523599), p=clamp(tilt,-.174533,.174533);
    raw=[y,.2+.2*p,-.6*p,.2*p,0];
    if(action==='acknowledge') ignored.push('antennae acknowledgement: unsupported; aim only');
  }
  const joints=raw.map((v,i)=>clamp(v,...DEVICES[device].limits[i]));
  const limited=device==='lamp' ? Math.abs(yaw)>.523599||Math.abs(tilt)>.174533||raw.some((v,i)=>v!==joints[i]) : raw.some((v,i)=>v!==joints[i]);
  return {joints,requested:{yaw,tilt},limited,reachable:!limited,ignored};
}

export class IntentController {
  device: DeviceId;
  epoch: number;
  seq: number;
  lastInput: number;
  lastTick: number | null;
  active: boolean;
  ready: boolean;
  reason: string;
  started: number;
  pose: number[];
  goal: number[];
  savedPoses: Partial<Record<DeviceId, number[]>>;
  intent: AttentionIntent;
  source: InputSource | null;
  ignored: string[];
  limited: boolean;
  constructor(device: DeviceId='reachy') {
    if(!DEVICES[device]) throw Error('Unknown device');
    this.device=device;this.epoch=0;this.seq=-1;this.lastInput=-Infinity;this.lastTick=null;
    this.active=false;this.ready=false;this.reason='release to arm';this.started=0;
    this.pose=DEVICES[device].home.slice();this.goal=this.pose.slice();
    this.savedPoses={};
    this.intent={targetId:'forward-default',target:[0,0,1],action:'acknowledge'};this.source=null;this.ignored=[];this.limited=false;
  }
  stop(reason='released'): void {this.active=false;this.ready=false;this.goal=this.pose.slice();this.reason=reason;}
  selectTarget(targetId: string,target: number[],action: IntentAction): void {
    const mapped=mapIntent(this.device,target,action);
    if(typeof targetId!=='string'||!targetId.length||targetId.length>80) throw Error('Invalid target identity');
    this.stop('target selected · release to arm');
    this.intent={targetId,target:target.slice(),action};this.limited=mapped.limited;this.ignored=mapped.ignored;
  }
  select(device: DeviceId): boolean {
    if(!DEVICES[device]) {this.stop('unknown device');return false;}
    this.savedPoses[this.device]=this.pose.slice();
    this.stop('device switched · release to arm');this.device=device;this.epoch++;this.seq=-1;
    this.pose=(this.savedPoses[device]||DEVICES[device].home).slice();this.goal=this.pose.slice();this.lastInput=-Infinity;
    const m=mapIntent(device,this.intent.target,this.intent.action);this.ignored=m.ignored;this.limited=m.limited;return true;
  }
  receive(p: InputPacket | null | undefined,now: number): boolean {
    if(!p || !Number.isFinite(now) || !Number.isFinite(p.time) || p.time>now || now-p.time>WATCHDOG_MS ||
      p.epoch!==this.epoch || !Number.isSafeInteger(p.seq) || p.seq<=this.seq ||
      !SOURCES.includes(p.source) || typeof p.held!=='boolean' || typeof p.tracked!=='boolean') {
      this.stop('invalid, stale or replayed input');return false;
    }
    // A stopped stream cannot revive an active clutch after a receiver pause.
    if(this.active && now-this.lastInput>WATCHDOG_MS) this.stop('stale input · release to arm');
    this.seq=p.seq;this.lastInput=p.time;this.source=p.source;
    if(!p.tracked) {this.stop('tracking lost · release to arm');return false;}
    if(!p.held) {this.stop('released');this.ready=true;return true;}
    if(!this.ready) {this.reason='release to arm';return false;}
    try {mapIntent(this.device,p.target,p.action);} catch {this.stop('invalid target');return false;}
    if(!this.active) this.started=now;
    if(p.targetId!==undefined && (typeof p.targetId!=='string'||!p.targetId.length||p.targetId.length>80)) {this.stop('invalid target identity');return false;}
    this.intent={targetId:p.targetId||'unidentified-fixture-target',target:p.target.slice(),action:p.action};this.active=true;this.reason='operator driving';return true;
  }
  tick(now: number): IntentSnapshot {
    if(!Number.isFinite(now)) {this.stop('invalid clock');return this.snapshot();}
    let dt=this.lastTick===null?0:(now-this.lastTick)/1000;this.lastTick=now;
    if(dt<0 || dt>WATCHDOG_MS/1000) {this.stop('frame gap · release to arm');dt=0;}
    if(now-this.lastInput>WATCHDOG_MS) this.stop('stale input · release to arm');
    if(this.active) {
      const m=mapIntent(this.device,this.intent.target,this.intent.action,now-this.started);
      this.goal=m.joints;this.ignored=m.ignored;this.limited=m.limited;
      this.pose=this.pose.map((v,i)=>clamp(v+clamp(this.goal[i]-v,-RATE_RAD_S*dt,RATE_RAD_S*dt),...DEVICES[this.device].limits[i]));
    }
    return this.snapshot();
  }
  snapshot(): IntentSnapshot {
    const mapped=mapIntent(this.device,this.intent.target,this.intent.action),observed=commandedAim(this.device,this.pose);
    const errorRad=Math.hypot(mapped.requested.yaw-observed.yaw,mapped.requested.tilt-observed.tilt);
    const aim={requested:mapped.requested,observed,errorRad,reachable:mapped.reachable,
      status:!mapped.reachable?'unreachable':errorRad<.01?'command aligned':'not aligned',
      observation:'commanded semantic estimate; no optical or hardware measurement',beamSupported:false};
    return {device:this.device,epoch:this.epoch,seq:this.seq,active:this.active,ready:this.ready,
    reason:this.reason,pose:this.pose.slice(),goal:this.goal.slice(),intent:{...this.intent,target:this.intent.target.slice()},
    source:this.source,limited:this.limited,aim,ignored:this.ignored.slice(),hardware:false,remoteNetworking:false,
    base:{forward:0,yaw:0,reason:'optional hoverboard not enabled; never a lamp capability'}};}
}

// This spike intentionally has no physical transport implementation.
export function physicalActuation(): never {throw Error('Physical actuation is disabled in this private R&D spike');}
