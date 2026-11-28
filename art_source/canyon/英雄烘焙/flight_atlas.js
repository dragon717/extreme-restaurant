import * as T from 'three';

// The dragon's breast is the flight origin. Frame the entire wingspan once,
// so banking and folding wings cannot change either the camera scale or pivot.
export function flightAtlas({body, meshes, pose, idle, walk, renderer, scene, normal, span}) {
  const chest = body.getObjectByName('Spine2') || body.getObjectByName('Spine1');
  if (!chest) throw Error('Missing dragon spine');
  const tile = 160, columns = 16, wingFrames = Math.ceil(walk.duration * 30 / 12) * 12;
  const counts = [12, wingFrames, wingFrames, wingFrames], rows = Math.ceil(counts.reduce((a,b)=>a+b,0)/columns);
  const ground = new T.Vector3(), vertex = new T.Vector3();
  let radius = 0;
  for (const clip of [idle, walk]) for (let frame=0;frame<36;frame++) {
    pose(clip,frame/36);chest.getWorldPosition(ground);
    for (const mesh of meshes.filter(m=>m.visible)) {
      mesh.skeleton?.update();
      for (let i=0;i<mesh.geometry.attributes.position.count;i+=5) {
        mesh.getVertexPosition(i,vertex).applyMatrix4(mesh.matrixWorld).sub(ground);
        radius=Math.max(radius,vertex.length());
      }
    }
  }
  const side = radius * 2.06, camera=new T.OrthographicCamera(-side/2,side/2,side/2,-side/2,.01,span*14);
  const sheets = [tile,tile/2].map(size=>{
    const canvas=document.createElement('canvas');canvas.width=columns*size;canvas.height=rows*size;
    const ctx=canvas.getContext('2d');ctx.imageSmoothingQuality='high';return {canvas,ctx,size};
  });
  sheets[1].ctx.fillStyle='rgb(128,128,255)';sheets[1].ctx.fillRect(0,0,sheets[1].canvas.width,sheets[1].canvas.height);
  renderer.setSize(tile,tile);const soles=[];
  for(let row=0;row<counts.length;row++){
    const yaw=[.14,.14,Math.PI/2,Math.PI-.10][row];
    const direction=new T.Vector3(Math.sin(yaw)*3,.57,Math.cos(yaw)*3).multiplyScalar(span);
    for(let frame=0;frame<counts[row];frame++){
      pose(row?walk:idle,frame/counts[row]);chest.getWorldPosition(ground);
      camera.position.copy(ground).add(direction);camera.lookAt(ground);camera.updateMatrixWorld(true);
      const index=soles.length;soles.push([.5,.5,.5,.5]);
      for(let layer=0;layer<2;layer++){
        const {ctx,size}=sheets[layer];scene.overrideMaterial=layer?normal:null;
        renderer.outputColorSpace=layer?T.LinearSRGBColorSpace:T.SRGBColorSpace;
        renderer.render(scene,camera);ctx.drawImage(renderer.domElement,(index%columns)*size,Math.floor(index/columns)*size,size,size);
      }
    }
  }
  const [atlas,relief]=sheets.map(({canvas})=>canvas.toDataURL('image/webp',.94).split(',')[1]);
  return {atlas,relief,soles,map_frames:counts,map_columns:columns};
}
