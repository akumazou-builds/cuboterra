import {effects as settings,frameLimit,loadOptions,remap,settingsPanel} from './preferences.js';
import {touchControls,useTouch} from './touch.js';
import {precipitation} from './weather.js';
import {equipment} from './equipment.js';
import {guardianTexture} from './bell.js';
import bellModel from './bell-models.json' with {type:'json'};
import {nature} from './nature.js';
import {inventory,stack,miningTime,yieldCount,tool,roman,enchantments,switchHand,foodValue,eatFood,harvestDrop} from './inventory.js';
import {readSave,saveKey,demoLight,createSaveSession,resolveSaveSlot} from './saves.js';
import {adventure} from './adventure.js';
import { addActors } from './actors.js';
import { createMarket } from './market.js';
import { people, tr, translateUI, merchantPanel } from './market-ui.js';
import { createStage } from './render.js';
import { createWorld } from './world.js';
import { createPlayer, locations } from './player.js';
import { addLife } from './life.js';
import {addCove,watchCount} from './cove.js';
import {WINDMILL} from './windmills.js';
import {WIND_GENERATOR,WIND_BLADE,HYDRO_GENERATOR,ELECTRIC_LAMP,electricalRole,electricalItem} from './energy.js';
import {energyItemIcon} from './energy-item-icons.js';
import mill from '../../assets/living/windmill.json' with {type:'json'};
import { addTrail } from './trail.js';
import { names, tiles, solid } from './blocks.js';

