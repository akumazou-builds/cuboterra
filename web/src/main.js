import {equipment} from './equipment.js';
import {guardianTexture} from './bell.js';
import bellModel from './bell-models.json' with {type:'json'};
import {nature} from './nature.js';
import {inventory,stack,miningTime,yieldCount,tool,roman,enchantments} from './inventory.js';
import {readSave,writeSave,saveKey,demoLight} from './saves.js';
import {adventure} from './adventure.js';
import { addActors } from './actors.js';
import { createMarket } from './market.js';
import { people, tr, translateUI, merchantPanel } from './market-ui.js';
import { createStage } from './render.js';
import { createWorld } from './world.js';
import { createPlayer, locations } from './player.js';
import { addLife } from './life.js';
import {addCove,watchCount} from './cove.js';
import { addTrail } from './trail.js';
import { names, tiles, solid } from './blocks.js';

const $=id=>document.getElementById(id);
const canvas=document.querySelector('canvas');
const atlases=ATLASES;
const textureKey='cuboterra.web.textureSize';
async function decodeAtlas(size) {
    const image=new Image();
    image.src=atlases[size];
    const strip=new Image();
    strip.src=EXTRA_STRIP[size];
    await Promise.all([image.decode(),strip.decode()]);
    // A cena usa a página compacta. A última célula está livre no WebGL.
    const canvas=document.createElement('canvas');
    canvas.width=canvas.height=size*16;
    const ctx=canvas.getContext('2d');
    ctx.drawImage(image,0,0);
    ctx.drawImage(strip,size*7,0,size,size,size*15,size*15,size,size);
    return canvas;
}
function paintIcons(size) {
    document.documentElement.style.setProperty('--atlas','url("'+atlases[size]+'")');
    document.documentElement.style.setProperty('--extra','url("'+EXTRA_STRIP[size]+'")');
}
const settings=['wave','life','cutout','canopy_light','leaf_wind','wind','animals','reflect','coast','skyLamps','motion','sails'];
let stopped=false;
function fail(message) {
    stopped=true;
    $('loading').hidden=false;
    $('loadText').textContent=tr('Não foi possível abrir o mundo. Confira a aceleração gráfica e o WebGL 2.')+' '+message;
    console.error(message);
}
function icon(tile,side=tile,flat=false) {
    const element=document.createElement('span');
    element.className=flat?'tool':'cube';
    function paint(node,n) {
        if(n>=312&&n<=317){
            node.style.backgroundImage='url('+(n===312?bellModel.icon:bellModel.guardians[n-313].icon)+')';
            node.style.backgroundSize='100% 100%';
            return;
        }
        if(n>=358&&n<=365) {
            node.style.backgroundImage='var(--extra)';
            node.style.backgroundSize='800% 100%';
            node.style.backgroundPosition=(n-358)*100/7+'% 0%';
            return;
        }
        node.style.backgroundImage='var(--atlas)';
        node.style.backgroundSize='1600% 1600%';
        node.style.backgroundPosition=(n%16)*100/15+'% '+Math.floor(n/16)*100/15+'%';
    }
    if(flat) paint(element,tile);
    else for(const t of [tile,side,side]) {
        const face=document.createElement('i');
        paint(face,t);
        element.appendChild(face);
    }
    return element;
}
async function boot() {
    const picker=$('textureSize');
    let textureSize=32, request=0;
    try {
        const stored=Number(localStorage.getItem(textureKey));
        if(Object.hasOwn(atlases,stored)) textureSize=stored;
    } catch {}
    picker.value=String(textureSize);
    const mask=new Image();
    mask.src=CANOPY_MASK;
    const [art]=await Promise.all([decodeAtlas(textureSize),mask.decode(),guardianTexture(textureSize)]);
    const stage=createStage(canvas,art,mask);
    paintIcons(textureSize);
    picker.onchange=async()=>{
        const current=++request, size=Number(picker.value);
        if(size===textureSize) return;
        try {
            const [image]=await Promise.all([decodeAtlas(size),guardianTexture(size)]);
            if(current!==request) return;
            stage.setAtlas(image);
            textureSize=size;
            paintIcons(size);
            try { localStorage.setItem(textureKey,String(size)); } catch {}
        } catch(error) {
            if(current===request) picker.value=String(textureSize);
            console.error(error);
        }
    };
    const {camera,scene,renderer,uniforms}=stage;
    renderer.debug.onShaderError=(gl,program,v,f)=>fail(gl.getShaderInfoLog(v)+gl.getShaderInfoLog(f));
    canvas.addEventListener('webglcontextlost',()=>fail(tr('A conexão com a GPU foi perdida. Recarregue a página.')));
    const query=new URLSearchParams(window.location.search);
    const demo=demoLight(121126,query.get('demo')==='1');
    uniforms.demoFill.value=demo;
    const key=saveKey(query.get('slot')||'1',demo);
    let saved,readonly=false;
    try{saved=readSave(key)}catch{readonly=true}
    const biomeChunks=saved?(saved.biomeChunks??0):(query.get('biomes')==='64'?64:32);
    const world=createWorld(stage,fail,saved?.edits,saved?.axes,biomeChunks);
    const sounds=nature(camera,world,$('sounds'));
    stage.cue=sounds.cue;
    document.addEventListener('visibilitychange',()=>sounds.pause(paused));
    const player=createPlayer(stage,world,()=>{
        if(!inv.take(8))return false;
        refreshBag();
        return true;
    });
    const life=addLife(stage,world);
    const p=camera.position;
    const inv=inventory(saved?.slots),slots=inv.slots;
    if(!saved)[[260,2],[276,1],[267,1],[24,8],[15,12],[263,4],[361,1],[362,12],[371,1]].forEach(([id,n],i)=>slots[i]=stack(id,n));
    let selected=0,notice,paused=false,playing=false,day=true,activeLife=true,location='inicio';
    let collecting=saved?.collected??0,placed=saved?.placed??0;
    const actors=addActors(stage,world,people);
    const market=createMarket(people,inv,saved);
    const gear=equipment(stage,world,slots);
    const game=adventure(stage,world,inv,saved,icon,say,save,player),state=game.state;
    state.aquatic_homes=saved?.aquatic_homes??[];
    saved?.villagers.forEach((a,i)=>actors.residents[i].fromArray(a));
    selected=saved?.selected??0;
    function save(manual=false){
        if(!playing)return;
        try{
            if(readonly)throw Error();
            writeSave(key,{...state,biomeChunks,collected:collecting,placed,seed:121126,version:1,slots,selected,pose:[...p.toArray(),camera.rotation.y,camera.rotation.x],
                location,flying:player.flying,free:[...market.creative],edits:[...world.edits],axes:[...world.axes],stalls:market.stalls,
                villagers:actors.residents.map(v=>v.toArray()),enemies:game.enemies(),archers:game.archers()});
            if(manual)$('save').textContent=tr('Jogo salvo.');
        }catch{$('save').textContent=tr('Não foi possível salvar tudo. O jogo vai tentar novamente.')}
    }
    window.addEventListener('pagehide',()=>save());
    document.addEventListener('visibilitychange',()=>{if(document.hidden)save()});
    $('save').onclick=()=>save(true);
    $('worldSlot').value=query.get('slot')||'1';
    function openSlot(slot,size){
        save();
        query.set('slot',slot);
        query.set('biomes',size);
        window.location.search=query.toString();
    }
    // Os três espaços são independentes. Criar só pode usar um espaço vazio.
    function emptySlot(){
        try {
            return ['1','2','3'].find(i=>saveKey(i,demo)!==key&&localStorage.getItem(saveKey(i,demo))===null);
        }catch{return null}
    }
    $('worldSlot').onchange=()=>openSlot($('worldSlot').value,$('newBiomes').value);
    $('createSlot').onclick=()=>{
        const free=emptySlot();
        if(free)openSlot(free,$('newBiomes').value);
    };
    $('newSlot').hidden=readonly||!emptySlot();
    function describeRegions(){
        $('biomeInfo').textContent=biomeChunks?tr('Tamanho dos biomas')+' · '+tr(biomeChunks===64?'Estendido · 64 chunks':'Normal · 32 chunks'):'';
    }
    describeRegions();
    function bag(open,id=0,pos=''){
        if(open){gear.cancelDraw();stopMining()}
        paused=open;sounds.pause(paused);player.keys.clear();$('inventory').hidden=!open;
        $('creativeItems').hidden=!open||!state.creative||id!==0;
        $('clearPrompt').hidden=true;
        $('clearBag').hidden=false;
        if(open){game.open(id,pos,selected);if(document.pointerLockElement)document.exitPointerLock()}
        else {refreshBag();save();lock()}
    }
    $('closeBag').onclick=()=>bag(false);
    $('creativeMode').checked=state.creative;
    $('creativeMode').onchange=()=>{state.creative=$('creativeMode').checked;save()};
    function creativeBag(){return state.creative&&!$('creativeItems').hidden&&!$('inventory').hidden}
    $('clearBag').onclick=()=>{
        if(!creativeBag())return;
        $('clearBag').hidden=true;
        $('clearPrompt').hidden=false;
        $('cancelClear').focus();
    };
    $('cancelClear').onclick=()=>{
        $('clearPrompt').hidden=true;
        $('clearBag').hidden=false;
        $('clearBag').focus();
    };
    $('confirmClear').onclick=()=>{
        if(!creativeBag()||$('clearPrompt').hidden)return;
        slots.fill(null);
        game.open(0,'');
        $('cancelClear').click();
        refreshBag();
        save();
    };
    function eggPalette(){
        $('waterEggs').replaceChildren();
        for(let id=433;id<=438;id++){
            const b=document.createElement('button');
            b.className='slot';
            b.title=tr(names[id]);
            b.setAttribute('aria-label',b.title);
            b.append(icon(tiles[id],tiles[id],true));
            b.onclick=()=>{
                if(!creativeBag())return;
                if(!inv.count(id)&&!inv.add(id))return say(tr('Libere espaço na mochila.'));
                game.open(0,'');
                refreshBag();
                save();
            };
            $('waterEggs').append(b);
        }
    }
    state.lanterns=saved?.lanterns??0;
    state.turtles=saved?.turtles??0;
    const cove=addCove(stage,world,state,{say,tr,commit:save});
    const trail=addTrail(stage,world,state,inv,{say,tr,commit(){refreshBag();save()},pause(open){
        paused=open;sounds.pause(paused);
        player.keys.clear();
        if(open&&document.pointerLockElement) document.exitPointerLock();
        if(!open)lock();
    }});
    $('trailKey').onclick=()=>{if(playing&&!paused)trail.open()};
    const panel=merchantPanel(market,icon,state,open=>{
        paused=open;sounds.pause(paused);
        player.keys.clear();
        if(open && document.pointerLockElement) document.exitPointerLock();
        if(!open){refreshBag();select(selected);lock()}
    });
    function say(text) {
        clearTimeout(notice);
        $('notice').textContent=text;
        $('notice').hidden=false;
        notice=setTimeout(()=>$('notice').hidden=true,1450);
    }
    function select(index){
        if(selected!==(index+9)%9){gear.cancelDraw();stopMining()}
        selected=(index+9)%9;
        refreshBag();
    }
    $('brand').prepend(icon(0,1));
    function refreshBag(){
        $('bar').replaceChildren();
        for(let i=0;i<9;i++){
            const b=document.createElement('button'),item=slots[i];
            b.className='slot'+(i===selected?' active':'');
            if(item){
                b.title=tr(names[item.id]);b.append(icon(tiles[item.id],tiles[item.id],item.id>=256||item.id===24));
                const q=document.createElement('small');q.textContent=(item.runes?'✦ ':'')+(item.hp||item.n);b.append(q);
                for(const [k,n] of Object.entries(item.runes||{}))b.title+='\n'+tr(enchantments[k][0])+' '+roman[n];
            }
            const label=document.createElement('label');label.textContent=i+1;b.append(label);
            b.onclick=()=>select(i);$('bar').append(b);
        }
        $('tip').textContent=tr(names[slots[selected]?.id]||'Mão');
    }
    refreshBag();
    function options() {
        for(const setting of settings) {
            if (setting==='life') activeLife=$('life').checked;
            else if (uniforms[setting]) uniforms[setting].value=$(setting).checked;
            try { localStorage.setItem('cuboterra.web.'+setting,String($(setting).checked)); } catch {}
        }
    }
    for(const key of settings) {
        try {
            const stored=localStorage.getItem('cuboterra.web.'+key);
            $(key).checked=stored!=='false';
        } catch {}
        $(key).onchange=options;
    }
    const distance=$('horizonChunks'), rangeKey='cuboterra.web.horizonChunks';
    try{
        distance.value=localStorage.getItem(rangeKey)??(localStorage.getItem('cuboterra.web.extended')==='true'?64:32);
    }catch{}
    distance.oninput=()=>{$('rangeValue').value=tr('%d chunks').replace('%d',distance.value)};
    distance.onchange=()=>{
        distance.oninput();
        world.setHorizon(distance.valueAsNumber);
        try{localStorage.setItem(rangeKey,distance.value)}catch{}
    };
    distance.onchange();
    options();
    function lock() {
        if (document.pointerLockElement===canvas) return;
        canvas.focus();
        try { canvas.requestPointerLock()?.catch(()=>say(tr('Use as setas para olhar ao redor'))); } catch {}
    }
    function records(){
        const total=watchCount;
        const stats=[['Itens recolhidos',collecting],['Blocos colocados',placed],
            ['Rota das Lanternas',total(state.lanterns)+' / 3'],['Enseada das Tartarugas',total(state.turtles)+' / 3']];
        $('records').replaceChildren(...stats.map(([label,value])=>{
            const row=document.createElement('div'),num=document.createElement('b');
            row.className='record';row.textContent=tr(label);num.textContent=value;
            row.append(num);return row;
        }));
    }
    function pause(value) {
        if(value){gear.cancelDraw();records()}
        paused=value;sounds.pause(paused);
        $('pause').hidden=!paused;
        player.keys.clear();
        if (paused && document.pointerLockElement) document.exitPointerLock();
    }
    function go(place) {
        stopMining();
        location=place;
        player.visit(place);
        $('place').textContent=tr(locations[place][6]);
        coordinates();
    }
    function coordinates() {
        $('coords').textContent=(player.fuel===null?tr(player.flying?'Voo':'A pé'):tr('Balão')+' '+player.fuel+' s · '+tr('Carvão')+' ×'+inv.count(8))+'   '+Math.floor(p.x)+' / '+Math.floor(p.y-1.6199)+' / '+Math.floor(p.z);
    }
    $('gear').onclick=$('help').onclick=()=>pause(true);
    $('resume').onclick=()=>{pause(false);lock()};
    for (const button of document.querySelectorAll('nav button')) button.onclick=()=>{
        pause(false);go(button.dataset.go);lock();
    };
    document.addEventListener('pointerlockchange',()=>{
        if(document.pointerLockElement!==canvas)stopMining();
        if (document.pointerLockElement===canvas) select(selected);
        else if (!paused) pause(true);
    });
    window.addEventListener('blur',()=>{stopMining();gear.cancelDraw();player.keys.clear()});
    window.addEventListener('mousemove',e=>{
        if(!paused && document.pointerLockElement===canvas) player.look(e.movementX*.0024,e.movementY*.0024);
    });
    let mining=null;
    function stopMining(){
        if(!mining)return;
        mining=null;
        $('mining').hidden=true;
    }
    function breakBlock(hit){
        const k=hit.cells.join(',');
        if(hit.id===28||hit.id===45)return false;
        if(state.boxes[k]?.some(Boolean)||state.furnaces[k]?.some(Boolean)){
            say(tr('Esvazie o recipiente antes de quebrá-lo.'));
            return false;
        }
        const item=slots[selected];
        const n=yieldCount(item,hit.id,!state.creative&&!world.edits.has(k));
        if(!inv.exchange([],hit.id,n,false)){
            say(tr('Libere espaço na mochila.'));
            return false;
        }
        if(!world.edit(...hit.cells,0))return false;
        delete state.boxes[k];
        delete state.furnaces[k];
        if(!state.creative&&tool(item?.id))inv.use(selected,true);
        if(market.mine(hit.cells,hit.id,n)){
            collecting+=n;
            say('+'+n+' '+tr(names[hit.id]));
        }
        refreshBag();
        return true;
    }
    function mineStep(hit,dt){
        if(!hit||hit.id===28||hit.id===45||player.stunned||document.pointerLockElement!==canvas||
            mining.id!==slots[selected]?.id)return stopMining();
        const key=hit.cells.join(',');
        if(mining.target!==key||mining.block!==hit.id){
            mining.target=key;mining.block=hit.id;mining.elapsed=0;
            mining.time=miningTime(slots[selected],hit.id);
        }
        mining.elapsed+=dt;
        mining.stroke+=dt;
        if(mining.stroke>=.33){gear.action();mining.stroke-=.33}
        $('mining').hidden=false;
        $('mining').value=Math.min(1,mining.elapsed/Math.max(.001,mining.time));
        if(mining.elapsed>=mining.time){
            mining.target=null;
            $('mining').hidden=true;
            if(!breakBlock(hit))stopMining();
        }
    }
    function interact(place,talk=place) {
        stopMining();
        if(player.stunned)return;
        gear.action();
        if(place&&(game.bell.use()||game.realms.use())){refreshBag();return}
        const actor=talk?actors.focus():-1;
        if(actor>=0) return panel.open(actor);
        const id=slots[selected]?.id;
        if(place&&id===8&&player.fuel!==null){
            say(tr(player.refuel()?'Carvão no queimador · +30 s':'Queimador cheio'));
            return;
        }
        if(place&&id===438){
            if(!inv.count(8))return say(tr('Leve carvão para acender o balão.'));
            if(!player.inflate())return say(tr('Use o balão em solo, ao ar livre e com espaço acima.'));
            if(!state.creative)inv.use(selected);
            say(tr('Balão · Use carvão na mão para somar 30 s · Shift desce'));
            refreshBag();
            return;
        }
        const waterEgg=place&&id>=433&&id<=437;
        const hit=player.target(waterEgg);
        if(waterEgg){
            if(!$('coast').checked)return say(tr('Ative Tartarugas e peixes em Efeitos.'));
            if(!hit||hit.id!==23)return say(tr('Mire na água para usar este ovo.'));
            if(state.aquatic_homes.length>=24)return say(tr('Limite de animais aquáticos atingido.'));
            state.aquatic_homes.push([id-433,...hit.cells]);
            if(!state.creative)inv.use(selected);
            refreshBag();
            save();
            return;
        }
        if(!place&&game.attack(id,selected,hit)){refreshBag();return}
        if(place&&hit&&[25,26,27].includes(hit.id)&&!player.keys.has('ShiftLeft')&&!player.keys.has('ShiftRight'))return bag(true,hit.id,hit.cells.join(','));
        if(place&&[263,265].includes(id)){state.food=Math.min(20,state.food+5);state.hp=Math.min(20,state.hp+3);inv.use(selected);refreshBag();return}
        if(place&&id===361){game.attack(id,selected,hit);refreshBag();return}
        if(!hit)return;
        if(place){
            if(!id||id>=256||solid(id)&&player.overlaps(...hit.previous))return;
            const axis=[13,14,15,55,64].includes(id)?
                (hit.previous[0]!==hit.cells[0]?1:hit.previous[2]!==hit.cells[2]?2:0):0;
            if(world.edit(...hit.previous,id,axis)){placed++;inv.use(selected)}
            refreshBag();
        }else if(state.creative||!miningTime(slots[selected],hit.id)){
            breakBlock(hit);
        }else{
            mining={id,stroke:0};
        }
    }
    canvas.oncontextmenu=e=>e.preventDefault();
    canvas.onmousedown=e=>{
        if (paused || !playing) return;
        if (document.pointerLockElement!==canvas) return lock();
        if(e.button===2&&slots[36]?.id===371&&actors.focus()<0){game.guard(true);return}
        if(e.button===2&&slots[selected]?.id===361&&actors.focus()<0&&!player.stunned){
            if(!state.creative&&!inv.count(362))return say(tr('Flecha')+' × 0');
            return gear.beginDraw();
        }
        if (!gear.drawing&&(e.button===0 || e.button===2)) interact(e.button===2);
    };
    window.addEventListener('mouseup',e=>{
        if(e.button===0)stopMining();
        if(e.button!==2)return;
        game.guard(false);
        if(!gear.drawing)return;
        gear.releaseDraw();
        if(!paused&&playing&&!player.stunned&&slots[selected]?.id===361){
            game.attack(361,selected,player.target());
            refreshBag();
        }
    });
    canvas.onwheel=e=>{if(!paused) select(selected+Math.sign(e.deltaY))};
    window.addEventListener('keydown',e=>{
        if (!playing || e.altKey || e.metaKey) return;
        if(e.ctrlKey && !e.code.startsWith('Control')){
            if(!['KeyW','KeyA','KeyS','KeyD','Space'].includes(e.code) || paused || !document.pointerLockElement)return;
            e.preventDefault();
        }
        const k=e.code;
        if(!$('inventory').hidden){if(!e.repeat&&['KeyE','KeyB','Escape'].includes(k))bag(false);return}
        if(panel.isOpen()){if(k==='Escape') panel.close();return}
        if(trail.isOpen()){if(!e.repeat&&['KeyJ','Escape'].includes(k))trail.close();return}
        if(k==='F5'){
            e.preventDefault();
            if(!paused&&!e.repeat) gear.cycle();
            return;
        }
        if (k==='Escape') {
            if (!e.repeat && !document.pointerLockElement) pause(!paused);
            return;
        }
        if (paused) return;
        if (k==='Space' || k==='F3' || k.startsWith('Arrow')) e.preventDefault();
        if(e.repeat) return;
        player.keys.add(k);
        if(k==='KeyJ'){gear.cancelDraw();trail.open();return}
        const place={KeyI:'ilha',KeyY:'sino',KeyG:'mina',KeyR:'inicio',KeyV:'voo',KeyH:'vila',KeyM:'moinho',KeyL:'farol',KeyC:'jardim',KeyP:'enseada'}[k];
        if (place) go(place);
        if (k==='KeyN') {day=!day;state.hour=day?9:21;if(day)market.dawn();say(tr(day?'Amanhecer':'Anoitecer'))}
        if (k==='KeyF') say(tr(player.toggle()?'Voo · Espaço para subir, Shift para descer':'A pé'));
        if (k==='F3') $('debug').hidden=!$('debug').hidden;
        if(k==='KeyE'||k==='KeyB')bag(true);
        if(k==='KeyK'){gear.cancelDraw();inv.transfer(slots[selected]?selected:36,slots[selected]?36:selected);refreshBag()}
        if(/^Digit[1-9]$/.test(k))select(Number(k.slice(-1))-1);
        if(k==='KeyQ'&&!gear.drawing)interact(true,true);
    });
    window.addEventListener('keyup',e=>player.keys.delete(e.code));
    translateUI(()=>{
        eggPalette();
        records();
        $('place').textContent=tr(locations[location][6]);
        refreshBag();
        describeRegions();
        distance.oninput();
        if(playing) select(selected);
        coordinates();
    });
    go(saved&&Object.hasOwn(locations,saved.location)?saved.location:location);
    if(saved){
        p.fromArray(saved.pose);camera.rotation.set(saved.pose[4],saved.pose[3],0,'YXZ');
        if(player.flying!==!!saved.flying)player.toggle();
        world.update(p,camera.rotation.y,true);
    }
    day=state.hour>=5&&state.hour<19;
    let autosave=0;
    let last=performance.now(),stamp=last,frames=0,fps=0;
    function report() {
        const {calls,triangles}=renderer.info.render;
        return {textureSize,biomeChunks,drawing:gear.drawing,horizon:uniforms.horizonEnd.value,fuel:player.fuel,location,bell:game.bell.report(),realms:game.realms.report(),x:p.x,y:p.y,z:p.z,yaw:camera.rotation.y,pitch:camera.rotation.x,
            day:uniforms.day.value,playing,paused,flying:player.flying,ready:world.ready,chunks:world.count,
            demo,torch:uniforms.heldTorch.value,health:state.hp,enemies:game.enemies().length,hour:state.hour,fps,calls,triangles,collecting,placed,selected,activeLife,hit:player.target()?.id,merchant:actors.focus(),market:panel.isOpen(),copper:market.bag[260],turtles:state.turtles};
    }
    window.cuboterra={report};
    function tick(now) {
        if (stopped) return;
        requestAnimationFrame(tick);
        const dt=Math.max(0,Math.min(.05,(now-last)/1000));
        last=now;
        if(paused || document.hidden) {stopMining();stamp=now;frames=0;return}
        world.flush();
        if(!playing) {
            $('progress').firstElementChild.style.width=Math.round(world.count/797*100)+'%';
            $('loadText').textContent=world.count+' / 797 chunks';
            if(!world.ready) return;
            $('loading').hidden=true;
            playing=true;
            stamp=now;
        }
        player.step(dt);
        state.hour=(state.hour+dt/30)%24;
        const daytime=state.hour>=5&&state.hour<19;
        if(!day&&daytime)market.dawn();
        day=daytime;
        game.tick(dt,()=>go('inicio'));
        uniforms.heldTorch.value=slots[selected]?.id===24||slots[36]?.id===24;
        if((autosave+=dt)>12){autosave=0;save()}
        const hit=player.target();
        if(mining)mineStep(hit,dt);
        uniforms.clock.value+=dt;
        if(uniforms.wind.value) uniforms.cloudTime.value+=dt;
        uniforms.day.value+=(Number(day)-uniforms.day.value)*Math.min(1,dt*4);
        uniforms.waterline.value=Number(world.block(Math.floor(p.x),Math.floor(p.y),Math.floor(p.z))===23);
        sounds.update(!!uniforms.waterline.value);
        uniforms.depth.value=Math.min(1,Math.max(0,(61-p.y)/16));
        life(uniforms.clock.value,activeLife,$('animals').checked);
        trail.tick(dt,$('sails').checked);
        cove(dt,$('coast').checked,$('motion').checked,$('skyLamps').checked,day);
        actors.update(uniforms.clock.value,$('animals').checked,state.hour,$('motion').checked);
        const target=actors.focus();
        const tip=target>=0?'Q · '+tr('Falar com')+' '+people[target].name:tr(names[slots[selected]?.id]??'Mão');
        if($('tip').textContent!==tip && (document.pointerLockElement===canvas || target>=0 || $('tip').textContent.startsWith('Q · '))) $('tip').textContent=tip;
        stage.reflect($('reflect').checked);
        gear.render(dt,slots[selected]?.id,game.blocking);
        frames++;
        if (frames<5 && now-stamp>300) {frames=0;stamp=now}
        if (now-stamp>440) {
            fps=Math.round(frames*1000/(now-stamp));
            frames=0;stamp=now;
            const {calls,triangles}=renderer.info.render;
            $('stats').textContent=fps+' FPS';
            coordinates();
            if (!$('debug').hidden) $('debug').textContent=tr('Seed 121126 · raio 16')+'\n'+world.count+' chunks · '+calls+' '+tr('chamadas')+'\n'+triangles.toLocaleString(document.documentElement.lang)+' '+tr('triângulos')+'\n'+canvas.width+' × '+canvas.height+' · WebGL 2';
        }
    }
    requestAnimationFrame(tick);
}
boot().catch(e=>fail(e.message));
