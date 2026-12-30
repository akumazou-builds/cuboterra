import * as T from 'three';
import descent from '../../assets/living/descent.json' with {type:'json'};
import map from '../../assets/living/realms.json' with {type:'json'};
import model from './bell-models.json' with {type:'json'};
import {guardianArts} from './guardian-arts.js';
import {geometry,guardianMaterial} from './bell.js';
import {solid,firstBlock} from './blocks.js';
import {tr} from './market-ui.js';

// Deslocamentos em blocos a partir do centro de cada salão, na ordem do gerador.
const doors=descent.pages.slice(1).map(p=>p.altar);
const prizes=descent.pages.slice(1,6).map(p=>p.prize);
const spawns=[[0,0],[0,0],[0,-4],[0,2],[-4,0],[5,0]];
const centers=[0,0,0,0,-7,5];
const colors=[0x91ed68,0xe097ff,0x45dcff,0xffad4b,0xff6633,0xffdc7d];
const rooms=map.halls.map(({at:[x,y,z],boss},i)=>({
    x:x+.5,y,z:z+.5,boss,halfX:i<2?4.5:3.5,halfZ:i<3?4.5:3.5
}));

// Um único conjunto de regiões alimenta o aviso no chão e o teste de dano.
function pattern(i,player,side){
    switch(i){
    case 0:return [[player.x,player.z,1.35]];
    case 1:return [[0,0,9,.95],[0,0,.95,9]];
    case 2:return [[0,-2,7,1],[0,0,7,1],[0,2,7,1]];
    case 3:return [[1,-2,1.1],[2,1,1.1],[-1,1,1.1]];
    case 4:return [[-4,0,5.65,0,.44,-1]];
    case 5:return [[5,0,3.1,2.2,Math.PI-.59,side]];
    }
}

function warnings(root,i){
    const mat=new T.MeshBasicMaterial({color:colors[i],transparent:true,opacity:.65,side:T.DoubleSide,depthWrite:false});
    const tiles=new T.Group();
    root.add(tiles);
    tiles.visible=false;
    const zones=pattern(i,{x:0,z:0},1);
    for(const zone of zones){
        const [x,z,w,h,angle,side]=zone;
        const shape=angle?new T.RingGeometry(h,w,48,1,-angle,angle*2):h?new T.PlaneGeometry(w,h):new T.CircleGeometry(w,24);
        const m=new T.Mesh(shape,mat);
        m.rotation.x=-Math.PI/2;
        if(side<0)m.rotation.z=Math.PI;
        m.position.set(x,.06,z);
        tiles.add(m);
    }
    return {
        tiles,mat,
        arm(x,z,side){
            if(i===0){
                zones[0][0]=x;zones[0][1]=z;
                tiles.children[0].position.set(x,.06,z);
            }else if(i===5){
                zones[0][5]=side;
                tiles.children[0].rotation.z=side<0?Math.PI:0;
            }
        },
        contains(x,z){
            return zones.some(([a,b,w,h,angle,side])=>{
                const u=x-a,v=z-b,r=Math.hypot(u,v);
                if(angle)return r>=h&&r<=w&&side*u>=r*Math.cos(angle);
                return h?Math.abs(u)<=w/2&&Math.abs(v)<=h/2:r<=w;
            });
        }
    };
}

