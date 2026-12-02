(function(global){
    'use strict';
    const key='canyon_tavern_core_v1';
    const label=document.documentElement.getAttribute('data-platform')||'web';
    let pending=Promise.resolve();
    async function xhsTool(){
        const x=global.xhs;
        if(!x || !x.miniTool)return null;
        let opt=x.launchOptions;
        if(!(opt && opt.miniToolEnv) && typeof x.miniTool.getLaunchOptions==='function')opt=await x.miniTool.getLaunchOptions();
        const version=Number(opt && opt.miniToolEnv && opt.miniToolEnv.buildVersion);
        return Number.isSafeInteger(version)&&Math.floor(version/1000)>=9460?x.miniTool:null;
    }
    async function read(){
        try{
            if(label==='xhs'){
                const m=await xhsTool();if(!m||typeof m.getStorage!=='function')return null;
                const r=await m.getStorage({key});return r&&r.data?JSON.parse(r.data):null;
            }
            return JSON.parse(global.localStorage.getItem(key)||'null');
        }catch(e){return null;}
    }
    function write(state){
        const data=JSON.stringify(state);
        pending=pending.then(async()=>{
            if(label==='xhs'){
                const m=await xhsTool();if(!m||typeof m.setStorage!=='function')return false;
                const result=await m.setStorage({key,data});return !!result&&result.errMsg==='setStorage:ok';
            }
            global.localStorage.setItem(key,data);return true;
        }).catch(()=>false);
        return pending;
    }
    global.TavernStore={read,write};
})(window);
