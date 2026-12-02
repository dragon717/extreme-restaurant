/* Orthographic cutaway with the restaurant's baked furniture and animated staff sheets. */
(function(global){
    'use strict';
    const VS='attribute vec3 a;attribute vec3 c;uniform vec3 pos,scale,tint;uniform vec4 proj;uniform float rotation;varying vec3 col;void main(){vec3 p=a*scale;float cs=cos(rotation),sn=sin(rotation);p=vec3(cs*p.x-sn*p.z,p.y,sn*p.x+cs*p.z)+pos;gl_Position=vec4((p.x*.94-p.z*.34)*proj.x+proj.z,(p.y*.80-p.z*.56-p.x*.20)*proj.y+proj.w,(-p.z*.72-p.x*.26-p.y*.64)*.027,1.);col=c*tint;}';
    const FS='precision mediump float;varying vec3 col;void main(){gl_FragColor=vec4(col,1.);}';
    const SV='attribute vec2 corner;uniform vec3 pos;uniform vec4 proj;uniform vec2 dim,uvStart,uvSize;varying vec2 uv;void main(){gl_Position=vec4((pos.x*.94-pos.z*.34+corner.x*dim.x)*proj.x+proj.z,(pos.y*.8-pos.z*.56-pos.x*.20+corner.y*dim.y)*proj.y+proj.w,(-pos.z*.72-pos.x*.26-pos.y*.64)*.027-.007,1.);uv=uvStart+vec2(corner.x+.5,1.-corner.y)*uvSize;}';
    const SF='precision mediump float;uniform sampler2D sheet;varying vec2 uv;void main(){vec4 color=texture2D(sheet,uv);if(color.a<.18)discard;gl_FragColor=color;}';
    function program(gl,v,f){
        const out=gl.createProgram();
        for(const pair of [[gl.VERTEX_SHADER,v],[gl.FRAGMENT_SHADER,f]]){
            const sh=gl.createShader(pair[0]);gl.shaderSource(sh,pair[1]);gl.compileShader(sh);
            if(!gl.getShaderParameter(sh,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(sh));
            gl.attachShader(out,sh);
        }
        gl.linkProgram(out);if(!gl.getProgramParameter(out,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(out));return out;
    }
    function box(){
        const b=[];const faces=[[[0,1,3,2],.70],[[4,6,7,5],.85],[[0,4,5,1],.68],[[2,3,7,6],1],[[0,2,6,4],.74],[[1,5,7,3],.9]];
        for(const face of faces)for(const index of [0,1,2,0,2,3]){
            const i=face[0][index];b.push((i&1)-.5,(i>>1)&1,(i>>2)-.5,face[1],face[1],face[1]);
        }
        return b;
    }
    class Room3D {
        constructor(canvas){
            this.canvas=canvas;this.gl=canvas.getContext('webgl',{alpha:false,antialias:true,powerPreference:'low-power'});
            if(!this.gl)throw Error('设备未提供 WebGL。');
            this.models={};this.sheets={};this.lost=false;this.init();
            canvas.addEventListener('webglcontextlost',e=>{e.preventDefault();this.lost=true;});
            canvas.addEventListener('webglcontextrestored', () => {
                this.models = {};
                this.sheets = {};
                try {
                    this.init();
                    this.lost = false;
                } catch (error) {
                    this.lost = true;
                }
            });
        }
        init(){
            const g=this.gl;this.p=program(g,VS,FS);this.s=program(g,SV,SF);
            const locations=(p,attrs,uniforms)=>{const loc={};attrs.forEach(k=>loc[k]=g.getAttribLocation(p,k));uniforms.forEach(k=>loc[k]=g.getUniformLocation(p,k));return loc;};
            this.m=locations(this.p,['a','c'],['pos','scale','tint','proj','rotation']);
            this.u=locations(this.s,['corner'],['pos','proj','dim','uvStart','uvSize','sheet']);
            const upload=(a)=>{const buf=g.createBuffer();g.bindBuffer(g.ARRAY_BUFFER,buf);g.bufferData(g.ARRAY_BUFFER,new Float32Array(a),g.STATIC_DRAW);return {buf,n:a.length/6};};
            this.models.box=upload(box());
            for(const name of Object.keys(global.TavernModels)){
                const b=atob(global.TavernModels[name]),v=new Float32Array(b.length);
                for(let i=0;i<b.length;i+=6){
                    v[i]=b.charCodeAt(i)/255-.5;v[i+1]=b.charCodeAt(i+1)/255;v[i+2]=b.charCodeAt(i+2)/255-.5;
                    for(let j=3;j<6;j++)v[i+j]=b.charCodeAt(i+j)/255;
                }
                this.models[name]=upload(v);
            }
            this.quad=upload([-.5,0,.5,0,.5,1,-.5,0,.5,1,-.5,1]).buf;
            g.enable(g.DEPTH_TEST);g.depthFunc(g.LEQUAL);g.enable(g.BLEND);g.blendFunc(g.SRC_ALPHA,g.ONE_MINUS_SRC_ALPHA);
        }
        unit(asset){
            if(this.sheets[asset])return this.sheets[asset];
            const g=this.gl,entry={ready:false};this.sheets[asset]=entry;
            const img=new Image();img.onload=()=>{
                if(this.lost||this.sheets[asset]!==entry)return;
                entry.tex=g.createTexture();g.bindTexture(g.TEXTURE_2D,entry.tex);g.texImage2D(g.TEXTURE_2D,0,g.RGBA,g.RGBA,g.UNSIGNED_BYTE,img);
                g.texParameteri(g.TEXTURE_2D,g.TEXTURE_MIN_FILTER,g.LINEAR);g.texParameteri(g.TEXTURE_2D,g.TEXTURE_MAG_FILTER,g.LINEAR);
                g.texParameteri(g.TEXTURE_2D,g.TEXTURE_WRAP_S,g.CLAMP_TO_EDGE);g.texParameteri(g.TEXTURE_2D,g.TEXTURE_WRAP_T,g.CLAMP_TO_EDGE);
                entry.cols=global.TavernCatalog.frames[asset][0];entry.rows=Math.round(img.height/(img.width/entry.cols));entry.ready=true;
            };img.src='./assets/'+asset+'-walk.webp';return entry;
        }
        drawMesh(name,x,y,z,sx,sy,sz,color,angle){
            const g=this.gl,l=this.m,model=this.models[name];g.bindBuffer(g.ARRAY_BUFFER,model.buf);
            g.vertexAttribPointer(l.a,3,g.FLOAT,false,24,0);g.vertexAttribPointer(l.c,3,g.FLOAT,false,24,12);
            g.uniform3f(l.pos,x,y,z);g.uniform3f(l.scale,sx,sy,sz);g.uniform3fv(l.tint,color||[1,1,1]);g.uniform1f(l.rotation,angle||0);g.drawArrays(g.TRIANGLES,0,model.n);
        }
        projection(){
            const c=this.canvas,r=c.getBoundingClientRect(),d=Math.min(global.devicePixelRatio||1,1.6);
            const w=Math.max(1,Math.round(r.width*d)),h=Math.max(1,Math.round(r.height*d));
            if(c.width!==w||c.height!==h){c.width=w;c.height=h;}
            const span=Math.max(16.8,10*w/h),sx=2/span,sy=sx*w/h;
            return [sx,sy,-(7*.94-7*.34)*sx,(7*.56+7*.2-.6)*sy];
        }
        project(x,y,z){
            const p=this.projection(),r=this.canvas.getBoundingClientRect();
            return [(1+(x*.94-z*.34)*p[0]+p[2])*r.width/2,(1-(y*.80-z*.56-x*.20)*p[1]-p[3])*r.height/2];
        }
        tileAt(x,y){
            let best=null,dist=Infinity;
            for(let z=7;z<=13;z++)for(let i=2;i<=12;i++){
                const p=this.project(i,0,z),d=Math.hypot(x-p[0],y-p[1]);if(d<dist){dist=d;best=[i,z];}
            }
            return dist<Math.max(16,this.canvas.clientWidth*.035)?best:null;
        }
        sprite(asset,x,z,t,moving){
            const g=this.gl,u=this.u,im=this.unit(asset);if(!im.ready)return;
            const anim=global.TavernCatalog.frames[asset][1],count=moving?anim[1]:anim[0];
            const frame=(moving?anim[0]:0)+Math.floor(t*9)%count;
            g.bindTexture(g.TEXTURE_2D,im.tex);g.uniform2f(u.uvStart,(frame%im.cols)/im.cols,Math.floor(frame/im.cols)/im.rows);
            g.uniform2f(u.uvSize,1/im.cols,1/im.rows);g.uniform2f(u.dim,2.25,2.25);g.uniform3f(u.pos,x,0,z);g.drawArrays(g.TRIANGLES,0,6);
        }
        render(save,service,time,chosen){
            if(this.lost)return;
            const g=this.gl,proj=this.projection(),night=!service,light=night?.77:1;
            g.viewport(0,0,this.canvas.width,this.canvas.height);g.clearColor(night?.12:.27,night?.20:.36,night?.18:.29,1);g.clear(g.COLOR_BUFFER_BIT|g.DEPTH_BUFFER_BIT);
            g.useProgram(this.p);g.uniform4fv(this.m.proj,proj);g.enableVertexAttribArray(this.m.a);g.enableVertexAttribArray(this.m.c);
            const mesh=(name,x,y,z,w,h,d,col,rot)=>this.drawMesh(name,x,y,z,w,h,d,(col||[1,1,1]).map(v=>v*light),rot);
            mesh('box',6.5,-.7,7,14,.65,14,[.32,.26,.18]);
            for(let i=0;i<14;i++)mesh('box',6.5,-.11, .55+i,13.95,.11,.97,i<6?[.62,.64,.53]:i%2?[.68,.51,.32]:[.74,.57,.37]);
            mesh('box',6.6,0,.15,14,1.8,.28,[.60,.47,.29]);mesh('box',13.45,0,7,.28,1.5,14,[.55,.43,.27]);
            for(let i=0;i<15;i+=3){mesh('box',i-.25,0,.05,.19,2.2,.32,[.31,.23,.14]);}
            mesh('box',6.75,1.8,.1,14.1,.18,.40,[.34,.24,.14]);
            mesh('stove',2.6,0,2.4,1.55,1.15,1.2);mesh('stove',5.1,0,2.4,1.55,1.15,1.2);
            mesh('order',8,0,3,1.6,1.1,1.1);mesh('pass',10.3,0,3,1.7,1.05,1.05);
            mesh('plant',11.9,0,1.1,1.5,1.7,.75);mesh('cash',1.9,0,9.8,1.25,1,1.15);
            for(const x of [1,6.5,12])mesh('lamp',x,1,.4,.55,1,.55,[1.12,1.03,.76]);
            for(let i=0;i<save.tables.length;i++){
                const p=save.tables[i];if(i===chosen)mesh('box',p[0],.01,p[1],1.85,.03,1.65,[.96,.74,.29]);
                mesh('table',p[0],0,p[1],1.5,.85,1.25);
                mesh('chair',p[0]-.72,0,p[1]+.53,.48,.70,.54,undefined,-.50);
                mesh('chair',p[0]+.72,0,p[1]-.57,.48,.70,.54,undefined,2.6);
            }
            g.disableVertexAttribArray(this.m.a);g.disableVertexAttribArray(this.m.c);g.useProgram(this.s);g.uniform4fv(this.u.proj,proj);
            g.bindBuffer(g.ARRAY_BUFFER,this.quad);g.enableVertexAttribArray(this.u.corner);g.vertexAttribPointer(this.u.corner,2,g.FLOAT,false,0,0);
            g.activeTexture(g.TEXTURE0);g.uniform1i(this.u.sheet,0);
            if(service){
                service.guests.forEach(customer=>{if(customer.stage!=='gone')this.sprite(customer.look,customer.pos[0]-.42,customer.pos[1]+.45,time,customer.stage==='walk'||customer.stage==='leave');});
                service.people.forEach(p=>this.sprite(p.id==='minion'?'MeleeMinion':global.TavernCatalog.heroes[p.id].asset,p.pos[0],p.pos[1],time,p.task!=='idle'&&p.task!=='cook'));
            }else save.lineup.forEach((v,i)=>this.sprite(global.TavernCatalog.heroes[v.id].asset,2.7+i*1.95,v.role==='chef'?3.8:6.2,time,false));
            g.disableVertexAttribArray(this.u.corner);
        }
    }
    class Room2D {
        constructor(canvas) {
            this.canvas = canvas;
            this.context = canvas.getContext('2d');
            this.sheets = {};
        }
        layout() {
            const width = this.canvas.clientWidth;
            const height = this.canvas.clientHeight;
            const tile = Math.min((width - 16) / 14, (height - 18) / 14);
            return {width, height, tile, left: (width - tile * 14) / 2, top: (height - tile * 14) / 2};
        }
        tileAt(x, y) {
            const {tile, left, top} = this.layout();
            const column = Math.round((x - left) / tile);
            const row = Math.round((y - top) / tile);
            return column >= 2 && column <= 12 && row >= 7 && row <= 13 ? [column, row] : null;
        }
        sprite(asset, x, y, size, time, moving, color) {
            const ctx = this.context;
            let image = this.sheets[asset];
            if (!image) {
                image = this.sheets[asset] = new Image();
                image.src = './assets/' + asset + '-walk.webp';
            }
            if (image.complete && image.naturalWidth > 0) {
                const [columns, counts] = global.TavernCatalog.frames[asset];
                const cell = image.naturalWidth / columns;
                const frame = (moving ? counts[0] : 0) + Math.floor(time * 9) % counts[moving ? 1 : 0];
                ctx.drawImage(image, frame % columns * cell, Math.floor(frame / columns) * cell,
                    cell, cell, x - size / 2, y - size * .82, size, size);
                return;
            }
            ctx.fillStyle = color;
            ctx.beginPath();
            ctx.arc(x, y - size * .22, size * .15, 0, Math.PI * 2);
            ctx.fill();
        }
        render(save, service, time, selected) {
            const ctx = this.context;
            const {width, height, tile, left, top} = this.layout();
            if (!ctx || tile <= 0) return;
            const scale = Math.min(global.devicePixelRatio || 1, 1.6);
            const pixelWidth = Math.round(width * scale);
            const pixelHeight = Math.round(height * scale);
            if (this.canvas.width !== pixelWidth || this.canvas.height !== pixelHeight) {
                this.canvas.width = pixelWidth;
                this.canvas.height = pixelHeight;
            }
            ctx.setTransform(scale, 0, 0, scale, 0, 0);
            ctx.fillStyle = service ? '#385240' : '#253c31';
            ctx.fillRect(0, 0, width, height);
            ctx.save();
            ctx.translate(left, top);
            ctx.scale(tile, tile);
            ctx.fillStyle = service ? '#a97d4b' : '#775e42';
            ctx.fillRect(0, 0, 14, 14);
            ctx.fillStyle = '#616c54';
            ctx.fillRect(0, 0, 14, 5.5);
            ctx.strokeStyle = '#473e2d';
            ctx.lineWidth = .07;
            for (let row = 1; row < 14; row++) {
                ctx.beginPath();
                ctx.moveTo(0, row);
                ctx.lineTo(14, row);
                ctx.stroke();
            }
            ctx.fillStyle = '#4b3727';
            ctx.fillRect(0, 0, 14, .33);
            ctx.fillRect(13.65, 0, .35, 14);
            ctx.textAlign = 'center';
            ctx.textBaseline = 'middle';
            ctx.font = '600 .62px sans-serif';
            const station = (name, x, y, color) => {
                ctx.fillStyle = color;
                ctx.fillRect(x - .9, y - .42, 1.8, .84);
                ctx.fillStyle = '#fff0ce';
                ctx.fillText(name, x, y);
            };
            station('灶台', 2.6, 2.4, '#7c4e2f');
            station('灶台', 5.1, 2.4, '#7c4e2f');
            station('订单口', 8, 3.3, '#784c32');
            station('出餐口', 10.3, 3.3, '#406149');
            station('收银台', 1.9, 9.8, '#845d36');
            save.tables.forEach(([x, y], index) => {
                const occupied = service && service.stations[index].guest;
                ctx.fillStyle = selected === index ? '#e8bd68' : occupied ? '#956c41' : '#63452e';
                ctx.fillRect(x - .47, y - .39, .94, .78);
                ctx.fillStyle = selected === index ? '#3b281c' : '#ffebc1';
                ctx.fillText(String(index + 1), x, y);
            });
            const draw = (asset, x, y, moving, color) => this.sprite(asset, x, y, 1.7, time, moving, color);
            if (service) {
                service.guests.forEach(guest => {
                    if (guest.stage !== 'gone') draw(guest.look, guest.pos[0], guest.pos[1], true, '#c3d2ac');
                });
                service.people.forEach(worker => {
                    const hero = global.TavernCatalog.heroes[worker.id];
                    draw(hero ? hero.asset : 'MeleeMinion', worker.pos[0], worker.pos[1],
                        worker.task !== 'idle' && worker.task !== 'cook', '#f2cc75');
                });
            } else {
                save.lineup.forEach((worker, index) => {
                    draw(global.TavernCatalog.heroes[worker.id].asset, 2.7 + index * 1.95,
                        worker.role === 'chef' ? 3.8 : 6.2, false, '#f2cc75');
                });
            }
            ctx.restore();
        }
    }

    class Room {
        constructor(webglCanvas, fallbackCanvas) {
            this.fallback = new Room2D(fallbackCanvas);
            this.webgl = null;
            try {
                this.webgl = new Room3D(webglCanvas);
            } catch (error) {
                // A WebView may provide Canvas2D while disabling WebGL.
            }
            this.canvas = null;
            this.selectRenderer();
            webglCanvas.addEventListener('webglcontextlost', () => this.selectRenderer(), false);
            webglCanvas.addEventListener('webglcontextrestored', () => this.selectRenderer(), false);
            if (!this.webgl) webglCanvas.hidden = true;
        }
        selectRenderer() {
            this.renderer = this.webgl && !this.webgl.lost ? this.webgl : this.fallback;
            this.canvas = this.renderer.canvas;
            this.fallback.canvas.hidden = this.renderer !== this.fallback;
            if (this.webgl) this.webgl.canvas.hidden = this.renderer !== this.webgl;
        }
        render(save, service, time, selected) {
            this.renderer.render(save, service, time, selected);
        }
        tileAt(x, y) {
            return this.renderer.tileAt(x, y);
        }
    }
    global.TavernRoom = Room;
})(window);
