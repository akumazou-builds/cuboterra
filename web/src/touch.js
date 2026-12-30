// Ícones originais da edição de iPhone de 27/12, compartilhados com o site.
const icons={gear:'<path fill="#ffecc3" d="M5 4h5v16H5zM14 4h5v16h-5z"/>',
    trailKey:'<path fill="#ffca75" d="M3 4h8v2h2V4h8v15h-8v2h-2v-2H3z"/><path fill="#93502b" d="M11 6h2v13h-2zM5 8h4v2H5zm10 0h4v2h-4zM5 12h4v2H5z"/><path fill="#5ca09a" d="M16 4h3v11l-1-1h-1l-1 1z"/>',
    packKey:'<path fill="#d88648" d="M8 2h8v3h3v4h2v12H3V9h2V5h3z"/><path fill="#5b3525" d="M10 4h4v2h-4zM5 11h14v3H5zM7 16h10v4H7z"/><path fill="#ffce70" d="M10 10h4v5h-4zM6 6h12v2H6z"/>',
    hitKey:'<path fill="#e4ffff" d="M18 2h4v5L10 18l-4-4z"/><path fill="#70b3bb" d="M22 3v4L10 18l-2-2z"/><path fill="#cb8840" d="M2 19l5-5 3 3-5 5H2z"/><path fill="#ffe591" d="M3 10h3l8 8v3h-3l-8-8z"/>',
    useKey:'<path fill="#f3b061" d="M2 7l10-5 10 5-10 6z"/><path fill="#c9793e" d="M2 8l9 5v9l-9-5z"/><path fill="#9b512d" d="M13 13l9-5v9l-9 5z"/><path fill="#fff1c1" d="M16 10h3v3h3v3h-3v3h-3v-3h-3v-3h3z"/>',
    jumpKey:'<path fill="#ffedc7" d="M10 3h4v3h3v3h3v4h-4v-2h-2v6h-4v-6H8v2H4V9h3V6h3zM6 19h12v2H6z"/>',
    guardKey:'<path fill="#eab665" d="M3 3h18v11l-9 8-9-8z"/><path fill="#447a76" d="M6 6h12v7l-6 5-6-5z"/><path fill="#f8d879" d="M11 6h2v11h-2z"/>'};

export function useTouch(query,coarse,device){
    if(query.has('touch'))return query.get('touch')==='1';
    return coarse||/iPhone|iPad|iPod/.test(device.userAgent)
        ||(device.maxTouchPoints>1&&device.platform==='MacIntel');
}

// Cada contato controla uma ação. Girar a câmera nunca rouba o dedo da caminhada.
export function joystick(x,y,radius){
    const d=Math.hypot(x,y);
    const fraction=d/radius;
    const input=Math.min(1,Math.max(0,(fraction-.12)/.63))/Math.max(.01,d);
    const limit=Math.min(1,radius/Math.max(1,d));
    return {x:x*input,y:y*input,sprint:fraction>=.92,dx:x*limit,dy:y*limit};
}

