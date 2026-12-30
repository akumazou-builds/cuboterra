import bellModel from './bell-models.json' with {type:'json'};
// O navegador libera o canal só após uma ação do jogador.
export function nature(camera,world,control,options){
    let context,bus,shore,level,under=false,nextScan=0;
    const clips={},next={};
    const point=camera.position;
    function enable(forMusic=false){
        if((!control.checked&&forMusic!==true)||!window.AudioContext||document.hidden)return;
        if(context){if(context.state!=='running')context.resume().catch(()=>{});return}
        context=new AudioContext();
        if(context.state!=='running')context.resume().catch(()=>{});
        bus=context.createGain();
        bus.connect(context.destination);
        volume();
        level=context.createGain();
        level.gain.value=0;
        level.connect(bus);
        for(const [key,data] of Object.entries({...NATURE_AUDIO,...bellModel.audio})){
            const bytes=Uint8Array.from(atob(data),c=>c.charCodeAt(0));
            context.decodeAudioData(bytes.buffer,buffer=>{
                clips[key]=buffer;
                if(key!=='water')return;
                shore=context.createBufferSource();
                shore.buffer=buffer;
                shore.loop=true;
                shore.connect(level);
                shore.start();
            });
        }
    }
    const music=new Audio();
    music.loop=true;
    let paused=true;
    function volume(){
        if(bus)bus.gain.setTargetAtTime(paused||document.hidden||!control.checked?0:options.master*options.sfx/10000,context.currentTime,.025);
        if(musicNode)musicNode.gain.value=options.master*options.music/10000;
    }
    let musicNode;
    function track(file){
        music.pause();
        if(music.src)URL.revokeObjectURL(music.src);
        music.removeAttribute('src');
        if(!file)return;
        enable(true);
        if(!musicNode&&context){
            musicNode=context.createGain();
            context.createMediaElementSource(music).connect(musicNode);
            musicNode.connect(context.destination);
        }
        music.src=URL.createObjectURL(file);
        volume();
    }
    function pause(value){
        paused=value;
        volume();
        if(value||document.hidden)music.pause();
        else if(music.src)music.play().catch(()=>{document.getElementById('trackInfo').textContent='Não foi possível reproduzir este áudio.'});
    }
    control.onchange=()=>{enable();pause(true)};
    for(const event of ['keydown','pointerdown','touchend'])window.addEventListener(event,enable,{once:true});
    function cue(name,x,y,z,pitch=1){
        if(!clips[name]||!control.checked||context.currentTime<(next[name]||0))return;
        const dx=x-point.x,dz=z-point.z,dist=Math.hypot(dx,y-point.y,dz);
        if(dist>=15)return;
        const src=context.createBufferSource(),gain=context.createGain(),pan=context.createStereoPanner();
        src.buffer=clips[name];
        src.playbackRate.value=pitch;
        gain.gain.value=({fish:.42,turtle:.6,bird:.14,dive:.58,bone:.55}[name]??.4)*(1-dist/15);
        pan.pan.value=(dx*Math.cos(camera.rotation.y)-dz*Math.sin(camera.rotation.y))/Math.max(1,dist);
        src.connect(gain).connect(pan).connect(bus);
        src.start();
        next[name]=context.currentTime+({fish:.8,turtle:4,bird:6,bone:.65}[name]??1);
    }
    function update(submerged){
        if(!context)return;
        if(!under&&submerged)cue('dive',point.x,point.y,point.z);
        under=submerged;
        if(context.currentTime<nextScan)return;
        nextScan=context.currentTime+.35;
        const x=Math.floor(point.x),y=Math.floor(point.y-1.62),z=Math.floor(point.z);
        let volume=0;
        if(under)volume=.035;
        else if(world.block(x,y,z)===23)volume=.24;
        else search:for(const d of [1,3,6]){
            for(const [u,v] of [[d,0],[-d,0],[0,d],[0,-d],[0,0]])for(let h=y;h>y-4;h--){
                if(world.block(x+u,h,z)===23){volume=d===1?.20:d===3?.13:.07;break search}
            }
        }
        level.gain.setTargetAtTime(volume,context.currentTime,.18);
    }
    return {cue,update,pause,enable,volume,track};
}
