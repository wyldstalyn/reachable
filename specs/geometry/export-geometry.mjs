import fs from 'node:fs/promises';
import path from 'node:path';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { makeReachyConstructor } from './fixtures/reachy-mini-constructor.mjs';

// Standard package imports by default; optionally use one existing Three package
// directory without installing dependencies or rewriting imports in a copied bundle.
const existingThree = process.env.REACHABLE_THREE_ROOT;
function threeImport(specifier, relativePath) {
  return import(existingThree ? pathToFileURL(path.resolve(existingThree, relativePath)).href : specifier);
}
const THREE = await threeImport('three', 'build/three.module.js');
const { GLTFExporter } = await threeImport('three/addons/exporters/GLTFExporter.js', 'examples/jsm/exporters/GLTFExporter.js');
const { GLTFLoader } = await threeImport('three/addons/loaders/GLTFLoader.js', 'examples/jsm/loaders/GLTFLoader.js');

// Offline only: no renderer, network, editor, animation loop or motor transport.
const out = path.dirname(fileURLToPath(import.meta.url));
const sources = {
  reachy: 'fixtures/reachy-mini-constructor.mjs',
  lamp: 'fixtures/lamp-kinematics.json',
  assets: 'fixtures/asset-envelopes.json',
  provenance: 'source-provenance.json',
};
const sourceText = Object.fromEntries(await Promise.all(Object.entries(sources).map(async ([key,p]) => [key, await fs.readFile(key==='lamp'&&process.env.REACHABLE_LAMP_KINEMATICS ? path.resolve(process.env.REACHABLE_LAMP_KINEMATICS) : path.join(out,p),'utf8')])));
const kinematics = JSON.parse(sourceText.lamp);
const planned = JSON.parse(sourceText.assets);
// Execute the EXACT existing constructor and helpers, excluding unrelated Duck imports.
// Its initial tick(0) poses antennas; reset all four joints to semantic zero below.
const createReachy = makeReachyConstructor(THREE, {renderOnly:true,hardwareConnected:false}, [null, {
  name:'Reachy Mini',author:'Pollen Robotics / Hugging Face; simplified visualization by Oblique Research LLC',
  source:'https://github.com/pollen-robotics/reachy_mini',
  license:'Original Oblique primitive visualization; no official Reachy CAD or SDK included',
  notice:'Simplified visual, not a validated digital twin or connected hardware',
}]);
const reachy = createReachy().group;
reachy.name = 'ReachableReachyMini';
reachy.userData = { truthLabel:'Reachy Mini · Playground proxy', renderOnly:true, hardwareConnected:false,
  fidelity:'Existing original Oblique primitive visualization; not official CAD or validated dynamics', sourceUnits:'metres' };
const reachyJoints = ['body_yaw','head_pitch','left_antenna','right_antenna'];
for (const name of reachyJoints) {
  const node=reachy.getObjectByName(`reachy_${name}`); assert(node, name);
  node.name=name; node.quaternion.identity();
  node.userData={semanticAxis:name==='body_yaw'?[0,1,0]:name==='head_pitch'?[1,0,0]:[0,0,-1]};
}
const mount = new THREE.Group(); mount.name='ReachyFPVMount'; mount.position.set(0,0,.064);
mount.rotation.y=Math.PI; mount.userData={lensCameraLocalForward:[0,0,-1],simulated:true};
reachy.getObjectByName('head_pitch').add(mount);
const eyes = new THREE.Group(); eyes.name='ReachyEyeReference'; eyes.position.set(0,0,.056);
eyes.userData={robotForward:[0,0,1]}; reachy.getObjectByName('head_pitch').add(eyes);

const orange=new THREE.MeshStandardMaterial({color:0xff9500,roughness:.65});
const white=new THREE.MeshStandardMaterial({color:0xffffff,roughness:.5});
const lamp=new THREE.Group(); lamp.name='ReachableAutonomousLamp';
lamp.userData={truthLabel:'Autonomous Lamp · optical aim uncalibrated', renderOnly:true,hardwareConnected:false,
  fidelity:'Native Simulation.swift primitive fixture with vendor origin/axis chain',sourceUnits:'metres',beamSupported:false};
