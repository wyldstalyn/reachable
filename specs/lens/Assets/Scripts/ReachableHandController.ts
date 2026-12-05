/** Owns real IK right-hand input and frozen-camera mapping. Main owns session/tick.
 * Inputs: worldCamera, operatorUIRoot. No UI drawing, scene creation or motors. */
import {HandInputData} from 'InteractionKit.lspkg/Providers/HandInputData/HandInputData';
import TrackedHand from 'InteractionKit.lspkg/Providers/HandInputData/TrackedHand';
import {IK} from 'InteractionKit.lspkg/IK';
import {Interactor, InteractorInputType} from 'InteractionKit.lspkg/Core/Interactor/Interactor';
import {HandIntentSession} from './ReachableHandSession';

export interface ReachableHandObservation {
  tracked: boolean; held: boolean; freshPinchEvent: boolean; uiSuppressed: boolean;
  inputKind: string; deliveryCut: boolean;
}
@component
export class ReachableHandController extends BaseScriptComponent {
  @input worldCamera!: Camera;
  @input operatorUIRoot!: SceneObject;
  @input handDisplacementGain: number = 1.0;
  // Optional explicit editor fixture. Disabled by default: Preview hand tools use IK.
  @input previewMouseFixture: boolean = false;
  private hand!: TrackedHand;
  private session: HandIntentSession | null = null;
  private frame: mat4 | null = null;
  private origin: vec3 | null = null;
  // IK can emit onPinchDown one frame before isPinching changes. Preserve only
  // that fresh edge, never a polled held state, for at most 150 ms.
  private pendingDownAt: number | null = null;
  private readonly pinchEdgeMaxAgeMs = 150;
  private blockedUntilOpen = true;
  private cut = false;
  private mouse: Interactor | null = null;
  private removeListeners: (()=>void)[] = [];

  onAwake(): void {
    if (!this.worldCamera || !this.operatorUIRoot) throw Error('ReachableHandController: worldCamera/operatorUIRoot not wired');
    this.hand = HandInputData.getInstance().getHand('right');
    this.createEvent('OnStartEvent').bind(()=>this.bindHand());
    this.createEvent('OnDisableEvent').bind(()=>this.invalidate('input disabled'));
    this.createEvent('OnPauseEvent').bind(()=>this.invalidate('application paused'));
    this.createEvent('OnResumeEvent').bind(()=>this.invalidate('application resumed · release to arm'));
    this.createEvent('OnDestroyEvent').bind(()=>{this.invalidate('input destroyed');this.removeListeners.forEach(f=>f());});
  }
  public initialize(session: HandIntentSession): void {this.session=session;}
  public setInputCut(cut: boolean): void {
    this.cut=cut;this.pendingDownAt=null;
    if (!cut) this.invalidate('input restored · release then pinch');
  }
  public invalidate(reason: string): void {
    this.pendingDownAt=null;this.blockedUntilOpen=true;this.frame=null;this.origin=null;
    if(this.session)this.session.stop(reason);
  }
  private bindHand(): void {
    this.removeListeners.push(this.hand.onPinchDown.add(()=>this.pinchDown()));
    this.removeListeners.push(this.hand.onPinchUp.add(()=>this.pinchUp('pinch released')));
    this.removeListeners.push(this.hand.onPinchCancel.add(()=>this.pinchUp('pinch cancelled')));
    if(global.deviceInfoSystem.isEditor() && this.previewMouseFixture) {
      this.mouse=IK.InteractionManager.getInteractorsByType(InteractorInputType.Mouse)[0]||null;
      if(this.mouse) {
        this.removeListeners.push(this.mouse.onTriggerStart.add(()=>this.pinchDown()));
        this.removeListeners.push(this.mouse.onTriggerEnd.add(()=>this.pinchUp('mouse fixture released')));
        this.removeListeners.push(this.mouse.onTriggerCanceled.add(()=>this.pinchUp('mouse fixture cancelled')));
      }
    }
  }
  private pinchDown(): void {
    if(!this.cut && this.session && !this.session.engaged && !this.blockedUntilOpen && this.pendingDownAt===null)
      this.pendingDownAt=getTime()*1000;
  }
  private pinchUp(reason: string): void {
    // A known local release is an emergency stop even during heartbeat-cut tests.
    this.invalidate(reason);
  }
  private uiTargeted(): boolean {
    // Current AND previous target avoids authorizing a UI pinch on transition frames.
    const interactors=IK.InteractionManager.getInteractorsByType(InteractorInputType.RightHand|InteractorInputType.Mouse);
    return interactors.some(i=>[i.currentInteractable,i.previousInteractable].some(a=>{
      if(!a||isNull(a))return false;
      let o: SceneObject|null=a.getSceneObject();
      while(o && !isNull(o)) {if(o===this.operatorUIRoot)return true;o=o.getParent();}
      return false;
    }));
  }
  /** Called once from Main LateUpdate, after IK targeting. Cut skips delivery only. */
  public sample(now: number): ReachableHandObservation {
    const useMouse=!!this.mouse;
    const tracked=useMouse ? !!this.mouse!.startPoint : this.hand.isTracked();
    const held=useMouse ? this.mouse!.isTriggering : this.hand.isPinching();
    const blocked=this.uiTargeted();
    if(this.pendingDownAt!==null && (!Number.isFinite(now) || now<this.pendingDownAt ||
      now-this.pendingDownAt>this.pinchEdgeMaxAgeMs)) this.pendingDownAt=null;
    const down=this.pendingDownAt!==null;
    const obs={tracked,held,freshPinchEvent:down,uiSuppressed:blocked,
      inputKind:useMouse?'preview_mouse_fixture':'IK_right_tracked_hand',deliveryCut:this.cut};
    if(!this.session || this.cut)return obs;
    if(!tracked) {this.invalidate('tracking lost · release to arm');this.session.step(now,{tracked:false,pinching:held});return obs;}
    if(blocked) {this.invalidate('UI targeting · release then pinch');return obs;}
    if(!held) {this.blockedUntilOpen=false;this.frame=null;this.origin=null;this.session.step(now,{tracked:true,pinching:false});return obs;}
    if(this.blockedUntilOpen) {this.session.stop('release then pinch to arm');return obs;}
    // Consume only once the corresponding held state arrives. An explicit up,
    // cancel, tracking loss, UI target, switch or delivery cut clears it earlier.
    this.pendingDownAt=null;
    try {
      const wrist=useMouse?this.mouse!.startPoint!:this.hand.wrist.position;
      if(down && this.session.beginPinch(now,tracked)) {
        this.frame=this.worldCamera.getTransform().getWorldTransform().inverse();
        this.origin=this.frame.multiplyPoint(wrist);
      }
      let offset=[0,0,0];
      if(this.session.engaged && this.frame && this.origin) {
        const d=this.frame.multiplyPoint(wrist).sub(this.origin);
        const g=Math.max(.25,Math.min(2,this.handDisplacementGain))/100;
        offset=[g*d.x,g*d.y,-g*d.z];
      }
      this.session.step(now,{tracked,pinching:held,offset});
    } catch(_) {this.invalidate('hand frame unavailable');}
    return obs;
  }
}
