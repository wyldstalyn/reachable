// Exact existing Reachy helpers and constructor body, scoped to injected Three and metadata.
// See source-provenance.json. No Duck imports, assets, choreography, or private application code.
export function makeReachyConstructor(THREE, PARTY_COMPANION_CONTRACT, PARTY_COMPANION_CREDITS) {
function release(group){
 const geometries=new Set(),materials=new Set(),textures=new Set();
 group.traverse(o=>{if(o.isMesh){geometries.add(o.geometry);for(const m of Array.isArray(o.material)?o.material:[o.material]){materials.add(m);if(m.map)textures.add(m.map);}}});
 group.removeFromParent();for(const g of geometries)g.dispose();for(const m of materials)m.dispose();for(const t of textures)t.dispose();
}
function add(parent,name,geometry,material,x=0,y=0,z=0){
 const o=new THREE.Mesh(geometry,material);o.name=name;o.position.set(x,y,z);o.castShadow=o.receiveShadow=true;parent.add(o);return o;
}

function createReachyMiniPreview(){
 const group=new THREE.Group();group.name='Reachy Mini · simplified visual preview';
 group.userData={...PARTY_COMPANION_CONTRACT,robot:'reachy-mini',fidelity:'simplified-original-visual',credit:PARTY_COMPANION_CREDITS[1]};
 const white=new THREE.MeshStandardMaterial({color:0xf7f7f1,roughness:.38,metalness:.015});
 const dark=new THREE.MeshStandardMaterial({color:0x101317,roughness:.48,metalness:.17});
 const glass=new THREE.MeshStandardMaterial({color:0x05080c,roughness:.13,metalness:.36});
 const ring=new THREE.MeshStandardMaterial({color:0x9a9fa4,roughness:.3,metalness:.72});
 const points=[[.066,0],[.074,.004],[.080,.014],[.081,.026],[.079,.038]].map(([r,y])=>new THREE.Vector2(r,y));
 add(group,'rounded_desktop_base',new THREE.LatheGeometry(points,40),white);
 add(group,'base_underside',new THREE.CylinderGeometry(.066,.066,.006,32),dark,0,.002,0);
 add(group,'base_top',new THREE.CylinderGeometry(.079,.079,.002,32),white,0,.038,0);
 // The mounting base stays fixed. Only this body assembly follows body_yaw.
 const body=new THREE.Group();body.name='reachy_body_yaw';body.position.y=.095;group.add(body);
 const bodyPoints=[[.078,-.056],[.081,-.047],[.080,-.009],[.075,.015],[.061,.026]].map(([r,y])=>new THREE.Vector2(r,y));
 add(body,'rounded_body_shell',new THREE.LatheGeometry(bodyPoints,40),white);
 add(body,'neck_turntable',new THREE.CylinderGeometry(.030,.037,.008,28),dark,0,.027,0);
 add(body,'neck_stem',new THREE.CylinderGeometry(.014,.023,.021,18),ring,0,.036,0);
 const head=new THREE.Group();head.name='reachy_head_pitch';head.position.y=.078;body.add(head);
 // A softly bevelled capsule face reads as the product's white binocular head,
 // rather than the previous flattened sphere with metallic goggles.
 const shape=new THREE.Shape(),w=.180,h=.064,r=.017,x=-w/2,y=-h/2;
 shape.moveTo(x+r,y);shape.lineTo(x+w-r,y);shape.quadraticCurveTo(x+w,y,x+w,y+r);
 shape.lineTo(x+w,y+h-r);shape.quadraticCurveTo(x+w,y+h,x+w-r,y+h);
 shape.lineTo(x+r,y+h);shape.quadraticCurveTo(x,y+h,x,y+h-r);
 shape.lineTo(x,y+r);shape.quadraticCurveTo(x,y,x+r,y);
 const shell=new THREE.ExtrudeGeometry(shape,{depth:.074,bevelEnabled:true,bevelSegments:4,steps:1,bevelSize:.009,bevelThickness:.009,curveSegments:10});shell.translate(0,0,-.037);
 add(head,'white_binocular_head_shell',shell,white);
 add(head,'dark_eye_bridge',new THREE.BoxGeometry(.058,.006,.005),dark,0,.001,.048);
 for(const [side,eyeX]of [['left',-.043],['right',.043]]){
  const eyeRadius=.0275,barrel=new THREE.CylinderGeometry(eyeRadius,eyeRadius+.002,.012,32);barrel.rotateX(Math.PI/2);
  add(head,side+'_camera_eye',barrel,dark,eyeX,.001,.049);
  add(head,side+'_lens_rim',new THREE.TorusGeometry(.0235,.0011,8,32),dark,eyeX,.001,.056);
  const lens=new THREE.SphereGeometry(.0238,28,16);lens.scale(1,1,.32);
  add(head,side+'_camera_glass',lens,glass,eyeX,.001,.056);
  add(head,side+'_lens_glint',new THREE.SphereGeometry(.0024,10,8),white,eyeX-.007,.010,.063);
 }
 add(head,'small_front_sensor',new THREE.SphereGeometry(.0018,10,8),dark,0,-.019,.047);
 const antennae=[];
 for(const sign of [-1,1]){
  const antenna=new THREE.Group();antenna.name=sign<0?'reachy_left_antenna':'reachy_right_antenna';antenna.position.set(sign*.062,.035,-.006);head.add(antenna);antennae.push(antenna);
  add(antenna,'antenna_socket',new THREE.CylinderGeometry(.004,.0045,.008,12),dark,0,.004,0);
  add(antenna,'antenna_stem',new THREE.CylinderGeometry(.0016,.0018,.083,10),dark,0,.043,0);
  for(let i=0;i<5;i++){const coil=add(antenna,'antenna_spring',new THREE.TorusGeometry(.0028,.00055,5,12),ring,0,.012+i*.0016,0);coil.rotation.x=Math.PI/2;}
  add(antenna,'antenna_tip',new THREE.SphereGeometry(.0021,10,8),dark,0,.085,0);
 }
 // Restrained rear ventilation belongs to the turning body, never the table.
 for(let col=0;col<7;col++)add(body,'speaker_port',new THREE.BoxGeometry(.002,.012,.001),dark,(col-3)*.006,-.023,-.078);
 const tick=t=>{
  body.rotation.set(0,.28*Math.sin(t*.8),0);head.rotation.set(.10*Math.sin(t*2),0,0);
  antennae.forEach((a,i)=>a.rotation.set(0,0,(i?1:-1)*(.08+.13*Math.sin(t*3+i*.8))));
 };
 tick(0);return{group,tick,dispose:()=>release(group)};
}
return createReachyMiniPreview;
}