export function assemble(scene,i){
    const def=model.guardians[i],root=new T.Group(),body=new T.Group(),marker=new T.Group();
    const {x,y,z}=rooms[i];
    root.position.set(x,y,z);
    scene.add(root);root.add(body,marker);
    const material=new T.MeshBasicMaterial({vertexColors:true,side:T.DoubleSide});
    function prop(key,parent){
        const item=new T.Mesh(geometry(model.meshes[key]),material);
        parent.add(item);
        return item;
    }
    prop('plinth',marker);
    const token=prop('seal',marker);
    token.material=material.clone();
    token.material.color.setHex(colors[i]);
    const altar=new T.Group();
    root.add(altar);
    altar.position.x=-5;
    let palace,closed,opened;
    if(i===5){
        prop('stone',altar);prop('arch',altar);
        closed=prop('closed',altar);opened=prop('opened',altar);
        palace=prop('palace',root);
        palace.position.set(5,0,1);
    }
    const painted=guardianMaterial(),meshes=def.meshes.map(geometry);
    const pieces=def.parts.map(index=>{
        const m=new T.Mesh(meshes[index],painted);
        body.add(m);return m;
    });
    body.position.set(spawns[i][0],0,spawns[i][1]);
    const q=new T.Quaternion(),v=new T.Vector3();
    function pose(phase,t){
        const frame=def.poses[phase];
        for(let j=0;j<pieces.length;j++){
            const k=j*10,m=pieces[j];
            m.position.lerp(v.set(frame[k],frame[k+1],frame[k+2]).multiplyScalar(.0001),t);
            m.quaternion.slerp(q.fromArray(frame,k+3).normalize(),t);
            m.scale.lerp(v.set(frame[k+7],frame[k+8],frame[k+9]).multiplyScalar(.0001),t);
        }
    }
    pose(0,1);
    const warning=warnings(root,i);
    function refresh(value,active){
        body.visible=active;
        marker.visible=!active&&value<2&&(i!==5||value===1);
        if(marker.visible){
            const [dx,dz]=i<5&&value===1?prizes[i]:doors[i];
            marker.position.set(dx,0,dz);
            token.material.color.setHex(i<5&&value===1?0xffdf78:colors[i]);
        }
        if(i===5){
            closed.visible=value===0;opened.visible=value>0;palace.visible=value===2;
        }
        if(!active)warning.tiles.visible=false;
    }
    return {root,body,marker,altar,warning,pose,def,refresh,token,arts:guardianArts(i,root,body,pieces)};
}

