/** Owns scene naming, coordinate transforms and renderer metadata. No state/IO. */
import {IntentSnapshot, TARGETS, TargetKey} from './ReachableIntentCore';
export const TARGET_KEYS: TargetKey[] = ['visitor','exhibit','edge'];
export const REACHY_AXES = [[0,1,0],[1,0,0],[0,0,-1],[0,0,-1]];
// Autonomous lamp.urdf dynamic axes; static origins stay in the imported model.
export const LAMP_AXES = [[0,0,-1],[0,1,0],[0,-1,0],[0,1,0],[-.6724062615795348,0,-.7401822879457698]];
export const LAMP_JOINT_NAMES = ['base_yaw','base_pitch','elbow_pitch','wrist_pitch','wrist_roll'];
export const REACHY_JOINT_NAMES = ['body_yaw','head_pitch','left_antenna','right_antenna'];
export const TARGET_ORIGIN_CM = [0,17.3,5.6];
export function vector(a: number[]): vec3 { return new vec3(a[0],a[1],a[2]); }
export function xyz(v: vec3): number[] {return [v.x,v.y,v.z];}
export function semanticToWorld(stage: Transform, p: number[], scale: number): vec3 {
  return stage.getWorldTransform().multiplyPoint(new vec3(
    TARGET_ORIGIN_CM[0]+scale*p[0],TARGET_ORIGIN_CM[1]+scale*p[1],TARGET_ORIGIN_CM[2]+scale*p[2]));
}
export function targetKey(state: IntentSnapshot): TargetKey {
  return TARGET_KEYS.find(k=>TARGETS[k].id===state.intent.targetId)||'visitor';
}
export interface RendererObservation {
  jointNames: string[]; jointAngles: number[]; localQuaternions: number[][];
  headForwardWorld: number[]; eyeWorld: number[]; targetWorld: number[];
  targetForwardDot: number; fpvTargetScreen: number[]; fpvTargetInFront: boolean;
  fpvCameraQuaternion: number[]; fpvView: string; observation: string;
}
