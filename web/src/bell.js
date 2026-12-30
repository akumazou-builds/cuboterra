import * as T from 'three';
import room from '../../assets/living/bell_mine.json' with {type:'json'};
import model from './bell-models.json' with {type:'json'};
import sheets from '../../assets/living/guardian_textures.json' with {type:'json'};
import {solid,firstBlock} from './blocks.js';
import {tr} from './market-ui.js';

const [cx,cy,cz]=room.arena, center=new T.Vector3(cx+.5,cy,cz+.5);
const KEY=1,PENDING=2,CLAIMED=3;
const tips={idle:'A investida atordoa! Ataque pelos flancos.',windup:'Saia da frente!',
    charge:'Investida',stunned:'Atordoado • Ataque agora!',recover:'Retomando o fôlego'};

// Uma geometria por peça. Os quatro apoios e todas as barras reutilizam as malhas.
const skin=new T.Texture();
skin.magFilter=skin.minFilter=T.NearestFilter;
skin.colorSpace=T.SRGBColorSpace;
skin.generateMipmaps=false;
skin.flipY=false;
let version=0;
export async function guardianTexture(size){
    const next=++version;
    const art=new Image();
    art.src='data:image/png;base64,'+sheets[size];
    await art.decode();
    if(next===version){skin.image=art;skin.needsUpdate=true}
}
export function guardianMaterial(){
    return new T.MeshBasicMaterial({map:skin,vertexColors:true,side:T.DoubleSide});
}
export function geometry({v,i,uv}){
    const g=new T.BufferGeometry(),points=[],colors=[],c=new T.Color();
    for(let k=0;k<v.length;k+=4){
        points.push(v[k]/1000,v[k+1]/1000,v[k+2]/1000);
        colors.push(...c.set('#'+v[k+3]).toArray());
    }
    g.setAttribute('position',new T.Float32BufferAttribute(points,3));
    g.setAttribute('color',new T.Float32BufferAttribute(colors,3));
    if(uv?.length)g.setAttribute('uv',new T.Float32BufferAttribute(uv.map(n=>n/4096),2));
    g.setIndex(i);
    return g;
}

export function build(scene){
    const root=new T.Group(),body=new T.Group(),material=new T.MeshBasicMaterial({vertexColors:true,side:T.DoubleSide});
    const painted=guardianMaterial(),parts={};
    for(const [key,value] of Object.entries(model.meshes))parts[key]=geometry(value);
    scene.add(root);root.add(body);
    function mesh(key,parent,x=0,y=0,z=0){
        const m=new T.Mesh(parts[key],model.meshes[key].uv?.length?painted:material);
        m.position.set(x,y,z);parent.add(m);return m;
    }
    const shell=mesh('body',body,0,.94),face=mesh('face',shell,0,.17,-.49);
    const lamp=mesh('lamp',face),drill=mesh('drill',face,0,-.11,-.22);
    lamp.material=material.clone();
    const legs=[];
    for(const x of [-.48,.48])for(const z of [-.4,.4])legs.push(mesh('leg',body,x,.48,z));
    function marker(kind,[x,y,z]){
        const base=mesh('plinth',root,x+.5,y,z+.5);
        mesh(kind,base);
        if(kind==='seal')base.rotation.y=Math.PI/2;
        return base;
    }
    const bars=new T.InstancedMesh(parts.gate,material,27);
    root.add(bars);
    const bell=mesh('bell',root,center.x,cy+7,center.z);
    return {root,body,bell,shell,face,drill,lamp,legs,bars,key:marker('key',room.key),seal:marker('seal',room.treasure)};
}

