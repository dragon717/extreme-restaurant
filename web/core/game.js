(function(){
    'use strict';
    const C=window.TavernCatalog,S=window.TavernSim,store=window.TavernStore;
    const el=id=>document.getElementById(id), txt=(id,value)=>{el(id).textContent=value;};
    const button=(text,action,css)=>{const b=document.createElement('button');b.textContent=text;if(css)b.className=css;b.addEventListener('click',action);return b;};
    const clear=n=>{while(n.firstChild)n.removeChild(n.firstChild);};
    const asset=name=>'./assets/'+name+'.webp';
    let save=S.fresh(),draft=[],service=null,room=null,speed=1,selected=-1,screen='welcome',last=0,clock=0,hudTime=0,needsDraw=true,savedOK=true;
    function persist(){store.write(save).then(ok=>{savedOK=ok;if(!ok)txt('feedback','当前环境仅能保留本次游玩进度。');});}
    function screenAt(id){screen=id;['welcome','roster','hall'].forEach(s=>el(s).hidden=s!==id);needsDraw=true;window.scrollTo(0,0);}
    function top(){txt('date','第 '+save.day+' 天');txt('gold',save.gold+' 金');}
    function modal(kicker,title,body,actions){
        txt('dialogKicker',kicker);txt('dialogTitle',title);const panel=el('dialogBody');clear(panel);clear(el('dialogActions'));
        if(typeof body==='string'){const p=document.createElement('p');p.textContent=body;panel.appendChild(p);}else panel.appendChild(body);
        actions.forEach(a=>el('dialogActions').appendChild(button(a[0],a[1],a[2])));el('dialog').hidden=false;
    }
    function close(){el('dialog').hidden=true;needsDraw=true;}
    function artBody(image,caption){
        const d=document.createElement('div'),open=button('',()=>{const img=el('lightbox').querySelector('img');img.src=image;img.alt=caption;el('lightbox').hidden=false;el('lightbox').focus();},'poster');
        open.setAttribute('aria-label','放大海报');const img=new Image();img.src=image;img.alt=caption;open.appendChild(img);d.appendChild(open);
        const text=document.createElement('p');text.textContent=caption;d.appendChild(text);return d;
    }
    function showPlate(key,cb,cta){const p=C.stories[key];modal('河港夜市 · 经营手记',p[0],artBody(asset(key),p[1]),[[cta||'收进营业簿',cb,'primary']]);}
    function records(){
        const list=document.createElement('div');list.className='rows';
        save.history.slice().reverse().forEach(r=>{let p=document.createElement('div');p.textContent='第 '+r.day+' 天 · 接待 '+r.served+' 位 · 收入 '+r.income+' 金';list.appendChild(p);});
        save.stories.forEach(k=>list.appendChild(button(C.stories[k][0]+'　查看海报',()=>showPlate(k,records,'返回营业簿'))));
        if(!list.children.length)list.textContent='第一天的收入与接待人数，会在打烊后记在这里。';
        modal('柜台下的账本','营业簿',list,[['合上',close]]);
    }
    function lineScreen(){draft=save.lineup.map(s=>Object.assign({},s));screenAt('roster');lineUI();}
    function lineUI(){
        const parent=el('heroes');clear(parent);
        C.ids.forEach(id=>{
            const h=C.heroes[id],slot=draft.find(s=>s.id===id),box=document.createElement('div');box.className='hero'+(slot?' chosen':'');
            const b=button('',()=>{
                if(slot)draft.splice(draft.indexOf(slot),1);
                else if(draft.length<5){
                    let role=h.roles.find(r=>draft.filter(s=>s.role===r).length<(r==='chef'?2:4));
                    if(!role)return;draft.push({id,role});
                }
                lineUI();
            });
            b.setAttribute('aria-pressed',slot?'true':'false');b.setAttribute('aria-label',h.name+(slot?' 已当班':' 加入当班'));
            if(!slot&&(draft.length===5||!h.roles.some(r=>draft.filter(s=>s.role===r).length<(r==='chef'?2:4))))b.disabled=true;
            const image=new Image();image.src=asset(id);image.alt='';const name=document.createElement('b');name.textContent=h.name;
            const role=document.createElement('small');role.textContent=(slot?'✓ ':'')+(slot?(slot.role==='chef'?'后厨':'前厅'):h.roles.map(v=>v==='chef'?'后厨':'前厅').join(' / '));
            b.append(image,name,role);box.appendChild(b);
            if(slot&&h.roles.length>1){const rb=button('交换岗位',()=>{const other=slot.role==='chef'?'waiter':'chef';if(draft.filter(s=>s.role===other).length<(other==='chef'?2:4))slot.role=other;lineUI();},'role');box.appendChild(rb);}
            parent.appendChild(box);
        });
        txt('seats',draft.length+' / 5 当班');el('confirm').disabled=!S.validLine(draft);
    }
    function hall(){
        screenAt('hall');if(!room){
            try{room=new window.TavernRoom(el('world'));}catch(e){txt('sceneCaption','当前设备未能开启 3D 画面，仍可经营与结算。');}
        }
        top();refresh();if(save.phase==='report'){afterDay();return;}if(save.phase==='ended'){ending();return;}
        if(save.guide){modal('跑堂 · 阿禾','老板，这边走。','靠后两座灶台中间是订单口，右边是出餐口。前厅把客人的单交进去，再从出餐口端菜。你先选好菜谱，开门后我来跑堂。',[['记住了',()=>{save.guide=false;close();persist();},'primary']]);}
    }
    function refresh(){
        const live=!!service&&!service.closed;
        txt('phase',live?'开门营业':'打烊备店');txt('season',['春 · 河港初晴','夏 · 长街晚风','秋 · 雨后石桥','冬 · 门前灯火'][Math.min(3,Math.floor((save.day-1)/7))]);
        const rent=C.rents.find(r=>r.day>=save.day);txt('rent',rent?'第 '+rent.day+' 天交租 '+rent.amount+' 金':'房租已结清');
        el('prep').hidden=live;el('skills').hidden=!live;el('speed').disabled=!live;txt('speed',speed===1?'原速':speed+' 倍速');
        txt('queueCount',live?service.queue.length:0);txt('foodCount',live?service.orders.length+service.meals.length:0);txt('served',live?service.served:0);txt('income',live?service.income:0);
        el('clock').firstElementChild.style.width=(live?Math.min(100,service.t/C.duration*100):0)+'%';
        if(room)txt('sceneCaption',live?(service.dayEvents.map(e=>e.name).join(' · ')||'伙计正在接单出餐'):'备店时点一张桌，再点空地可挪桌');
        if(live)for(const b of el('skills').children){
            const h=C.heroes[b.dataset.id],left=Math.ceil((service.cooldowns[b.dataset.id]||0)-service.t);b.disabled=left>0;b.textContent=h.name+' · '+(left>0?left+' 秒':h.skill);
        }
        top();
    }
    function postNotice(index,events,done){
        if(index>=events.length){close();done();return;}
        const e=events[index];modal('门口告示 · 第 '+save.day+' 天',e.name,artBody(asset(e.id+'-notice'),e.description),[['揭下告示',()=>postNotice(index+1,events,done),'primary']]);
    }
    function open(){
        if(service||save.phase!=='night')return;
        postNotice(0,S.events(save.day).filter(e=>e.notice&&e.day===save.day),()=>{
            persist();service=new S.Service(save);speed=1;selected=-1;clear(el('skills'));txt('feedback','');
            save.lineup.forEach(slot=>{const b=button('',()=>{if(service&&service.use(slot.id)){txt('feedback',C.heroes[slot.id].name+' · '+C.heroes[slot.id].skill);refresh();}});b.dataset.id=slot.id;el('skills').appendChild(b);});
            refresh();
        });
    }
    function afterDay(){
        service=null;refresh();
        if(save.pending.length){showPlate(save.pending[0],()=>{save.pending.shift();persist();afterDay();},save.pending.length>1?'翻到下一幕':'打开营业复盘');return;}
        const r=save.history[save.history.length-1];if(!r)return;
        const text='今天有 '+r.served+' 位客人结账，收入 '+r.income+' 金。平均等餐 '+r.wait+' 秒。'+(r.rent?(r.paid?'已交房租 ':'房租未能结清，需 ')+r.rent+' 金。':'');
        modal('河港夜市 · 第 '+r.day+' 天','打烊，算算今天的账。',text,[[r.ending?'合上本季营业簿':'准备明天',()=>{
            if(r.ending){save.phase='ended';persist();ending();}
            else{save.day++;save.phase='night';persist();close();hall();}
        },'primary']]);
    }
    function ending(){
        const r=save.history[save.history.length-1];
        modal('营业簿 · 终章',r&&r.ending==='win'?'第四张收据':'最后一次打烊',r&&r.ending==='win'?'第 28 天的租金结清了。伙计把凳子翻回桌上，门廊还留着一盏灯。':'账上的金币不够付清房租，这次经营告一段落。',[
            ['翻看手记',()=>{const body=document.createElement('div');body.className='rows';save.stories.forEach(k=>body.appendChild(button(C.stories[k][0],()=>showPlate(k,ending,'返回'))));if(!body.children.length)body.textContent='还没有收录故事画。';modal('收好的插画','经营手记',body,[['返回',ending]]);}],
            ['重新开店',()=>{modal('新营业簿','另开一局？','这会替换当前设备上的本季经营进度。',[['保留',ending],['开新局',()=>{save=S.fresh();persist();close();lineScreen();},'primary']]);},'primary']]);
    }
    function menu(){
        const list=document.createElement('div');list.className='rows';
        C.recipes.filter(r=>r.offer_from_day<=save.day).forEach(r=>{
            const owned=save.bought.includes(r.id);
            const b=button(r.name+'　'+r.base_value+' 金 / 份　'+(save.menu===r.id?'供应中':owned?'换上':'解锁 '+r.unlock_cost+' 金'),()=>{
                if(!owned){if(save.gold<r.unlock_cost)return;save.gold-=r.unlock_cost;save.bought.push(r.id);}
                save.menu=r.id;persist();top();menu();
            });b.disabled=(!owned&&save.gold<r.unlock_cost)||save.menu===r.id;list.appendChild(b);
        });modal('开店前 · 厨房','今日菜谱',list,[['收好菜单',close,'primary']]);
    }
    el('begin').disabled=true;store.read().then(v=>{save=S.recover(v);top();txt('begin',save.lineup.length?'翻开营业簿':'推门进店');el('begin').disabled=false;});
    el('begin').onclick=()=>save.lineup.length?hall():lineScreen();el('arrange').onclick=lineScreen;
    el('back').onclick=()=>save.lineup.length?hall():screenAt('welcome');el('confirm').onclick=()=>{if(!S.validLine(draft))return;save.lineup=draft.map(s=>Object.assign({},s));persist();hall();};
    el('open').onclick=open;el('journal').onclick=records;el('menu').onclick=menu;el('speed').onclick=()=>{speed=speed===1?2:speed===2?4:1;refresh();};
    el('lightbox').onclick=()=>el('lightbox').hidden=true;document.addEventListener('keydown',e=>{if(e.key==='Escape'&&!el('lightbox').hidden)el('lightbox').hidden=true;});
    el('world').addEventListener('click',e=>{
        if(!room||service||save.phase!=='night')return;
        const bounds=el('world').getBoundingClientRect(),p=room.tileAt(e.clientX-bounds.left,e.clientY-bounds.top);if(!p)return;
        const index=save.tables.findIndex(t=>t[0]===p[0]&&t[1]===p[1]);
        if(index>=0){selected=index;txt('feedback','已选餐桌 '+(index+1)+'，点空地放下。');}
        else if(selected>=0){if(p[0]===2&&p[1]===10)return;save.tables[selected]=p;selected=-1;persist();txt('feedback','餐桌已挪好。');}
        needsDraw=true;
    });
    function frame(now){
        const dt=Math.min(.12,Math.max(0,(now-last)/1000));last=now;
        if(screen==='hall'&&!document.hidden){
            const playing=service&&!service.closed&&el('dialog').hidden;
            if(playing){
                let left=dt*speed;while(left>0&&!service.closed){const step=Math.min(.08,left);service.tick(step);left-=step;}
                if(service.closed){persist();afterDay();}
            }
            clock+=dt;hudTime+=dt;
            if(room&&(needsDraw||clock>=1/24) && el('dialog').hidden){room.render(save,service,now/1000,selected);needsDraw=false;clock=0;}
            if(hudTime>.18){refresh();hudTime=0;if(!savedOK&&!el('feedback').textContent)txt('feedback','当前环境仅保留本次进度。');}
        }
        requestAnimationFrame(frame);
    }
    requestAnimationFrame(frame);
})();