export function livingRealms(stage,world,inv,state,say,commit,pull){
    const progress=state.realms,cache=[],p=stage.camera.position;
    const ray=new T.Ray(p),hit=new T.Vector3(),box=new T.Box3(),where=new T.Vector3();
    let index=-1,room,rig,active=false,hp=0,phase=0,left=0,cycle=0;
    const target={body:new T.Group(),hurt,weak:()=>rig.arts.weak()};
    function inside(){
        return Math.abs(p.x-room.x-centers[index])<=room.halfX&&Math.abs(p.z-room.z)<=room.halfZ&&Math.abs(p.y-room.y-1.62)<2.7;
    }
    function enter(next){
        phase=next;
        left=[.72,rig.def.windup,.21,rig.def.exposed][phase];
        rig.warning.tiles.visible=phase===1||phase===2;
        if(phase===1){
            rig.arts.prepare(p);
            rig.warning.arm(p.x-room.x,p.z-room.z,hp<rig.def.hp*.5&&cycle++%2?-1:1);
            stage.cue(rig.def.sound,...target.body.position.toArray(),1);
        }
    }
    function save(value,msg){
        progress[index]=value;
        rig.refresh(value,active);
        say(tr(msg));commit();
    }
    function hurt(amount){
        if(!active||!inside())return;
        const applied=rig.arts.strike(amount,p,phase,()=>{enter(3);left=1.45},stage.camera);
        changeHealth(-applied);
    }
    function changeHealth(delta){
        hp=T.MathUtils.clamp(hp+delta,0,rig.def.hp);
        if(!hp){
            active=false;rig.arts.reset(false);
            stage.cue('down',...target.body.position.toArray(),1);
            if(index===5)save(2,'O pórtico do Jardim foi restaurado.');
            else save(1,'Vitória! Recolha o selo no pedestal dourado.');
        }
    }
    function use(){
        if(!rig||active||progress[index]===2)return false;
        const ritual=index===5&&!progress[5];
        const pedestal=ritual?rig.altar:rig.marker;
        pedestal.getWorldPosition(where);
        const {x,y,z}=where;
        box.min.set(x-.48,y,z-.48);box.max.set(x+.48,y+(ritual?1.4:.92),z+.48);
        stage.camera.getWorldDirection(ray.direction);
        if(!ray.intersectBox(box,hit)||p.distanceTo(hit)>4.5||firstBlock(world,p,ray.direction,p.distanceTo(hit),solid))return false;
        if(ritual){
            if(state.bell!==3||progress.slice(0,5).some(v=>v!==2))say(tr('Registre os seis selos para liberar o altar do leste.'));
            else save(1,'Ritual aberto. Odran aguarda no altar leste.');
        }else if(index<5&&progress[index]===1){
            if(inv.add(390+index))save(2,'Selo registrado.');
            else say(tr('Mochila cheia. O selo continua no pedestal.'));
        }else if(!inside())say(tr('Entre na arena para desafiar o guardião.'));
        else{
            rig.arts.reset(true);
            hp=rig.def.hp;active=true;cycle=0;
            rig.refresh(progress[index],true);
            rig.body.getWorldPosition(target.body.position);
            enter(0);
        }
        return true;
    }
    function ignoreDamage(){}
    function tick(dt,damage){
        const next=p.x<-90&&p.z<-35?rooms.findIndex(r=>Math.abs(r.x-p.x)<17&&Math.abs(r.z-p.z)<16&&Math.abs(p.y-r.y)<12):-1;
        if(next!==index){
            if(rig)rig.root.visible=false;
            index=next;active=false;room=rooms[index];
            rig=room?(cache[index]??=assemble(stage.scene,index)):null;
            if(rig){rig.arts.reset(false);rig.root.visible=true;rig.refresh(progress[index],false)}
        }
        if(!rig)return;
        if(!active){
            const animate=stage.uniforms?.animateDrops?.value!==false;
            rig.token.userData.baseY??=rig.token.position.y;
            if(animate)rig.token.rotation.y+=dt;
            rig.token.position.y=rig.token.userData.baseY+(animate?.06*Math.sin(rig.token.rotation.y*2.2):0);
            return;
        }
        if(!inside()){
            active=false;rig.arts.reset(false);rig.refresh(progress[index],false);
            return;
        }
        const a=target.body.position;
        if(phase===0||index===1||index===3)rig.body.rotation.y=Math.atan2(a.x-p.x,a.z-p.z);
        rig.pose(phase,1-Math.exp(-dt*14));
        const hit=state.creative?ignoreDamage:damage;
        rig.arts.tick(dt,p,phase,hit,state.creative?null:pull);
        left-=dt;
        rig.warning.mat.opacity=phase===2?.9:.48+.2*Math.cos(15*left);
        if(left>0)return;
        if(phase===1){
            const caught=rig.warning.contains(p.x-room.x,p.z-room.z)&&!(index===2&&p.y-room.y>2.11);
            const delta=rig.arts.release(p,caught,hit);
            if(delta)changeHealth(delta);
            if(!active)return;
            if(caught)hit(rig.def.damage);
        }
        enter((phase+1)%4);
    }
    function hint(mobile=false){
        if(!rig)return '';
        if(active)return room.boss+'   '+Math.ceil(hp)+' / '+rig.def.hp+'   ·   '+tr(rig.arts.hint(phase,left));
        if(progress[index]===2)return '';
        const text=index===5&&!progress[5]?'Ritual dos seis selos':index<5&&progress[index]===1?'Recolher selo':room.boss;
        return tr(text)+'   ·   '+tr(mobile?'Toque em Usar no altar':'Q ou botão direito no altar');
    }
    return {tick,use,hint,get near(){return !!rig},get roomName(){return rig?map.halls[index].name:null},target:()=>active&&inside()?target:null,
        report:()=>({index,progress:[...progress],phase:active?phase:null,hp:active?hp:0})};
}
