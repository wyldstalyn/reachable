/** Owns articulated presentation + independent transform readback. No input/IO.
 * All roots, dynamic joints, markers and cameras are authored/wired by bootstrap. */
import {IntentSnapshot,TARGETS,DEVICES,commandedAim} from './ReachableIntentCore';
import {LAMP_AXES,LAMP_JOINT_NAMES,REACHY_AXES,REACHY_JOINT_NAMES,TARGET_KEYS,
  RendererObservation,vector,xyz,semanticToWorld} from './ReachableSceneContracts';
@component
export class ReachableSimulation extends BaseScriptComponent {
  @input robotStage!: SceneObject;
  @input reachyRoot!: SceneObject;
  @input reachyYaw!: SceneObject;
  @input reachyPitch!: SceneObject;
  @input leftAntenna!: SceneObject;
  @input rightAntenna!: SceneObject;
  @input lampRoot!: SceneObject;
  @input lampJointNodes!: SceneObject[];
  @input visitorMarker!: SceneObject;
  @input exhibitMarker!: SceneObject;
  @input edgeMarker!: SceneObject;
  @input handTargetMarker!: SceneObject;
  @input reachyFPVCamera!: Camera;
  @input lampAimCamera!: Camera;
  @input fpvTexture!: Texture;
  @input targetDisplayScale: number = 40;
  @input fpvFovDegrees: number = 65;
  @input @widget(new ColorWidget()) reachableMarkerColor: vec4 = new vec4(.25,.95,.69,1);
  @input @widget(new ColorWidget()) unreachableMarkerColor: vec4 = new vec4(1,.35,.08,1);
  @input @widget(new ColorWidget()) unselectedMarkerColor: vec4 = new vec4(.3,.34,.36,1);
  private initialized=false;
  private reachyNodes: SceneObject[]=[];
  private markers: SceneObject[]=[];
  private markerMaterials: Material[][]=[];
  public initialize(): void {
    if(this.initialized)return;
    const required=[this.robotStage,this.reachyRoot,this.reachyYaw,this.reachyPitch,this.leftAntenna,this.rightAntenna,
      this.lampRoot,this.visitorMarker,this.exhibitMarker,this.edgeMarker,this.handTargetMarker,
      this.reachyFPVCamera,this.lampAimCamera,this.fpvTexture];
    if(required.some(x=>!x||isNull(x))||!this.lampJointNodes||this.lampJointNodes.length!==5)
      throw Error('ReachableSimulation: required root/joint/marker/camera/texture input missing');
    this.reachyNodes=[this.reachyYaw,this.reachyPitch,this.leftAntenna,this.rightAntenna];
    [...this.reachyNodes,...this.lampJointNodes].forEach((n,i)=>{
      const expected=[...REACHY_JOINT_NAMES,...LAMP_JOINT_NAMES][i];
      if(!n||isNull(n)||n.name!==expected)throw Error('ReachableSimulation: wrong dynamic joint '+expected);
    });
    this.markers=[this.visitorMarker,this.exhibitMarker,this.edgeMarker,this.handTargetMarker];
    this.markerMaterials=this.markers.map(m=>this.cloneMarkerMaterials(m));
    this.reachyFPVCamera.renderTarget=this.fpvTexture;this.lampAimCamera.renderTarget=this.fpvTexture;
    this.reachyFPVCamera.fov=this.fpvFovDegrees*Math.PI/180;this.lampAimCamera.fov=this.fpvFovDegrees*Math.PI/180;
    this.writePose(this.reachyNodes,REACHY_AXES,DEVICES.reachy.home);
    this.writePose(this.lampJointNodes,LAMP_AXES,DEVICES.lamp.home);
    this.initialized=true;
  }
  private cloneMarkerMaterials(root: SceneObject): Material[] {
    const mats: Material[]=[];
    const visit=(o: SceneObject)=>{
      o.getComponents('Component.RenderMeshVisual').forEach(v=>{
        if(v.mainMaterial){
          const m=v.mainMaterial.clone();
          // Clone only marker materials; imported GLBs and robot materials stay intact.
          v.clearMaterials();v.addMaterial(m);mats.push(m);
        }
      });
      for(let i=0;i<o.getChildrenCount();i++)visit(o.getChild(i));
    };visit(root);return mats;
  }
  private setMarkerColor(materials: Material[], color: vec4): void {
    // glTF uber.graphShader exposes emissiveFactor as RGB. The lighting flag is
    // a static shader feature, not a runtime uniform. Emission keeps marker
    // states visible without depending on environment lighting in either camera.
    const emissive=new vec3(color.x,color.y,color.z);
    materials.forEach(m=>{
      m.mainPass.baseColorFactor=color;
      m.mainPass.emissiveFactor=emissive;
    });
  }
  private writePose(nodes: SceneObject[], axes: number[][], pose: number[]): void {
    nodes.forEach((n,i)=>n.getTransform().setLocalRotation(quat.angleAxis(pose[i],vector(axes[i]))));
  }
  public render(state: IntentSnapshot): RendererObservation {
    if(!this.initialized)throw Error('ReachableSimulation: initialize before render');
    const reachy=state.device==='reachy',nodes=reachy?this.reachyNodes:this.lampJointNodes;
    const axes=reachy?REACHY_AXES:LAMP_AXES;
    this.reachyRoot.enabled=reachy;this.lampRoot.enabled=!reachy;
    this.reachyFPVCamera.enabled=reachy;this.lampAimCamera.enabled=!reachy;
    this.writePose(nodes,axes,state.pose);
    const stage=this.robotStage.getTransform(),target=semanticToWorld(stage,state.intent.target,this.targetDisplayScale);
    const fixedTarget=TARGET_KEYS.map(k=>TARGETS[k]).find(t=>t.id===state.intent.targetId);
    const displaced=!fixedTarget || state.intent.target.some((v,i)=>Math.abs(v-fixedTarget.point[i])>1e-6);
    this.handTargetMarker.enabled=displaced;
    TARGET_KEYS.forEach((k,i)=>{
      const selected=TARGETS[k].id===state.intent.targetId;
      // A displaced request replaces its selected fixed marker, avoiding two
      // overlapping surfaces when the hand first moves away from the anchor.
      this.markers[i].enabled=(i!==2||selected)&&!(selected&&displaced);
      this.markers[i].getTransform().setWorldPosition(semanticToWorld(stage,TARGETS[k].point,this.targetDisplayScale));
      const color=selected?(state.aim.reachable?this.reachableMarkerColor:this.unreachableMarkerColor):this.unselectedMarkerColor;
      this.setMarkerColor(this.markerMaterials[i],color);
    });
    this.handTargetMarker.getTransform().setWorldPosition(target);
    this.setMarkerColor(this.markerMaterials[3],state.aim.reachable?this.reachableMarkerColor:this.unreachableMarkerColor);
    // Read the actual dynamic transforms after setting them, independent of state.pose.
    const qs=nodes.map(n=>n.getTransform().getLocalRotation());
    const angles=qs.map((q,i)=>{
      const a=vector(axes[i]);let angle=2*Math.atan2(q.x*a.x+q.y*a.y+q.z*a.z,q.w);
      if(angle>Math.PI)angle-=2*Math.PI;if(angle< -Math.PI)angle+=2*Math.PI;return angle;
    });
    if(!reachy) {
      const aim=commandedAim('lamp',angles);
      const origin=semanticToWorld(stage,[0,0,0],this.targetDisplayScale);
      this.lampAimCamera.getTransform().setWorldPosition(origin);
      // Virtual aim view: semantic estimate, explicitly not calibrated lamp optics.
      const rotation=stage.getWorldRotation().multiply(quat.angleAxis(aim.yaw,new vec3(0,1,0)))
        .multiply(quat.angleAxis(-aim.tilt,new vec3(1,0,0))).multiply(quat.angleAxis(Math.PI,new vec3(0,1,0)));
      this.lampAimCamera.getTransform().setWorldRotation(rotation);
    }
    const camera=reachy?this.reachyFPVCamera:this.lampAimCamera,ct=camera.getTransform();
    const forward=ct.getWorldRotation().multiplyVec3(new vec3(0,0,-1));
    const eye=ct.getWorldPosition(),dot=target.sub(eye).dot(forward),screen=camera.worldSpaceToScreenSpace(target);
    const cq=ct.getWorldRotation();
    return {jointNames:(reachy?REACHY_JOINT_NAMES:LAMP_JOINT_NAMES).slice(),jointAngles:angles,
      localQuaternions:qs.map(q=>[q.x,q.y,q.z,q.w]),headForwardWorld:xyz(forward),eyeWorld:xyz(eye),targetWorld:xyz(target),
      targetForwardDot:dot,fpvTargetScreen:[screen.x,screen.y],fpvTargetInFront:dot>0,
      fpvCameraQuaternion:[cq.x,cq.y,cq.z,cq.w],fpvView:reachy?'simulated head-mounted camera':'virtual semantic lamp aim',
      observation:'renderer transform readback; no hardware or calibrated optical sensing'};
  }
}
