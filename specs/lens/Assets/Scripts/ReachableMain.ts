/** Owns lifecycle, UI subscriptions, exactly one portable hand session and watchdog.
 * Inputs are authored peers. No geometry creation, motor/network/audio/video APIs. */
import {ReachableOperatorUI} from './ReachableOperatorUI';
import {ReachableSimulation} from './ReachableSimulation';
import {ReachableHandController,ReachableHandObservation} from './ReachableHandController';
import {HandIntentSession} from './ReachableHandSession';
import {IntentSnapshot,DeviceId,IntentAction,TargetKey,commandedAim} from './ReachableIntentCore';
import {RendererObservation,targetKey} from './ReachableSceneContracts';

@component
export class ReachableMain extends BaseScriptComponent {
  @input ui!: ReachableOperatorUI;
  @input simulation!: ReachableSimulation;
  @input handController!: ReachableHandController;
  @input debugColliders: boolean = false;
  @input defaultDevice: string = 'reachy';
  @input defaultTarget: string = 'visitor';
  @input defaultAction: string = 'acknowledge';
  private session!: HandIntentSession;
  private started=false;
  private inputCut=false;
  private rows: object[]=[];
  private current: object={status:'initializing',hardware:false};
  private lastPaint=-Infinity;
  private lastInput: ReachableHandObservation={tracked:false,held:false,freshPinchEvent:false,uiSuppressed:false,inputKind:'IK_right_tracked_hand',deliveryCut:false};
  onAwake(): void {
    if(!this.ui||!this.simulation||!this.handController)throw Error('ReachableMain: ui/simulation/handController inputs not wired');
    this.session=new HandIntentSession(global.deviceInfoSystem.isEditor()?'lens_preview_synthetic_hand':'specs_hand_tracking');
    this.createEvent('OnStartEvent').bind(()=>this.startExperience());
    this.createEvent('LateUpdateEvent').bind(()=>this.updateExperience());
    this.createEvent('OnDisableEvent').bind(()=>this.stopExperience('main disabled'));
    this.createEvent('OnPauseEvent').bind(()=>this.stopExperience('application paused'));
    this.createEvent('OnResumeEvent').bind(()=>this.stopExperience('application resumed · release then pinch'));
    this.createEvent('OnDestroyEvent').bind(()=>{this.stopExperience('main destroyed');this.started=false;});
  }
  private startExperience(): void {
    if(!['reachy','lamp'].includes(this.defaultDevice)||!['visitor','exhibit','edge'].includes(this.defaultTarget)
      ||!['acknowledge','direct'].includes(this.defaultAction))throw Error('ReachableMain: invalid default selection');
    this.session.selectDevice(this.defaultDevice as DeviceId);
    this.session.selectTarget(this.defaultTarget as TargetKey);
    this.session.selectAction(this.defaultAction as IntentAction);
    this.handController.initialize(this.session);
    this.simulation.initialize();
    this.ui.onSelectDevice.add(device=>{
      if(!['reachy','lamp'].includes(device))return;
      this.handController.invalidate('device switched · release then pinch');
      this.session.selectDevice(device as DeviceId);this.present(true);
    });
    this.ui.onSelectTarget.add(key=>{
      if(!['visitor','exhibit','edge'].includes(key))return;
      this.handController.invalidate('target changed · release then pinch');
      this.session.selectTarget(key as TargetKey);this.present(true);
    });
    this.ui.onSelectAction.add(action=>{
      if(!['acknowledge','direct'].includes(action))return;
      this.handController.invalidate('action changed · release then pinch');
      this.session.selectAction(action as IntentAction);this.present(true);
    });
    this.ui.onStop.add(()=>this.stopExperience('operator STOP · release then pinch'));
    this.ui.onSetInputCut.add(cut=>{
      this.inputCut=cut;this.handController.setInputCut(cut);this.ui.setInputCut(cut);this.present(true);
    });
    this.ui.initialize();this.started=true;
    this.ui.setInputCut(false);
    if(this.debugColliders)this.setColliderDebugAll(this.getSceneObject(),true);
    // Deliberately expose no actuator setter, session reference, packet injection or raw sensor data.
    if(global.deviceInfoSystem.isEditor()) {
      const debug={getSnapshotJson:()=>this.getSnapshotJson(),getTraceJson:()=>this.getTraceJson(),clearTrace:()=>this.clearTrace()};
      (global as typeof global & {reachableDebug?: typeof debug}).reachableDebug=Object.freeze(debug);
    }
    this.present(true);
    print('[ReachableMain] READY: IK clutch, bounded simulated adapters, metadata trace; motors/network off');
  }
  private updateExperience(): void {
    if(!this.started)return;
    const now=getTime()*1000;
    this.lastInput=this.handController.sample(now);
    // Always tick, including cut input and control-hover suppression.
    this.session.control.tick(now);
    this.present(false);
  }
  private stopExperience(reason: string): void {
    if(this.session)this.session.stop(reason);
    if(!this.started)return;
    this.handController.invalidate(reason);this.present(true);
  }
  private present(force: boolean): void {
    if(!this.started)return;
    const now=getTime()*1000,state=this.session.snapshot();
    const renderer=this.simulation.render(state);
    this.current={monotonicTimeMs:now,source:this.session.source,device:state.device,epoch:state.epoch,sequence:state.seq,
      inputTracked:this.lastInput.tracked,inputHeld:this.lastInput.held,freshPinchEvent:this.lastInput.freshPinchEvent,
      inputKind:this.lastInput.inputKind,uiSuppressed:this.lastInput.uiSuppressed,inputCut:this.inputCut,
      targetId:state.intent.targetId,targetPoint:state.intent.target.slice(),action:state.intent.action,
      active:state.active,ready:state.ready,reason:state.reason,pose:state.pose.slice(),goal:state.goal.slice(),
      requestedAim:state.aim.requested,commandEstimate:state.aim.observed,
      rendererJointAngles:renderer.jointAngles,renderer,reachable:state.aim.reachable,ignoredCapabilities:state.ignored,
      hardware:false,remoteNetworking:false,beamSupported:false,base:state.base};
    this.rows.push(this.current);if(this.rows.length>512)this.rows.shift();
    if(force || now-this.lastPaint>=100) {this.paint(state,renderer);this.lastPaint=now;}
  }
  private paint(state: IntentSnapshot, renderer: RendererObservation): void {
    const deg=180/Math.PI,observed=commandedAim(state.device,renderer.jointAngles);
    const mode=!state.aim.reachable?'UNREACHABLE':state.active?'PINCH + HOLD TO AIM':state.ready?'PINCH TO AIM':'OPEN HAND TO ARM';
    this.ui.setSelection(state.device,targetKey(state),state.intent.action);
    this.ui.setStatus(mode,state.reason+(this.inputCut?' · INPUT CUT':'')+' · '+this.lastInput.inputKind,state.intent.targetId,state.active);
    this.ui.setAim(state.aim.requested.yaw*deg,state.aim.requested.tilt*deg,state.aim.observed.yaw*deg,state.aim.observed.tilt*deg,
      Math.hypot(state.aim.requested.yaw-observed.yaw,state.aim.requested.tilt-observed.tilt)*deg,state.aim.reachable);
    this.ui.setRenderedAim(observed.yaw*deg,observed.tilt*deg,true);
    this.ui.setCapabilities(state.device==='reachy'?'Reachy proxy · aim + acknowledge\nNo locomotion · no motor connection':
      'Lamp · aim only; acknowledgement unsupported\nOptical aim uncalibrated · beam unavailable');
    this.ui.setFPV(this.simulation.fpvTexture,state.device==='reachy'?'ROBOT FPV · SIMULATED':'LAMP AIM VIEW · VIRTUAL');
  }
  public getSnapshotJson(): string {return JSON.stringify(this.current);}
  public getTraceJson(): string {return JSON.stringify(this.rows);}
  public clearTrace(): void {this.rows=[];}
  private setColliderDebugAll(obj: SceneObject, enabled: boolean): void {
    const c=obj.getComponent('Physics.ColliderComponent');if(c)c.debugDrawEnabled=enabled;
    const b=obj.getComponent('Physics.BodyComponent');if(b)b.debugDrawEnabled=enabled;
    for(let i=0;i<obj.getChildrenCount();i++)this.setColliderDebugAll(obj.getChild(i),enabled);
  }
}
