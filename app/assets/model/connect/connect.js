// Draws one Rig (see lib/data/rig.dart) as a 3D picture. Not to scale: panels are shown smaller so everything fits.
// API: setRig(rig, dark), setStep(n). Parts and wires appear at their step; the ones of the current step glow.
(function(){
"use strict";
const canvas=document.getElementById('c'),labelsEl=document.getElementById('labels');
const renderer=new THREE.WebGLRenderer({canvas,antialias:true});renderer.setPixelRatio(Math.min(devicePixelRatio,2));
const scene=new THREE.Scene(),camera=new THREE.PerspectiveCamera(38,1,1,2000),controls=new THREE.OrbitControls(camera,canvas);
controls.enableDamping=true;controls.maxPolarAngle=1.5;controls.minDistance=30;controls.maxDistance=500;
scene.add(new THREE.HemisphereLight(0xffffff,0x8899aa,.8));
const sun=new THREE.DirectionalLight(0xfff4e0,.8);sun.position.set(-60,120,80);scene.add(sun);
const grid=new THREE.GridHelper(600,40,0x8b989f,0x8b989f);grid.material.transparent=true;grid.material.opacity=.22;scene.add(grid);
const RED=0xd32f2f,BLACK=0x15191c,GLOW=0xff7a00;
const mat=(c,o)=>new THREE.MeshStandardMaterial(Object.assign({color:c,roughness:.55,metalness:.1},o));
const bx=(w,h,d,c,x,y,z,o)=>{const m=new THREE.Mesh(new THREE.BoxGeometry(w,h,d),mat(c,o));m.position.set(x,y,z);return m;};
const cy=(r,h,c,x,y,z,axis)=>{const m=new THREE.Mesh(new THREE.CylinderGeometry(r,r,h,20),mat(c));m.position.set(x,y,z);if(axis==='x')m.rotation.z=Math.PI/2;return m;};
const V=(x,y,z)=>new THREE.Vector3(x,y,z);
function sign(t,col,x,y,z,s){const c=document.createElement('canvas');c.width=c.height=64;const g=c.getContext('2d');g.fillStyle=col;g.beginPath();g.arc(32,32,30,0,7);g.fill();
  g.fillStyle='#fff';g.font='bold 54px sans-serif';g.textAlign='center';g.textBaseline='middle';g.fillText(t,32,34);
  const m=new THREE.Sprite(new THREE.SpriteMaterial({map:new THREE.CanvasTexture(c)}));m.position.set(x,y,z);m.scale.setScalar(s||3.4);return m;}
const plusMinus=(g,xp,xn,y,z,s)=>{g.add(sign('+','#d32f2f',xp,y,z,s));g.add(sign('−','#15191c',xn,y,z,s));};

let world=new THREE.Group(),parts=[],wires=[],step=0,last=0,flowUntil=0,dirty=true;scene.add(world);

// each builder returns {g, port(name)->[position, direction the cable leaves], top}
const BUILD={
  panel(n,c){const k=Math.max(.45,Math.sqrt(n.w/405)),w=38*k,h=56*k,g=new THREE.Group(),i=c.panels.indexOf(n),x=c.px[i];
    const t=new THREE.Group();t.add(bx(w,h,1.6,0x9aa3a9,0,h/2,0,{metalness:.6}));t.add(bx(w-1.6,h-1.6,.4,n.new?0x1c3354:0x16233a,0,h/2,.9,{roughness:.25}));
    for(let a=1;a<4;a++)t.add(bx(.25,h-2,.1,0x7f8c99,-w/2+a*w/4,h/2,1.15));for(let a=1;a<7;a++)t.add(bx(w-2,.25,.1,0x7f8c99,0,a*h/7,1.15));
    t.rotation.x=-.42;g.add(t);g.add(bx(2,2.2,3,RED,-6,1.6,3));g.add(bx(2,2.2,3,BLACK,6,1.6,3));plusMinus(g,-6,6,5.4,5.5);g.position.set(x,0,-62);
    return{g,port:p=>[V(x+(p==='+'?-6:6),1.6,-57.6),V(0,0,7)],top:V(x,h*.95,-62-h*.4)};},
  y(n,c){const g=new THREE.Group(),x=n.plus?-29:29,col=n.plus?RED:BLACK;g.add(bx(5,2.4,5,col,0,0,0));g.add(bx(2,2,4,col,0,0,4));g.add(bx(1.6,1.6,3,col,-1.6,0,-3.6));g.add(bx(1.6,1.6,3,col,1.6,0,-3.6));
    g.position.set(x,2,-22);g.add(sign(n.plus?'+':'−',n.plus?'#d32f2f':'#15191c',0,4,0));let k=0;const cnt=c.rig.wires.filter(w=>w.b===n.id).length;
    return{g,port:p=>p==='out'?[V(x,2,-16),V(0,1,5)]:[V(x+(cnt>1?((k++)%cnt/(cnt-1)-.5)*3.2:0),2,-27),V(0,0,-6)],top:V(x,7,-22)};},
  inlet(){const g=new THREE.Group();g.add(bx(9,1,7,0x17191b,0,31,-2));g.add(bx(5,3,2.4,RED,0,31.4,-2));plusMinus(g,-4,4,35.5,-2,2.6);
    return{g,port:p=>[V(p[0]==='+'?-1.3:1.3,p.length>1?29:33,-2),V(0,p.length>1?-4:9,p.length>1?0:-3)],top:V(0,38,-2)};},
  charger(n){const g=new THREE.Group();g.add(bx(11,12,4,0x1f5fa8,13,20.5,-2));g.add(bx(11,1.8,4.4,0x16181a,13,14.6,-2));
    const X={'bat+':9,'bat-':11.6,'pv-':14.2,'pv+':16.8};return{g,port:p=>[V(X[p],13.6,-1),V(0,-2.5,2.5)],top:V(16,27.5,0)};},
  battery(n,c){return BUILD._bat(n,c,0x2a2d30,0xe8952b);},
  lead(n,c){return BUILD._bat(n,c,0x5b6167,0xd9dcde);},
  _bat(n,c,col,band){const i=+n.id.slice(3),X=c.batX(n,i),g=new THREE.Group();g.add(bx(24,12,14,col,0,6,0));g.add(bx(24.1,5,14.1,n.new?0x2f9e6e:band,0,6,0));
    g.add(cy(.9,1.8,RED,-9,12.8,3));g.add(cy(.9,1.8,0xb8bec3,9,12.8,3));plusMinus(g,-9,9,9,7.6);g.position.x=X;let k=0;
    return{g,port:p=>[V(X+(p==='+'?-9:9),13.6+(k++)*.35,3),V(0,5,1.5)],top:V(X+2,11,8)};},
  stud(n,c){const X=c.batX(c.rig.nodes.find(q=>q.id==='bat0'),0)-9,g=new THREE.Group();g.add(bx(4,2.2,4,0x8d6e63,X,18,3,{transparent:true,opacity:.85}));g.add(cy(.5,3.4,0xc9ced1,X,20,3));let k=0;
    return{g,port:p=>p==='in'?[V(X,16.9,3),V(0,-.6,0)]:[V(X,20.6+(k++)*.5,3),V(1,3,2)],top:V(X-2,23,3)};},
  fuse(n,c){const P=c.fusePos(n),g=new THREE.Group();g.add(cy(.9,4,0x111111,P[0],P[1],P[2],'x'));g.add(cy(1.15,1.3,0xfdd835,P[0],P[1],P[2],'x'));const s=P[3];
    return{g,port:p=>[V(P[0]+(p==='a'?-2:2)*s,P[1],P[2]),V((p==='a'?-3:3)*s,0,0)],top:V(P[0],P[1]+2,P[2])};},
  socket(){const g=new THREE.Group();g.add(cy(2.4,2,0x1565c0,-14,31,5));g.add(cy(1.6,.4,0x0b0d0e,-14,32.1,5));return{g,port:p=>p==='plug'?[V(-14,32,5),V(-2,8,0)]:[V(-14+(p==='+'?-.8:.8),29.6,5),V(0,-3,0)],top:V(-14,35,5)};},
  station(){const g=new THREE.Group();g.add(bx(24,17,17,0x343b40,-52,8.5,5));g.add(bx(14,7,.3,0x0b1a22,-52,11,13.6));g.add(bx(16,1.6,3,0x1c2226,-52,18,5));return{g,port:()=>[V(-40,5,8),V(7,0,3)],top:V(-52,20,5)};}
};

function clear(){scene.remove(world);world.traverse(o=>{if(o.geometry)o.geometry.dispose();if(o.material){if(o.material.map)o.material.map.dispose();o.material.dispose();}});world=new THREE.Group();scene.add(world);labelsEl.innerHTML='';parts=[];wires=[];}
window.setRig=function(rig,dark){
  clear();document.body.classList.toggle('dark',!!dark);scene.background=new THREE.Color(dark?0x131c1b:0xdce3e8);
  const c={rig,panels:rig.nodes.filter(n=>n.kind==='panel')};
  // a wider gap between strings than inside a string
  let x=0;c.px=[];c.panels.forEach((p,i)=>{if(i)x+=42+(p.group!==c.panels[i-1].group?8:0);c.px.push(x);});const mid=x/2;c.px=c.px.map(v=>v-mid);
  c.batX=(n,i)=>n.kind==='lead'?-46:i===0?-6:44+(i-1)*32;   // a lead battery never stands in the closed box
  const cf=rig.nodes.find(n=>n.id==='bat0'&&n.kind==='lead');
  c.fusePos=n=>{if(n.id==='cf')return cf?[-12,19,6,-1]:[1,19.5,7,-1];const i=+n.id.slice(2);return n.id[1]==='a'?[-6,23+i*2.6,10,1]:[c.batX({},i)-20,19+i*2.6,10,-1];};
  // the case
  const shell=new THREE.Group();[[42,1,22,0,.5,0],[42,1,22,0,30,0],[1,30,22,-21,15,0],[1,30,22,21,15,0],[42,30,1,0,15,-11]].forEach(a=>{const m=bx(a[0],a[1],a[2],0x2f3a42,a[3],a[4],a[5],{transparent:true,opacity:.2,depthWrite:false});shell.add(m);
    const e=new THREE.LineSegments(new THREE.EdgesGeometry(m.geometry),new THREE.LineBasicMaterial({color:dark?0x5f7480:0x1d252b,transparent:true,opacity:.6}));e.position.copy(m.position);shell.add(e);});world.add(shell);
  const by={};
  rig.nodes.forEach(n=>{const b=BUILD[n.kind](n,c);world.add(b.g);by[n.id]=b;const el=document.createElement('div');el.className='lb'+(n.new?' new':'');el.textContent=n.label;labelsEl.appendChild(el);parts.push({n,g:b.g,top:b.top,el});});
  rig.wires.forEach((w,i)=>{
    const [p,dp]=by[w.a].port(w.ap),[q,dq]=by[w.b].port(w.bp),P=p.clone().add(dp),Q=q.clone().add(dq),m=P.clone().lerp(Q,.5),d=P.distanceTo(Q);
    if(w.color!=='link')m.y=Math.max(1,m.y-Math.min(6,d*.06));else{m.z+=6;m.y=1.2;}
    // long cables beside the box: keep − below and in front, so the pair stays readable
    if(d>45&&w.a.startsWith('bat')&&w.b.startsWith('bat')){m.z+=13;m.y=4;}
    const curve=new THREE.CatmullRomCurve3([p,P,m,Q,q],false,'centripetal'),col=w.color==='+'?RED:w.color==='-'?BLACK:w.color==='link'?0x7a4a2a:0x37474f;
    const r=w.a==='stud'&&w.ap==='in'?1:.55,mesh=new THREE.Mesh(new THREE.TubeGeometry(curve,48,r,8),mat(col));world.add(mesh);
    // the current step is marked with a halo: the wire itself always keeps its true colour
    const halo=new THREE.Mesh(new THREE.TubeGeometry(curve,48,r+.75,8),new THREE.MeshBasicMaterial({color:GLOW,transparent:true,opacity:.38,depthWrite:false,side:THREE.BackSide}));halo.visible=false;world.add(halo);
    // a light rim makes black cables visible on a dark ground
    if(dark&&col===BLACK)mesh.material.color.setHex(0x59666d);
    const dots=[];const dn=Math.min(6,Math.floor(curve.getLength()/16));for(let k=0;k<dn;k++){const s=new THREE.Mesh(new THREE.SphereGeometry(r+.3,10,8),new THREE.MeshBasicMaterial({color:0xffd54f}));s.visible=false;world.add(s);dots.push(s);}
    wires.push({w,mesh,halo,curve,dots,len:curve.getLength(),dir:1});});
  last=rig.steps;resize();setStep(0);home();
};
window.setStep=function(n){step=n;
  const fresh=s=>n>0&&s===n;
  const glow=(o,on)=>o.traverse(m=>{if(m.isMesh&&m.material.emissive){m.material.emissive.setHex(on?GLOW:0);m.material.emissiveIntensity=on?.16:0;}});
  parts.forEach(p=>{const v=n===0||p.n.step<=n;p.g.visible=v;p.show=v;glow(p.g,fresh(p.n.step));});
  wires.forEach(w=>{w.mesh.visible=n===0||w.w.step<=n;w.halo.visible=fresh(w.w.step);});
  flowUntil=(n===0||n===last)&&!matchMedia('(prefers-reduced-motion: reduce)').matches?performance.now()+9000:0;dirty=true;};
window.home=home;
function home(){const b=new THREE.Box3();b.expandByObject(world);const c=b.getCenter(V(0,0,0)),dir=V(.14,.62,1).normalize(),q=V(0,0,0);let d=60;
  // step back until every corner is inside the picture, with room for the labels
  for(;d<700;d+=6){camera.position.copy(c).addScaledVector(dir,d);camera.lookAt(c);camera.updateMatrixWorld();let ok=true;
    for(let i=0;i<8&&ok;i++){q.set(i&1?b.max.x:b.min.x,i&2?b.max.y:b.min.y,i&4?b.max.z:b.min.z).project(camera);ok=Math.abs(q.x)<.97&&q.y<.9&&q.y>-.97;}
    if(ok)break;}
  camera.position.copy(c).addScaledVector(dir,d*.9);controls.target.copy(c);controls.update();dirty=true;}
function resize(){const w=innerWidth,h=innerHeight;if(!w||!h)return;renderer.setSize(w,h,false);camera.aspect=w/h;camera.updateProjectionMatrix();dirty=true;}
addEventListener('resize',()=>{resize();if(parts.length)home();});controls.addEventListener('change',()=>dirty=true);
const v=V(0,0,0);
function tick(now){requestAnimationFrame(tick);controls.update();const flow=now<flowUntil;
  if(!dirty&&!flow&&!tick.was)return;dirty=false;tick.was=flow; // draw only when something moves: saves phone battery
  wires.forEach(w=>w.dots.forEach((s,k)=>{s.visible=flow&&w.mesh.visible;if(!s.visible)return;let t=(k/w.dots.length+now/1000*16/w.len)%1;if(FLOWBACK(w))t=1-t;w.curve.getPointAt(t,s.position);}));
  renderer.render(scene,camera);
  const placed=[];
  parts.forEach(p=>{v.copy(p.top).project(camera);const ok=p.show&&v.z<1&&Math.abs(v.x)<1.02&&Math.abs(v.y)<1.02;p.el.hidden=!ok;if(!ok)return;
    let X=(v.x+1)/2*innerWidth,Y=(1-v.y)/2*innerHeight;const w=p.el.offsetWidth,h=p.el.offsetHeight;X=Math.max(w/2+4,Math.min(innerWidth-w/2-4,X));
    for(let k=0;k<8;k++){const hit=placed.find(o=>Math.abs(o[0]-X)<(o[2]+w)/2+3&&Math.abs(o[1]-Y)<h+2);if(!hit)break;Y=hit[1]-h-3;}
    placed.push([X,Y,w]);p.el.style.left=X+'px';p.el.style.top=Math.max(h+2,Y)+'px';});}
// Dots run the way the charging current runs: + from the panel to the battery, − back again.
function FLOWBACK(f){const w=f.w;return w.color==='-'&&!(w.a==='bat0'&&w.b.startsWith('bat'))||w.color==='link'||(w.a==='bat0'&&w.color==='-'&&w.b.startsWith('bat'));}
resize();requestAnimationFrame(tick);
})();
