/* Night planning and the tick-based service loop for the ten-hero H5 edition. */
(function (global) {
    'use strict';
    const C = global.TavernCatalog;
    const distance = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);
    function events(day) {
        return C.calendar.filter(e => e.day <= day && day < e.day + (e.duration_days || 1))
            .map(e => Object.assign({id:e.event, day:e.day, end:e.day + (e.duration_days || 1) - 1}, C.events[e.event]));
    }
    function fresh() {
        return {version:1, day:1, gold:C.initialGold, phase:'night', lineup:[], menu:C.recipes[0].id,
            bought:[C.recipes[0].id], tables:C.tables.map(t=>t.slice()), history:[], stories:[], pending:[], guide:true};
    }
    function validLine(line) {
        return Array.isArray(line) && line.length === 5 && new Set(line.map(s=>s.id)).size === 5 &&
            line.every(s=>C.heroes[s.id] && C.heroes[s.id].roles.indexOf(s.role)>=0) &&
            line.filter(s=>s.role==='chef').length <= 2 && line.filter(s=>s.role==='waiter').length <= 4;
    }
    function recover(value) {
        if (!value || value.version!==1 || !Number.isInteger(value.day) || value.day<1 || value.day>28 ||
            !Number.isFinite(value.gold) || !['night','report','ended'].includes(value.phase) ||
            !Array.isArray(value.tables) || value.tables.length!==C.tables.length ||
            !value.tables.every(p=>Array.isArray(p)&&p.length===2&&p.every(Number.isFinite)) ||
            !Array.isArray(value.bought)||!C.recipes.some(r=>r.id===value.menu)||!Array.isArray(value.history) ||
            !Array.isArray(value.stories)||!Array.isArray(value.pending) || !(validLine(value.lineup)||Array.isArray(value.lineup)&&!value.lineup.length)) return fresh();
        return value;
    }
    function move(actor, target, dt, speed) {
        const d=distance(actor.pos,target), step=speed*dt;
        if(d<=step || d<.001){actor.pos=target.slice();return true;}
        actor.pos=[actor.pos[0]+(target[0]-actor.pos[0])*step/d, actor.pos[1]+(target[1]-actor.pos[1])*step/d]; return false;
    }
    class Service {
        constructor(save) {
            if(!validLine(save.lineup)) throw Error('需要五位当班英雄');
            this.save=save;this.t=0;this.closed=false;this.recipe=C.recipes.find(r=>r.id===save.menu);
            this.events=events(save.day);this.guests=[];this.orders=[];this.meals=[];this.queue=[];
            this.stations=save.tables.map((pos,i)=>({pos:pos.slice(),index:i,guest:null}));
            this.pass=[10,4];this.order=[8,4];this.door=[.7,10.7];this.people=[];this.effects={};this.cooldowns={};
            this.income=0;this.served=0;this.lost=0;this.elapsedWait=0;this.rng=1009+7919*save.day;
            const rate=this.events.reduce((r,e)=>r*(e.regular_traffic_multiplier||1)*(1+Number((e.traffic||{}).normal||0)),1);
            const count=Math.max(10,Math.round((C.baseCustomers+save.day*.95)*rate));
            this.arrivals=Array.from({length:count},(_,i)=>Math.max(.1,(i+this.random()*.72)/count*(C.duration-9)));
            this.bonus=this.events.reduce((sum,e)=>sum+(e.payment_pct||0),0);
            this.grant=this.events.reduce((sum,e)=>sum+(e.day===save.day && e.notice && e.notice.grant ? e.notice.grant.gold||0:0),0);
            this.specials=[];
            this.events.forEach(e=>{
                (e.special_visits||[]).filter(v=>e.day+v.day_offset===save.day).forEach(v=>{
                    for(let i=0;i<v.size;i++)this.specials.push({time:v.spawn_seconds+i*.25,kind:e.special_guest});
                });
                if(e.arrival_peak){
                    const peak=e.arrival_peak;
                    for(let i=0;i<Math.round(count*peak.share);i++)this.arrivals[i]=(peak.start_minute-480+this.random()*(peak.end_minute-peak.start_minute))/960*C.duration;
                }
            });
            this.arrivals.sort((a,b)=>a-b);this.specials.sort((a,b)=>a.time-b.time);
            save.lineup.forEach(slot=>this.addWorker(slot.id,slot.role));
            for(const role of ['chef','waiter'])while(this.people.filter(s=>s.role===role).length<(role==='chef'?2:4))this.addWorker('minion',role);
            this.dayEvents=this.events.filter(e=>e.notice);
        }
        random(){this.rng=(Math.imul(this.rng,1664525)+1013904223)>>>0;return this.rng/4294967296;}
        addWorker(id,role){
            const index=this.people.filter(s=>s.role===role).length;
            const pos=role==='chef'?[3+index*2,3]:[4+index*1.5,6];
            this.people.push({id,role,pos:pos.slice(),home:pos,task:'idle',guest:null,dest:pos.slice(),clock:0});
        }
        active(name){return (this.effects[name]||0)>this.t;}
        use(id){
            if(this.closed || !this.save.lineup.some(s=>s.id===id) || (this.cooldowns[id]||0)>this.t)return false;
            const hero=C.heroes[id], type=hero.ability;
            this.cooldowns[id]=this.t+(hero.cooldown||24);
            this.effects[type]=this.t+8;
            if(type==='finish')this.people.filter(p=>p.task==='cook').forEach(p=>{p.clock=Math.min(.3,p.clock);});
            if(type==='deliver') this.meals.filter(g=>!g.worker).forEach(g=>{g.express=true;});
            return true;
        }
        tick(dt){
            if(this.closed)return;this.t+=dt;
            while(this.arrivals.length&&this.arrivals[0]<=this.t){this.arrivals.shift();this.arrive('regular');}
            while(this.specials.length&&this.specials[0].time<=this.t)this.arrive(this.specials.shift().kind);
            for(const table of this.stations){
                if(table.guest||!this.queue.length)continue;
                const g=this.queue.shift();g.table=table;table.guest=g;g.stage='walk';
            }
            for(const g of this.guests){
                g.clock+=dt;
                if(g.stage==='walk' && move(g,g.table.pos,dt,2.8)){g.stage='choose';g.clock=0;}
                if(g.stage==='choose'&&g.clock>=C.guest.choose_seconds){g.stage='order';g.clock=0;}
                if(['order','ticket','kitchen','meal'].includes(g.stage))g.wait+=dt*(this.active('calm')?.55:1);
                if(g.stage==='order' && !g.worker && g.wait>36){this.leave(g,false);continue;}
                if(g.stage==='eat'&&g.clock>=C.guest.eat_seconds){this.leave(g,true);continue;}
                if(g.stage==='leave'&&move(g,this.door,dt,3))g.stage='gone';
            }
            this.people.forEach(p=>p.role==='waiter'?this.waiter(p,dt):this.chef(p,dt));
            if(!this.arrivals.length && !this.specials.length && this.guests.every(g=>g.stage==='gone') || this.t>=C.duration+70)this.settle();
        }
        arrive(kind){
            const g={id:this.guests.length,kind,stage:'queue',clock:0,wait:0,pos:this.door.slice(),table:null,worker:null,look:this.random()>.5?'CasterMinion':'MeleeMinion'};
            this.guests.push(g);this.queue.push(g);
        }
        leave(g,paid){
            if(paid){const tip=g.wait<18?Math.round(this.recipe.base_value*.15):0;this.income+=Math.round(this.recipe.base_value*(1+this.bonus))+(g.kind==='food_inspector'&&g.wait>28?0:tip);this.served++;this.elapsedWait+=g.wait;}
            else this.lost++;
            g.stage='leave';g.table.guest=null;g.worker=null;
        }
        take(p,g,task,dest){p.guest=g;g.worker=p;p.task=task;p.dest=dest.slice();}
        free(p){if(p.guest)p.guest.worker=null;p.guest=null;p.task='idle';}
        waiter(p,dt){
            if(p.task==='idle'){
                const meal=this.meals.find(g=>!g.worker);
                const ticket=this.guests.find(g=>g.stage==='order'&&!g.worker);
                if(meal)this.take(p,meal,'pickup',this.pass);
                else if(ticket)this.take(p,ticket,'order',ticket.table.pos);
                else{move(p,p.home,dt,2);return;}
            }
            const g=p.guest,speed=C.movement.waiter_speed*(this.active('rush')?1.9:1)*(this.active('serve')?1.35:1)*(g.express?1.5:1);
            if(!move(p,p.dest,dt,speed))return;
            if(p.task==='order'){g.stage='ticket';p.task='ticket';p.dest=this.order.slice();}
            else if(p.task==='ticket'){g.stage='kitchen';this.orders.push(g);this.free(p);}
            else if(p.task==='pickup'){this.meals.splice(this.meals.indexOf(g),1);p.task='deliver';p.dest=g.table.pos.slice();}
            else if(p.task==='deliver'){g.stage='eat';g.clock=0;this.free(p);}
        }
        chef(p,dt){
            if(p.task==='idle'){
                if(!this.orders.length){move(p,p.home,dt,2);return;}
                this.take(p,this.orders.shift(),'cookTrip',p.home);
            }
            if(p.task==='cook'){p.clock-=dt*(this.active('fire')||this.active('heat')?1.8:1);if(p.clock>0)return;p.task='plate';p.dest=this.pass.slice();}
            if(!move(p,p.dest,dt,C.movement.chef_speed))return;
            if(p.task==='cookTrip'){p.task='cook';p.clock=this.recipe.cook_seconds/this.recipe.batch_yield;}
            else if(p.task==='plate'){p.guest.stage='meal';this.meals.push(p.guest);this.free(p);}
        }
        settle(){
            if(this.closed)return;this.closed=true;
            const s=this.save, rent=C.rents.find(r=>r.day===s.day);
            s.gold+=this.income+this.grant;const paid=!!rent&&s.gold>=rent.amount;
            if(paid)s.gold-=rent.amount;
            const keys=[];
            if(paid)keys.push('rent_'+(C.rents.indexOf(rent)+1));
            this.dayEvents.forEach(e=>{if(e.end===s.day&&C.stories[e.id])keys.push(e.id);});
            s.stories=s.stories.concat(keys);s.pending=keys.slice();
            const report={day:s.day,income:this.income,grant:this.grant,served:this.served,lost:this.guests.length-this.served,wait:Math.round(this.elapsedWait/Math.max(1,this.served)),rent:rent?rent.amount:0,paid,ending:rent&&!paid?'lose':s.day===28?'win':''};
            s.history.push(report);s.phase='report';return report;
        }
    }
    global.TavernSim={fresh,recover,validLine,events,Service};
})(window);