export function bellMine(stage,world,inv,state,say,commit,clearShot){
    const p=stage.camera.position,ray=new T.Ray(p),hit=new T.Vector3(),box=new T.Box3();
    const origin=new T.Vector3(),axis=new T.Vector3(),path=new T.Line3(),feet=new T.Vector3();
    const gates=new Set(),turn=new T.Matrix4().makeRotationY(Math.PI/2);
    let rig,revision=-1,active=false,phase='idle',remaining=0,hp=model.hp,flash=0,clock=0;
    const boss={body:null,hurt};
    // Barreiras efêmeras. Uma alteração de bloco continua pertencendo ao jogador.
    const index=(x,y,z)=>((x-cx+8)*16+(z-cz+12))*3+y-cy;
    world.setBarrier((x,y,z)=>y>=cy&&y<cy+3&&x>=cx-8&&x<cx+8&&z>=cz-12&&z<cz+4&&gates.has(index(x,y,z)));
    function refresh(){
        const {bars}=rig;
        gates.clear();
        bars.count=0;
        for(const [name,floor] of [['gate',19],['seal',18],['shortcut',65]]){
            if(state.bell>=PENDING||name==='gate'&&state.bell>=KEY)continue;
            const [x,y,z]=room[name];
            for(let a=z-1;a<=z+1;a++){
                if(world.block(x,y-1,a)!==floor)continue;
                for(let b=y;b<y+3;b++)if(!world.block(x,b,a)){
                    gates.add(index(x,b,a));
                    bars.setMatrixAt(bars.count++,turn.setPosition(x+.5,b+.5,a+.5));
                }
            }
        }
        bars.instanceMatrix.needsUpdate=true;
        bars.computeBoundingSphere();
        rig.bell.visible=world.block(cx,cy+7,cz)===64;
        rig.key.visible=!state.bell&&world.block(room.key[0],room.key[1]-1,room.key[2])===65;
        rig.seal.visible=state.bell===PENDING&&world.block(room.treasure[0],room.treasure[1]-1,room.treasure[2])===65;
        revision=world.revision;
    }
    function advance(value,msg){
        state.bell=value;
        refresh();
        say(tr(msg));
        commit();
    }
    function use(){
        if(!rig?.root.visible)return false;
        const marker=rig.key.visible?rig.key:rig.seal;
        if(!marker.visible)return false;
        const {x,y,z}=marker.position;
        box.min.set(x-.38,y,z-.38);box.max.set(x+.38,y+.58,z+.38);
        stage.camera.getWorldDirection(ray.direction);
        if(!ray.intersectBox(box,hit)||p.distanceTo(hit)>4.5||firstBlock(world,p,ray.direction,p.distanceTo(hit),solid))return false;
        if(marker===rig.key)advance(KEY,'Chave encontrada. O portão da arena abriu.');
        else if(inv.add(389))advance(CLAIMED,'Selo do Sino Partido recebido.');
        else say(tr('Mochila cheia. O selo continua no pedestal.'));
        return true;
    }
    function sound(name,pitch){
        const q=rig.body.position;
        stage.cue(name,q.x,q.y+.95,q.z,pitch);
    }
    function enter(next){
        phase=next;remaining=model[next]||0;
        if(next==='windup')sound('windup',.65);
        if(next==='stunned')sound('stun',.72);
    }
    function hurt(amount){
        hp=Math.max(0,hp-amount*(phase==='stunned'?1:model.armor));flash=.14;
        if(!hp){
            sound('down',.94);
            active=rig.body.visible=false;
            advance(PENDING,'Brocaço derrotado! Selo na sala do tesouro. O atalho está aberto.');
        }
    }
    function inside(){
        return Math.abs(p.x-center.x)<5.5&&Math.abs(p.z-center.z)<5.5&&p.y>=cy+1.37&&p.y<cy+4.72;
    }
    function collision(x,z){
        if(!solid(world.block(Math.floor(x),cy-1,Math.floor(z))))return true;
        for(let a=Math.floor(x-model.radius);a<=Math.floor(x+model.radius);a++)
            for(let b=Math.floor(z-model.radius);b<=Math.floor(z+model.radius);b++)
                if(solid(world.block(a,cy,b))||solid(world.block(a,cy+1,b)))return true;
        return false;
    }
    function charge(dt,damage){
        const q=rig.body.position,limit=4.65-model.radius;
        path.start.copy(q);
        const x=q.x+axis.x*model.speed*dt,z=q.z+axis.z*model.speed*dt;
        const blocked=Math.abs(x-center.x)>limit||Math.abs(z-center.z)>limit||collision(x,z);
        if(!blocked)q.set(x,cy,z);
        path.end.copy(q).addScaledVector(axis,model.reach);
        feet.set(p.x,cy,p.z);
        path.closestPointToPoint(feet,true,hit);
        if(hit.distanceToSquared(feet)<=model.width**2&&p.y<cy+2.97&&clearShot(origin,p)){
            enter('recover');sound('impact',.57);damage(model.damage);
        }else if(blocked)enter('stunned');
        else if(!remaining)enter('recover');
    }
    function tick(dt,damage){
        const dx=Math.abs(p.x-center.x),dz=Math.abs(p.z-center.z),dy=Math.abs(p.y-1.62-cy);
        if(dx>35||dz>35||dy>16){
            if(rig)rig.root.visible=false;
            active=false;return;
        }
        if(!rig){rig=build(stage.scene);boss.body=rig.body}
        rig.root.visible=true;
        if(revision!==world.revision)refresh();
        if(dx>=8||dz>=8||dy>=3.5||state.bell!==KEY||world.block(cx,cy-1,cz)!==18){
            active=rig.body.visible=false;return;
        }
        const {body,face,lamp,drill,shell,legs}=rig,q=body.position;
        if(!active){
            body.visible=false;
            if(!inside()||world.block(cx,cy,cz)||world.block(cx,cy+1,cz))return;
            active=body.visible=true;hp=model.hp;q.copy(center);body.rotation.y=-Math.PI/2;
            enter('idle');say(tr(tips.idle));
        }
        origin.set(q.x,cy+.95,q.z);
        const step=Math.min(dt,remaining);
        remaining=Math.max(0,remaining-dt);
        if(state.creative||!inside())enter('idle');
        else if(phase==='idle'){
            if(clearShot(origin,p)){
                axis.set(p.x-q.x,0,p.z-q.z).normalize();
                if(!axis.lengthSq())axis.set(0,0,-1);
                body.rotation.y=Math.atan2(-axis.x,-axis.z);
                enter('windup');
            }
        }else if(phase==='charge')charge(step,damage);
        else if(!remaining)enter(phase==='windup'?'charge':'idle');
        clock+=dt;flash=Math.max(0,flash-dt);
        const wind=phase==='windup',stun=phase==='stunned',running=phase==='charge';
        shell.position.y=.94+(wind?-.09:stun?-.17:.018*Math.sin(clock*4));
        face.rotation.x=stun?-.36:wind?.1:0;
        shell.rotation.z=flash?flash*.55:stun?.09*Math.sin(clock*9):0;
        drill.rotation.z+=dt*(running?24:wind?14:stun?0:1);
        drill.position.z=running?-.34:wind?-.15:-.22;
        lamp.material.color.setHex(stun?0x55ccff:wind?0xff5032:0xffffff);
        for(let i=0;i<4;i++)legs[i].position.y=.48+(running?.12*Math.max(0,Math.sin(clock*23+(i===1||i===2?Math.PI:0))):0);
    }
    function hint(mobile=false){
        if(active&&inside())return 'Brocaço   '+Math.ceil(hp)+' / '+model.hp+'   ·   '+tr(tips[phase]);
        if(!rig?.root.visible)return '';
        if(rig.key.visible&&rig.key.position.distanceToSquared(p)<36)return tr(mobile?'Chave da mina • Usar':'Chave da mina • Q ou botão direito');
        if(rig.seal.visible&&rig.seal.position.distanceToSquared(p)<36)return tr(mobile?'Selo do Sino Partido • Usar':'Selo do Sino Partido • Q ou botão direito');
        return '';
    }
    return {tick,use,hint,target:()=>active&&inside()?boss:null,
        report:()=>({progress:state.bell,phase:active?phase:null,hp:active?hp:0,position:active?rig.body.position.toArray():null})};
}