function mesh(parent,name,geometry,material,position=[0,0,0]) {
  const node=new THREE.Mesh(geometry,material); node.name=name; node.position.fromArray(position); parent.add(node); return node;
}
mesh(lamp,'lamp_base',new THREE.CylinderGeometry(.09,.09,.035,32),orange,[0,.015,0]);
const frame=new THREE.Group(); frame.name='LampURDFFrame'; frame.rotation.x=-Math.PI/2; lamp.add(frame);
const links=new Map([['base',frame]]);
for (const j of kinematics) {
  const parent=links.get(j.parent); assert(parent, j.parent);
  const origin=new THREE.Group(); origin.name=`${j.name}_origin`; origin.position.fromArray(j.xyz);
  origin.quaternion.setFromAxisAngle(new THREE.Vector3(0,0,1),j.rpy[2])
    .multiply(new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0,1,0),j.rpy[1]))
    .multiply(new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(1,0,0),j.rpy[0]));
  origin.userData={urdfXYZMetres:j.xyz,urdfRPYRadians:j.rpy}; parent.add(origin);
  const v=new THREE.Vector3().fromArray(j.xyz),length=v.length();
  if(length>0) {
    const bone=mesh(parent,`${j.parent}_to_${j.child}_link`,new THREE.CylinderGeometry(.008,.008,length,24),orange,v.clone().multiplyScalar(.5).toArray());
    bone.quaternion.setFromUnitVectors(new THREE.Vector3(0,1,0),v.clone().normalize());
  }
  const joint=new THREE.Group(); joint.name=j.name;
  joint.userData={urdfAxis:j.axis,normalizedAxis:new THREE.Vector3().fromArray(j.axis).normalize().toArray(),limitsRadians:j.limits,parentLink:j.parent,childLink:j.child};
  origin.add(joint); links.set(j.child,joint);
  mesh(joint,`${j.name}_marker`,new THREE.SphereGeometry(.013,24,16),white);
}
mesh(links.get('head'),'lamp_head',new THREE.SphereGeometry(.055,32,24),orange).scale.y=.6;
// Match existing controller's home, keeping static origins separate from dynamic pose.
lamp.getObjectByName('base_pitch').quaternion.setFromAxisAngle(new THREE.Vector3(0,1,0),.2);
lamp.userData.homePoseRadians=[0,.2,0,0,0];
const target=new THREE.Group(); target.name='ReachableTargetMarker';
target.userData={sourceUnits:'metres',targetIdentity:'assigned by controller',colors:{selectedReachable:'#67dcc4',unreachable:'#ff9500',unselected:'#25343a'}};
mesh(target,'target_sphere',new THREE.SphereGeometry(.018,32,24),new THREE.MeshStandardMaterial({color:0x67dcc4,roughness:.5}));