const $=id=>document.getElementById(id);
const canvas=document.querySelector('canvas');
const query=new URLSearchParams(window.location.search);
const mobile=useTouch(query,matchMedia('(pointer: coarse)').matches,navigator);
document.documentElement.classList.toggle('touch',mobile);
const prefs=loadOptions(mobile);
const atlases=ATLASES;
const textureKey='cuboterra.web.textureSize';
// Reservar dois ladrilhos da página compacta para os módulos da página extra.
function energyTile(on){
    const canvas=document.createElement('canvas');
    canvas.width=canvas.height=32;
    const ctx=canvas.getContext('2d');
    const box=(x,y,w,h,c)=>{ctx.fillStyle='#'+c;ctx.fillRect(x,y,w,h)};
    box(0,0,32,32,'39323a');box(2,2,28,28,'5a5c61');box(2,2,28,2,'74777a');
    for(const x of [4,22]){box(x,13,6,8,'54362b');box(x,13,6,3,'a76643')}
    box(7,7,18,18,'4b352d');box(8,8,16,16,'b4704d');box(8,8,16,2,'deaa71');box(8,22,16,2,'794b38');
    box(11,11,10,10,'232c31');box(12,12,8,8,on?'f4b34b':'39525b');
    if(on){box(14,13,4,6,'ffee9c');box(13,15,6,2,'ffee9c')}
    else box(13,14,6,2,'628a87');
    return canvas;
}
const electricTiles=[energyTile(false),energyTile(true)];
const electricIcons=electricTiles.map(tile=>tile.toDataURL());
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
    ctx.imageSmoothingEnabled=false;
    electricTiles.forEach((tile,i)=>ctx.drawImage(tile,(13+i)*size,15*size,size,size));
    ctx.drawImage(strip,size*7,0,size,size,size*15,size*15,size,size);
    return canvas;
}
function paintIcons(size) {
    document.documentElement.style.setProperty('--atlas','url("'+atlases[size]+'")');
    document.documentElement.style.setProperty('--extra','url("'+EXTRA_STRIP[size]+'")');
}
let stopped=false;
function fail(message) {
    stopped=true;
    $('loading').hidden=false;
    $('loadText').textContent=tr('Não foi possível abrir o mundo. Confira a aceleração gráfica e o WebGL 2.')+' '+message;
    console.error(message);
}
function bucketIcon(full){
    const c=document.createElement('canvas');
    c.width=c.height=16;
    const g=c.getContext('2d');
    function rect(x,y,w,h,s){g.fillStyle='#'+s;g.fillRect(x,y,w,h)}
    for(const x of [3,12])rect(x,3,1,6,'e5c898');
    rect(4,2,8,1,'e5c898');
    rect(2,5,12,6,'372736');rect(3,10,10,4,'372736');rect(4,14,8,1,'372736');
    rect(3,6,10,5,'8699aa');rect(4,10,8,4,'526379');rect(4,7,2,6,'d6ebf0');
    rect(2,5,12,2,'edf0ce');rect(3,11,10,1,'bb783c');
    rect(3,5,10,2,full?'38acdb':'42465a');
    if(full)rect(4,5,5,1,'88f2ff');
    return c.toDataURL();
}
const buckets=[bucketIcon(false),bucketIcon(true)];
let millIcon;
function windmillIcon(){
    if(millIcon)return millIcon;
    const canvas=document.createElement('canvas');
    canvas.width=canvas.height=32;
    const ctx=canvas.getContext('2d');
    mill.icon.forEach((row,y)=>[...row].forEach((key,x)=>{
        if(key==='.')return;
        ctx.fillStyle='#'+mill.palette[key];
        ctx.fillRect(x,y,1,1);
    }));
    return millIcon=canvas.toDataURL();
}
function icon(tile,side=tile,flat=false) {
    const element=document.createElement('span');
    element.className=flat?'tool':'cube';
    function paint(node,n) {
        if([367,369,370].includes(n)){node.style.backgroundImage='url('+energyItemIcon(n)+')';node.style.backgroundSize='100% 100%';return;}
        if(n===372||n===373){
            node.style.backgroundImage='url('+buckets[n-372]+')';
            node.style.backgroundSize='100% 100%';
            return;
        }
        if(n===253||n===254){
            node.style.backgroundImage='url('+electricIcons[n-253]+')';
            node.style.backgroundSize='100% 100%';
            return;
        }
        if(n===366){
            node.style.backgroundImage='url('+windmillIcon()+')';
            node.style.backgroundSize='100% 100%';
            return;
        }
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
    let pack;
    try{pack=localStorage.getItem('cuboterra.web.customAtlas')}catch{}
    async function atlas(size,custom){
        if(!custom)return decodeAtlas(size);
        const image=new Image();
        image.src=custom;
        await image.decode();
        if(image.naturalWidth!==512||image.naturalHeight!==512)throw Error('atlas');
        const result=await decodeAtlas(size);
        const ctx=result.getContext('2d');
        ctx.imageSmoothingEnabled=false;
        // A célula de fauna do jogo tem seu próprio mapa.
        const fauna=ctx.getImageData(size*15,size*15,size,size);
        ctx.clearRect(0,0,result.width,result.height);
        ctx.drawImage(image,0,0,result.width,result.height);
        ctx.putImageData(fauna,size*15,size*15);
        return result;
    }
    const [art]=await Promise.all([atlas(textureSize,pack).catch(()=>{pack=null;return decodeAtlas(textureSize)}),mask.decode(),guardianTexture(textureSize)]);
    const stage=createStage(canvas,art,mask,prefs,mobile);
    function paint(){
        paintIcons(textureSize);
        if(pack)document.documentElement.style.setProperty('--atlas','url("'+pack+'")');
    }
    paint();
    async function applyPack(file){
        const current=++request;
        try{
            if(file&&(file.size>3145728||file.type!=='image/png'))throw Error();
            const data=file?await new Promise((ok,no)=>{
                const reader=new FileReader();
                reader.onload=()=>ok(reader.result);
                reader.onerror=no;
                reader.readAsDataURL(file);
            }):null;
            const image=await atlas(textureSize,data);
            if(current!==request)return;
            stage.setAtlas(image);
            pack=data;
            paint();
            $('atlasNote').textContent=tr(pack?'Texturas aplicadas.':'Texturas originais restauradas.');
            try{
                if(pack)localStorage.setItem('cuboterra.web.customAtlas',pack);
                else localStorage.removeItem('cuboterra.web.customAtlas');
            }catch{$('atlasNote').textContent+=' · '+tr('Somente nesta sessão')}
        }catch{$('atlasNote').textContent=tr('Escolha um PNG de 512 × 512.')}
    }
    $('customAtlas').onclick=()=>$('atlasFile').click();
    $('atlasFile').onchange=()=>{
        const file=$('atlasFile').files[0];
        if(file)applyPack(file);
        $('atlasFile').value='';
    };
    $('resetAtlas').onclick=()=>applyPack(null);
    picker.onchange=async()=>{
        const current=++request, size=Number(picker.value);
        if(size===textureSize) return;
        try {
            const [image]=await Promise.all([atlas(size,pack),guardianTexture(size)]);
            if(current!==request) return;
            stage.setAtlas(image);
            textureSize=size;
            paint();
            try { localStorage.setItem(textureKey,String(size)); } catch {}
        } catch(error) {
            if(current===request) picker.value=String(textureSize);
            console.error(error);
        }
    };
    const {camera,scene,renderer,uniforms}=stage;
    renderer.debug.onShaderError=(gl,program,v,f)=>fail(gl.getShaderInfoLog(v)+gl.getShaderInfoLog(f));
    canvas.addEventListener('webglcontextlost',()=>fail(tr('A conexão com a GPU foi perdida. Recarregue a página.')));
    const demo=demoLight(121126,query.get('demo')==='1');
    uniforms.demoFill.value=demo;
    const currentSlot=resolveSaveSlot(query.get('slot')),key=saveKey(currentSlot,demo);
    const saveSession=createSaveSession(key);
    let saved,readonly=false;
    try{saved=readSave(key)}catch{readonly=true}
    const biomeChunks=saved?(saved.biomeChunks??0):(query.get('biomes')==='64'?64:query.get('biomes')==='0'?0:32);
    const world=createWorld(stage,fail,saved?.edits,saved?.axes,biomeChunks,prefs.radius);
    const sounds=nature(camera,world,$('sounds'),prefs);
    stage.cue=sounds.cue;
    document.addEventListener('visibilitychange',()=>sounds.pause(paused));
    const player=createPlayer(stage,world,()=>{
        if(!inv.take(8))return false;
        refreshBag();
        return true;
    },prefs);
    const life=addLife(stage,world);
    const p=camera.position;
    const inv=inventory(saved?.slots),slots=inv.slots;
    if(!saved)[[260,2],[276,1],[267,1],[24,8],[15,12],[263,4],[361,1],[362,12],[371,1]].forEach(([id,n],i)=>slots[i]=stack(id,n));
    let selected=0,notice,paused=false,playing=false,day=true,activeLife=true,location='inicio';
    let collecting=saved?.collected??0,placed=saved?.placed??0;
    let secondary=saved?.secondary??false;
    const activeSlot=()=>secondary?36:selected;
    const supportSlot=()=>secondary?selected:36;
    const actors=addActors(stage,world,people);
    const market=createMarket(people,inv,saved);
    const gear=equipment(stage,world,slots,player,prefs);
    // Contabilizar a cena e a mão no mesmo quadro, incluindo o espelho quando ativo.
    renderer.info.autoReset=false;
    const game=adventure(stage,world,inv,saved,icon,say,save,player,mobile),state=game.state;
    state.aquatic_homes=saved?.aquatic_homes??[];
    state.windmills=saved?.windmills??[];
    state.energy=saved?.energy;
    state.electricDevices=saved?.electricDevices;
    state.water=saved?.water;
    state.lighthouse=saved?.lighthouse??{off:false,charge:[0,0]};
    state.weatherDays=saved?.weatherDays??0;
    const weather=precipitation(stage,world,state,mobile);
    saved?.villagers.forEach((a,i)=>actors.residents[i].fromArray(a));
    selected=saved?.selected??0;
    function save(manual=false){
        if(!playing||saveSession.resetting)return;
        try{
            if(readonly)throw Error();
            saveSession.write({...state,biomeChunks,collected:collecting,placed,seed:121126,version:1,slots,selected,secondary,pose:[...p.toArray(),camera.rotation.y,camera.rotation.x],
                location,flying:player.flying,free:[...market.creative],edits:[...world.edits],axes:[...world.axes],stalls:market.stalls,
                villagers:actors.residents.map(v=>v.toArray()),enemies:game.enemies(),archers:game.archers()});
            if(manual)$('save').textContent=tr('Jogo salvo.');
            return true;
        }catch{$('save').textContent=tr('Não foi possível salvar tudo. O jogo vai tentar novamente.')}
    }
    window.addEventListener('pagehide',()=>save());
    document.addEventListener('visibilitychange',()=>{if(document.hidden)save()});
    $('save').onclick=()=>save(true);
    $('worldSlot').value=currentSlot;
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
    let resetStatusKey='';
    function setResetStatus(message=''){
        resetStatusKey=message;
        $('resetStatus').textContent=message?tr(message):'';
    }
    function closeResetPrompt(focus=false){
        $('resetPrompt').hidden=true;
        if(focus)$('resetSlot').focus();
    }
    $('resetSlot').disabled=!saveSession.canReset;
    if(!saveSession.canReset)setResetStatus('Este espaço não aceita resetar o mundo.');
    $('resetSlot').onclick=()=>{
        if(!saveSession.canReset||saveSession.resetting||$('pause').hidden)return;
        setResetStatus();
        $('resetPrompt').hidden=false;
        $('cancelReset').focus();
    };
    $('cancelReset').onclick=()=>closeResetPrompt(true);
    $('confirmReset').onclick=()=>{
        if($('resetPrompt').hidden||$('pause').hidden||saveSession.resetting)return;
        // Explicit confirmation and synchronous storage deletion. No other
        // slot/settings is touched, and the old session can no longer save.
        try{saveSession.reset()}
        catch{
            closeResetPrompt(true);
            setResetStatus('Não foi possível resetar o mundo. Seu progresso não foi apagado.');
            return;
        }
        clearActions();
        paused=true;
        stopped=true;
        closeResetPrompt();
        $('resetSlot').disabled=true;
        setResetStatus('Mundo resetado. Recarregue a página para começar.');
        const url=new URL(window.location.href);
        url.searchParams.set('slot',currentSlot);
        url.searchParams.set('biomes',String(biomeChunks));
        // Also preserves the demo parameter and other URL preferences.
        window.location.replace(url.href);
    };

    function describeRegions(){
        $('biomeInfo').textContent=biomeChunks?tr('Tamanho dos biomas')+' · '+tr(biomeChunks===64?'Estendido · 64 chunks':'Normal · 32 chunks'):'';
    }
    describeRegions();
    let touch;
    function clearActions(){
        touch?.clear();
        player.keys.clear();
        stopMining();
        gear.cancelDraw();
        game.guard(false);
    }
    function bag(open,id=0,pos=''){
        clearActions();
        paused=open;sounds.pause(paused);$('inventory').hidden=!open;
        $('creativeItems').hidden=!open||!state.creative||id!==0;
        $('clearPrompt').hidden=true;
        $('clearBag').hidden=false;
        if(open){game.open(id,pos,activeSlot());if(document.pointerLockElement)document.exitPointerLock()}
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
    function creativePalette(){
        $('waterEggs').replaceChildren();
        for(const id of [433,434,435,436,437,438,WINDMILL,254,WIND_GENERATOR,HYDRO_GENERATOR,ELECTRIC_LAMP,373,367,368,369,370]){
            const b=document.createElement('button');
            b.className='slot';
            b.title=tr(names[id]);
            b.setAttribute('aria-label',b.title);
            b.append(icon(tiles[id],tiles[id],true));
            b.onclick=()=>{
                if(!creativeBag())return;
                if((id===WINDMILL||!inv.count(id))&&!inv.add(id,id===WINDMILL?4:1))return say(tr('Libere espaço na mochila.'));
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
    const trail=addTrail(stage,world,state,inv,{say,tr,commit(){refreshBag();save()},mobile,
        waterAnimated:()=>prefs.shader>0&&$('wave').checked,motionAnimated:()=>$('sails').checked,pause(open){
        clearActions();
        paused=open;sounds.pause(paused);
        if(open&&document.pointerLockElement) document.exitPointerLock();
        if(!open)lock();
    }});
    $('trailKey').onclick=()=>{if(playing&&!paused)trail.open()};
    const panel=merchantPanel(market,icon,state,open=>{
        clearActions();
        paused=open;sounds.pause(paused);
        if(open && document.pointerLockElement) document.exitPointerLock();
        if(!open){refreshBag();lock()}
    });
    function say(text) {
        clearTimeout(notice);
        $('notice').textContent=text;
        $('notice').hidden=false;
        notice=setTimeout(()=>$('notice').hidden=true,1450);
    }
    function select(index){
        if(selected!==(index+9)%9||secondary){gear.cancelDraw();stopMining();game.guard(false)}
        secondary=false;
        selected=(index+9)%9;
        refreshBag();
    }
    $('brand').prepend(icon(0,1));
    function refreshBag(){
        $('bar').replaceChildren();
        $('bar').classList.toggle('secondary',secondary);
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
        $('tip').textContent=heldName();
    }
    function heldName(){
        return (secondary?(prefs.hand===1?'▶  ':'◀  '):'')+tr(names[slots[activeSlot()]?.id]||'Mão');
    }
    refreshBag();
    const initialSize=[prefs.quality,prefs.resolution];
    $('applyScreen').onclick=()=>{
        if(save(true))window.location.reload();
        else{
            $('screenError').hidden=false;
            $('screenError').textContent=$('save').textContent;
        }
    };
    function applyPreferences(key){
        $('applyScreen').hidden=!mobile||(initialSize[0]===prefs.quality&&initialSize[1]===prefs.resolution);
        if(!key||['quality','resolution','radius','fov','shader'].includes(key))stage.configure($('detailedHorizon').checked);
        if(!key||['radius','pace','cache'].includes(key))world.configure(prefs);
        if(!key||key==='uiScale'){
            document.documentElement.style.setProperty('--ui',prefs.uiScale/100);
        }
        sounds.volume();
    }
    const menu=settingsPanel(mobile,prefs,applyPreferences,options,tr);
    function options() {
        for(const setting of settings) {
            if (setting==='life') activeLife=$('life').checked;
            else if (uniforms[setting]) uniforms[setting].value=$(setting).checked;
            try { localStorage.setItem('cuboterra.web.'+setting,String($(setting).checked)); } catch {}
        }
        prefs.animateHands=$('animateHands').checked;
        stage.configure($('detailedHorizon').checked);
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
    menu.highlight();
    applyPreferences();
    $('chooseMusic').onclick=()=>$('track').click();
    $('track').onchange=()=>{
        const file=$('track').files[0];
        if(!file)return;
        sounds.track(file);
        $('trackInfo').textContent=file.name;
        $('stopMusic').hidden=false;
    };
    $('stopMusic').onclick=()=>{
        sounds.track(null);
        $('track').value=$('trackInfo').textContent='';
        $('stopMusic').hidden=true;
    };
    function lock() {
        if (mobile||document.pointerLockElement===canvas) return;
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
        closeResetPrompt();
        menu.cancel();
        if(value){
            clearActions();
            records();
            $('sections').firstElementChild.click();
        }
        paused=value;sounds.pause(paused);
        $('pause').hidden=!paused;
        player.keys.clear();
        if (paused && document.pointerLockElement) document.exitPointerLock();
    }
    function go(place) {
        clearActions();
        location=place;
        player.visit(place);
        coordinates();
    }
    function coordinates() {
        // O atalho salvo é o ponto de entrada. A legenda acompanha também quem chegou a pé.
        const area=game.realms.roomName||(trail.atPlaza?'Vila das Flores':locations[location][6]);
        const caption=tr(area);
        if($('place').textContent!==caption)$('place').textContent=caption;
        if(mobile){
            $('flight').hidden=player.fuel===null&&!player.flying;
            $('flight').textContent=player.fuel===null?tr('Voo'):tr('Balão')+' '+player.fuel+' s · '+tr('Carvão')+' ×'+inv.count(8);
        }
        $('coords').textContent=(player.fuel===null?tr(player.flying?'Voo':'A pé'):tr('Balão')+' '+player.fuel+' s · '+tr('Carvão')+' ×'+inv.count(8))+'   '+Math.floor(p.x)+' / '+Math.floor(p.y-1.6199)+' / '+Math.floor(p.z);
    }
    $('gear').onclick=$('help').onclick=()=>pause(true);
    $('resume').onclick=()=>{pause(false);lock()};
    for (const button of document.querySelectorAll('nav button')) button.onclick=()=>{
        pause(false);go(button.dataset.go);lock();
    };
    document.addEventListener('pointerlockchange',()=>{
        if(mobile)return;
        if(document.pointerLockElement!==canvas)stopMining();
        if (document.pointerLockElement===canvas) refreshBag();
        else if (!paused) pause(true);
    });
    if(!mobile)window.addEventListener('blur',clearActions);
    window.addEventListener('mousemove',e=>{
        if(!paused && document.pointerLockElement===canvas) player.look(e.movementX*prefs.sensitivity*.02,e.movementY*prefs.sensitivity*.02);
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
        const item=slots[activeSlot()];
        const n=yieldCount(item,hit.id,!state.creative&&!world.edits.has(k));
        const origin=trail.mills.origin(k);
        const device=trail.lighthouse.grid.devices.get(k);
        const [dropId,dropN]=device?[electricalItem(device[3]),1]:origin?[WINDMILL,4]:harvestDrop(hit.id===255?254:hit.id,n,state.creative);
        const refund=state.creative?0:trail.mills.refund(k)+(device?.[6]??0);
        const freeDevice=device&&market.creative.has(k);
        if(refund){
            const room=inventory(slots.map(s=>s&&{...s}));
            if(!room.add(WINDMILL,refund)||!freeDevice&&!room.add(dropId,dropN)){
                say(tr('Libere espaço na mochila.'));
                return false;
            }
        }
        if(!freeDevice&&!inv.exchange([],dropId,dropN,false)){
            say(tr('Libere espaço na mochila.'));
            return false;
        }
        const wall=hit.id===254?trail.lighthouse.support(k):0;
        if(origin?!trail.mills.remove(k):!world.edit(...hit.cells,wall||0))return false;
        if(hit.id===254||hit.id===255)trail.lighthouse.grid.removed(hit.cells);
        if(refund)inv.add(WINDMILL,refund);
        while(trail.mills.count(k))trail.mills.detach(k);
        delete state.boxes[k];
        delete state.furnaces[k];
        if(!state.creative&&tool(item?.id))inv.use(activeSlot(),true);
        if(market.mine(origin??hit.cells,dropId,dropN)){
            collecting+=dropN;
            say('+'+dropN+' '+tr(names[dropId]));
        }
        refreshBag();
        if(device)save();
        return true;
    }
    function mineStep(hit,dt){
        if(!hit||hit.id===28||hit.id===45||player.stunned||(!mobile&&document.pointerLockElement!==canvas)||
            mining.id!==slots[activeSlot()]?.id)return stopMining();
        const key=hit.cells.join(',');
        if(mining.target!==key||mining.block!==hit.id){
            mining.target=key;mining.block=hit.id;mining.elapsed=0;
            mining.time=miningTime(slots[activeSlot()],hit.id);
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
    function interact(place) {
        stopMining();
        if(player.stunned)return;
        gear.action();
        const actor=place?actors.focus():-1;
        if(actor>=0) return panel.open(actor);
        const id=slots[activeSlot()]?.id;
        if(place&&id===8&&player.fuel!==null){
            say(tr(player.refuel()?'Carvão no queimador · +30 s':'Queimador cheio'));
            return;
        }
        if(place&&id===438){
            if(!inv.count(8))return say(tr('Leve carvão para acender o balão.'));
            if(!player.inflate())return say(tr('Use o balão em solo, ao ar livre e com espaço acima.'));
            if(!state.creative)inv.use(activeSlot());
            say(tr(mobile?'Use carvão para somar 30 s ao balão.':'Balão · Use carvão na mão para somar 30 s · Shift desce'));
            refreshBag();
            return;
        }
        const waterEgg=place&&id>=433&&id<=437;
        const bucket=place&&(id===372||id===373);
        const hit=player.target(waterEgg||bucket,bucket?trail.lighthouse.water.flow:null);
        if(bucket){
            if(!trail.lighthouse.water.bucket(slots[activeSlot()],hit,pos=>trail.mills.reserved(pos))){
                return say(tr(id===372?'Mire na fonte de água.':'Escolha uma face livre para despejar água.'));
            }
            refreshBag();save();return;
        }
        if(waterEgg){
            if(!$('coast').checked)return say(tr('Ative Tartarugas e peixes em Efeitos.'));
            if(!hit||hit.id!==23)return say(tr('Mire na água para usar este ovo.'));
            if(state.aquatic_homes.length>=24)return say(tr('Limite de animais aquáticos atingido.'));
            state.aquatic_homes.push([id-433,...hit.cells]);
            if(!state.creative)inv.use(activeSlot());
            refreshBag();
            save();
            return;
        }
        if(!place&&game.attack(id,activeSlot(),hit)){refreshBag();return}
        const grid=trail.lighthouse.grid;
        const device=hit&&grid.devices.get(hit.cells.join(','));
        if(place&&hit&&id===WIND_BLADE&&device?.[3]===1){
            if(!grid.installBlade(hit.cells,state.creative))return say(tr('Gerador eólico · três pás já instaladas.'));
            if(!state.creative)inv.use(activeSlot());
            say(tr('Pás no eixo · %d/3').replace('%d',device[5]));
            trail.lighthouse.tick(0);refreshBag();save();return;
        }
        if(place&&hit&&!id&&device?.[3]===1){
            if(!mobile&&!player.keys.has('ShiftLeft')&&!player.keys.has('ShiftRight')){
                say(tr(device[5]?'Mão vazia + Agachar remove uma pá':'Insira três pás de moinho · Área frontal livre de 7 × 7'));
                return;
            }
            if(device[5]&&device[5]===device[6]&&!inv.exchange([],WIND_BLADE,1,false))return say(tr('Libere espaço na mochila.'));
            const paid=grid.detachBlade(hit.cells);
            if(paid===1)inv.add(WIND_BLADE);
            if(paid>=0){
                say(tr('Pás no eixo · %d/3').replace('%d',device[5]));
                trail.lighthouse.tick(0);refreshBag();save();
            }
            return;
        }
        if(place&&hit?.previous&&id===WINDMILL){
            if(!trail.mills.mount(hit.cells,hit.previous,state.creative)){
                say(tr('Use a lateral de um bloco alto. Deixe o giro das quatro pás livre.'));
                return;
            }
            if(!state.creative)inv.use(activeSlot());
            placed++;
            say(tr('Pás no eixo · %d/4').replace('%d',trail.mills.count(hit.cells.join(','))));
            trail.mills.refresh(p);
            refreshBag();save();return;
        }
        if(place&&hit&&!id&&trail.mills.count(hit.cells.join(','))){
            const k=hit.cells.join(',');
            if(!state.creative&&trail.mills.refund(k)===trail.mills.count(k)&&!inv.add(WINDMILL))return say(tr('Libere espaço na mochila.'));
            trail.mills.detach(k);
            say(tr('Pás no eixo · %d/4').replace('%d',trail.mills.count(k)));
            refreshBag();save();return;
        }
        if(place&&hit&&id===254&&trail.lighthouse.support(hit.cells.join(','))===hit.id){
            if(world.edit(...hit.cells,254)){
                if(!state.creative)inv.use(activeSlot());
                placed++;refreshBag();save();
            }
            return;
        }
        if(place&&hit&&trail.lighthouse.operate(hit.cells)){save();return}
        if(place&&hit&&id===260&&trail.lighthouse.grid.toggle(hit.cells)){
            trail.lighthouse.tick(0);save();return;
        }
        if(place&&hit&&electricalRole(id)===undefined&&(!id||player.keys.has('ShiftLeft')||player.keys.has('ShiftRight'))&&grid.cycle(hit.cells)){
            trail.lighthouse.tick(0);save();return;
        }
        if(place&&hit&&[25,26,27].includes(hit.id)&&!player.keys.has('ShiftLeft')&&!player.keys.has('ShiftRight'))return bag(true,hit.id,hit.cells.join(','));
        if(place&&foodValue(id)){if(eatFood(inv,state,activeSlot())){refreshBag();save()}return}
        if(place&&id===361){game.attack(id,activeSlot(),hit);refreshBag();return}
        if(!hit)return;
        if(place){
            const role=electricalRole(id),blockId=role===undefined?id:254;
            if(!id||blockId>=256||!hit.previous||trail.mills.reserved(hit.previous)||solid(blockId)&&player.overlaps(...hit.previous))return;
            // Um módulo sozinho não produz tijolos se o suporte também foi retirado.
            if(role!==undefined&&trail.lighthouse.support(hit.previous.join(',')))return;
            const axis=[13,14,15,55,64].includes(id)?
                (hit.previous[0]!==hit.cells[0]?1:hit.previous[2]!==hit.cells[2]?2:0):0;
            if(role!==undefined&&!grid.canPlace(hit.previous,role!==0))return say(tr('Limite de módulos atingido.'));
            const previous=world.block(...hit.previous);
            if(world.edit(...hit.previous,blockId,axis)){
                placed++;
                if(role!==undefined){
                    grid.placed(hit.previous);
                    const dx=hit.previous[0]-hit.cells[0],dz=hit.previous[2]-hit.cells[2];
                    const vx=p.x-hit.previous[0]-.5,vz=p.z-hit.previous[2]-.5;
                    const face=dx?dx>0?1:3:dz?dz>0?0:2:Math.abs(vx)>Math.abs(vz)?vx>0?1:3:vz>0?0:2;
                    const configured=grid.configureDevice(hit.previous,role,face);
                    if(!configured&&role!==0){
                        world.edit(...hit.previous,previous);grid.removed(hit.previous);placed--;return;
                    }
                    if(configured&&role!==0&&state.creative)market.place(hit.previous);
                    const tip={0:'Mão vazia alterna condutor e bateria · Lingote de cobre abre o circuito',
                        1:'Insira três pás de moinho · Área frontal livre de 7 × 7',
                        3:'Lâmpada · Conecte à rede elétrica',
                        4:'Instale na margem · Correnteza lateral atravessa as pás inferiores da roda de 3×3'}[role];
                    say(tr(tip));
                }
                if(!state.creative||role===undefined)inv.use(activeSlot());
                trail.lighthouse.water.update();
                if(role!==undefined){trail.lighthouse.tick(0);save()}
            }
            refreshBag();
        }else if(state.creative||!miningTime(slots[activeSlot()],hit.id)){
            breakBlock(hit);
        }else{
            mining={id,stroke:0};
        }
    }
    canvas.oncontextmenu=e=>e.preventDefault();
    function press(button,quick=false){
        if(paused||!playing||game.blocking||player.stunned||gear.drawing)return;
        // Uma chave ou um altar na mira recebe Usar antes do arco e do escudo.
        if(button===2&&(game.bell.use()||game.realms.use())){
            stopMining();gear.action();refreshBag();
            return;
        }
        if(quick)return interact(true);
        const aimed=button===2&&actors.focus()<0;
        if(aimed&&(slots[activeSlot()]?.id===WINDMILL||foodValue(slots[activeSlot()]?.id)))return interact(true);
        if(aimed){
            const target=player.target()?.cells;
            const id=slots[activeSlot()]?.id,k=target?.join(',');
            if(electricalRole(id)!==undefined||id===372||id===373||trail.lighthouse.isSwitch(target)||
                ((!id||id===260)&&target&&trail.lighthouse.grid.statuses.has(k))||(!id&&trail.mills.count(k)))return interact(true);
        }
        if(aimed&&slots[activeSlot()]?.id!==361&&!mobile&&shieldSlot()>=0){
            guard(true);
            return;
        }
        if(aimed&&slots[activeSlot()]?.id===361){
            if(!state.creative&&!inv.count(362))return say(tr('Flecha')+' × 0');
            return gear.beginDraw();
        }
        if(button===0||button===2)interact(button===2);
    }
    function release(button,cancel=false){
        if(button===0)stopMining();
        if(button!==2)return;
        if(!mobile&&!player.keys.has('KeyX'))guard(false);
        if(!gear.drawing)return;
        if(cancel)return gear.cancelDraw();
        gear.releaseDraw();
        if(!paused&&playing&&!player.stunned&&slots[activeSlot()]?.id===361){
            game.attack(361,activeSlot(),player.target());
            refreshBag();
        }
    }
    if(!mobile){
        canvas.onmousedown=e=>{
            if(paused||!playing)return;
            if(document.pointerLockElement!==canvas)return lock();
            press(e.button);
        };
        window.addEventListener('mouseup',e=>release(e.button));
    }
    function daylight(){
        day=!day;state.hour=day?9:21;
        if(day)market.dawn();
        say(tr(day?'Amanhecer':'Anoitecer'));
    }
    function shieldSlot(){
        return slots[supportSlot()]?.id===371?supportSlot():slots[activeSlot()]?.id===371?activeSlot():-1;
    }
    function guard(value){
        const index=shieldSlot();
        if(value&&index>=0&&!player.stunned){
            stopMining();
            gear.cancelDraw();
            game.guard(true,index);
        }else game.guard(false);
    }
    function swap(){
        stopMining();
        game.guard(false);
        gear.cancelDraw();
        secondary=switchHand(slots,selected,secondary);
        refreshBag();
        say(tr((prefs.hand===1)!==secondary?'Mão ativa · esquerda':'Mão ativa · direita'));
    }
    if(mobile){
        $('mark').append(icon(0,1));
        touch=touchControls({canvas,preferences:prefs,player,guard,shieldSlot,active:()=>playing&&!paused,bag,swap,daylight,
            cycle:()=>gear.cycle(),pause,press,release,stopMining,mining:()=>!!mining,enableAudio:sounds.enable,tr});
    }
    canvas.onwheel=e=>{if(!paused) select(selected+Math.sign(e.deltaY))};
    window.addEventListener('keydown',e=>{
        if (!playing || e.altKey || e.metaKey || !$('intro').hidden) return;
        if(e.ctrlKey && !e.code.startsWith('Control')){
            if(!['KeyW','KeyA','KeyS','KeyD','Space'].includes(e.code) || paused || !document.pointerLockElement)return;
            e.preventDefault();
        }
        const k=remap(prefs.keys,e.code);
        if(!k)return;
        if(k==='F1'){
            e.preventDefault();
            if(!paused&&!e.repeat)$('screen').hidden=!$('screen').hidden;
            return;
        }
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
        if(k==='KeyA'&&player.keys.has('F3')){
            e.preventDefault();
            player.keys.delete('F3');
            $('debug').hidden=!$('debug').hidden;
            reloadTerrain();
            return;
        }
        player.keys.add(k);
        if(k==='KeyJ'){gear.cancelDraw();trail.open();return}
        const place={KeyI:'ilha',KeyY:'sino',KeyG:'mina',KeyR:'inicio',KeyV:'voo',KeyH:'vila',KeyM:'moinho',KeyL:'farol',KeyC:'jardim',KeyP:'enseada'}[k];
        if (place) go(place);
        if (k==='KeyN')daylight();
        if (k==='KeyF') say(tr(player.toggle()?'Voo · Espaço para subir, Shift para descer':'A pé'));
        if (k==='F3') $('debug').hidden=!$('debug').hidden;
        if(k==='KeyE'||k==='KeyB')bag(true);
        if(k==='KeyK')swap();
        if(k==='KeyX')guard(true);
        if(/^Digit[1-9]$/.test(k))select(Number(k.slice(-1))-1);
        if(k==='KeyQ')press(2,true);
    });
    window.addEventListener('keyup',e=>{
        const k=remap(prefs.keys,e.code);
        player.keys.delete(k);
        if(k==='KeyX')guard(false);
    });
    translateUI(()=>{
        touch?.labels();
        creativePalette();
        records();
        refreshBag();
        describeRegions();
        setResetStatus(resetStatusKey);
        distance.oninput();
        coordinates();
    });
    go(saved&&Object.hasOwn(locations,saved.location)?saved.location:location);
    if(saved){
        p.fromArray(saved.pose);camera.rotation.set(saved.pose[4],saved.pose[3],0,'YXZ');
        if(player.flying!==!!saved.flying)player.toggle();
        world.update(p,camera.rotation.y,true);
    }
    day=state.hour>=5&&state.hour<19;
    // Mudar o tamanho do canvas apaga os pixels mesmo com o relógio em pausa.
    window.addEventListener('resize',()=>{
        if(playing&&paused&&!document.hidden)gear.render(0,slots[activeSlot()]?.id,game.blocking,secondary,slots[supportSlot()]?.id);
    });
    let autosave=0;
    let last=performance.now(),stamp=last,frames=0,fps=0;
    function reloadTerrain(){
        if(world.reload())say(tr('Recarregando o terreno…'));
    }
    $('reloadTerrain').onclick=reloadTerrain;
    function report() {
        const {calls,triangles}=renderer.info.render;
        return {energy:state.energy,electricDevices:state.electricDevices,flow:state.water.flow.length,lighthouse:trail.lighthouse.report(),visibility:world.sight.stats(),reloads:world.reloads,textureSize,mobile,radius:prefs.radius,fov:camera.fov,roll:gear.roll,running:player.running,
            viewMotion:prefs.viewMotion,biomeChunks,ringing:trail.ringing,drawing:gear.drawing,horizon:uniforms.horizonEnd.value,fuel:player.fuel,location,bell:game.bell.report(),realms:game.realms.report(),x:p.x,y:p.y,z:p.z,yaw:camera.rotation.y,pitch:camera.rotation.x,
            day:uniforms.day.value,playing,paused,flying:player.flying,ready:world.ready,chunks:world.count,
            demo,torch:uniforms.heldTorch.value,health:state.hp,enemies:game.enemies().length,hour:state.hour,fps,calls,triangles,collecting,placed,selected,secondary,blocking:game.blocking,held:slots[activeSlot()]?.id,activeLife,hit:player.target()?.id,merchant:actors.focus(),market:panel.isOpen(),copper:market.bag[260],turtles:state.turtles};
    }
    window.cuboterra={report};
    let nextFrame=0;
    function tick(now) {
        if (stopped) return;
        requestAnimationFrame(tick);
        const limit=frameLimit(prefs,document.hasFocus());
        if(limit){
            if(now+.5<nextFrame&&!paused)return;
            nextFrame=(nextFrame<now-1000/limit||paused?now:nextFrame)+1000/limit;
        }else nextFrame=0;
        const dt=Math.max(0,Math.min(.05,(now-last)/1000));
        last=now;
        if(paused || document.hidden) {stopMining();stamp=now;frames=0;return}
        world.flush();
        if(!playing) {
            $('progress').firstElementChild.style.width=Math.round(world.count/world.total*100)+'%';
            $('loadText').textContent=world.count+' / '+world.total+' chunks';
            if(!world.ready) return;
            $('loading').hidden=true;
            playing=true;
            if(mobile)$('intro').hidden=false;
            stamp=now;
        }
        touch?.tick(dt);
        player.step(dt);
        state.hour=(state.hour+dt*24/(60*prefs.dayMinutes))%24;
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
        weather(dt,prefs.dayMinutes);
        life(uniforms.clock.value,activeLife,$('animals').checked);
        trail.tick(dt,$('sails').checked);
        cove(dt,$('coast').checked,$('motion').checked,$('skyLamps').checked,day);
        actors.update(uniforms.clock.value,$('animals').checked,state.hour,$('motion').checked);
        const target=actors.focus();
        const electrical=hit&&(hit.id===254||hit.id===255)?trail.lighthouse.grid.describe(hit.cells):null;
        const tip=target>=0?(mobile?'': 'Q · ')+tr('Falar com')+' '+people[target].name:electrical||heldName();
        if($('tip').textContent!==tip && (mobile || document.pointerLockElement===canvas || target>=0 || $('tip').textContent.startsWith('Q · '))) $('tip').textContent=tip;
        renderer.info.reset();
        world.customAtlas=!!pack;
        stage.reflect(prefs.shader>0&&$('reflect').checked,world.sight.mirror);
        gear.render(dt,slots[activeSlot()]?.id,game.blocking,secondary,slots[supportSlot()]?.id);
        if(mobile&&!$('intro').hidden){
            paused=true;
            sounds.pause(true);
        }
        frames++;
        if (frames<5 && now-stamp>300) {frames=0;stamp=now}
        if (now-stamp>440) {
            fps=Math.round(frames*1000/(now-stamp));
            frames=0;stamp=now;
            const {calls,triangles}=renderer.info.render;
            $('stats').textContent=fps+' FPS';
            coordinates();
            if (!$('debug').hidden) $('debug').textContent=tr('Seed 121126 · raio 16').replace(/16$/,prefs.radius)+'\n'+world.count+' chunks · '+calls+' '+tr('chamadas')+'\n'+triangles.toLocaleString(document.documentElement.lang)+' '+tr('triângulos')+'\n'+canvas.width+' × '+canvas.height+' · WebGL 2'+'\n'+tr('Seções ocultas')+' '+world.sight.stats().hidden+'/'+world.sight.stats().total+' · F3+A';
        }
    }
    requestAnimationFrame(tick);
}
boot().catch(e=>fail(e.message));
