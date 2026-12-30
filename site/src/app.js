(function(){
"use strict";
const $=id=>document.getElementById(id);
const reduce=matchMedia('(prefers-reduced-motion: reduce)').matches;

/* ================= renderer / scene ================= */
const canvas=$('c');
const renderer=new THREE.WebGLRenderer({canvas,antialias:true});
renderer.setPixelRatio(Math.min(devicePixelRatio,2));
const scene=new THREE.Scene();
function tok(n,f){return getComputedStyle(document.documentElement).getPropertyValue(n).trim()||f;}
function sceneBg(){scene.background=new THREE.Color(tok('--scene','#dce3e8'));}
sceneBg();
try{matchMedia('(prefers-color-scheme: dark)').addEventListener('change',()=>setTimeout(sceneBg,50));}catch(e){}
new MutationObserver(()=>setTimeout(sceneBg,20)).observe(document.documentElement,{attributes:true,attributeFilter:['data-theme']});

const camera=new THREE.PerspectiveCamera(40,1,0.5,4000);
const controls=new THREE.OrbitControls(camera,canvas);
controls.enableDamping=true; controls.maxDistance=900; controls.minDistance=12;

const hemi=new THREE.HemisphereLight(0xffffff,0x8899aa,0.75); scene.add(hemi);
const sunL=new THREE.DirectionalLight(0xfff4e0,0.8); sunL.position.set(-60,120,40); scene.add(sunL);
const fill=new THREE.DirectionalLight(0xffffff,0.3); fill.position.set(60,30,80); scene.add(fill);
const grid=new THREE.GridHelper(600,60,0x9aa6ae,0xbac4ca); grid.position.y=-3.2; grid.material.opacity=.3; grid.material.transparent=true; scene.add(grid);

function mat(c,o={}){return new THREE.MeshStandardMaterial(Object.assign({color:c,roughness:.6,metalness:.1},o));}
function boxR(x0,x1,y0,y1,z0,z1,color,o){
  const m=new THREE.Mesh(new THREE.BoxGeometry(x1-x0,y1-y0,z1-z0),mat(color,o));
  m.position.set((x0+x1)/2,(y0+y1)/2,(z0+z1)/2); return m;
}
function cyl(r,h,color,axis,pos,seg=24){
  const m=new THREE.Mesh(new THREE.CylinderGeometry(r,r,h,seg),mat(color));
  if(axis==='x') m.rotation.z=Math.PI/2; if(axis==='z') m.rotation.x=Math.PI/2;
  m.position.set(...pos); return m;
}
const RED=0xc62828, BLACK=0x15191c;

/* world: x right, y up, z front. Case frame x 0..32, y 0..46.5, z 0..19.5 (back wall at z=0, lid = front door) */
const root=new THREE.Group(); root.position.set(-16,0,-10); scene.add(root);
const box=new THREE.Group(); root.add(box);          // everything that is "one box" (gets cloned for Expand)
const outside=new THREE.Group(); root.add(outside);  // inverter + panel + their cables

/* ---------- case shell ---------- */
const T=0.9, IW=32, IH=46.5, ID=19.5, LID=5;
const EX=SOLAR_DATA.case.extrusion;   // trolley-handle channel bulging in from the back wall
const shell=new THREE.Group(); box.add(shell);
const wallMat=mat(0x2f3a42,{transparent:true,opacity:.2,depthWrite:false,side:THREE.DoubleSide});
const edgeMat=new THREE.LineBasicMaterial({color:0x1d252b,transparent:true,opacity:.7});
shell.add(boxR(-T,IW+T,-T,IH+T,-T,0,0x2a333a));
[boxR(-T,0,0,IH,0,ID,0),boxR(IW,IW+T,0,IH,0,ID,0),boxR(0,IW,-T,0,0,ID,0),boxR(0,IW,IH,IH+T,0,ID,0)].forEach(w=>{
  w.material=wallMat; shell.add(w);
  const e=new THREE.LineSegments(new THREE.EdgesGeometry(w.geometry),edgeMat); e.position.copy(w.position); shell.add(e);});
// the bump: solid, same plastic as the back wall, with its two moulded screw bosses
const bump=boxR(EX.x0,EX.x1,EX.y0,IH,0,EX.depth,0x313b42); shell.add(bump);
{const be=new THREE.LineSegments(new THREE.EdgesGeometry(bump.geometry),edgeMat); be.position.copy(bump.position); shell.add(be);}
[(EX.x0+EX.x1)/2-3,(EX.x0+EX.x1)/2+3].forEach(x=>shell.add(cyl(0.6,0.3,0x111111,'z',[x,43.5,EX.depth+0.1])));
[3,IW-3].forEach(x=>shell.add(cyl(2.6,3,0x1d252b,'x',[x,0.4,-T-1.6])));
shell.add(boxR(6,8,IH,IH+9,-T-2.5,-T-0.8,0x3a4249)); shell.add(boxR(24,26,IH,IH+9,-T-2.5,-T-0.8,0x3a4249));
shell.add(boxR(6,26,IH+9,IH+10.5,-T-2.8,-T-0.5,0x1d252b));
shell.add(boxR(IW+T,IW+T+2,20,30,7,12,0x1d252b));
[14,16,34,36].forEach(y=>shell.add(boxR(IW+T,IW+T+0.9,y,y+1,-T,ID,0x232b31)));
shell.add(cyl(1.1,1.4,0x111111,'x',[IW+T+0.7,25,15.5]));
[14,16,30,32,34].forEach(y=>shell.add(boxR(-T-0.9,-T,y,y+1,-T,ID,0x232b31)));
[8,38].forEach(y=>shell.add(cyl(0.5,4,0x232b31,'y',[-T-0.6,y,ID+0.2])));
shell.add(boxR(-T-0.12,-T-0.05,0,IH,0,ID,0xc62828,{transparent:true,opacity:.16,depthWrite:false}));
const noDrill=boxR(IW+T+0.05,IW+T+0.12,0,IH,0,ID,0xc62828,{transparent:true,opacity:.16,depthWrite:false}); shell.add(noDrill);
const lidPivot=new THREE.Group(); lidPivot.position.set(-T,0,ID); shell.add(lidPivot);
const lidMat=mat(0x2f3a42,{transparent:true,opacity:.32,depthWrite:false,side:THREE.DoubleSide});
const lid=boxR(0,IW+2*T,-T,IH+T,0,LID,0); lid.material=lidMat; lidPivot.add(lid);
const lidEdge=new THREE.LineSegments(new THREE.EdgesGeometry(lid.geometry),edgeMat); lidEdge.position.copy(lid.position); lidPivot.add(lidEdge);
let lidTarget=-1.95, lidAngle=-1.95;

/* ---------- parts ---------- */
const parts=[], byId={};
const POWER_LABELS=['panel','inverter','battery','victron','mrbf','fuseblock','sb175','switch'];
function part(o){
  const g=new THREE.Group(); o.objs.forEach(x=>g.add(x)); (o.parent||box).add(g);
  Object.assign(o,SOLAR_DATA.parts[o.id]); o.group=g; o.anchorV=new THREE.Vector3(...o.anchor);
  parts.push(o); byId[o.id]=o; return o;
}
const TOP=IH+T; // outer top surface
const EZ=EX.depth; // front face of the bump
part({id:'battery',
  objs:[boxR(3,29,0,16,1,18,0x2a2d30),boxR(3.05,28.95,3,13,17.9,18.05,0xe8952b),boxR(3,29,16,21,1,18,0x1d2124),cyl(0.9,1.8,RED,'y',[6,21.9,14.5]),cyl(0.9,1.8,0xe8e8e8,'y',[26,21.9,4.5])],anchor:[16,23.5,12]});
// No stud bars (design with what he has): + junction = output stud of the 300 A switch, − junction = battery − terminal.
const SW_IN=[4.8,39.4,7.75], SW_OUT=[8.2,39.4,7.75], BNEG=[26,23,4.5]; // stud positions
const ring=(x,y,z,ax)=>{const m=new THREE.Mesh(new THREE.TorusGeometry(0.75,0.22,8,18),mat(0xc9a227,{metalness:.6,roughness:.35}));m.position.set(x,y,z);if(ax==='y')m.rotation.x=Math.PI/2;return m;};
part({id:'lugs',
  objs:[0,1,2].map(i=>ring(SW_OUT[0],SW_OUT[1]-0.3-i*0.45,SW_OUT[2],'y')).concat([0,1,2].map(i=>ring(BNEG[0],BNEG[1]+i*0.45,BNEG[2],'y'))),anchor:[16,30,10]});
// Its flat tab goes UNDER the battery + terminal bolt. An MRBF fuse is a clear cube with ONE hole: current flows from its
// bottom face (holder plate = battery side) up to its top face (cable lug); the white sleeve insulates the stud so nothing bypasses it.
// Stack on stud A (the stud on the tab's plate): plate → fuse → main-cable lug → washer → nut. Stud B: 2nd fused output / spare.
const STEEL=0xb8bec3;
const hexNut=(x,y,z)=>cyl(0.68,0.55,0xd0d4d7,'y',[x,y,z],6);
part({id:'mrbf',
  objs:[
    boxR(4.9,7.1,21,22.6,7.6,13.4,0x4a4f54),                      // grey base on the battery lid
    boxR(5.3,6.7,22.6,22.8,10.8,15.6,STEEL,{metalness:.7,roughness:.3}), // plate + tab out to the + terminal
    cyl(0.75,0.35,0xd0d4d7,'y',[6,23.0,14.5],6),                    // terminal bolt head on the tab
    cyl(0.38,3.2,STEEL,'y',[6,24.2,12]),                          // stud A (battery side)
    cyl(0.38,2.4,STEEL,'y',[6,23.8,9]),                           // stud B (2nd output / spare)
    boxR(4.85,7.15,22.8,24.1,11.0,13.0,0x8d6e63,{transparent:true,opacity:.7}), // MRBF fuse cube on stud A
    cyl(0.85,0.12,0xd0d4d7,'y',[6,24.15,12],24),                  // fuse top contact washer
    ring(6,24.4,12,'y'),                                          // main cable lug on top of the fuse
    hexNut(6,24.85,12),
    hexNut(6,23.1,9),
    boxR(4.6,7.4,22.8,25.6,10.6,13.4,0xd32f2f,{transparent:true,opacity:.45}) // red flip cover over stud A
  ],anchor:[6,26.6,11]});
// sockets, switch, SB175 and solar inlet all on the TOP. Back row z≈4.5–11, front row z≈14.
part({id:'switch',
  objs:[boxR(3,10,40,IH,4.5,11,0x1b1b1b),cyl(0.5,1.4,0xb0b6ba,'y',[SW_IN[0],SW_IN[1],SW_IN[2]]),cyl(0.5,1.4,0xb0b6ba,'y',[SW_OUT[0],SW_OUT[1],SW_OUT[2]]),cyl(2.2,2.4,RED,'y',[6.5,TOP+1.2,7.75]),boxR(5.6,7.4,TOP+2.4,TOP+3.4,5.75,9.75,RED)],anchor:[6.5,TOP+4.2,7.75]});
part({id:'sb175',
  objs:[boxR(27.6,IW,23.4,28.6,2.4,8.6,0x9ea5aa),boxR(IW+T,IW+T+1.2,22.6,29.3,1.4,9.6,0x6f777c)],anchor:[IW+T+2.5,30.3,5.5]});
// 2-pole plug, 4 countersunk screws, smoked flip cover (hinge at the back, latch at the front), two black arms holding the red twin-barrel body.
// Sizes ESTIMATED (cm): change them in INL when measured. Local origin = centre of the frame on the outer top surface.
const INL={x:16.75,z:8.4,w:7.2,d:6,h:0.8,holeW:4.7,holeD:2.6,bodyW:3.7,bodyD:1.7,bodyL:4.8};
const rrShape=(w,d,r,C=THREE.Shape)=>{const s=new C(),x=w/2,y=d/2;
  s.moveTo(-x+r,-y);s.lineTo(x-r,-y);s.quadraticCurveTo(x,-y,x,-y+r);s.lineTo(x,y-r);s.quadraticCurveTo(x,y,x-r,y);
  s.lineTo(-x+r,y);s.quadraticCurveTo(-x,y,-x,y-r);s.lineTo(-x,-y+r);s.quadraticCurveTo(-x,-y,-x+r,-y);return s;};
// flat rounded slab lying in XZ from y0 to y0+h, optional rounded hole [w,d,r]
const slab=(w,d,r,y0,h,color,o,hole,bev=0)=>{const s=rrShape(w-2*bev,d-2*bev,r); if(hole)s.holes.push(rrShape(hole[0]+2*bev,hole[1]+2*bev,hole[2],THREE.Path));
  const g=new THREE.ExtrudeGeometry(s,{depth:h-2*bev,bevelEnabled:bev>0,bevelThickness:bev,bevelSize:bev,bevelSegments:3,curveSegments:8});
  g.rotateX(-Math.PI/2); const m=new THREE.Mesh(g,mat(color,o)); m.position.y=y0+bev; return m;};
const textDecal=(txt,w,h,oval)=>{const c=document.createElement('canvas');c.width=256;c.height=Math.round(256*h/w);const x=c.getContext('2d');
  x.strokeStyle=x.fillStyle='rgba(225,225,220,.75)';x.lineWidth=7;
  if(oval){const r=c.height/2-5;x.beginPath();x.arc(r+5,c.height/2,r,Math.PI/2,Math.PI*1.5);x.arc(251-r,c.height/2,r,-Math.PI/2,Math.PI/2);x.closePath();x.stroke();}
  x.font='bold '+Math.round(c.height*.62)+'px sans-serif';x.textAlign='center';x.textBaseline='middle';x.fillText(txt,128,c.height/2+3);
  const m=new THREE.Mesh(new THREE.PlaneGeometry(w,h),new THREE.MeshBasicMaterial({map:new THREE.CanvasTexture(c),transparent:true,depthWrite:false}));
  m.rotation.x=-Math.PI/2;return m;};
// red 2-pole housing; dir -1 = barrels point down (inlet), +1 = barrels point up (plug on the panel cable). y0 = mating face
const redPlug=(y0,dir)=>{const g=new THREE.Group(),P=INL,b=P.bodyW/4,RP={roughness:.45},yb=(a,c)=>[Math.min(y0+dir*a,y0+dir*c),Math.max(y0+dir*a,y0+dir*c)];
  const bx=(x0,x1,a,c,z0,z1,col,o)=>{const [u,v]=yb(a,c);g.add(boxR(x0,x1,u,v,z0,z1,col,o));};
  const W=P.bodyW/2,D=P.bodyD/2,t=0.22;
  bx(-W,W,1.3,2.6,-D,D,RED,RP);                                          // solid middle
  bx(-W,W,0,1.3,-D,-D+t,RED,RP);bx(-W,W,0,1.3,D-t,D,RED,RP);               // hood walls round the two chambers
  [-W+t/2,0,W-t/2].forEach(x=>bx(x-t/2,x+t/2,0,1.3,-D,D,RED,RP));
  [-b,b].forEach(x=>{bx(x-.42,x+.42,.35,1.3,-.12,.1,0xd5dadd,{metalness:.8,roughness:.25}); // silver contact blade
    bx(x-.55,x+.55,.12,1.3,.1,.42,RED,RP);                                 // red tongue behind the blade
    g.add(cyl(b-.02,P.bodyL-2.3,RED,'y',[x,y0+dir*(2.3+(P.bodyL-2.3)/2),0],28)); // round cable barrel
    g.add(cyl(b-.25,.06,0x240808,'y',[x,y0+dir*(P.bodyL+.01),0],24));});     // dark cable opening
  [2.7,3.9].forEach(a=>{g.add(cyl(.2,.3,0xc9ced1,'z',[0,y0+dir*a,D-.38],14));bx(-.14,.14,a-.03,a+.03,D-.22,D-.2,0x555b5f);}); // 2 small screws in the groove
  return g;};
const inlet=new THREE.Group(), inletLid=new THREE.Group();
{const P=INL,K=0x17191b;
  inlet.position.set(P.x,TOP,P.z);
  inlet.add(slab(P.w,P.d,.75,0,P.h,K,{roughness:.55},[P.holeW,P.holeD,.25],.1));           // thick frame
  inlet.add(slab(P.holeW+.5,P.holeD+.5,.3,-1,1,0x0f1112,{},[P.holeW,P.holeD,.2]));           // collar going down through the case
  inlet.add(redPlug(.25,-1));
  [-1,1].forEach(k=>{ // holding arms left + right of the red body, wide at the frame, narrow at the end
    const a=new THREE.Shape();a.moveTo(-1.25,0);a.lineTo(1.25,0);a.lineTo(.8,-3.3);a.lineTo(-.8,-3.3);a.closePath();
    const g=new THREE.ExtrudeGeometry(a,{depth:.28,bevelEnabled:false});g.rotateY(Math.PI/2);
    const m=new THREE.Mesh(g,mat(K));m.position.set(k>0?P.bodyW/2+.04:-P.bodyW/2-.32,-.1,0);inlet.add(m);
    [-1,1].forEach(q=>{const x=k*(P.w/2-.75),z=q*(P.d/2-.75);                                // 4 countersunk screws + nuts under the top
      inlet.add(cyl(.36,.06,0x34393d,'y',[x,P.h+.01,z],20));inlet.add(cyl(.15,.05,0x050505,'y',[x,P.h+.04,z],6));
      inlet.add(cyl(.17,2.1,0x1b1b1b,'y',[x,-.7,z],12));inlet.add(cyl(.42,.35,0xd0d4d7,'y',[x,-T-.2,z],6));});});
  inlet.add(boxR(-.3,.3,P.h-.02,P.h+.02,P.d/2-.65,P.d/2-.35,0x000000));                   // latch slot
  // hinge: 2 knuckles on the frame + pin; the cover turns round it
  const HY=P.h+.28,HZ=-P.d/2-.05;
  [-1,1].forEach(k=>{inlet.add(cyl(.36,.5,K,'x',[k*1.45,HY,HZ],20));inlet.add(boxR(k*1.45-.25,k*1.45+.25,.2,HY,HZ-.1,HZ+.5,K));});
  inlet.add(cyl(.14,3.5,0x8d9397,'x',[0,HY,HZ],14));
  inletLid.position.set(0,HY,HZ);
  const SM={transparent:true,opacity:.5,roughness:.2,depthWrite:false},c=P.d/2+.05,put=m=>{m.position.z=c;inletLid.add(m);return m;};
  put(slab(P.w,P.d,.75,-.24,.75,0x2b2723,Object.assign({},SM,{opacity:.72}),[P.w-.7,P.d-.7,.5],.08)); // rim
  put(slab(P.w-.65,P.d-.65,.5,.28,.2,0x4a443c,Object.assign({},SM,{opacity:.4})));                     // clear pane
  put(slab(P.w-2,P.d-2.7,.35,.48,.07,0x5a5349,Object.assign({},SM,{opacity:.35})));                    // raised window
  inletLid.add(cyl(.36,2.3,K,'x',[0,0,0],20));inletLid.add(boxR(-1.15,1.15,-.1,.3,0,.6,K));          // hinge middle
  inletLid.add(boxR(-.28,.28,-.55,.3,P.d-.55,P.d-.4,K));inletLid.add(boxR(-.6,.6,-.1,.25,P.d+.04,P.d+.22,K)); // latch hook + finger lip
  const logo=textDecal('GVOV',1.5,.55,true);logo.position.set(P.w/2-1.45,.57,.95);inletLid.add(logo);
  const op=textDecal('OPEN',1.4,.45);op.position.set(0,.57,P.d-.8);inletLid.add(op);
  inlet.add(inletLid);
}
part({id:'solar',objs:[inlet],anchor:[INL.x,TOP+2.6,INL.z]});
// matching plug on the panel cable, only there when "Panel + inverter" is shown
const matePlug=redPlug(0,1); matePlug.position.set(INL.x,TOP+.35,INL.z); outside.add(matePlug);
const sockY=(x,c)=>[cyl(1.6,5,0x111111,'y',[x,IH-2.2,14]),cyl(2,0.5,c,'y',[x,TOP+0.25,14])];
part({id:'usb',objs:sockY(5,0x222222),anchor:[5,TOP+1.6,14]});
part({id:'sock1',objs:sockY(11.5,0x1565c0),anchor:[11.5,TOP+1.6,14]});
part({id:'sock2',objs:sockY(18,0x1565c0),anchor:[18,TOP+1.6,14]});
part({id:'volt',objs:[boxR(22.5,27.2,43.9,TOP+0.4,12.4,15.6,0x111111)],anchor:[24.85,TOP+1.6,14]});
// Victron on the RIGHT wall, standing upright (long side vertical), toward the front, right under the MC4 inlet,
part({id:'victron',
  objs:[boxR(IW-4,IW,30,41.3,8.5,18.5,0x1f5fa8),boxR(IW-4.3,IW-0.4,29.7,31.6,9,18,0x16181a)],anchor:[IW-5,36,19.5]});
const FBX=12, FBZ=EZ; // left edge, back face
part({id:'fuseblock',
  objs:[boxR(FBX,FBX+8,28,42,FBZ,FBZ+2.4,0x202428),boxR(FBX+0.3,FBX+7.7,28.3,41.7,FBZ+2.4,FBZ+3.2,0x9fb7c6,{transparent:true,opacity:.6})]
   .concat([0,1,2,3,4,5].map(i=>boxR(FBX+2.5,FBX+5.5,30+i*1.8,31+i*1.8,FBZ+2.4,FBZ+3.6,[0xe53935,0x1e88e5,0x1e88e5,0xfdd835,0xfdd835,0x8d6e63][i])))
   .concat([boxR(FBX+6.3,FBX+7.3,29,41,FBZ+2.4,FBZ+2.9,0xb8bec3)]),anchor:[FBX+4,43,FBZ+3.5]});
// swapped 18:28: intake RIGHT wall low beside the battery (front half, SB175 is at the back), exhaust LEFT wall high (back half, away from the hinges).
part({id:'fanin',
  objs:[boxR(IW-2.6,IW-0.1,5,13,10,18,0x2d2d2d),cyl(3.6,0.4,0x555555,'x',[IW+T+0.2,9,14],32)],anchor:[IW+T+1,14,14]});
part({id:'fanout',
  objs:[boxR(0.1,2.6,37.5,45.5,8,16,0x2d2d2d),cyl(3.6,0.4,0x555555,'x',[-T-0.2,41.5,12],32)],anchor:[-T-1,46.5,12]});
// inline ATC fuse holders: Victron + lead (20 A) and fuse-block feed (30 A)
const inl=(x,y,z,ax)=>[cyl(0.55,2.6,0x111111,ax,[x,y,z]),cyl(0.62,0.5,0xfdd835,ax,[x,y,z])];
part({id:'inline',objs:inl(22,36.5,13.5,'y').concat(inl(6.2,37.2,10.8,'y')),anchor:[14,35,13]});
part({id:'thermo',objs:[cyl(0.8,1.2,0x1a1a1a,'z',[22.6,44.2,EZ+0.6]),boxR(21.4,23.8,43.6,44.8,EZ,EZ+0.15,0xb0b6ba)],anchor:[22.6,45.6,EZ+1]});
part({id:'inverter',parent:outside,
  objs:[boxR(40,70,0,9.5,-14,4,0x1c1f22),boxR(40.4,69.6,6.8,7.6,4,4.1,0xff7a1a),boxR(39.8,40,2,7,-8,-2,0x2a2e31)],anchor:[55,10.2,-5]});
// SENEC panel: real size 172 × 113 cm, leaning back on the balcony
const panelObjs=(()=>{
  const g=new THREE.Group();
  const frame=boxR(-56.5,56.5,0,172,-1.8,1.8,0x9aa3a9,{metalness:.6,roughness:.35}); g.add(frame);
  const cells=boxR(-54.5,54.5,2,170,1.8,2.2,0x16233a,{metalness:.3,roughness:.25}); g.add(cells);
  for(let i=1;i<6;i++) g.add(boxR(-54.5+i*18.17-.15,-54.5+i*18.17+.15,2,170,2.2,2.3,0x7f8c99));
  for(let j=1;j<10;j++) g.add(boxR(-54.5,54.5,2+j*16.8-.15,2+j*16.8+.15,2.2,2.3,0x7f8c99));
  g.add(boxR(-8,8,40,52,-3.6,-1.8,0x111111)); // junction box
  g.rotation.x=-0.42; g.position.set(-120,-3,-70);
  return [g];})();
part({id:'panel',parent:outside,
  objs:panelObjs,anchor:[-120,150,-40]});
const panelCells=panelObjs[0].children[1];

// voltmeter display (on the top, readable from the front) as a live texture
const vCan=document.createElement('canvas'); vCan.width=128; vCan.height=64;
const vTex=new THREE.CanvasTexture(vCan);
const vFace=new THREE.Mesh(new THREE.PlaneGeometry(4.2,1.8),new THREE.MeshBasicMaterial({map:vTex}));
vFace.rotation.x=-Math.PI/2; vFace.position.set(24.85,TOP+0.42,14);
byId.volt.group.add(vFace);
function drawVolt(v,on){const x=vCan.getContext('2d');x.fillStyle='#05080a';x.fillRect(0,0,128,64);
  if(on){x.fillStyle='#4fc3f7';x.font='bold 40px monospace';x.textAlign='center';x.textBaseline='middle';x.fillText(v.toFixed(1),64,34);}
  vTex.needsUpdate=true;}
drawVolt(13.2,true);

/* ---------- cables (each can carry a flow of dots) ---------- */
const cables=[];
const cableGroup=new THREE.Group(); box.add(cableGroup);
const outCables=new THREE.Group(); outside.add(outCables);
function cable(step,pts,r,color,flow,dir,parent){
  const curve=new THREE.CatmullRomCurve3(pts.map(p=>new THREE.Vector3(...p)),false,'catmullrom',0.15);
  const m=new THREE.Mesh(new THREE.TubeGeometry(curve,Math.max(24,pts.length*16),r,10,false),mat(color,{roughness:.45}));
  (parent||cableGroup).add(m);
  const c={step,curve,mesh:m,r,flow,dir:dir||1,parent:parent||cableGroup}; cables.push(c); return c;
}
cable(2,[[6,24.6,11.3],[6,27,9.5],[5.4,32,7.6],[SW_IN[0],SW_IN[1]-0.6,SW_IN[2]]],0.3,RED,'branch',1);
// Victron + (10 AWG) -> 20 A inline fuse -> switch output stud ; Victron − -> battery − terminal
cable(4,[[IW-2,29.4,11],[26.5,31,12.5],[20,30,12.5],[12,28,12],[7.5,25.6,11.5],[6.2,24.9,11.3]],0.22,0xff8f00,'chg',1);
cable(4,[[IW-2.6,29.4,14],[27.6,26,10],[26.5,24.5,6],[BNEG[0],BNEG[1]+0.4,BNEG[2]]],0.22,BLACK,'chg',-1);
// fuse block feed: switch output -> 30 A inline fuse -> fuse block; fuse block negative bus -> battery −
cable(5,[[SW_OUT[0],SW_OUT[1]-1,SW_OUT[2]+0.6],[6.2,38.5,10.8],[6.2,35.5,10.8],[10,40,EZ+3.6],[FBX+1.2,40.5,FBZ+3]],0.22,RED,'branch',1);
cable(5,[[BNEG[0],BNEG[1]+0.8,BNEG[2]],[23,25,7],[FBX+7,27.5,FBZ+3],[FBX+6.8,29.2,FBZ+2.9]],0.22,BLACK,'branch',-1);
// fuse block -> outputs on the top, 12 AWG (touch voltmeter wired direct, it has its own touch switch)
const outKeys=['usb','dc1','dc2','volt'];
[[5,41.6,14],[11.5,41.6,14],[18,41.6,14],[24.85,43.5,14]].forEach((t,i)=>{
  cable(6,[[FBX+5.6,30.5+i*1.8,FBZ+3.4],[FBX+3+i*2,37+i*0.5,11.5],[t[0],t[1]-3,t[2]-0.5],t],0.15,0xd84315,outKeys[i],1);
});
// fans: fuse slot 5 -> KSD9700 40 °C on the bump -> exhaust left wall high, intake right wall low by the battery
cable(7,[[FBX+5.6,37.7,FBZ+3.4],[21,41.5,EZ+2.5],[22.6,44.2,EZ+1.2],[18,40,12.5],[8,38.5,13],[2.7,40,12.5]],0.15,0xd84315,'fan',1);
cable(7,[[22.6,44.2,EZ+1.2],[25,38,7],[26.3,28,18.8],[29,20,18.8],[30.3,13.6,15]],0.15,0xd84315,'fan',1);
// − a few cm down to the battery − terminal (spare length coiled)
cable(8,[[28,27.5,4.5],[24,29.5,6],[14,28.5,8],[8.5,26.2,8.8],[6.3,24.9,8.8]],0.55,RED,'inv',1);
cable(8,[[28,25,7],[29,22.8,9],[27.5,23.6,6],[BNEG[0],BNEG[1]+1.2,BNEG[2]]],0.55,BLACK,'inv',-1);
// PV: solar inlet on the top -> along under the top -> Victron PV terminals (~35 cm)
const INY=TOP+.25-INL.bodyL; // where the wires leave the two barrels
cable(8,[[INL.x+.92,INY+.3,INL.z],[INL.x+1,INY-1.2,INL.z+.6],[20.5,40,11],[24.5,40,13],[26.8,38.5,17.5],[27,35,18.9],[27.6,30.5,17.6],[IW-2,29.4,16.9]],0.22,RED,'pv',1);
cable(9,[[IW+T+1.4,27,4.5],[36,22,2],[38.8,9,-3.5],[39.8,5.5,-5]],0.55,RED,'inv',1,outCables);
cable(9,[[IW+T+1.4,25,6.8],[36.6,20,3],[39.2,7,-2],[39.8,3.8,-3]],0.55,BLACK,'inv',-1,outCables);
// panel -> window feed-through -> MC4 extension -> solar inlet on top
const PANEL_PATH=o=>[[-120,42,-60+o],[-110,-2.4,-40+o],[-60,-2.4,-10+o],[-20,-2.4,-8+o],[0,4,-9+o],[25,6,-9+o],[30+o,30,-7],[30+o,TOP+3,-5],[26,TOP+11+o,2],[20,TOP+11.5+o,7],[INL.x+(o?-.92:.92),TOP+9,INL.z],[INL.x+(o?-.92:.92),TOP+.2+INL.bodyL,INL.z]];
cable(10,PANEL_PATH(0),0.24,RED,'pv',1,outCables);

// names for the wiring tab (same order as the cable() calls above)
['main','vicPos','vicNeg','fbFeed','fbNeg','usb','sock1','sock2','volt','fanOut','fanIn','sbPos','sbNeg','pv','invPos','invNeg','panel'].forEach((n,i)=>{if(cables[i])cables[i].cid=n;});
// black partners of the two solar cables (added after the naming, so the order above stays right)
cable(8,[[INL.x-.92,INY+.3,INL.z],[INL.x-.8,INY-1.6,INL.z+.9],[20.3,39.2,11.6],[24.3,39.3,13.6],[26.2,38,17.9],[26.4,34.6,19],[27,30.2,17],[IW-2,29.4,15.6]],0.22,BLACK,'pv',-1).cid='pv';
cable(10,PANEL_PATH(.6),0.24,BLACK,'pv',-1,outCables).cid='panel';
const panelCables=cables.filter(c=>c.cid==='panel');
/* ---------- flow dots ---------- */
const dotGeo=new THREE.SphereGeometry(1,10,8);
const FLOWCOL={pv:0xf5c242,chg:0xf5c242,batt:0xff7a1a,inv:0xff7a1a,branch:0xff7a1a,usb:0xff7a1a,dc1:0xff7a1a,dc2:0xff7a1a,volt:0xff7a1a,fan:0xff7a1a};
const dummy=new THREE.Object3D();
cables.forEach(c=>{
  const len=c.curve.getLength(), n=Math.max(3,Math.round(len/2.6));
  const im=new THREE.InstancedMesh(dotGeo,new THREE.MeshBasicMaterial({color:FLOWCOL[c.flow]}),n);
  im.visible=false; im.frustumCulled=false; c.parent.add(im);
  Object.assign(c,{len,n,im,phase:Math.random()});
});

/* ================= labels ================= */
const labelsEl=$('labels');
const labels=[]; // {el, obj, local:Vector3, vis:()=>bool}
function addLabel(text,cls,obj,local,vis){
  const el=document.createElement('div'); el.className='lb '+(cls||''); el.textContent=text; labelsEl.appendChild(el);
  const L={el,obj,local:new THREE.Vector3(...local),vis:vis||(()=>true)}; labels.push(L); return L;
}
parts.forEach(p=>{ p.label=addLabel(p.name.replace(/ \(.*\)/,''),p.status==='ok'?'':p.status,p.group.parent,p.anchor,()=>mode!=='expand'&&p.group.visible&&isShown(p)&&wireLabelOk(p)&&(!['power','explore'].includes(mode)||POWER_LABELS.includes(p.id)||(mode==='explore'&&(explodeOn||selected===p)))); });

/* ================= state ================= */
let mode='explore', showLabels=true, explodeT=0, explodeOn=false, showOut=false, buildStep=1, selected=null;
const S={soc:70,sun:40,ac:120,usb:20,dc:0,hot:false,imax:15,fuse:50,playing:false,clock:12};
function isShown(p){
  if(mode==='build') return p.step<=buildStep;
  if(p.parent===outside) return showOut||mode==='power';
  return true;
}

/* ================= camera fly ================= */
let fly=null;
function flyTo(pos,tgt,ms){
  if(reduce||!ms){camera.position.copy(pos);controls.target.copy(tgt);controls.update();fly=null;return;}
  fly={p0:camera.position.clone(),t0:controls.target.clone(),p1:pos.clone(),t1:tgt.clone(),start:performance.now(),ms};
}
const narrow=()=>canvas.clientWidth<560;
const VIEWS={
  explore:()=>[new THREE.Vector3(62,88,100).multiplyScalar(narrow()?1.35:1),new THREE.Vector3(-6,22,0)],
  power:()=>[new THREE.Vector3(95,85,150).multiplyScalar(narrow()?1.45:1),new THREE.Vector3(-45,38,-30)],
  wiring:()=>[new THREE.Vector3(45,75,80).multiplyScalar(narrow()?1.35:1),new THREE.Vector3(-1,22,0)],
  build:()=>[new THREE.Vector3(45,75,80).multiplyScalar(narrow()?1.35:1),new THREE.Vector3(-1,22,0)],
  expand:()=>[new THREE.Vector3(60,170,330).multiplyScalar(narrow()?1.4:1),new THREE.Vector3(0,10,30)]
};
function homeView(ms){const [p,t]=VIEWS[mode]();flyTo(p,t,ms);}
function worldOf(p){return p.group.parent.localToWorld(p.anchorV.clone());}
function focusPart(p){
  const t=worldOf(p);
  const dir=camera.position.clone().sub(controls.target).normalize();
  const dist=p.id==='panel'?260:p.id==='inverter'?90:62;
  flyTo(t.clone().add(dir.multiplyScalar(dist)),t,700);
}

/* ================= glow ================= */
function setGlow(p,color){
  p.group.traverse(o=>{if(o.isMesh&&o.material.emissive){
    if(!o.userData.own){o.material=o.material.clone();o.userData.own=true;o.userData.base=o.material.emissive.getHex();o.userData.bi=o.material.emissiveIntensity;}
    if(color){o.material.emissive.setHex(color);o.material.emissiveIntensity=.55;} else {o.material.emissive.setHex(o.userData.base);o.material.emissiveIntensity=o.userData.bi;}
  }});
}

/* ================= EXPLORE pane ================= */
const PART_OF=new WeakMap();
const STAT={ok:'in the box',todo:'optional',fix:'check'};
const listEl=$('parts');
parts.forEach(p=>{
  const b=document.createElement('button'); b.className='part'; b.type='button';
  b.innerHTML='<i class="dot d-'+p.status+'"></i><div><b></b><span></span></div><em></em>';
  b.querySelector('b').textContent=p.name; b.querySelector('span').textContent=p.sub; b.querySelector('em').textContent=p.status==='ok'?'':'optional';
  b.addEventListener('click',()=>select(p,true)); listEl.appendChild(b); p.btn=b;
  p.group.traverse(o=>{if(o.isMesh) PART_OF.set(o,p);});
});
function renderDetail(){
  const d=$('detail');
  if(!selected){d.innerHTML='';return;}
  const p=selected;
  d.innerHTML=`<div class="card"><span class="pill ${p.status}">${STAT[p.status]}</span><h3></h3><div class="spec"></div><p></p><div class="sub"></div></div>`;
  d.querySelector('h3').textContent=p.name; d.querySelector('.spec').textContent=p.spec; d.querySelector('p').textContent=p.desc;
  d.querySelector('.sub').textContent='Build step '+p.step;
}
function select(p,fromList){
  if(selected){selected.btn.classList.remove('on');selected.label.el.classList.remove('hl');setGlow(selected,null);}
  if(selected===p||!p){selected=null;renderDetail();return;}
  selected=p; p.btn.classList.add('on'); p.label.el.classList.add('hl'); setGlow(p,0x2a6fdb);
  if(p.parent===outside&&!showOut){setOut(true);}
  renderDetail(); focusPart(p);
  if(!fromList) p.btn.scrollIntoView({block:'nearest',behavior:reduce?'auto':'smooth'});
}

/* ================= POWER sim ================= */
const CAP=1280; // Wh
const VCURVE=[[0,10.5],[3,12.0],[10,12.8],[20,13.0],[30,13.1],[40,13.15],[60,13.25],[80,13.3],[90,13.35],[99,13.5],[100,13.6]];
function vOf(s){for(let i=1;i<VCURVE.length;i++){const[a,va]=VCURVE[i-1],[b,vb]=VCURVE[i];if(s<=b)return va+(vb-va)*(s-a)/(b-a);}return 13.6;}
let R={};
function compute(){
  const V=vOf(S.soc), r={V,alerts:[]};
  const pvAvail=405*S.sun/100*0.85;              // temp + wiring losses
  const ctrlCap=S.imax*V;
  let charge=Math.min(pvAvail*0.97,ctrlCap);
  r.pvAvail=pvAvail; r.clip=Math.max(0,pvAvail*0.97-ctrlCap);
  // loads
  let ac=S.ac, invDC=ac>0?ac/0.9+10:0, invOver=ac>1000;
  if(invOver){invDC=0; r.alerts.push(['bad','Inverter overload',`${ac} W is over the inverter's 1000 W continuous rating. It shuts down (2000 W is only for short start-up peaks).`]);}
  let usb=S.usb, dc=S.dc, fan=S.hot?4:0;
  if(dc/V>15){r.alerts.push(['bad','12 V socket fuse blows',`${dc} W at ${V.toFixed(1)} V is ${(dc/V).toFixed(1)} A, over the 15 A blade fuse.`]); dc=0;}
  let branch=usb+dc+fan+0.3;
  if(branch/V>30){r.alerts.push(['bad','30 A branch fuse blows','Too much on the fuse block.']); usb=dc=fan=0; branch=0;}
  if(invDC/V>S.fuse){r.alerts.push(['bad','Inverter fuse blows',`The inverter pulls ${(invDC/V).toFixed(0)} A through the ${S.fuse} A fuse on stud B. 12 V and USB keep working, because they have their own fuses.`+(S.fuse<150?' A 150 A fuse would hold.':'')]); invDC=0;}
  let load=invDC+branch;
  if(S.soc>=100) charge=Math.min(charge,load);
  let batt=load-charge, I=batt/V, cut=null;
  if(S.soc<=0&&batt>0) cut='Battery empty: the BMS has switched off. Everything is dark until the sun or a charger brings it back.';
    else if(I>100) cut=`BMS trips: ${I.toFixed(0)} A is over its 100 A limit.`;
  if(cut){r.alerts.unshift(['bad','Power cut',cut+(charge>0?' The charger now sees the panel without a battery, which must never happen.':'')]); invDC=0; usb=dc=fan=0; branch=0; load=0; charge=0; batt=0; I=0;}
  Object.assign(r,{charge,invDC,usb,dc,fan,branch,load,batt,I,ac:invDC>0?ac:0,cut:!!cut});
  if(r.clip>5) r.alerts.push(['warn','The charger limits the panel',`The panel could give ${pvAvail.toFixed(0)} W, the ${S.imax===15?'75/15':'100/30'} passes ${ctrlCap.toFixed(0)} W. ${S.imax===15?'The 100/30 would take it all.':''}`]);
  if(!cut&&invDC/V>S.fuse*0.8) r.alerts.push(['warn','Close to the inverter fuse',`${(invDC/V).toFixed(0)} A on a ${S.fuse} A fuse.`]);
  if(!cut&&S.ac>0&&!invOver&&S.ac>800) r.alerts.push(['warn','Inverter near its limit',`${S.ac} W of 1000 W.`]);
  if(!r.alerts.length) r.alerts.push(['good','All within limits',`Battery current ${Math.abs(I).toFixed(1)} A. Its protection cuts off at 100 A.`]);
  // flow watts per cable key (positive = along the cable's drawn direction × dir)
  r.flow={pv:charge>0?charge/0.97:0,chg:charge,batt,inv:invDC,branch,usb,dc1:dc>0?dc*0.6:0,dc2:dc>0?dc*0.4:0,volt:0,fan};
  R=r; return r;
}
function fmtH(h){if(!isFinite(h)||h<=0)return '—';if(h>=48)return (h/24).toFixed(1)+' days';const H=Math.floor(h),M=Math.round((h-H)*60);return H+' h '+String(M).padStart(2,'0')+' min';}
const fmtW=w=>Math.abs(w)<1?'0 W':Math.round(w).toLocaleString('en')+' W';
function renderPower(){
  const r=compute();
  $('oSoc').textContent=Math.round(S.soc)+' %'; $('oSun').textContent=S.sun+' % · '+r.pvAvail.toFixed(0)+' W';
  $('oAc').textContent=S.ac+' W'; $('oUsb').textContent=S.usb+' W'; $('oDc').textContent=S.dc+' W';
  $('sSoc').value=Math.round(S.soc);
  $('gSoc').innerHTML=Math.round(S.soc)+'<small> %</small>';
  $('gVolt').textContent=r.V.toFixed(2)+' V · '+Math.round(CAP*S.soc/100)+' Wh left';
  const cell=$('gCell'); cell.style.height=Math.max(2,S.soc*0.94)+'%';
  cell.style.background=S.soc<15?'var(--fix)':S.soc<35?'var(--todo)':'var(--ok)';
  let eta='Balanced';
  if(r.cut) eta='Output off';
  else if(r.batt>1) eta='Empty in '+fmtH(CAP*S.soc/100/r.batt);
  else if(r.batt<-1) eta=S.soc>=100?'Full':'Full in '+fmtH(CAP*(100-S.soc)/100/(-r.batt));
  $('gEta').textContent=eta;
  const sw=c=>`<i class="sw" style="background:${c}"></i>`;
  $('flows').innerHTML=
    `<tr><td>${sw('var(--sun)')}Solar into the battery</td><td>${fmtW(r.charge)}</td></tr>`+
    `<tr><td>${sw('var(--amp)')}Inverter (${fmtW(r.ac)} out)</td><td>${fmtW(r.invDC)}</td></tr>`+
    `<tr><td>${sw('var(--amp)')}USB + 12 V + fans</td><td>${fmtW(r.branch)}</td></tr>`+
    `<tr class="tot"><td>Battery ${r.batt>=0?'gives':'takes'}</td><td>${fmtW(Math.abs(r.batt))} · ${Math.abs(r.I).toFixed(1)} A</td></tr>`;
  const al=$('alerts'); al.innerHTML='';
  r.alerts.forEach(([k,t,m])=>{const d=document.createElement('div');d.className='alert '+(k==='bad'?'bad':k==='good'?'good':'');d.innerHTML='<b></b>';d.querySelector('b').textContent=t;d.append(m);al.appendChild(d);});
  drawVolt(r.V,!r.cut&&S.soc>0);
  panelCells.material.emissive=panelCells.material.emissive||new THREE.Color(); panelCells.material.emissive.setHex(0x3a5a99); panelCells.material.emissiveIntensity=S.sun/100*0.5;
  sunL.intensity=0.45+S.sun/100*0.6;
  $('clock').textContent=String(Math.floor(S.clock)).padStart(2,'0')+':'+String(Math.floor((S.clock%1)*60)).padStart(2,'0');
}
function bindRange(id,key){$(id).addEventListener('input',e=>{S[key]=+e.target.value;renderPower();});}
bindRange('sSoc','soc');bindRange('sSun','sun');bindRange('sAc','ac');bindRange('sUsb','usb');bindRange('sDc','dc');
$('sHot').addEventListener('change',e=>{S.hot=e.target.checked;renderPower();});
function seg(id,key){$(id).querySelectorAll('button').forEach(b=>b.addEventListener('click',()=>{
  $(id).querySelectorAll('button').forEach(x=>x.setAttribute('aria-pressed',x===b));S[key]=+b.dataset.v;renderPower();}));}
seg('segCtrl','imax'); seg('segFuse','fuse');
const PRESETS=SOLAR_DATA.presets;
PRESETS.forEach(([n,v])=>{const b=document.createElement('button');b.type='button';b.textContent=n;
  b.addEventListener('click',()=>{Object.assign(S,v);['Sun','Ac','Usb','Dc'].forEach(k=>$('s'+k).value=S[k.toLowerCase()]);renderPower();});$('presets').appendChild(b);});
let peakSun=40;
$('bDay').addEventListener('click',()=>{
  S.playing=!S.playing; $('bDay').textContent=S.playing?'Pause':'Play 24 h';
  if(S.playing){peakSun=S.sun||40; if(S.clock>=23.9) S.clock=0;}
  else {$('sSun').value=S.sun;}
});
function decemberSun(h){return Math.max(0,Math.sin(Math.PI*(h-8.3)/(16.6-8.3)));}

/* ================= BUILD pane ================= */
const STEPS=SOLAR_DATA.steps;
const stepsEl=$('steps');
STEPS.forEach((s,i)=>{const b=document.createElement('button');b.type='button';b.className='step';
  b.innerHTML='<div><b></b><span></span></div>';b.querySelector('b').textContent=s[0];
  b.querySelector('span').textContent=parts.filter(p=>p.step===i+1).map(p=>p.name.replace(/ \(.*\)/,'')).join(' · ');
  b.addEventListener('click',()=>setStep(i+1));stepsEl.appendChild(b);});
function setStep(n){
  buildStep=Math.max(1,Math.min(STEPS.length,n));
  const s=STEPS[buildStep-1];
  [...stepsEl.children].forEach((b,i)=>{b.classList.toggle('on',i+1===buildStep);b.classList.toggle('done',i+1<buildStep);});
  const c=$('stepCard'); c.innerHTML='<span class="pill todo" style="color:var(--amp)">Step '+buildStep+' of '+STEPS.length+'</span><h3></h3><p></p><ul class="tips"></ul>';
  c.querySelector('h3').textContent=s[0]; c.querySelector('p').textContent=s[1];
  s[2].forEach(t=>{const li=document.createElement('li');li.textContent=t;c.querySelector('ul').appendChild(li);});
  $('stepNo').textContent=buildStep+' / '+STEPS.length;
  $('bPrev').disabled=buildStep===1; $('bNext').textContent=buildStep===STEPS.length?'Start over':'Next step';
  applyVisibility();
  const fresh=parts.filter(p=>p.step===buildStep);
  if(mode==='build'&&fresh.length){
    const ctr=new THREE.Vector3(); fresh.forEach(p=>ctr.add(worldOf(p))); ctr.divideScalar(fresh.length);
    const far=buildStep===10?300:buildStep===9?130:100;
    const dir=new THREE.Vector3(0.5,0.75,1).normalize();
    flyTo(ctr.clone().add(dir.multiplyScalar(far)),ctr,800);
  }
}
$('bPrev').addEventListener('click',()=>setStep(buildStep-1));
$('bNext').addEventListener('click',()=>setStep(buildStep===STEPS.length?1:buildStep+1));

/* ================= EXPAND (5 boxes + hub) ================= */
const fleet=new THREE.Group(); fleet.visible=false; scene.add(fleet);
const ghostMat=new THREE.MeshBasicMaterial({color:0x7d8b95,transparent:true,opacity:.12,depthWrite:false});
const fleetBoxes=[], fleetLabels=[];
const HUB=new THREE.Vector3(0,0,90);
function buildFleet(){
  lidPivot.rotation.y=-1.95;
  for(let i=0;i<4;i++){
    const solid=new THREE.Group();
    const b=box.clone(true);
    b.traverse(o=>{if(o.isInstancedMesh) o.visible=false;});
    solid.add(b);
    const ghost=box.clone(true);
    ghost.traverse(o=>{if(o.isInstancedMesh){o.visible=false;return;} if(o.isMesh) o.material=ghostMat; if(o.isLineSegments) o.visible=false;});
    const holder=new THREE.Group(); holder.add(solid); holder.add(ghost);
    holder.position.set(-102+i*56,0,0); fleet.add(holder);
    fleetBoxes.push({holder,solid,ghost});
    const L=addLabel(i===0?'Box 1 · built':'Box '+(i+1)+' · idea',i===0?'':'info',holder,[16,52,10],()=>mode==='expand');
    fleetLabels.push(L);
    // its panel cable stub (to show each box has its own panel)
    // box -> hub cable pair (SB175 on the left wall)
    const sb=new THREE.Vector3(26.5,TOP+1.5,8).add(holder.position);
    const inX=-24+i*12;
    [[RED,0.9],[BLACK,-0.9]].forEach(([col,off])=>{
      const pts=[sb.clone().add(new THREE.Vector3(0,off,0)),sb.clone().add(new THREE.Vector3(-6,6,8+off)),new THREE.Vector3(sb.x-4,-1.8,40+off*2),new THREE.Vector3(inX+off*1.6,-1.8,HUB.z-14),new THREE.Vector3(inX+off*1.6,3.5,HUB.z-6)];
      const m=new THREE.Mesh(new THREE.TubeGeometry(new THREE.CatmullRomCurve3(pts),60,0.7,8,false),mat(col,{roughness:.45}));
      m.userData.box=i; fleet.add(m); fleetBoxes[i]['cable'+(col===RED?'P':'N')]=m;
    });
  }
  // hub board
  const hub=new THREE.Group(); hub.position.copy(HUB); fleet.add(hub);
  hub.add(boxR(-36,36,-3,0,-10,14,0x5d4a36));                         // board
  hub.add(boxR(-30,30,0,2.5,-6,-2,0xb87333,{metalness:.7,roughness:.3}));  // + busbar (copper)
  hub.add(boxR(-30,30,0,2.5,4,8,0x2a2a2a));                           // − busbar
  for(let i=0;i<4;i++){ hub.add(boxR(-27+i*12,-21+i*12,2.5,5,-7,-1,0x1a1a1a)); hub.add(boxR(-26.5+i*12,-21.5+i*12,5,5.4,-6.5,-1.5,0xd32f2f)); }
  hub.add(boxR(32,38,0,5,-7,-1,0x333333));        // Class-T
  hub.add(cyl(3,4,RED,'y',[44,2,-4]));            // 600 A switch
  hub.add(boxR(32,40,0,3,4,8,0x1f5fa8));          // SmartShunt
  addLabel('Hub · busbars ≥ 600 A + 125 A MRBF per input','info',hub,[0,8,-4],()=>mode==='expand');
  addLabel('Class-T 400 A','info',hub,[35,7,-4],()=>mode==='expand');
  addLabel('600 A switch','info',hub,[46,8,-4],()=>mode==='expand');
  addLabel('SmartShunt (optional)','info',hub,[36,5,8],()=>mode==='expand');
  // 3000 W inverter
  const inv=new THREE.Group(); inv.position.set(80,0,HUB.z); fleet.add(inv);
  inv.add(boxR(-15,25,0,14,-12,12,0x1c1f22)); inv.add(boxR(-14.6,24.6,10,11,12,12.1,0xff7a1a));
  addLabel('3000 W inverter','info',inv,[5,17,0],()=>mode==='expand');
  [[RED,-4],[BLACK,6]].forEach(([c,z])=>{
    const pts=[new THREE.Vector3(30,2,HUB.z+z-4),new THREE.Vector3(48,2,HUB.z+z-2),new THREE.Vector3(65,5,HUB.z+z)];
    fleet.add(new THREE.Mesh(new THREE.TubeGeometry(new THREE.CatmullRomCurve3(pts),30,1.1,8,false),mat(c)));
  });
  lidPivot.rotation.y=lidAngle;
}
function renderExpand(){
  const n=+$('sBoxes').value; $('oBoxes').textContent=n+(n===1?' box':' boxes');
  fleetBoxes.forEach((f,i)=>{const on=i<n; f.solid.visible=on; f.ghost.visible=!on; f.cableP.visible=on; f.cableN.visible=on;
    fleetLabels[i].el.textContent=(i===0?'Box 1 · built':'Box '+(i+1)+(on?' · idea':' · not connected'));});
  const wh=1280*n, cont=Math.min(1100*n,3000), sol=n*Math.round(Math.min(405*0.85,30*13.2));
  const run=wh*0.9/(500/0.9);
  $('xStats').innerHTML=
    `<div><b>${wh.toLocaleString('en')} Wh</b><span>stored (${n} × 1,280)</span><div class="bar"><i style="width:${n*25}%"></i></div></div>`+
    `<div><b>${cont.toLocaleString('en')} W</b><span>continuous${n===3?' (tight)':n>=4?' (full 3000)':''}</span><div class="bar"><i style="width:${cont/30}%"></i></div></div>`+
    `<div><b>${sol.toLocaleString('en')} W</b><span>solar peak, each with a 100/30</span><div class="bar"><i style="width:${n*25}%"></i></div></div>`+
    `<div><b>${fmtH(run)}</b><span>at a steady 500 W load</span><div class="bar"><i style="width:${n*25}%"></i></div></div>`;
}
$('sBoxes').addEventListener('input',renderExpand);


/* ================= WIRING pane ================= */
const W=SOLAR_DATA.wiring, TERM=W.terminals, PBY={}; parts.forEach(p=>PBY[p.id]=p);
const WST={done:'done',next:'next',todo:'to do',later:'later'};
let wireSel=-1, wireGlow=[], wireOnly=true;
function wireFocusSet(){if(mode!=='wiring'||!wireOnly||wireSel<0)return null;return new Set(W.wires[wireSel].cables||[]);}
function wireLabelOk(p){return !(mode==='wiring'&&wireOnly&&wireSel>=0)||wireGlow.includes(p);}
function setWireOnly(v){wireOnly=v;const b=$('tWireAll');b.setAttribute('aria-pressed',!v);b.textContent=v?'Show all wiring':'Only this wire';applyVisibility();}
function chip(k,txt){const t=TERM[k]||TERM.none;const s=document.createElement('span');s.className='tchip';
  s.innerHTML='<i></i><b></b><small></small>';s.querySelector('i').style.background=t.swatch;
  s.querySelector('b').textContent=t.label;s.querySelector('small').textContent=txt;return s;}
function glowWire(i,fly){
  wireGlow.forEach(p=>setGlow(p,null)); wireGlow=[];
  const w=W.wires[i]; if(!w) return;
  wireGlow=w.parts.map(id=>PBY[id]).filter(Boolean);
  wireGlow.forEach(p=>setGlow(p,0xff6a00));
  if(wireGlow.some(p=>p.parent===outside)&&!showOut){showOut=true;applyVisibility();wireGlow.forEach(p=>setGlow(p,0xff6a00));}
  applyVisibility();
  if(fly&&wireGlow[0]) focusPart(wireGlow[0]);
}
const wEl=$('wires');
// done/not-done is saved on the server (state.json via serve.py) so phone + PC share it; localStorage = offline fallback
let WDONE={};
function isDone(w){return w.id in WDONE?!!WDONE[w.id]:w.status==='done';}
function wStatus(w,nextId){return isDone(w)?'done':w.status==='later'?'later':w.id===nextId?'next':'todo';}
function saveDone(){
  try{localStorage.setItem('solarbox-wiring',JSON.stringify(WDONE));}catch(e){}
}
function renderWires(){
  const nowW=W.wires.filter(w=>w.status!=='later'), next=nowW.find(w=>!isDone(w));
  const d=nowW.filter(isDone).length;
  $('wProg').innerHTML='<div class="bar"><i style="width:'+Math.round(d/nowW.length*100)+'%"></i></div><span class="sub"></span>';
  $('wProg').querySelector('span').textContent=d+' of '+nowW.length+' done · next: '+(next?next.title:'all done');
  [...wEl.children].forEach((c,i)=>{const w=W.wires[i], st=wStatus(w,next&&next.id);
    c.className='wire w-'+st+(i===wireSel?' on':'');
    const pl=c.querySelector('.pill'); pl.className='pill '+(st==='done'?'ok':st==='next'?'fix':'todo'); pl.textContent=WST[st];
    const b=c.querySelector('.wdone'); b.setAttribute('aria-pressed',isDone(w)); b.textContent=isDone(w)?'✓ Completed (tap to undo)':'Mark as completed';});
}
W.wires.forEach((w,i)=>{
  const c=document.createElement('div'); c.tabIndex=0; c.setAttribute('role','button');
  c.innerHTML='<div class="wh"><span class="wn"></span><b></b><span class="pill"></span></div><dl><dt>Wire</dt><dd class="ww"></dd><dt>Tool</dt><dd class="wt"></dd><dt>Fuse</dt><dd class="wf"></dd><dt>End A</dt><dd class="wa"></dd><dt>End B</dt><dd class="wb"></dd></dl><p></p><button type="button" class="wdone"></button>';
  c.querySelector('.wn').textContent=i+1; c.querySelector('b').textContent=w.title;
  c.querySelector('.ww').textContent=w.wire; c.querySelector('.wt').textContent=w.tool||'—'; c.querySelector('.wf').textContent=w.fuse;
  c.querySelector('.wa').appendChild(chip(w.a[0],w.a[1])); c.querySelector('.wb').appendChild(chip(w.b[0],w.b[1]));
  c.querySelector('p').textContent=w.note;
  c.querySelector('.wdone').addEventListener('click',e=>{e.stopPropagation();WDONE[w.id]=!isDone(w);saveDone();renderWires();});
  const pick=()=>{if(wireSel===i){wireSel=-1;glowWire(-1);$('tWireAll').hidden=true;renderWires();return;}
    $('tWireAll').hidden=false; wireSel=i; renderWires(); glowWire(i,true);};
  c.addEventListener('click',pick);
  c.addEventListener('keydown',e=>{if((e.key==='Enter'||e.key===' ')&&e.target===c){e.preventDefault();pick();}});
  wEl.appendChild(c);
});
WDONE=Object.assign({},window.SOLAR_STATE&&window.SOLAR_STATE.wiring);
try{Object.assign(WDONE,JSON.parse(localStorage.getItem('solarbox-wiring')||'{}'));}catch(e){}
renderWires();
const tc=$('tChart');
Object.values(TERM).filter(t=>t.label!=='No wire').forEach(t=>{const d=document.createElement('div');d.className='trow';
  d.innerHTML='<i></i><div><b></b><span></span></div><em></em>';d.querySelector('i').style.background=t.swatch;
  d.querySelector('b').textContent=t.label;d.querySelector('span').textContent=t.use;d.querySelector('em').textContent=t.fits;tc.appendChild(d);});
$('wToolIntro').textContent=W.tools.intro;
$('wTools').innerHTML='<tr><th>Wire</th><th>Strip</th><th>Crimp with</th><th>Terminal</th></tr>';
W.tools.rows.forEach(r=>{const tr=document.createElement('tr');r.forEach(x=>{const td=document.createElement('td');td.textContent=x;tr.appendChild(td);});$('wTools').appendChild(tr);});
W.tools.tips.forEach(r=>{const li=document.createElement('li');li.textContent=r;$('wToolTips').appendChild(li);});
W.rules.forEach(r=>{const li=document.createElement('li');li.textContent=r;$('wRules').appendChild(li);});

/* ================= visibility / modes ================= */
function applyVisibility(){
  const inBuild=mode==='build';
  root.visible=mode!=='expand'; fleet.visible=mode==='expand'; grid.visible=true;
  parts.forEach(p=>{
    p.group.visible=isShown(p);
    const fresh=inBuild&&p.step===buildStep;
    if(p!==selected) setGlow(p,fresh||(mode==='wiring'&&typeof wireGlow!=='undefined'&&wireGlow.includes(p))?0xff6a00:null);
    p.label.el.classList.toggle('new',fresh);
  });
  outside.visible=mode==='power'||mode==='build'||showOut;
  const wf=wireFocusSet();
  cables.forEach(c=>{c.mesh.visible=inBuild?c.step<=buildStep:wf?wf.has(c.cid):true;});
  cableGroup.visible=explodeT<0.02;
  outCables.visible=explodeT<0.02;
}
function setOut(v){showOut=v;$('tOut').setAttribute('aria-pressed',v);applyVisibility();}
function setMode(m,instant){
  if(!['explore','power','build','wiring','expand'].includes(m)) m='explore';
  const prev=mode; mode=m;
  document.querySelectorAll('nav a').forEach(a=>a.setAttribute('aria-current',a.dataset.mode===m?'page':'false'));
  document.querySelectorAll('[data-pane]').forEach(p=>p.hidden=p.dataset.pane!==m);
  if(m==='expand'&&!fleetBoxes.length){applyVisibility();explodeT=0;parts.forEach(p=>p.group.position.set(0,0,0));buildFleet();}
  if(m!=='power'&&S.playing){S.playing=false;$('bDay').textContent='Play 24 h';}
  if(m!=='explore'&&selected) select(null);
  if(m!=='explore'&&explodeOn){explodeOn=false;$('tExplode').setAttribute('aria-pressed','false');}
  $('tExplode').hidden=m!=='explore'; $('tWireAll').hidden=!(m==='wiring'&&wireSel>=0); $('tOut').hidden=m!=='explore'; $('tLid').hidden=m==='expand'; $('tWalls').hidden=m==='expand';
  if(m==='power') renderPower();
  if(m==='expand') renderExpand();
  if(m==='build') setStep(buildStep);
  applyVisibility();
  if(m==='wiring'&&wireSel>=0) glowWire(wireSel,false);
  if(prev!==m||instant) homeView(instant?0:900);
  $('side').scrollTop=0;
}
function fromHash(instant){setMode((location.hash||'#explore').slice(1),instant);}
window.addEventListener('hashchange',()=>fromHash(false));

/* ================= tool buttons ================= */
function tog(id,fn){const b=$(id);b.addEventListener('click',()=>{const v=b.getAttribute('aria-pressed')!=='true';b.setAttribute('aria-pressed',v);fn(v);});}
tog('tLid',v=>{lidTarget=v?-1.95:0;});
tog('tWalls',v=>{wallMat.opacity=v?.2:.92;lidMat.opacity=v?.32:.95;});
tog('tExplode',v=>{explodeOn=v;if(v)lidTarget=-1.95;});
tog('tOut',v=>{showOut=v;applyVisibility();});
$('tWireAll').addEventListener('click',()=>setWireOnly(!wireOnly));
tog('tLabels',v=>{showLabels=v;labelsEl.hidden=!v;});
if(innerWidth<560) $('tLabels').click(); // a phone is too small for all labels at once
$('tReset').addEventListener('click',()=>homeView(600));
/* full screen: Fullscreen API on the 3D stage (desktop, Android); focus mode fallback (iPhone, embedded views) */
const stageEl=document.querySelector('.stage'), appEl=document.querySelector('.app'), fullBtn=$('tFull');
const fsEl=()=>document.fullscreenElement||document.webkitFullscreenElement;
function setFullUI(on){fullBtn.setAttribute('aria-pressed',on);fullBtn.textContent=on?'✕ Exit full screen':'⛶ Full screen';setTimeout(resize,60);}
function toggleFull(){
  if(fsEl()){(document.exitFullscreen||document.webkitExitFullscreen).call(document);return;}
  if(appEl.classList.contains('focus')){appEl.classList.remove('focus');setFullUI(false);return;}
  const req=stageEl.requestFullscreen||stageEl.webkitRequestFullscreen;
  const fallback=()=>{appEl.classList.add('focus');setFullUI(true);};
  if(!req){fallback();return;}
  try{const r=req.call(stageEl);if(r&&r.catch)r.catch(fallback);}catch(e){fallback();}
}
fullBtn.addEventListener('click',toggleFull);
['fullscreenchange','webkitfullscreenchange'].forEach(ev=>document.addEventListener(ev,()=>setFullUI(!!fsEl())));
document.addEventListener('keydown',e=>{
  if(e.target.closest&&e.target.closest('input,textarea'))return;
  if(e.key==='f'||e.key==='F'){e.preventDefault();toggleFull();}
  if(e.key==='Escape'&&appEl.classList.contains('focus')){appEl.classList.remove('focus');setFullUI(false);}
});

/* ================= picking ================= */
const ray=new THREE.Raycaster(), mouse=new THREE.Vector2(); let down=null;
canvas.addEventListener('pointerdown',e=>{down=[e.clientX,e.clientY];canvas.style.cursor='grabbing';});
canvas.addEventListener('pointerup',e=>{
  canvas.style.cursor='grab';
  if(!down||Math.hypot(e.clientX-down[0],e.clientY-down[1])>5||mode==='expand') return;
  const r=canvas.getBoundingClientRect(); mouse.set((e.clientX-r.left)/r.width*2-1,-(e.clientY-r.top)/r.height*2+1);
  ray.setFromCamera(mouse,camera);
  const hit=ray.intersectObjects(parts.filter(p=>p.group.visible).map(p=>p.group),true).find(h=>PART_OF.get(h.object));
  if(!hit) return;
  if(mode!=='explore'){setMode('explore');location.hash='#explore';}
  select(PART_OF.get(hit.object),false);
});

/* ================= explode offsets ================= */
const CENTER=new THREE.Vector3(16,24,8);
parts.forEach(p=>{ if(p.parent===outside||p.parent===lidPivot){p.ex=new THREE.Vector3();return;}
  const d=p.anchorV.clone().sub(CENTER); d.z=Math.max(d.z,0)+6; p.ex=d.normalize().multiplyScalar(14);});

/* ================= loop ================= */
function resize(){const w=canvas.clientWidth,h=canvas.clientHeight;if(!w||!h)return;renderer.setSize(w,h,false);camera.aspect=w/h;camera.updateProjectionMatrix();}
window.addEventListener('resize',resize);
if(window.ResizeObserver) new ResizeObserver(resize).observe(canvas);
resize();

// SolarOne (phone app) embeds this page and sends real watts here: {pv, chg}. null = no signal, no dots.
let LIVE=null; window.solarBoxLive=o=>{LIVE=o; if(o&&!showOut&&!window.solarBoxLive.was){window.solarBoxLive.was=true;$('tOut').click();homeView(700);}};
const v=new THREE.Vector3(); let last=performance.now(), simAcc=0;
function tick(now){
  requestAnimationFrame(tick);
  const dt=Math.min(0.05,(now-last)/1000); last=now;
  // lid + explode
  lidAngle+=(lidTarget-lidAngle)*(reduce?1:0.12); lidPivot.rotation.y=lidAngle;
  // inlet cover: shut, opens when the panel is plugged in or the inlet is selected
  const plugged=outside.visible&&outCables.visible&&panelCables[0].mesh.visible; matePlug.visible=plugged;
  const ia=(plugged||selected===byId.solar)?-1.95:0; inletLid.rotation.x+=(ia-inletLid.rotation.x)*(reduce?1:0.12);
  const et=explodeOn?1:0; explodeT+=(et-explodeT)*(reduce?1:0.1);
  parts.forEach(p=>p.group.position.copy(p.ex).multiplyScalar(explodeT));
  const cv=explodeT<0.02; if(cableGroup.visible!==cv){cableGroup.visible=cv;outCables.visible=cv;}
  // camera fly
  if(fly){const k=Math.min(1,(now-fly.start)/fly.ms),e=k<.5?2*k*k:1-Math.pow(-2*k+2,2)/2;
    camera.position.lerpVectors(fly.p0,fly.p1,e);controls.target.lerpVectors(fly.t0,fly.t1,e);if(k>=1)fly=null;}
  // day simulation: 1 real second = 1 simulated hour
  if(mode==='power'&&S.playing){
    S.clock+=dt; if(S.clock>=24){S.clock=24;S.playing=false;$('bDay').textContent='Play 24 h';}
    S.sun=Math.round(peakSun*decemberSun(S.clock));
    const r=compute(); S.soc=Math.max(0,Math.min(100,S.soc-r.batt*dt/CAP*100));
    simAcc+=dt; if(simAcc>0.08||!S.playing){simAcc=0;$('sSun').value=S.sun;renderPower();}
  }
  // flow dots
  const live=LIVE&&mode!=='power', flowing=mode==='power'||live;
  cables.forEach(c=>{
    const W=flowing&&c.mesh.visible&&c.parent.visible?((live?LIVE:R.flow||{})[c.flow]||0)*c.dir:0;
    if(Math.abs(W)<0.5||!cableGroup.visible){c.im.visible=false;return;}
    c.im.visible=true;
    const speed=(4+Math.sqrt(Math.abs(W))*1.4)*(reduce?0.25:1);
    c.phase=(c.phase+Math.sign(W)*speed*dt/c.len+1)%1;
    const s=c.r+0.18+Math.min(0.5,Math.abs(W)/1500);
    for(let i=0;i<c.n;i++){const t=((i/c.n+c.phase)%1+1)%1; c.curve.getPointAt(t,dummy.position); dummy.scale.setScalar(s); dummy.updateMatrix(); c.im.setMatrixAt(i,dummy.matrix);}
    c.im.instanceMatrix.needsUpdate=true;
  });
  controls.update(); renderer.render(scene,camera);
  // labels
  if(showLabels){const w=canvas.clientWidth,h=canvas.clientHeight;
    labels.forEach(L=>{
      if(!L.vis()||!L.obj.visible){L.el.hidden=true;return;}
      v.copy(L.local); if(L.part) {} L.obj.localToWorld(v); v.project(camera);
      const vis=v.z<1&&Math.abs(v.x)<1.05&&Math.abs(v.y)<1.05; L.el.hidden=!vis;
      if(vis){L.el.style.left=((v.x+1)/2*w)+'px';L.el.style.top=((1-v.y)/2*h)+'px';}
    });}
}
// part labels follow the exploded offset
parts.forEach(p=>{p.label.obj=p.group; p.label.local=p.anchorV.clone();});
controls.autoRotate=!reduce&&!location.search.includes('still'); controls.autoRotateSpeed=.8;
['pointerdown','wheel','keydown'].forEach(e=>window.addEventListener(e,()=>{controls.autoRotate=false;},{once:true,passive:true}));
window.solarBox={camera,controls,grid};
fromHash(true);
requestAnimationFrame(tick);
})();
