import {lighthouse} from './lighthouse.js';
import {windmills} from './windmills.js';
import {addVigil} from './vigil.js';
import {descentPage} from './descent.js';
import * as T from 'three';
import {watchCount} from './cove.js';
import trail from '../../assets/living/trail.json' with {type:'json'};
import models from '../../assets/living/trail_models.json' with {type:'json'};

const {sites,home,reward,hub,crystals}=trail;
const near=([x,y,z],{at:[a,b,c],radius})=>(a-x)**2+(b-y)**2+(c-z)**2<=radius**2;
export const visits=(mask,feet)=>sites.reduce((m,s,i)=>near(feet,s)?m|(1<<i):m,mask);
const ready=(state,feet)=>state.lanterns===7&&near(feet,home);

export function claim(state,feet,inv){
    if(!ready(state,feet)||!inv.exchange([],...reward)) return false;
    state.lanterns=15;
    return true;
}

export function addTrail(stage,world,state,inv,ui){
    const $=id=>document.getElementById(id);
    const {say,tr,commit,pause}=ui;
    const cube=new T.BoxGeometry();
    const material=new T.MeshBasicMaterial();
    const rotorCube=cube.clone(),tones=[];
    for(let i=0;i<rotorCube.attributes.normal.count;i++){
        const tone=.8+.15*rotorCube.attributes.normal.getY(i)+.09*rotorCube.attributes.normal.getX(i);
        tones.push(tone,tone,tone);
    }
    rotorCube.setAttribute('color',new T.Float32BufferAttribute(tones,3));
    const rotorMaterial=new T.MeshBasicMaterial({vertexColors:true});
    function model(parts,x,y,z,shaded=false){
        const mesh=new T.InstancedMesh(shaded?rotorCube:cube,shaded?rotorMaterial:material,parts.length);
        const part=new T.Object3D();
        parts.forEach(([a,b,c,w,h,d,tilt,color],i)=>{
            part.position.set(a,b,c);
            part.rotation.x=tilt;
            part.scale.set(w,h,d);
            part.updateMatrix();
            mesh.setMatrixAt(i,part.matrix);
            mesh.setColorAt(i,new T.Color(color));
        });
        mesh.position.set(x,y,z);
        mesh.visible=false;
        stage.scene.add(mesh);
        return mesh;
    }
    const mills=windmills(world,state,model);
    const beacon=lighthouse(stage,world,state,model,ui);
    const rotor=model(models.rotor,hub[0]+1.26,hub[1]+.5,hub[2]+.5,true);
    rotor.rotation.x=.46;
    const gems=crystals.map(([x,y,z])=>model(models.geode,x+.5,y+1,z+.5));
    const p=stage.camera.position;
    const feet=()=>[p.x,p.y-1.62,p.z];
    const vigil=addVigil(stage,state,model,feet);
    let next=0;
    function tick(dt,animate){
        beacon.tick(dt);
        vigil.tick(dt);
        book.rotate(stage.camera);
        if(animate){
            mills.tick(dt);
            if(rotor.visible)rotor.rotation.x=(rotor.rotation.x+dt*.38)%(2*Math.PI);
        }
        const light=.37+.63*stage.uniforms.day.value;
        rotorMaterial.color.setRGB(light,light,light*.85+.15);
        if((next-=dt)>0)return;
        next=.2;
        mills.refresh(p);
        vigil.refresh();
        if(book.tracking)book.refresh(feet());
        const title='J · '+tr(book.tracking||p.y-1.62<50?'Diário da Descida':'Rota das Lanternas');
        if(!ui.mobile&&$('trailKey').textContent!==title)$('trailKey').textContent=title;
        rotor.visible=p.distanceToSquared(rotor.position)<10000&&world.block(...hub)===64;
        gems.forEach((g,i)=>{
            const [x,y,z]=crystals[i];
            g.visible=p.distanceToSquared(g.position)<1024&&world.block(x,y,z)===12&&!world.block(x,y+1,z);
        });
        const before=state.lanterns;
        state.lanterns=visits(before,feet());
        if(before!==state.lanterns){
            const found=sites.find((s,i)=>(before^state.lanterns)&(1<<i));
            say(tr(found.name)+(ui.mobile?'':'   ·   J'));
            commit();
        }
    }
    const dialog=$('journal');
    const close=()=>{dialog.hidden=true;pause(false)};
    const book=descentPage(state,tr,close,say,ui.mobile,vigil);
    function tab(below){
        $('surfaceTab').textContent=tr('Rota das Lanternas');
        $('descentTab').textContent=tr('Diário da Descida');
        $('surfaceTab').setAttribute('aria-pressed',String(!below));
        $('descentTab').setAttribute('aria-pressed',String(below));
        dialog.querySelector('article').setAttribute('aria-labelledby',below?'descentTab':'trailTitle');
        $('surface').hidden=$('claim').hidden=below;
        $('descent').hidden=$('trackGoal').hidden=$('villageGuide').hidden=!below;
        if(below)book.draw();
    }
    $('surfaceTab').onclick=()=>tab(false);
    $('descentTab').onclick=()=>tab(true);
    $('trailBack').onclick=close;
    $('claim').onclick=()=>{
        if(!claim(state,feet(),inv)){
            $('trailNote').textContent=tr('Libere espaço na mochila.');
            return;
        }
        commit();
        draw();
    };
    function draw(){
        let count=0;
        const cards=sites.map((s,i)=>{
            const found=!!(state.lanterns&(1<<i));
            count+=Number(found);
            const row=document.createElement('section');
            const heading=document.createElement('strong');
            const hint=document.createElement('span');
            row.classList.toggle('found',found);
            heading.textContent=(found?'✓  ':'0'+(i+1)+'   ')+tr(s.name);
            hint.textContent=tr(s.hint);
            row.append(heading,hint);
            return row;
        });
        const coast=document.createElement('section');
        const title=document.createElement('strong');
        title.textContent=tr('Enseada das Tartarugas')+'   '+watchCount(state.turtles)+' / 3';
        const tip=document.createElement('span');
        tip.textContent=tr(state.turtles===7?'Volte à enseada à noite para ver as lanternas.':
            $('coast').checked?'No píer da ponte, mire nas três tartarugas.':'Ative Tartarugas e peixes nas opções.');
        coast.classList.toggle('found',state.turtles===7);
        coast.append(title,tip);
        $('trailSites').replaceChildren(...cards,coast);
        $('trailTitle').textContent=tr('Rota das Lanternas')+'    '+count+' / 3';
        $('trailNote').textContent=tr(state.lanterns===15?'Recompensa entregue.':'Volte à praça da vila com as três descobertas.');
        $('claim').disabled=!ready(state,feet());
        $('claim').textContent=tr('Receber 12 lingotes de ferro');
        $('trailBack').textContent=tr('Voltar');
    }
    function open(){
        draw();
        tab(book.tracking||p.y-1.62<50||vigil.available());
        dialog.hidden=false;
        pause(true);
        $('trailBack').focus();
    }
    return {mills,lighthouse:beacon,tick,open,close,get atPlaza(){return near(feet(),home)},get ringing(){return vigil.playing},isOpen:()=>!dialog.hidden};
}
