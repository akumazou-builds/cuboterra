import { createStage } from './render.js';
import { createWorld } from './world.js';
import { createPlayer, locations } from './player.js';
import { addLife } from './life.js';
import { names, tiles, solid } from './blocks.js';

const $=id=>document.getElementById(id);
const canvas=document.querySelector('canvas');
const settings=['wave','life','cutout','wind'];
let stopped=false;
function fail(message) {
    stopped=true;
    $('loading').hidden=false;
    $('loadText').textContent='Não foi possível abrir o mundo. Confira a aceleração gráfica e o WebGL 2. '+message;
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
    canvas.addEventListener('webglcontextlost',()=>fail('A conexão com a GPU foi perdida. Recarregue a página.'));
    const world=createWorld(stage,fail);
    const player=createPlayer(stage,world);
    const life=addLife(stage,world);
    const p=camera.position;
    const slots=[0,1,65,15,56,66,24];
    let selected=0,notice,paused=false,playing=false,day=true,activeLife=true,location='inicio';
    let collecting=0,placed=0;
    const collected={};
    function say(text) {
        clearTimeout(notice);
        $('notice').textContent=text;
        $('notice').hidden=false;
        notice=setTimeout(()=>$('notice').hidden=true,1450);
    }
    function select(index) {
        selected=(index+slots.length)%slots.length;
        [...$('bar').children].forEach((el,i)=>el.classList.toggle('active',i===selected));
        $('tip').textContent=names[slots[selected]] ?? 'Picareta';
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
    function options() {
        for(const setting of settings) {
            if (setting==='life') activeLife=$('life').checked;
            else uniforms[setting].value=$(setting).checked;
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
        try { canvas.requestPointerLock()?.catch(()=>say('Use as setas para olhar ao redor')); } catch {}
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
        $('place').textContent=locations[place][6];
        coordinates();
    }
    function coordinates() {
        $('coords').textContent=(player.flying?'Voo':'A pé')+'   '+Math.floor(p.x)+' / '+Math.floor(p.y-1.6199)+' / '+Math.floor(p.z);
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
    function interact(place) {
        const hit=player.target();
        if (!hit) return;
        if (place) {
            const id=slots[selected];
            if (!id) return say('Selecione um bloco com 2–7');
            if (solid(id) && player.overlaps(...hit.previous)) return;
            if (world.edit(...hit.previous,id)) placed++;
        } else {
            if(!world.edit(...hit.cells,0)) return say('Rocha matriz');
            const n=collected[hit.id]=(collected[hit.id]??0)+1;
            collecting++;
            say('+1 '+names[hit.id]+' · '+n);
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
        if (k==='Escape') {
            if (!e.repeat && !document.pointerLockElement) pause(!paused);
            return;
        }
        if (paused) return;
        if (k==='Space' || k==='F3' || k.startsWith('Arrow')) e.preventDefault();
        player.keys.add(k);
        if(e.repeat) return;
        const place={KeyI:'ilha',KeyG:'mina',KeyR:'inicio',KeyV:'voo'}[k];
        if (place) go(place);
        if (k==='KeyN') {day=!day;say(day?'Amanhecer':'Anoitecer')}
        if (k==='KeyF') say(player.toggle()?'Voo · Espaço para subir, Shift para descer':'A pé');
        if (k==='F3') $('debug').hidden=!$('debug').hidden;
        if (/^Digit[1-7]$/.test(k)) select(Number(k.slice(-1))-1);
        if (k==='KeyE' || k==='KeyQ') interact(k==='KeyQ');
    });
    window.addEventListener('keyup',e=>player.keys.delete(e.code));
    go(location);
    let last=performance.now(),stamp=last,frames=0,fps=0;
    function report() {
        const {calls,triangles}=renderer.info.render;
        return {location,x:p.x,y:p.y,z:p.z,yaw:camera.rotation.y,pitch:camera.rotation.x,
            day:uniforms.day.value,playing,paused,flying:player.flying,ready:world.ready,chunks:world.count,
            fps,calls,triangles,collecting,placed,selected,activeLife,hit:player.target()?.id};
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
            $('loadText').textContent='Preparando a clareira · '+world.count+' de 797 chunks';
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
        life(uniforms.clock.value,activeLife);
        renderer.render(scene,camera);
        frames++;
        if (frames<5 && now-stamp>300) {frames=0;stamp=now}
        if (now-stamp>440) {
            fps=Math.round(frames*1000/(now-stamp));
            frames=0;stamp=now;
            const {calls,triangles}=renderer.info.render;
            $('stats').textContent=fps+' FPS';
            coordinates();
            if (!$('debug').hidden) $('debug').textContent='Seed 121126 · raio 16\n'+world.count+' chunks · '+calls+' chamadas\n'+triangles.toLocaleString('pt-BR')+' triângulos\n'+canvas.width+' × '+canvas.height+' · WebGL 2';
        }
    }
    requestAnimationFrame(tick);
}
boot().catch(e=>fail(e.message));