export function touchControls({canvas,preferences,player,slots,game,active,bag,swap,daylight,cycle,pause,
    press,release,stopMining,mining,enableAudio,tr}){
    const $=id=>document.getElementById(id);
    const stick=$('stick'),handle=stick.firstElementChild;
    const fingers=new Map();
    const pad=player.pad;
    let repeat=0;
    for(const [id,art] of Object.entries({...icons,downKey:icons.jumpKey})){
        const node=$(id);
        node.innerHTML='<svg viewBox="0 0 24 24" aria-hidden="true">'+art+'</svg>';
        if(node.dataset.caption)node.append(document.createTextNode(''));
    }
    $('location').prepend($('vitals'));
    $('screen').hidden=true;
    $('packKey').onclick=()=>{if(active())bag(true)};
    $('swapKey').onclick=()=>{swap();bag(false)};
    $('dayKey').onclick=()=>{daylight();pause(false)};
    $('flyKey').onclick=()=>{player.toggle();pause(false)};
    $('viewKey').onclick=()=>{cycle();pause(false)};
    $('begin').onclick=()=>{
        enableAudio();
        $('intro').hidden=true;
        $('screen').hidden=false;
        pause(false);
    };
    const nav=$('pause').querySelector('nav');
    for(const place of ['mina','enseada','inicio'])nav.prepend(nav.querySelector('[data-go="'+place+'"]'));
    function labels(){
        for(const button of nav.children)button.firstChild.data=button.textContent.replace(/^[A-Z] · /,'');
        for(const [id,label] of Object.entries({gear:'Pausa',trailKey:'Diário da Descida',packKey:'Inventário'})){
            $(id).setAttribute('aria-label',tr(label));
        }
        for(const b of $('actions').children){
            const text=tr(b.dataset.caption);
            b.lastChild.textContent=text;
            b.setAttribute('aria-label',text);
        }
    }
    function move(f,e){
        const dir=joystick(e.clientX-f.x,e.clientY-f.y,f.radius);
        pad.x=dir.x;
        pad.y=dir.y;
        pad.sprint=dir.sprint;
        stick.classList.toggle('running',dir.sprint);
        handle.style.transform='translate('+dir.dx+'px,'+dir.dy+'px)';
    }
    function down(e){
        if(!active()||e.button!==0)return;
        e.preventDefault();
        const node=e.currentTarget;
        const id=node===canvas?'look':node.id;
        for(const f of fingers.values())if(f.id===id)return;
        const f={id,node,x:e.clientX,y:e.clientY};
        node.setPointerCapture(e.pointerId);
        fingers.set(e.pointerId,f);
        if(id==='look')return;
        node.classList.add('pressed');
        switch(id){
            case 'stick':{
                const b=stick.getBoundingClientRect();
                f.x=b.left+b.width/2;
                f.y=b.top+b.height/2;
                f.radius=b.width*.36;
                move(f,e);
                break;
            }
            case 'jumpKey':pad.jump=pad.tap=true;break;
            case 'downKey':pad.descend=true;break;
            case 'guardKey':game.guard(true);break;
            case 'hitKey':repeat=.4;press(0);break;
            case 'useKey':press(2);break;
        }
    }
    function drag(e){
        const f=fingers.get(e.pointerId);
        if(!f||!active())return;
        if(f.id==='stick')move(f,e);
        if(f.id==='look'){
            const sensitivity=2.15*preferences.touchSensitivity/100/Math.max(300,Math.min(innerWidth,innerHeight));
            player.look((e.clientX-f.x)*sensitivity,(e.clientY-f.y)*sensitivity);
            f.x=e.clientX;
            f.y=e.clientY;
        }
    }
    function end(pointer,cancel){
        const f=fingers.get(pointer);
        if(!f)return;
        fingers.delete(pointer);
        f.node.classList.remove('pressed','running');
        switch(f.id){
            case 'stick':
                pad.x=pad.y=0;pad.sprint=false;
                handle.style.transform='';
                break;
            case 'jumpKey':pad.jump=false;if(cancel)pad.tap=false;break;
            case 'downKey':pad.descend=false;break;
            case 'guardKey':game.guard(false);break;
            case 'hitKey':repeat=0;stopMining();break;
            case 'useKey':release(2,cancel);break;
        }
    }
    function clear(){
        for(const id of fingers.keys())end(id,true);
        pad.tap=false;
        repeat=0;
        player.keys.clear();
        stopMining();
        game.guard(false);
    }
    for(const node of [canvas,stick,...$('actions').children]){
        node.addEventListener('pointerdown',down);
        node.addEventListener('pointermove',drag);
        for(const event of ['pointerup','pointercancel','lostpointercapture'])
            node.addEventListener(event,e=>end(e.pointerId,event!=='pointerup'));
    }
    function suspend(){
        clear();
        if(active())pause(true);
    }
    window.addEventListener('blur',suspend);
    window.addEventListener('pagehide',suspend);
    document.addEventListener('visibilitychange',()=>{if(document.hidden)suspend()});
    matchMedia('(orientation: portrait)').addEventListener('change',clear);
    function tick(dt){
        // A mineração já tem seu próprio relógio de dureza.
        if(repeat>0&&(repeat-=dt)<=0){
            repeat=.37;
            if(!mining())press(0);
        }
        const airborne=player.flying||player.fuel!==null;
        $('downKey').hidden=!airborne;
        $('guardKey').hidden=slots[36]?.id!==371;
        const caption=tr(airborne?'Subir':'Pular');
        if($('jumpKey').lastChild.textContent!==caption)$('jumpKey').lastChild.textContent=caption;
    }
    return {clear,tick,labels};
}
