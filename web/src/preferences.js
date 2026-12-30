// Opções pessoais ficam fora do manifesto do mundo.
export const effects=['wave','life','cutout','canopy_light','leaf_wind','wind','animals','reflect','coast',
    'skyLamps','motion','sails','detailedHorizon','clouds','weather','animateHands','animateDrops'];
const actions={
    KeyW:'Andar para frente',KeyS:'Andar para trás',KeyA:'Andar para a esquerda',KeyD:'Andar para a direita',
    Space:'Pular / subir no voo',ControlLeft:'Correr',ShiftLeft:'Descer',KeyE:'Inventário',KeyQ:'Usar',
    Escape:'Pausar',F1:'HUD',F3:'Informações de depuração',F5:'Alternar câmera',KeyK:'Alternar mão ativa',KeyX:'Defender',
    KeyF:'Alternar voo',KeyJ:'Diário da Descida'
};

function fields(mobile){
    return {
        cameraSettings:{
            fov:['Campo de visão (FOV)',74,50,110,1,'°'],
            viewMotion:['Balanço em primeira pessoa',70,0,100,5,'%'],
            fpsLimit:['Limite de FPS',0,['Sem limite','30','45','60','90','120','144']],
            background:['Economizar fora da janela',mobile],
            quality:['Qualidade gráfica',1,['Baixa','Média','Alta']],
            resolution:['Resolução',0,['Automática','1280 × 720','1366 × 768','1600 × 900','1920 × 1080','2560 × 1440']],
            shader:['Efeitos do shader',1,['Nenhum','Padrão','Bonito']]
        },
        renderSettings:{
            radius:['Distância ativa (chunks)',mobile?6:16,2,16,1,''],
            pace:['Ritmo de carregamento',1,['Lenta','Média','Rápida']],
            cache:['Cache visual em RAM',mobile?64:512,24,4096,8,' MiB']
        },
        movement:{
            sensitivity:['Sensibilidade do mouse',.12,.02,.5,.01,''],
            touchSensitivity:['Sensibilidade ao toque',100,20,250,5,'%'],
            invertY:['Inverter eixo vertical',false],
            autoJump:['Pulo automático em degraus',true],
            keepSprint:['Manter corrida até parar',true]
        },
        layout:{
            uiScale:['Escala da interface',100,75,150,5,'%'],
            hand:['Mão prioritária',0,['Direita','Esquerda']]
        },
        soundSettings:{
            master:['Volume geral',80,0,100,5,'%'],
            music:['Música',50,0,100,5,'%'],
            sfx:['Efeitos sonoros',80,0,100,5,'%']
        },
        daySettings:{dayMinutes:['Duração do dia completo (minutos)',12,2,60,1,'']},
        landscape:{detailedHorizon:['Horizonte detalhado',true],clouds:['Nuvens',true],weather:['Partículas de chuva e neve',true]},
        animation:{animateHands:['Mãos em primeira pessoa',true],animateDrops:['Giro e flutuação dos itens',true]}
    };
}
export function preferenceValue(spec,value){
    const [,initial,min,max,step]=spec;
    if(typeof initial==='boolean')return typeof value==='boolean'?value:initial;
    if(!Number.isFinite(value))return initial;
    if(Array.isArray(min))return Number.isInteger(value)&&min[value]!=null?value:initial;
    return Number(Math.min(max,Math.max(min,Math.round(value/step)*step)).toFixed(2));
}
export function preferences(mobile,stored={}){
    const options={};
    for(const group of Object.values(fields(mobile)))for(const [key,spec] of Object.entries(group))
        options[key]=preferenceValue(spec,stored?.[key]);
    options.keys={};
    const keys=Object.keys(actions).map(k=>stored?.keys?.[k]??k);
    // Preserve uma tecla X já atribuída antes da inclusão da defesa.
    if(!stored?.keys?.KeyX&&keys.filter(k=>k==='KeyX').length>1)
        keys[Object.keys(actions).indexOf('KeyX')]=['KeyZ','KeyU','KeyT','KeyO','KeyX'].find(k=>!keys.includes(k));
    if(keys.every(k=>typeof k==='string'&&/^(Key[A-Z]|Digit\d|F\d\d?|Arrow\w+|Space|Escape|ControlLeft|ShiftLeft|Enter|Backspace|Tab)$/.test(k))&&new Set(keys).size===keys.length)
        options.keys=Object.fromEntries(Object.keys(actions).map((k,i)=>[k,keys[i]]));
    else for(const key of Object.keys(actions))options.keys[key]=key;
    return options;
}
export function loadOptions(mobile){
    try{return preferences(mobile,JSON.parse(localStorage.getItem(storage(mobile))))}
    catch{return preferences(mobile)}
}
const storage=mobile=>'cuboterra.web.options.'+(mobile?'touch':'desktop');
const $=id=>document.getElementById(id);
export function remap(keys,code){
    if(code==='ControlRight'||code==='ShiftRight')code=code.replace('Right','Left');
    return Object.keys(keys).find(key=>keys[key]===code)??(Object.hasOwn(keys,code)?'':code);
}
export function graphicsSize(width,height,dpr,opts,mobile){
    const screen=[[0,0],[1280,720],[1366,768],[1600,900],[1920,1080],[2560,1440]][opts.resolution];
    const scale=opts.resolution?Math.min(screen[0]/Math.max(width,height),screen[1]/Math.min(width,height)):
        Math.min(dpr,2,mobile?Math.sqrt(1200000/(width*height)):2);
    const ratio=scale*[.75,1,1.25][opts.quality];
    return [Math.max(1,Math.round(width*ratio)),Math.max(1,Math.round(height*ratio))];
}
export function frameLimit(options,focused){
    const limit=[0,30,45,60,90,120,144][options.fpsLimit];
    return options.background&&!focused?15:limit;
}
export function settingsPanel(mobile,opts,apply,options,tr){
    function persist(){
        try{localStorage.setItem(storage(mobile),JSON.stringify(opts))}catch{}
    }
    for(const [container,group] of Object.entries(fields(mobile))){
        for(const [key,spec] of Object.entries(group)){
            const [title,initial,min,max,step,unit]=spec;
            const label=document.createElement('label');
            label.append(title);
            const field=document.createElement(Array.isArray(min)?'select':'input');
            field.id=key;
            const toggle=typeof initial==='boolean';
            const output=document.createElement('output');
            if(toggle){field.type='checkbox';field.checked=opts[key]}
            else if(Array.isArray(min)){
                min.forEach((name,i)=>field.append(new Option(name,i)));
                field.value=opts[key];
            }else{
                Object.assign(field,{type:'range',min,max,step,value:opts[key]});
                label.className='range';
                output.htmlFor.add(key);
                output.value=opts[key]+unit;
                label.append(output);
                field.oninput=()=>{
                    output.value=field.value+unit;
                    if(key==='master'||key==='music'||key==='sfx'){
                        opts[key]=Number(field.value);
                        apply(key);
                    }
                };
            }
            if(!effects.includes(key))field.onchange=()=>{
                opts[key]=preferenceValue(spec,toggle?field.checked:Number(field.value));
                persist();
                apply(key);
            };
            label.append(field);
            $(container).append(label);
        }
    }
    for(const id of ['cutout','canopy_light','reflect','animals','coast','skyLamps'])
        $('landscape').append($(id).parentElement);
    const tabs=[...$('sections').children];
    let listening;
    const bindings={};
    function cancel(){
        if(listening)bindings[listening].textContent=opts.keys[listening];
        listening=null;
    }
    for(const tab of tabs)tab.onclick=()=>{
        cancel();
        const combined=tab.dataset.panel==='journey';
        for(const b of tabs){
            // Mundo also exposes the same live graphics and effects controls.
            // The separate tabs keep their original views without duplicate IDs.
            $(b.dataset.panel).hidden=b!==tab&&!(combined&&['video','effects'].includes(b.dataset.panel));
            b.setAttribute('aria-pressed',String(b===tab));
        }
        $('newWorldSection').hidden=!combined;
        const article=tab.closest('article');
        article.classList.toggle('worldOptions',combined);
        article.scrollTop=0;
    };
    $('worldVideoJump').onclick=()=>$('horizonChunks').scrollIntoView({block:'center'});
    $('worldEffectsJump').onclick=()=>$('effects').scrollIntoView({block:'start'});
    // Match the first (Mundo) tab even before the first pause.
    tabs[0].click();
    for(const [action,title] of Object.entries(actions)){
        const row=document.createElement('label');
        const button=document.createElement('button');
        bindings[action]=button;
        button.textContent=opts.keys[action];
        button.onclick=()=>{cancel();listening=action;button.textContent=tr('Pressione uma tecla...')};
        row.append(title,button);
        $('bindings').append(row);
    }
    $('defaults').onclick=()=>{
        cancel();
        for(const [key,b] of Object.entries(bindings))b.textContent=opts.keys[key]=key;
        persist();
    };
    window.addEventListener('keydown',e=>{
        if(!listening||$('pause').hidden)return;
        e.preventDefault();e.stopImmediatePropagation();
        if(e.code==='Escape'){cancel();return}
        const key=e.code.replace(/^(Control|Shift)Right$/,'$1Left');
        if(!/^(Key[A-Z]|Digit\d|F\d\d?|Arrow\w+|Space|ControlLeft|ShiftLeft|Enter|Backspace|Tab)$/.test(key))return;
        const old=remap(opts.keys,key);
        if(old&&bindings[old]){
            opts.keys[old]=opts.keys[listening];
            bindings[old].textContent=opts.keys[old];
        }
        const next={...opts.keys,[listening]:key};
        if(preferences(mobile,{keys:next}).keys[listening]===key){
            opts.keys=next;
            persist();
        }
        cancel();
    },true);
    const presets=[...$('presets').children];
    function preset(i,key){return i===2||i===1&&key!=='cutout'}
    function highlight(){
        presets.forEach((button,i)=>button.setAttribute('aria-pressed',String(effects.every(k=>$(k).checked===preset(i,k)))));
    }
    presets.forEach((button,i)=>button.onclick=()=>{
        for(const k of effects)$(k).checked=preset(i,k);
        options();highlight();
    });
    for(const k of effects)$(k).addEventListener('change',highlight);
    if(document.fullscreenEnabled){
        $('full').hidden=false;
        $('full').onclick=()=>Promise.resolve(document.fullscreenElement?document.exitFullscreen():document.documentElement.requestFullscreen()).catch(()=>{});
    }
    return {cancel,highlight};
}
