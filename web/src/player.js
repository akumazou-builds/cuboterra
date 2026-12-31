import burner from '../../assets/living/burner.json' with {type:'json'};
import * as T from 'three';
import { MIN_Y, MAX_Y } from './terrain.js';
import { solid,firstBlock } from './blocks.js';

export const locations={
    enseada:[55.5,58.001,20.5,0,-.45,false,'Enseada das Tartarugas'],
    moinho:[3.5,65.001,25.5,Math.PI/2,.43,false,'Moinho das Flores'],
    farol:[56.5,62.001,33.5,-Math.PI/2,.42,false,'Farol da Sakura'],
    jardim:[-46.5,32.001,-16.5,-.48,.04,false,'Jardim de Cristais'],
    vila:[8.5,65.001,25.5,Math.PI,0,false,'Vila das Flores'],
    ilha:[37.5,74,10.5,-1.45,-.16,false,'Mirante das cerejeiras'],
    inicio:[8.5,65,11.5,-.095,.10,false,'Clareira da mina'],
    sino:[-72.5,32.001,-11.5,2.16,-.10,false,'Mina do Sino Partido'],
    mina:[-52.5,32,-11.5,Math.PI/2,-.065,false,'A Galeria Perdida'],
    voo:[8.5,128,8.5,-1.31,-.46,true,'Arquipélago']
};
export function createPlayer(stage,world,burnCoal,options={autoJump:true,keepSprint:true}) {
    const {camera,scene}=stage;
    const keys=new Set();
    const pad={x:0,y:0,sprint:false,jump:false,descend:false,tap:false};
    const p=camera.position;
    const direction=new T.Vector3();
    const cursor=new T.LineSegments(new T.EdgesGeometry(new T.BoxGeometry(1.004,1.004,1.004)),
        new T.LineBasicMaterial({color:0xfff5bc,transparent:true,opacity:.86}));
    cursor.visible=false;
    scene.add(cursor);
    let running=false,flying=false,vy=0,onGround=false,waiting=true;
    const momentum=new T.Vector2(),wish=new T.Vector2();
    let edge=0,buffer=0,jumpHeld=false,airSpeed=0;
    function clearJump(){
        momentum.set(0,0);
        edge=buffer=airSpeed=0;
        jumpHeld=false;
    }
    let balloon,lift=0,stunTime=0,swim=false;
    function canRise(){
        if(p.y>MAX_Y-5)return false;
        for(let dy=2;dy<=6;dy++)
            if(solid(world.block(Math.floor(p.x),Math.floor(p.y-1.62)+dy,Math.floor(p.z))))return false;
        return true;
    }
    const fire=new T.Group(), reserve=new T.Group();
    function updateFire(){
        fire.visible=lift>0;
        reserve.visible=lift>30;
    }
    function refuel(){
        if(!balloon?.visible||lift>30||!burnCoal())return false;
        lift+=30;updateFire();
        return true;
    }
    function inflate(){
        if(balloon?.visible||flying||!canRise()||world.block(Math.floor(p.x),Math.floor(p.y-1.2),Math.floor(p.z))===23)return false;
        if(!burnCoal())return false;
        if(!balloon){
            balloon=new T.Group();
            const geo=new T.CylinderGeometry(.88,1.12,1.42,12,1,false);
            const gold=new T.MeshBasicMaterial({color:0xffbf54});
            const red=new T.MeshBasicMaterial({color:0xcd4029});
            const silk=new T.Mesh(geo,red);
            silk.position.y=2.56;
            balloon.add(silk);
            for(const [top,bottom,y,h,mat] of [[1.12,.24,1.52,.66,red],[.90,1.13,1.89,.14,gold],[.22,.88,3.51,.48,gold]]){
                const m=new T.Mesh(new T.CylinderGeometry(top,bottom,h,12),mat);
                m.position.y=y;
                balloon.add(m);
            }
            const rope=new T.BoxGeometry(.035,2.16,.035);
            for(const x of [-.38,.38])for(const z of [-.38,.38]){
                const cord=new T.Mesh(rope,gold);
                cord.position.set(x,.24,z);
                balloon.add(cord);
            }
            const stove=new T.Group(),cube=new T.BoxGeometry();
            stove.position.set(.27,-1.62,-.49);
            balloon.add(stove);
            stove.add(fire,reserve);
            for(const [x,y,z,w,h,d,color,level] of burner){
                const piece=new T.Mesh(cube,new T.MeshBasicMaterial({color:parseInt(color,16)}));
                piece.scale.set(w,h,d);piece.position.set(x,y,z);
                [stove,fire,reserve][level].add(piece);
            }
            scene.add(balloon);
        }
        balloon.position.copy(p);
        balloon.visible=true;
        lift=30;updateFire();
        return true;
    }
    function visit(name) {
        stunTime=0;clearJump();
        if(balloon)balloon.visible=false;
        const [x,y,z,yaw,pitch,fly]=locations[name];
        p.set(x,y+1.62,z);
        camera.rotation.set(pitch,yaw,0,'YXZ');
        flying=fly;vy=0;waiting=true;onGround=false;
        running=false;
        keys.clear();
        world.update(p,yaw);
    }
    function look(dx,dy) {
        camera.rotation.y-=dx;
        camera.rotation.x=T.MathUtils.clamp(camera.rotation.x-(options.invertY?-dy:dy),-1.54,1.54);
    }
    function overlaps(x,y,z) {
        return p.x+.29>x && p.x-.29<x+1 && p.z+.29>z && p.z-.29<z+1 &&
            p.y+.16>y && p.y-1.62<y+1;
    }
    function blocked() {
        for(let x=Math.floor(p.x-.29);x<=Math.floor(p.x+.29);x++)
        for(let z=Math.floor(p.z-.29);z<=Math.floor(p.z+.29);z++)
        for(let y=Math.floor(p.y-1.62+.00001);y<=Math.floor(p.y+.16);y++)
            if (solid(world.block(x,y,z))) return true;
        return false;
    }
    function move(axis,delta) {
        if(!delta) return;
        const before=p[axis];
        p[axis]+=delta;
        if(!blocked()) return;
        if (axis!=='y' && options.autoJump && onGround && !flying) {
            p.y+=1;
            if(!blocked()) return;
            p.y-=1;
        }
        p[axis]=before;
        if(axis==='y') {
            if(delta<0) {
                onGround=true;
                p.y=Math.round(before-1.62)+1.62;
            } else p.y=Math.floor(before+.16)+.8399;
            vy=0;
        }
    }
    function step(dt) {
        stunTime=Math.max(0,stunTime-dt);
        const pressed=k=>!stunTime&&keys.has(k)?1:0;
        const f=pressed('KeyW')-pressed('KeyS')-(stunTime?0:pad.y);
        const r=pressed('KeyD')-pressed('KeyA')+(stunTime?0:pad.x);
        const shift=pressed('ShiftLeft')||pressed('ShiftRight')||(!stunTime&&pad.descend);
        const space=!!pressed('Space')||(!stunTime&&(pad.jump||pad.tap));
        pad.tap=false;
        look((pressed('ArrowRight')-pressed('ArrowLeft'))*dt*1.8,(pressed('ArrowDown')-pressed('ArrowUp'))*dt*1.8);
        const yaw=camera.rotation.y;
        const boost=pressed('ControlLeft')||pressed('ControlRight')||(!stunTime&&pad.sprint);
        running=(boost||(running&&options.keepSprint)) && (f!==0||r!==0||(flying&&space!==!!shift));
        const speed=(flying ? (running?30:13) : running?7.6:4.8)/Math.max(1,Math.hypot(f,r));
        wish.set(r*Math.cos(yaw)-f*Math.sin(yaw),-f*Math.cos(yaw)-r*Math.sin(yaw)).multiplyScalar(speed);
        if (f || r) world.update(p,yaw+Math.atan2(-r,f));
        else world.update(p,yaw);
        if (!world.chunkAt(Math.floor(p.x),Math.floor(p.z))?.blocks) return;
        if (waiting) {
            waiting=false;
            while(blocked() && p.y<MAX_Y) p.y++;
        }
        swim=world.block(Math.floor(p.x),Math.floor(p.y-1.2),Math.floor(p.z))===23;
        if (balloon?.visible && (swim||flying))balloon.visible=false;
        const land=!flying&&!swim&&!balloon?.visible;
        if(!land||stunTime){
            clearJump();
            momentum.copy(wish);
        }else{
            edge=onGround&&vy<=0 ? .07 : Math.max(0,edge-dt);
            buffer=space&&!jumpHeld ? .1 : Math.max(0,buffer-dt);
            const jump=edge>0&&(buffer>0||space&&onGround);
            const chain=onGround&&momentum.dot(wish)>7.6*7.6+.001;
            if(onGround)momentum.copy(wish);
            if(jump){
                if(running&&momentum.lengthSq())momentum.setLength(chain?8.1:7.8);
                airSpeed=momentum.length();
                vy=2*1.252/.30;
                edge=buffer=0;
                onGround=false;
            }else if(vy>0&&wish.lengthSq()&&airSpeed){
                wish.setLength(airSpeed).sub(momentum).clampLength(0,4*dt);
                momentum.add(wish);
            }
        }
        jumpHeld=space;
        let dy;
        if (flying) vy=(running?24:12)*(Number(space)-Number(shift));
        else if(balloon?.visible){
            if(lift>0){
                lift=Math.max(0,lift-dt);
                if(!lift||reserve.visible&&lift<=30)updateFire();
            }
            const desired=shift?-3.5:lift<=0?-1.75:!canRise()?0:space?6:2.3;
            vy+=T.MathUtils.clamp(desired-vy,-18*dt,18*dt);
        }
        else if(swim) vy=space?4:-2.4;
        else {
            // Mesma altura e mesma subida do Godot. Integra o ápice dentro do passo.
            const gravity=2*1.252/.09,up=Math.min(dt,Math.max(0,vy/gravity)),down=dt-up;
            dy=vy*up-.5*gravity*up*up;
            vy-=gravity*up;
            dy+=vy*down-.5*31.36*down*down;
            vy=Math.max(-38,vy-31.36*down);
        }
        dy??=vy*dt;
        const x0=p.x,y0=p.y,z0=p.z;
        const n=Math.max(1,Math.ceil(Math.max(Math.abs(dy),momentum.length()*dt)/.24));
        for(let i=0;i<n;i++) {
            const x=p.x,z=p.z;
            move('x',momentum.x*dt/n);
            move('z',momentum.y*dt/n);
            if(x===p.x)momentum.x=0;
            if(z===p.z)momentum.y=0;
            onGround=false;
            move('y',dy/n);
            p.y=T.MathUtils.clamp(p.y,MIN_Y+2.62,MAX_Y+2);
        }
        if(flying&&x0===p.x&&y0===p.y&&z0===p.z)running=false;
        if(balloon?.visible){
            balloon.position.copy(p);
            balloon.rotation.y=camera.rotation.y;
            if(onGround)balloon.visible=false;
        }
    }
    // Percurso exato de células até a primeira face atingida.
    function target(includeWater=false,flow=null) {
        cursor.visible=false;
        camera.getWorldDirection(direction);
        const hit=firstBlock(world,p,direction,7,(id,pos)=>id&&(id!==23||includeWater&&!flow?.has(pos.join(','))),includeWater);
        if(hit?.previous){
            const [x,y,z]=hit.cells;
            cursor.position.set(x+.5,y+.5,z+.5);
            cursor.visible=true;
        }
        return hit;
    }
    return {keys,pad,get grounded(){return onGround&&!flying&&!swim&&!balloon?.visible},get running(){return running},visit,look,step,target,overlaps,inflate,get flying(){return flying},
        stun(){stunTime=.72;running=false},get stunned(){return stunTime>0},
        pull(dx,dz){if(!flying){move('x',dx);move('z',dz)}},
        refuel,get fuel(){return balloon?.visible?Math.ceil(lift):null},
        toggle(){clearJump();running=false;flying=!flying;vy=0;return flying}};
}
