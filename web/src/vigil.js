import * as T from 'three';
import vigil from '../../assets/living/vigil.json' with {type:'json'};
import trail from '../../assets/living/trail.json' with {type:'json'};

// Os selos são os mesmos do diário, mesmo que o jogador tenha guardado os itens.
export function lights(state){
    let mask=Number(state.bell===3);
    for(let i=0;i<5;i++)if(state.realms[i]===2)mask|=2<<i;
    return mask===63&&state.realms[5]===2?127:mask;
}

export function canRing(state,feet){
    return lights(state)===127&&feet.reduce((d,x,i)=>d+(x-trail.home.at[i])**2,0)<=trail.home.radius**2;
}

export function addVigil(stage,state,model,feet){
    const [x,y,z]=vigil.at;
    const lamps=[];
    let chain,bell,sparks,elapsed=0,last=0,playing=false;
    const sample=new T.Object3D();
    function refresh(){
        const p=stage.camera.position;
        const mask=p.distanceToSquared(anchor)<48**2?lights(state):0;
        if(!mask&&!chain)return;
        chain??=model(vigil.chain,x,y,z);
        chain.visible=!!mask;
        vigil.lamps.forEach(([[a,b,c],parts],i)=>{
            if(mask&(1<<i))lamps[i]??=model(parts,x+a,y+b,z+c);
            if(lamps[i])lamps[i].visible=!!(mask&(1<<i));
        });
        if(mask===127)bell??=model(vigil.bell,x,y,z);
        if(bell)bell.visible=mask===127;
        if(playing&&!bell.visible)stop();
    }
    const anchor=new T.Vector3(...trail.home.at);
    const enabled=()=>document.getElementById('skyLamps').checked;
    function ring(){
        if(playing||!canRing(state,feet()))return false;
        refresh();
        if(enabled()&&!sparks){
            sparks=model(vigil.sparks.map(s=>[0,0,0,1,1,1,0,s[6]]),x,y,z);
            sparks.frustumCulled=false;
        }
        playing=true;
        elapsed=last=0;
        stage.cue('vigil',x,y,z);
        return true;
    }
    function stop(){
        playing=false;
        bell.rotation.z=0;
        if(sparks)sparks.visible=false;
    }
    function tick(dt){
        if(!playing)return;
        elapsed+=dt;
        if(elapsed>=vigil.duration)return stop();
        if(elapsed-last<1/30)return;
        last=elapsed;
        bell.rotation.z=.53*Math.sin(elapsed*7.8)*Math.exp(-1.05*elapsed);
        if(!sparks)return;
        sparks.visible=enabled();
        if(!sparks.visible)return;
        for(let i=0;i<vigil.sparks.length;i++){
            const [delay,dx,dy,vx,vy,vz]=vigil.sparks[i];
            const t=elapsed-delay,u=Math.max(0,t-.65),flight=T.MathUtils.clamp(t/.65,0,1);
            sample.position.set(dx*flight+vx*u,dy*flight+vy*u-3.8*u*u,vz*u);
            sample.scale.setScalar(t>0?.14*Math.max(0,1-u/1.7):0);
            sample.updateMatrix();
            sparks.setMatrixAt(i,sample.matrix);
        }
        sparks.instanceMatrix.needsUpdate=true;
    }
    return {tick,refresh,ring,available:()=>canRing(state,feet()),get playing(){return playing}};
}
