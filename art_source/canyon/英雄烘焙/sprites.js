import * as T from 'three';
import {flightAtlas} from './flight_atlas.js';
import {mapPivots} from './map_pivots.mjs';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {GLTFExporter} from 'three/addons/exporters/GLTFExporter.js';
import {decompress} from 'three/addons/utils/WebGLTextureUtils.js';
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
window.bake=async(name,castMode=false,flightOnly=false)=>{
 renderer.setSize(256,256);
 const gltf=await loader.loadAsync('./models/'+name+'.glb');
 const body=gltf.scene,scene=new T.Scene();scene.add(body);
 scene.add(new T.HemisphereLight(0xfff7e8,0x92807e,1.65));
 const key=new T.DirectionalLight(0xffefd7,1.65);key.position.set(-2,3,3);scene.add(key);
 const meshes=[];
 body.traverse(n=>{if(n.isMesh){n.frustumCulled=false;meshes.push(n)}});
 if(['Locke','Aatrox','BlueSentinel','RedBrambleback','CloudDrake','MountainDrake','InfernalDrake','OceanDrake','HextechDrake','ChemtechDrake','ElderDrake','BaronNashor','RiftHerald','Scuttler','Gromp','MeleeMinion','CasterMinion','SiegeMinion'].includes(name))for(const m of meshes){const old=m.material;m.material=new T.MeshBasicMaterial({name:old.name,map:old.map,side:T.DoubleSide});}
 const keep=meshes.filter(m=>!(name==='Locke' && /^(Nail|VFX_Head|VFX_Hair)$/i.test(m.material?.name||''))&&!(name==='Aatrox' && /wings/i.test(m.material?.name||''))&&!/recall|respawn|deathprop|weaponsmear|teleport|_vfx|_smear/i.test(m.material?.name||''));
 if(keep.length)for(const m of meshes)m.visible=keep.includes(m);
 const mixer=new T.AnimationMixer(body);
 const find=(...p)=>p.map(regex=>gltf.animations.find(c=>regex.test(c.name))).find(Boolean);

 const baseIdle=find(/_idle1v2\.anm$/i,/^idle1(?:$|_base)/i,/_idle1\.anm$/i,/^idle/i,/idle/i)||gltf.animations[0];
 const ultimate=find(/^spell_?4(?:_base)?$/i,/(?:^|_)r(?:_?cast|_?start|_?windup)?(?:\.anm)?$/i,/spell_?4(?:_|\.|$)/i,/^spell4[ab]$/i,/^ult_windup$/i,/^demonwindup$/i,/ultimate/i,/^r_cast/i);
 const idle=castMode?(ultimate||find(/^channel_wndup/i,/^attack1/i,/spell1/i)||baseIdle):baseIdle;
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
 if(flightOnly) return flightAtlas({body,meshes,pose,idle,walk,renderer,scene,normal,span});
 const cam=new T.OrthographicCamera(-span/2,span/2,span/2,-span/2,span*.01,span*10);
 const c=document.createElement('canvas'),n=document.createElement('canvas');
 const side=256, phases=12, rows=castMode?1:4;
 c.width=side*phases;c.height=side*rows;n.width=side/2*phases;n.height=side/2*rows;
 const out=c.getContext('2d'), normals=n.getContext('2d');out.imageSmoothingQuality='high';normals.imageSmoothingQuality='high';
 normals.fillStyle='rgb(128,128,255)';normals.fillRect(0,0,n.width,n.height);
 // Casting can move the root abruptly between two samples (e.g. Darius or Kayn).
 const cameraSamples=castMode?phases:4;
 const phaseOffset=.15/4;
 const poses=[];
 for(let row=0;row<rows;row++){
  const yaw=[.14,.14,Math.PI/2,Math.PI-.10][row];
  for(let col=0;col<cameraSamples;col++){
   const clip=row?walk:idle, t=(col/cameraSamples+phaseOffset)%1;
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
 const contacts=[];
 const poseCamera=(origin,dir,zoom,height)=>{
  cam.position.copy(origin).add(dir); cam.lookAt(origin);
  cam.translateY((zoom-height)*.32); cam.zoom=span/zoom;
  cam.updateProjectionMatrix();cam.updateMatrixWorld(true);
 };
 let idleCamera;
 for(let row=0;row<rows;row++){
  const samples=poses.slice(row*cameraSamples,(row+1)*cameraSamples);
  const available=samples.filter(Boolean);
  const zoom=Math.max(...(available.length ? available : valid).map(p=>Math.max(p.w,p.h)))*1.13;
  for(let col=0;col<phases;col++){
   const u=col*cameraSamples/phases;
   const first=samples[Math.floor(u)] || available[0] || valid[0];
   const second=samples[(Math.floor(u)+1)%cameraSamples] || first;
   const origin=first.origin.clone().lerp(second.origin,u%1);
   const height=T.MathUtils.lerp(first.h,second.h,u%1);
   pose(row?walk:idle, (col/phases+phaseOffset)%1);
   poseCamera(origin,first.dir,zoom,height);
   if(row===0 && col===0){
    const target=cam.position.clone().sub(first.dir);
    idleCamera={target:target.toArray(), direction:first.dir.clone().normalize().toArray(), size:zoom, distance:first.dir.length()};
   }
   scene.overrideMaterial=null;renderer.outputColorSpace=T.SRGBColorSpace;renderer.render(scene,cam);
   out.drawImage(renderer.domElement,col*side,row*side,side,side);
   scene.overrideMaterial=normal;renderer.outputColorSpace=T.LinearSRGBColorSpace;renderer.render(scene,cam);
   normals.drawImage(renderer.domElement,col*side/2,row*side/2,side/2,side/2);
  }
 }
 const pixels=out.getImageData(0,0,c.width,c.height).data;
 for(let row=0;row<rows;row++)for(let col=0;col<phases;col++){
  const hits=[];let foot=side-1;
  while(foot>0 && !hits.length){
   for(let x=0;x<side;x++)if(pixels[4*((row*side+foot)*c.width+col*side+x)+3]>100)hits.push(x);
   if(!hits.length)foot--;
  }
  for(let y=Math.max(foot-3,0);y<foot;y++)for(let x=0;x<side;x++){
   if(pixels[4*((row*side+y)*c.width+col*side+x)+3]>100)hits.push(x);
  }
  hits.sort((a,b)=>a-b);
  contacts.push([+(((hits[Math.floor(hits.length/2)]??side/2)+.5)/side).toFixed(4),+((foot+.5)/side).toFixed(4)]);
 }
 const soles=mapPivots(pixels,c.width,side,contacts,name);
 const atlas=c.toDataURL('image/webp',.94).split(',')[1],relief=n.toDataURL('image/webp',.90).split(',')[1];
 if(castMode){
  const result={atlas,relief,soles,clip:idle.name,original_r:!!ultimate,seconds:idle.duration};
  const materials=new Set(),maps=new Set();
  for(const m of meshes){m.geometry.dispose();for(const mat of [].concat(m.material)){materials.add(mat);for(const v of Object.values(mat))if(v?.isTexture)maps.add(v);}}
  for(const tex of maps)tex.dispose();for(const mat of materials)mat.dispose();
  mixer.stopAllAction();mixer.uncacheRoot(body);
  return result;
 }
 // Render the first stage image from the original rig at display resolution.
 pose(idle,.15/4);
 cam.zoom=span/idleCamera.size;
 cam.position.fromArray(idleCamera.target).addScaledVector(new T.Vector3(...idleCamera.direction),idleCamera.distance);
 cam.lookAt(new T.Vector3(...idleCamera.target));cam.updateProjectionMatrix();
 cam.left=-span*8/9;cam.right=span*8/9;cam.updateProjectionMatrix();
 renderer.setSize(1920,1080);renderer.outputColorSpace=T.SRGBColorSpace;scene.overrideMaterial=null;
 renderer.render(scene,cam);
 const figure=renderer.domElement.toDataURL('image/webp',.96).split(',')[1];
 // Ship just the idle performance; the game viewport samples the skeleton
 // continuously without holding dozens of full-resolution images in memory.
 mixer.stopAllAction();body.updateMatrixWorld(true);
 const converted=new Map();
 for(const m of keep){
  const geo=m.geometry;
  for(const attr of ['position','normal','uv','uv1','tangent']){
   const v=geo.attributes[attr];
   if(!v || v.array instanceof Float32Array)continue;
   const raw=new Float32Array(v.count*v.itemSize);
   for(let j=0;j<v.count;j++)for(let k=0;k<v.itemSize;k++)raw[j*v.itemSize+k]=v.getComponent(j,k);
   geo.setAttribute(attr,new T.BufferAttribute(raw,v.itemSize));
  }
  for(const mat of [].concat(m.material)){
   if(mat.map?.isCompressedTexture){
    const old=mat.map;
    if(!converted.has(old)){
     const map=decompress(old,Infinity,renderer);
     for(const key of ['offset','repeat','center'])map[key].copy(old[key]);
     map.rotation=old.rotation;map.flipY=!old.flipY;map.channel=old.channel;
     converted.set(old,map);
    }
    mat.map=converted.get(old);
   }
  }
 }
 const stageGLB=await new GLTFExporter().parseAsync(body,{binary:true,animations:idle?[idle]:[],onlyVisible:true});
 const bytes=new Uint8Array(stageGLB);let base64='';
 for(let i=0;i<bytes.length;i+=0x6000)base64+=btoa(String.fromCharCode(...bytes.subarray(i,i+0x6000)));
 for(const [old,map] of converted){old.dispose();map.dispose();}
 renderer.setSize(256,256);
 const materials=new Set(),tex=new Set();for(const m of meshes){m.geometry.dispose();for(const mat of [].concat(m.material)){materials.add(mat);for(const v of Object.values(mat))if(v?.isTexture)tex.add(v)}}
 for(const t of tex)t.dispose();for(const m of materials)m.dispose();mixer.stopAllAction();mixer.uncacheRoot(body);
 return {atlas,relief,figure,rig:base64,soles,native_extent:span/1.25,stage:idleCamera,idle_seconds:idle.duration,walk_seconds:walk.duration,run:walk.name,idle:idle.name};
};
