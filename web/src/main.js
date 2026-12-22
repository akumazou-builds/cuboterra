import { addActors } from './actors.js';
import { createMarket } from './market.js';
import { people, tr, translateUI, merchantPanel } from './market-ui.js';
import { createStage } from './render.js';
import { createWorld } from './world.js';
import { createPlayer, locations } from './player.js';
import { addLife } from './life.js';
import { names, tiles, solid } from './blocks.js';

const $=id=>document.getElementById(id);
const canvas=document.querySelector('canvas');
const settings=['wave','life','cutout','wind','animals'];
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
        node.style.backgroundImage='url("'+ATLAS+'")';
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
    const image=new Image();
    image.src=ATLAS;
    await image.decode();
    const stage=createStage(canvas,image);
    const {camera,scene,renderer,uniforms}=stage;
    renderer.debug.onShaderError=(gl,program,v,f)=>fail(gl.getShaderInfoLog(v)+gl.getShaderInfoLog(f));
    canvas.addEventListener('webglcontextlost',()=>fail(tr('A conexão com a GPU foi perdida. Recarregue a página.')));
    const world=createWorld(stage,fail);
    const player=createPlayer(stage,world);
    const life=addLife(stage,world);
    const p=camera.position;
    const slots=[0,1,65,15,56,66,24];
    let selected=0,notice,paused=false,playing=false,day=true,activeLife=true,location='inicio';
    let collecting=0,placed=0;
    const actors=addActors(stage,world,people);
    const market=createMarket(people);
    const panel=merchantPanel(market,icon,open=>{
        paused=open;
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
    function select(index) {
        selected=(index+slots.length)%slots.length;
        [...$('bar').children].forEach((el,i)=>el.classList.toggle('active',i===selected));
        $('tip').textContent=tr(names[slots[selected]] ?? 'Picareta');
    }
    $('brand').prepend(icon(0,1));
    slots.forEach((id,i)=>{
        const button=document.createElement('button');
        button.title=names[id] ?? 'Picareta · clique para minerar';
        button.className='slot'+(i===0?' active':'');
        const label=document.createElement('label');
        label.textContent=i+1;
        button.append(icon(id?tiles[id]:60,id===1?1:tiles[id],!id||id===24),label);
        button.onclick=()=>select(i);
        $('bar').appendChild(button);
    });
    const bagButton=document.createElement('button');
    bagButton.className='slot';
    bagButton.onclick=()=>refreshBag(true);
    $('bar').append(bagButton);
    function refreshBag(cycle=false) {
        const items=Object.keys(market.bag).map(Number).filter(id=>market.bag[id]>0 && tiles[id]!=null);
        const at=items.indexOf(slots[7]);
        bagButton.hidden=!items.length;
        if(!items.length){
            slots.length=7;
            if(selected===7) select(0);
            if(cycle) say(tr('Mochila vazia'));
            return;
        }
        const id=items[at<0?0:(at+Number(cycle))%items.length];
        slots[7]=id;
        const count=document.createElement('label');
        count.textContent='8 · '+market.bag[id];
        bagButton.title=tr(names[id])+' · B';
        bagButton.replaceChildren(icon(tiles[id],tiles[id],[24,29,30].includes(id)),count);
        if(cycle) select(7);
    }
    refreshBag();
    function options() {
        for(const setting of settings) {
            if (setting==='life') activeLife=$('life').checked;
            else if (setting!=='animals') uniforms[setting].value=$(setting).checked;
            try { localStorage.setItem('cuboterra.web.'+setting,String($(setting).checked)); } catch {}
        }
    }
    for(const key of settings) {
        try { $(key).checked=localStorage.getItem('cuboterra.web.'+key)!=='false'; } catch {}
        $(key).onchange=options;
    }
    options();
    function lock() {
        if (document.pointerLockElement===canvas) return;
        canvas.focus();
        try { canvas.requestPointerLock()?.catch(()=>say(tr('Use as setas para olhar ao redor'))); } catch {}
    }
    function pause(value) {
        paused=value;
        $('pause').hidden=!paused;
        player.keys.clear();
        if (paused && document.pointerLockElement) document.exitPointerLock();
    }
    function go(place) {
        location=place;
        player.visit(place);
        $('place').textContent=tr(locations[place][6]);
        coordinates();
    }
    function coordinates() {
        $('coords').textContent=tr(player.flying?'Voo':'A pé')+'   '+Math.floor(p.x)+' / '+Math.floor(p.y-1.6199)+' / '+Math.floor(p.z);
    }
    $('gear').onclick=$('help').onclick=()=>pause(true);
    $('resume').onclick=()=>{pause(false);lock()};
    for (const button of document.querySelectorAll('nav button')) button.onclick=()=>{
        pause(false);go(button.dataset.go);lock();
    };
    document.addEventListener('pointerlockchange',()=>{
        if (document.pointerLockElement===canvas) select(selected);
        else if (!paused) pause(true);
    });
    window.addEventListener('blur',()=>player.keys.clear());
    window.addEventListener('mousemove',e=>{
        if(!paused && document.pointerLockElement===canvas) player.look(e.movementX*.0024,e.movementY*.0024);
    });
    function interact(place,talk=place) {
        const actor=talk?actors.focus():-1;
        if(actor>=0) return panel.open(actor);
        const hit=player.target();
        if (!hit) return;
        if (place) {
            const id=slots[selected];
            if (!id) return say(tr('Selecione um bloco com 2–7'));
            if (solid(id) && player.overlaps(...hit.previous)) return;
            if (world.edit(...hit.previous,id)) {
                placed++;
                if(selected===7) {
                    market.bag[id]--;
                    refreshBag();
                } else market.place(hit.previous);
            }
        } else {
            if(!world.edit(...hit.cells,0)) return say(tr('Rocha matriz'));
            const n=market.mine(hit.cells,hit.id);
            refreshBag();
            collecting++;
            say((n?'+1 ':'')+tr(names[hit.id])+(n?' · '+n:''));
        }
    }
    canvas.oncontextmenu=e=>e.preventDefault();
    canvas.onmousedown=e=>{
        if (paused || !playing) return;
        if (document.pointerLockElement!==canvas) return lock();
        if (e.button===0 || e.button===2) interact(e.button===2);
    };
    canvas.onwheel=e=>{if(!paused) select(selected+Math.sign(e.deltaY))};
    window.addEventListener('keydown',e=>{
        if (!playing || e.altKey || e.metaKey || (e.ctrlKey && e.code!=='ControlLeft')) return;
        const k=e.code;
        if(panel.isOpen()){if(k==='Escape') panel.close();return}
        if (k==='Escape') {
            if (!e.repeat && !document.pointerLockElement) pause(!paused);
            return;
        }
        if (paused) return;
        if (k==='Space' || k==='F3' || k.startsWith('Arrow')) e.preventDefault();
        player.keys.add(k);
        if(e.repeat) return;
        const place={KeyI:'ilha',KeyG:'mina',KeyR:'inicio',KeyV:'voo',KeyH:'vila'}[k];
        if (place) go(place);
        if (k==='KeyN') {day=!day;if(day)market.dawn();say(tr(day?'Amanhecer':'Anoitecer'))}
        if (k==='KeyF') say(tr(player.toggle()?'Voo · Espaço para subir, Shift para descer':'A pé'));
        if (k==='F3') $('debug').hidden=!$('debug').hidden;
        if(k==='KeyB') refreshBag(true);
        if (/^Digit[1-8]$/.test(k) && Number(k.slice(-1))<=slots.length) select(Number(k.slice(-1))-1);
        if (k==='KeyE' || k==='KeyQ') interact(k==='KeyQ',true);
    });
    window.addEventListener('keyup',e=>player.keys.delete(e.code));
    translateUI(()=>{
        $('place').textContent=tr(locations[location][6]);
        [...$('bar').children].forEach((el,i)=>el.title=tr(names[slots[i]]??'Picareta · clique para minerar'));
        if(playing) select(selected);
        coordinates();
    });
    go(location);
    let last=performance.now(),stamp=last,frames=0,fps=0;
    function report() {
        const {calls,triangles}=renderer.info.render;
        return {location,x:p.x,y:p.y,z:p.z,yaw:camera.rotation.y,pitch:camera.rotation.x,
            day:uniforms.day.value,playing,paused,flying:player.flying,ready:world.ready,chunks:world.count,
            fps,calls,triangles,collecting,placed,selected,activeLife,hit:player.target()?.id,merchant:actors.focus(),market:panel.isOpen(),copper:market.bag[12]};
    }
    window.cuboterra={report};
    function tick(now) {
        if (stopped) return;
        requestAnimationFrame(tick);
        const dt=Math.max(0,Math.min(.05,(now-last)/1000));
        last=now;
        if(paused || document.hidden) {stamp=now;frames=0;return}
        world.flush();
        if(!playing) {
            $('progress').firstElementChild.style.width=Math.round(world.count/797*100)+'%';
            $('loadText').textContent=tr('Preparando a clareira')+' · '+world.count+' / 797 chunks';
            if(!world.ready) return;
            $('loading').hidden=true;
            playing=true;
            stamp=now;
        }
        player.step(dt);
        player.target();
        uniforms.clock.value+=dt;
        if(uniforms.wind.value) uniforms.cloudTime.value+=dt;
        uniforms.day.value+=(Number(day)-uniforms.day.value)*Math.min(1,dt*4);
        uniforms.waterline.value=Number(world.block(Math.floor(p.x),Math.floor(p.y),Math.floor(p.z))===23);
        uniforms.depth.value=Math.min(1,Math.max(0,(61-p.y)/16));
        life(uniforms.clock.value,activeLife,$('animals').checked);
        actors.update(uniforms.clock.value,$('animals').checked);
        const target=actors.focus();
        const tip=target>=0?'E · '+tr('Falar com')+' '+people[target].name:tr(names[slots[selected]]??'Picareta');
        if($('tip').textContent!==tip && (document.pointerLockElement===canvas || target>=0 || $('tip').textContent.startsWith('E · '))) $('tip').textContent=tip;
        renderer.render(scene,camera);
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