// GLTFExporter requires browser FileReader; this shim only reads generated local Blobs.
globalThis.FileReader=class {
  readAsArrayBuffer(blob){blob.arrayBuffer().then(result=>{this.result=result;this.onloadend?.();}).catch(error=>this.onerror?.(error));}
  readAsDataURL(blob){blob.arrayBuffer().then(result=>{this.result=`data:${blob.type};base64,${Buffer.from(result).toString('base64')}`;this.onloadend?.();}).catch(error=>this.onerror?.(error));}
};
function bounds(root) {
  root.updateMatrixWorld(true); const b=new THREE.Box3().setFromObject(root,true);
  assert(!b.isEmpty()); return {min:b.min.toArray(),max:b.max.toArray(),size:b.getSize(new THREE.Vector3()).toArray()};
}
function close(actual,expected,message,tolerance=2e-6) {
  assert.equal(actual.length,expected.length,message);
  actual.forEach((v,i)=>assert(Math.abs(v-expected[i])<tolerance,`${message}[${i}] ${v} vs ${expected[i]}`));
}
// No root scale: multiply mesh POSITION and local node translations by 100 once.
// Quaternions, normals, UVs, indices and dimensionless local scales are unchanged.
function descriptorCm(root) {
  const nodes=[],geometries=[]; const cache=new Map();
  function visit(node,parentIndex=null) {
    const index=nodes.length; const rec={name:node.name,parentIndex,positionCm:node.position.toArray().map(v=>v*100),quaternion:node.quaternion.toArray(),scale:node.scale.toArray(),extras:node.userData}; nodes.push(rec);
    if(node.isMesh) {
      let gi=cache.get(node.geometry);
      if(gi===undefined) {
        gi=geometries.length;cache.set(node.geometry,gi);const g=node.geometry;
        geometries.push({positionsCm:Array.from(g.attributes.position.array,v=>v*100),normals:Array.from(g.attributes.normal.array),uvs:g.attributes.uv?Array.from(g.attributes.uv.array):null,indices:g.index?Array.from(g.index.array):null});
      }
      rec.geometryIndex=gi; rec.material={linearRGB:node.material.color.toArray(),metalness:node.material.metalness,roughness:node.material.roughness};
    }
    node.children.forEach(child=>visit(child,index));
  }
  visit(root);return {format:'Reachable offline scene descriptor v1',units:'centimetres',conversion:'source metres x 100 baked once into positions and vertex positions; no additional root scaling',nodes,geometries};
}
function fromDescriptor(d) {
  const nodes=[];
  for(const n of d.nodes) {
    let node;
    if(n.geometryIndex!==undefined){const src=d.geometries[n.geometryIndex],g=new THREE.BufferGeometry();g.setAttribute('position',new THREE.Float32BufferAttribute(src.positionsCm,3));g.setAttribute('normal',new THREE.Float32BufferAttribute(src.normals,3));if(src.indices)g.setIndex(src.indices);node=new THREE.Mesh(g);}
    else node=new THREE.Group();
    node.name=n.name;node.position.fromArray(n.positionCm);node.quaternion.fromArray(n.quaternion);node.scale.fromArray(n.scale);nodes.push(node);
    if(n.parentIndex!==null)nodes[n.parentIndex].add(node);
  }return nodes[0];
}
const report={status:'offline geometry export verified; not imported or rendered in Lens Studio',sourceHashes:{},threeRevision:THREE.REVISION,artifacts:[],checks:[]};
for(const [key,p] of Object.entries(sources)) report.sourceHashes[key]={path:key==='lamp'&&process.env.REACHABLE_LAMP_KINEMATICS?'configured REACHABLE_LAMP_KINEMATICS override':p,sha256:crypto.createHash('sha256').update(sourceText[key]).digest('hex')};
for (const root of [reachy,lamp,target]) {
  root.updateMatrixWorld(true); const b=bounds(root),data=descriptorCm(root),roundTrip=fromDescriptor(data);
  const cmBounds=bounds(roundTrip);close(cmBounds.size,b.size.map(v=>v*100),'cm conversion',1e-4);
  const required=root===reachy?reachyJoints:root===lamp?kinematics.map(j=>j.name):[];
  const named=[];let triangles=0,vertices=0,meshes=0;
  root.traverse(n=>{named.push(n.name);if(n.isMesh){meshes++;vertices+=n.geometry.attributes.position.count;triangles+=(n.geometry.index?.count??n.geometry.attributes.position.count)/3;}});
  assert(vertices>0 && triangles>0 && meshes>0);required.forEach(name=>assert.equal(named.filter(n=>n===name).length,1));
  const glb=await new GLTFExporter().parseAsync(root,{binary:true,onlyVisible:true});
  const reloaded=await new GLTFLoader().parseAsync(glb,'');
  close(bounds(reloaded.scene).size,b.size,'GLB roundtrip');required.forEach(n=>assert(reloaded.scene.getObjectByName(n),`GLB named joint ${n}`));
  await fs.writeFile(path.join(out,`${root.name}.glb`),Buffer.from(glb));
  await fs.writeFile(path.join(out,`${root.name}.lens-cm.json`),JSON.stringify(data));
  const p=planned.find(a=>a.name===root.name);
  report.artifacts.push({name:root.name,glbUnits:'metres',descriptorUnits:'centimetres',bytes:glb.byteLength,meshes,vertices,triangles,boundsMetres:b,boundsCm:cmBounds,planEnvelopeCm:p.target_size_cm,
    exceedsPlanAxes:['x','y','z'].filter((axis,i)=>cmBounds.size[i]>p.target_size_cm[axis]+.001),jointNames:required,
    joints:data.nodes.filter(n=>required.includes(n.name)).map(({name,parentIndex,positionCm,quaternion,extras})=>({name,parent:data.nodes[parentIndex].name,positionCm,quaternion,...extras})),
    attachments:data.nodes.filter(n=>['ReachyFPVMount','ReachyEyeReference','LampURDFFrame'].includes(n.name))});
  report.checks.push(`${root.name}: nonempty geometry, named joints unique and preserved, GLB decode bounds within 2e-6m, cm descriptor reconstruction within 1e-4cm`);
}
const eye=reachy.getObjectByName('ReachyEyeReference').getWorldPosition(new THREE.Vector3());
close(eye.toArray(),[0,.173,.056],'eye reference');
const cameraForward=new THREE.Vector3(0,0,-1).transformDirection(mount.matrixWorld);
close(cameraForward.toArray(),[0,0,1],'FPV camera forward');
const sceneTargets=[[-.28,.1,1],[.45,.12,1],[.7,.05,1]].map(p=>eye.clone().add(new THREE.Vector3(...p).multiplyScalar(.4)));
const dots=sceneTargets.map(p=>p.clone().sub(eye).dot(new THREE.Vector3(0,0,1)));
assert(dots.every(d=>d>0));report.checks.push(`All three rest scene targets are in front of eyes: +Z dot ${dots.join(', ')}m; FPV camera local -Z maps to robot +Z`);
reachy.getObjectByName('body_yaw').rotation.y=.3;
reachy.getObjectByName('head_pitch').rotation.x=-.1;
reachy.updateMatrixWorld(true);
const posedForward=new THREE.Vector3(0,0,-1).transformDirection(mount.matrixWorld);
close(posedForward.toArray(),[Math.sin(.3)*Math.cos(.1),Math.sin(.1),Math.cos(.3)*Math.cos(.1)],'posed FPV inherits body and head');
report.checks.push('Posed Reachy yaw +0.3 and head_pitch -0.1: FPV actual forward equals [sin(yaw)*cos(tilt),sin(tilt),cos(yaw)*cos(tilt)]; positive head_pitch tilts downward');
report.posedReachyForward=posedForward.toArray();
reachy.getObjectByName('body_yaw').quaternion.identity();reachy.getObjectByName('head_pitch').quaternion.identity();
// Axis and origin check after a nonzero pose, with fixed URDF origins unchanged.
for(const j of kinematics) {
  close(lamp.getObjectByName(`${j.name}_origin`).position.toArray(),j.xyz,`${j.name} origin`);
  close(lamp.getObjectByName(j.name).userData.urdfAxis,j.axis,`${j.name} original axis`);
  const expectedOrigin=new THREE.Quaternion().setFromEuler(new THREE.Euler(...j.rpy,'ZYX'));
  close(lamp.getObjectByName(`${j.name}_origin`).quaternion.toArray(),expectedOrigin.toArray(),`${j.name} URDF RzRyRx rotation`);
}
report.checks.push('All five original URDF translations, Rz*Ry*Rx origins, normalized dynamic axes preserved; base_pitch home 0.2rad is dynamic only');
await fs.writeFile(path.join(out,'geometry-validation.json'),JSON.stringify(report,null,2)+'\n');
console.log(JSON.stringify({status:report.status,artifacts:report.artifacts.map(a=>({name:a.name,bytes:a.bytes,meshes:a.meshes,triangles:a.triangles,sizeCm:a.boundsCm.size,exceedsPlanAxes:a.exceedsPlanAxes})),checks:report.checks},null,2));
