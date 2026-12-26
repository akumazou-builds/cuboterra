import * as T from 'three';
import { MIN_Y, MAX_Y } from './terrain.js';
import { solid } from './blocks.js';

export const locations={
    enseada:[55.5,58.001,20.5,0,-.36,false,'Enseada das Tartarugas'],
    moinho:[3.5,65.001,25.5,Math.PI/2,.43,false,'Moinho das Flores'],
    farol:[56.5,62.001,33.5,-Math.PI/2,.42,false,'Farol da Sakura'],
    jardim:[-46.5,32.001,-16.5,-.48,.04,false,'Jardim de Cristais'],
    vila:[8.5,65.001,25.5,Math.PI,0,false,'Vila das Flores'],
    ilha:[37.5,74,10.5,-1.45,-.16,false,'Mirante das cerejeiras'],
    inicio:[8.5,65,11.5,-.095,.10,false,'Clareira da mina'],
    mina:[-48.5,32,-10.5,.278,.228,false,'Galeria do cobre'],
    voo:[8.5,128,8.5,-1.31,-.46,true,'Arquipélago']
};
export function createPlayer(stage,world) {
    const {camera,scene}=stage;
    const keys=new Set();
    const p=camera.position;
    const direction=new T.Vector3();
    const cursor=new T.LineSegments(new T.EdgesGeometry(new T.BoxGeometry(1.004,1.004,1.004)),
        new T.LineBasicMaterial({color:0xfff5bc,transparent:true,opacity:.86}));
    cursor.visible=false;
    scene.add(cursor);
    let flying=false,vy=0,onGround=false,waiting=true;
    function visit(name) {
        const [x,y,z,yaw,pitch,fly]=locations[name];
        p.set(x,y+1.62,z);
        camera.rotation.set(pitch,yaw,0,'YXZ');
        flying=fly;vy=0;waiting=true;onGround=false;
        keys.clear();
        world.update(p,yaw);
    }
    function look(dx,dy) {
        camera.rotation.y-=dx;
        camera.rotation.x=T.MathUtils.clamp(camera.rotation.x-dy,-1.54,1.54);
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
        if (axis!=='y' && onGround && !flying) {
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
        const pressed=k=>keys.has(k)?1:0;
        const f=pressed('KeyW')-pressed('KeyS'),r=pressed('KeyD')-pressed('KeyA');
        const shift=pressed('ShiftLeft')||pressed('ShiftRight');
        look((pressed('ArrowRight')-pressed('ArrowLeft'))*dt*1.8,(pressed('ArrowDown')-pressed('ArrowUp'))*dt*1.8);
        const yaw=camera.rotation.y;
        const boost=pressed('ControlLeft')||pressed('ControlRight');
        const running=shift && (f!==0||r!==0);
        const speed=(flying ? (boost?30:13) : running?7.6:4.8)*dt/Math.max(1,Math.hypot(f,r));
        if (f || r) world.update(p,yaw+Math.atan2(-r,f));
        else world.update(p,yaw);
        if (!world.chunkAt(Math.floor(p.x),Math.floor(p.z))?.blocks) return;
        if (waiting) {
            waiting=false;
            while(blocked() && p.y<MAX_Y) p.y++;
        }
        const swim=world.block(Math.floor(p.x),Math.floor(p.y-1.2),Math.floor(p.z))===23;
        if (flying) vy=12*(pressed('Space')-shift);
        else if(swim) vy=pressed('Space')?4:-2.4;
        else if(pressed('Space') && onGround) vy=8.6;
        else vy=Math.max(-38,vy-25*dt);
        const n=Math.max(1,Math.ceil(Math.max(Math.abs(vy*dt),speed)/.24));
        for(let i=0;i<n;i++) {
            move('x',speed*(r*Math.cos(yaw)-f*Math.sin(yaw))/n);
            move('z',speed*(-f*Math.cos(yaw)-r*Math.sin(yaw))/n);
            onGround=false;
            move('y',vy*dt/n);
            p.y=T.MathUtils.clamp(p.y,MIN_Y+2.62,MAX_Y+2);
        }
    }
    // Percurso exato de células até a primeira face atingida.
    function target() {
        cursor.visible=false;
        camera.getWorldDirection(direction);
        const cells=[Math.floor(p.x),Math.floor(p.y),Math.floor(p.z)];
        const sign=[],next=[],stride=[];
        for(let i=0;i<3;i++) {
            const d=direction.getComponent(i);
            sign[i]=Math.sign(d);
            stride[i]=1/Math.abs(d);
            next[i]=d ? (cells[i]+(d>0?1:0)-p.getComponent(i))/d : Infinity;
        }
        for(;;) {
            const axis=next[0]<next[1] ? (next[0]<next[2]?0:2) : (next[1]<next[2]?1:2);
            if(next[axis]>7) return;
            const previous=cells.slice();
            cells[axis]+=sign[axis];
            next[axis]+=stride[axis];
            const id=world.block(...cells);
            if (id && id!==23) {
                cursor.position.set(cells[0]+.5,cells[1]+.5,cells[2]+.5);
                cursor.visible=true;
                return {cells,previous,id};
            }
        }
    }
    return {keys,visit,look,step,target,overlaps,get flying(){return flying},
        toggle(){flying=!flying;vy=0;return flying}};
}
