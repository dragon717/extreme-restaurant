import * as T from 'three';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {KTX2Loader} from 'three/addons/loaders/KTX2Loader.js';
import {MeshoptDecoder} from 'three/addons/libs/meshopt_decoder.module.js';
const renderer=new T.WebGLRenderer({antialias:true,alpha:true,preserveDrawingBuffer:true});
renderer.setSize(480,480);renderer.setClearColor(0,0);renderer.outputColorSpace=T.SRGBColorSpace;
const kt=new KTX2Loader().setTranscoderPath('./node_modules/three/examples/jsm/libs/basis/').detectSupport(renderer);
const loader=new GLTFLoader().setKTX2Loader(kt).setMeshoptDecoder(MeshoptDecoder);
const normal=new T.MeshNormalMaterial({side:T.DoubleSide});
const quantile=(arr,t)=>arr[Math.floor((arr.length-1)*t)];
function visibleIsland(canvas){
 const c=document.createElement('canvas');c.width=c.height=112;const ctx=c.getContext('2d',{willReadFrequently:true});ctx.drawImage(canvas,0,0,112,112);
 const d=ctx.getImageData(0,0,112,112).data, seen=new Uint8Array(112*112), parts=[];
 for(let i=0;i<seen.length;i++){
  if(seen[i]||d[i*4+3]<30)continue;
  let stack=[i],count=0,x0=112,y0=112,x1=0,y1=0;seen[i]=1;
  while(stack.length){let j=stack.pop(),x=j%112,y=Math.floor(j/112);count++;x0=Math.min(x0,x);x1=Math.max(x1,x);y0=Math.min(y0,y);y1=Math.max(y1,y);
   for(let yy=Math.max(0,y-1);yy<=Math.min(111,y+1);yy++)for(let xx=Math.max(0,x-1);xx<=Math.min(111,x+1);xx++){let k=yy*112+xx;if(!seen[k]&&d[k*4+3]>=30){seen[k]=1;stack.push(k);}}}
  parts.push({x0,y0,x1,y1,count});
 }
 if(!parts.length)return null;
 parts.sort((a,b)=>b.count-a.count);const b={...parts[0]},dx=(b.x1-b.x0+1)*.52+1,dy=(b.y1-b.y0+1)*.38+1;
 for(const q of parts.slice(1))if(q.count>4&&q.x0<b.x1+dx&&q.x1>b.x0-dx&&q.y0<b.y1+dy&&q.y1>b.y0-dy){b.x0=Math.min(b.x0,q.x0);b.x1=Math.max(b.x1,q.x1);b.y0=Math.min(b.y0,q.y0);b.y1=Math.max(b.y1,q.y1);}
 return b;
}
window.bake=async(name)=>{
 const gltf=await loader.loadAsync('./models/'+name+'.glb');
 const body=gltf.scene,scene=new T.Scene();scene.add(body);
 scene.add(new T.HemisphereLight(0xfff7e8,0x92807e,1.65));
 const key=new T.DirectionalLight(0xffefd7,1.65);key.position.set(-2,3,3);scene.add(key);
 const meshes=[];
 body.traverse(n=>{if(n.isMesh){n.frustumCulled=false;meshes.push(n)}});
 if(['Locke','Aatrox'].includes(name))for(const m of meshes){const old=m.material;m.material=new T.MeshBasicMaterial({name:old.name,map:old.map,side:T.DoubleSide});}
 const keep=meshes.filter(m=>!(name==='Locke' && /^(Nail|VFX_Head|VFX_Hair)$/i.test(m.material?.name||''))&&!(name==='Aatrox' && /wings/i.test(m.material?.name||''))&&!/recall|respawn|deathprop|weaponsmear|teleport|_vfx|_smear/i.test(m.material?.name||''));
 if(keep.length)for(const m of meshes)m.visible=keep.includes(m);
 const mixer=new T.AnimationMixer(body);
 const find=(...p)=>p.map(regex=>gltf.animations.find(c=>regex.test(c.name))).find(Boolean);

 const idle=find(/_idle1v2\.anm$/i,/^idle1(?:$|_base)/i,/_idle1\.anm$/i,/^idle/i,/idle/i)||gltf.animations[0];
 const walk=find(/^run$/i,/^run(?:1|_base)$/i,/_run\.anm$/i,/^walk/i,/^run/i,/run/i)||idle;
 let run;
 function pose(clip,t){
  if(clip){if(run!==clip){mixer.stopAllAction();mixer.clipAction(clip).reset().play();run=clip;}mixer.setTime(t*clip.duration);}
  body.updateMatrixWorld(true);
 }
 pose(idle,.15);
 let coords=[[],[],[]];const local=new T.Vector3();
 for(const m of meshes.filter(x=>x.visible)){
  const geo=m.geometry, n=geo.attributes.position.count, step=Math.max(1,Math.floor(n/3500));
  m.skeleton?.update();
  for(let i=0;i<n;i+=step){m.getVertexPosition(i,local);local.applyMatrix4(m.matrixWorld);coords[0].push(local.x);coords[1].push(local.y);coords[2].push(local.z);}
 }
 for(const arr of coords)arr.sort((a,b)=>a-b);
 const low=coords.map(a=>quantile(a,.002)), high=coords.map(a=>quantile(a,.998));
 const center=new T.Vector3((high[0]+low[0])/2,(high[1]+low[1])/2,(high[2]+low[2])/2);
 const span=Math.max(high[1]-low[1],high[0]-low[0],high[2]-low[2],.01)*1.25;
 const cam=new T.OrthographicCamera(-span/2,span/2,span/2,-span/2,span*.01,span*10);
 const c=document.createElement('canvas'),n=document.createElement('canvas');let side=name==='SivirPizza'?320:256;
 c.width=c.height=side*4;n.width=n.height=(side/2)*4;
 const out=c.getContext('2d'), normals=n.getContext('2d');out.imageSmoothingQuality='high';normals.imageSmoothingQuality='high';
 normals.fillStyle='rgb(128,128,255)';normals.fillRect(0,0,n.width,n.height);
 const poses=[];
 for(let row=0;row<4;row++){
  const yaw=[.14,.14,Math.PI/2,Math.PI-.10][row];
  for(let col=0;col<4;col++){
   const clip=row?walk:idle, t=(col+.15)/4;
   pose(clip,t);
   cam.zoom=1;cam.updateProjectionMatrix();
   const origin=center.clone(),dir=new T.Vector3(Math.sin(yaw)*3,.57,Math.cos(yaw)*3).multiplyScalar(span);
   cam.position.copy(origin).add(dir);cam.lookAt(origin);cam.updateMatrixWorld(true);
   scene.overrideMaterial=null;renderer.outputColorSpace=T.SRGBColorSpace;renderer.render(scene,cam);
   let island=visibleIsland(renderer.domElement);
   if(!island||island.x0===0||island.x1>=111||island.y0===0||island.y1>=111){
    // Unbake root motion from clips whose rig leaves its idle bounding box.
    let xs=[],ys=[],zs=[];
    for(const m of meshes.filter(x=>x.visible)){m.skeleton?.update();for(let i=0;i<m.geometry.attributes.position.count;i+=11){m.getVertexPosition(i,local);local.applyMatrix4(m.matrixWorld);xs.push(local.x);ys.push(local.y);zs.push(local.z);}}
    for(const ar of [xs,ys,zs])ar.sort((a,b)=>a-b);
    origin.set((quantile(xs,.005)+quantile(xs,.995))*.5,(quantile(ys,.005)+quantile(ys,.995))*.5,(quantile(zs,.005)+quantile(zs,.995))*.5);
    cam.position.copy(origin).add(dir);cam.lookAt(origin);renderer.render(scene,cam);island=visibleIsland(renderer.domElement);
   }
   if(!island) {poses.push(null);continue;}
   const right=new T.Vector3(1,0,0).applyQuaternion(cam.quaternion),up=new T.Vector3(0,1,0).applyQuaternion(cam.quaternion);
   origin.addScaledVector(right,((island.x0+island.x1+1)/224-.5)*span).addScaledVector(up,(.5-(island.y0+island.y1+1)/224)*span);
   poses.push({origin,dir,clip,t,w:(island.x1-island.x0+1)*span/112,h:(island.y1-island.y0+1)*span/112});
  }
 }
 const valid=poses.filter(Boolean);if(!valid.length)throw new Error('no visible model');
 for(let i=0;i<poses.length;i++){
  const row=Math.floor(i/4),col=i%4,ps=poses[i]||poses[row*4]||valid[0];pose(ps.clip,ps.t);
  const rowPoses=poses.slice(row*4,row*4+4).filter(Boolean);
  const target=Math.max(...(rowPoses.length?rowPoses:[ps]).map(s=>Math.max(s.w,s.h)))*1.13;
  const up=new T.Vector3(0,1,0);
  cam.position.copy(ps.origin).add(ps.dir);cam.lookAt(ps.origin);up.applyQuaternion(cam.quaternion);
  const shift=(target-ps.h)*.32;cam.position.addScaledVector(up,shift);cam.zoom=span/target;cam.updateProjectionMatrix();
  scene.overrideMaterial=null;renderer.outputColorSpace=T.SRGBColorSpace;renderer.render(scene,cam);out.drawImage(renderer.domElement,col*side,row*side,side,side);
  scene.overrideMaterial=normal;renderer.outputColorSpace=T.LinearSRGBColorSpace;renderer.render(scene,cam);normals.drawImage(renderer.domElement,col*side/2,row*side/2,side/2,side/2);
 }
 const atlas=c.toDataURL('image/webp',.94).split(',')[1],relief=n.toDataURL('image/webp',.90).split(',')[1];
 const materials=new Set(),tex=new Set();for(const m of meshes){m.geometry.dispose();for(const mat of [].concat(m.material)){materials.add(mat);for(const v of Object.values(mat))if(v?.isTexture)tex.add(v)}}
 for(const t of tex)t.dispose();for(const m of materials)m.dispose();mixer.stopAllAction();mixer.uncacheRoot(body);
 return {atlas,relief,side,run:walk?.name||'',idle:idle?.name||''};
};
