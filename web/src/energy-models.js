import art from '../../assets/living/energy_models.json' with {type:'json'};
import tower from '../../assets/living/lighthouse.json' with {type:'json'};
import {faces,key,rotorPlane} from './energy.js';

const mounted=new Set(tower.wires.map(key));
const halfPi=Math.PI/2;
function extend(parts,bits,axis,sign){
    for(const bit of bits){const b=bit.slice();b[axis]*=sign;parts.push(b)}
}
function shell(role,value,mask,preferredFace=-1){
    const parts=[];
    let front=-1;
    for(let i=0;i<4;i++){
        if(mask&(1<<i))continue;
        if(front<0||i===preferredFace)front=i;
        const face=art.panels[role].slice();
        if(!role){
            if(value===2)face.push(...art.breaker);else face.push(art.wire[value]);
            for(const s of [-1,1]){
                if(mask&(1<<((i+s+4)%4)))extend(face,art.horizontal,0,s);
                if(mask&(s===1?16:32))extend(face,art.vertical,1,s);
            }
        }else if(role===2)face.push(...art.gauges[value]);
        else if(role===3)face.push(...art.light[value]);
        for(const b of face){
            let [x,y,z,w,h,d,a,c]=b;
            for(let j=0;j<i;j++)[x,z,w,d]=[z,-x,d,w];
            parts.push([x,y,z,w,h,d,a,c]);
        }
    }
    if(!(mask&16)){
        if(role===0){
            parts.push([0,.517,0,.994,.04,.994,0,'#855035'],[0,.548,0,.22,.04,.22,0,'#332632'],
                [0,.576,0,.145,.035,.145,0,value?'#ffdf68':'#d77842']);
            for(let i=0;i<4;i++)if(mask&(1<<i)){
                const [x,,z]=faces[i];
                for(const s of [-.05,.05])parts.push([x*.293+z*s,.55,z*.293+x*s,x?.414:.04,.033,z?.414:.04,0,'#e8914e']);
            }
        }else parts.push(...art.cap);
        if(role===2)parts.push(...art.terminals);
    }
    return {parts,front};
}

export function energyModels(model,world,grid,{splash=null,motionAnimated=()=>true}={}){
    const views=new Map(),spinning=new Set();
    function remove(k){
        const view=views.get(k);
        if(!view)return;
        for(const mesh of [view.body,view.axle,view.rotor])if(mesh){mesh.removeFromParent();mesh.dispose()}
        spinning.delete(view);
        views.delete(k);
    }
    function sync(flow){
        for(const k of views.keys())if(!grid.statuses.has(k))remove(k);
        for(const [k,{row,reserve,generation}] of grid.statuses){
            if(mounted.has(k))continue;
            const [x,y,z,role,charge]=row;
            let mask=0;
            faces.forEach(([a,b,c],i)=>{if(grid.statuses.has([x+a,y+b,z+c].join(',')))mask|=1<<i});
            if(role===1&&world.block(x,y+1,z)!==0)mask|=16;
            if(role===4)for(let i=0;i<4;i++){
                const [a,,b]=faces[i],id=world.block(x+a,y,z+b);
                if(id!==0&&id!==23)mask|=1<<i;
            }
            const value=row[5]?2:role===2?Math.ceil(charge/2):role===3?+(world.block(x,y,z)===255):+(!role&&!!(generation||reserve));
            // Alinha a roda com a corrente lateral que realmente a move.
            // Se houver somente uma queda vertical, conserva a face livre
            // original. Trocas de tomada precisam atualizar a posição da roda.
            let face=-1;
            if(role===4){
                const wet=grid.intakes.get(k)||0;
                for(let i=0;i<4;i++)if(wet&(1<<i)&&!(mask&(1<<i))){face=i;break}
            }
            const device=grid.devices?.get(k);
            const assembled=device&&(device[3]===1||device[3]===4)&&device[4]>=0;
            const bladeCount=assembled&&role===1?device[5]:0;
            if(assembled)face=device[4];
            const signature=(assembled?[role,face,1,bladeCount]:[role,value,mask,face,0]).join(':');
            const previous=views.get(k);
            if(previous?.signature!==signature){
                const angle=assembled&&previous?.assembled&&previous.face===face&&previous.role===role?previous.angle:0;
                remove(k);
                let body=null,axle=null,rotor=null;
                if(assembled){
                    const [a,,b]=faces[face];
                    const yaw=(face-1)*halfPi;
                    body=model(art.machineBody,x+.5,y+.5,z+.5,true);
                    axle=model(art.machineAxle,x+.5+a,y+.5,z+.5+b,true);
                    axle.rotation.y=yaw;
                    const parts=role===1?[...art.windHub,...art.windBlades.slice(0,bladeCount).flat()]:art.hydroWheel;
                    rotor=model(parts,x+.5+a,y+.5,z+.5+b,true);
                    rotor.rotation.y=yaw;
                    if(angle)rotor.rotateX(angle);
                }else{
                    const {parts,front}=shell(role,value,mask,face);
                    body=parts.length?model(parts,x+.5,y+.5,z+.5,!(role===3&&value)):null;
                    if(role===1&&!(mask&16))rotor=model(tower.turbine,x+.5,y+1,z+.5,true);
                    if(role===4&&front!==-1){
                        const [a,,b]=faces[front];
                        rotor=model(art.wheel,x+.5+a*.67,y+.5,z+.5+b*.67,true);
                        rotor.rotation.y=(front-1)*halfPi;
                    }
                }
                if(body)body.visible=true;
                if(axle)axle.visible=true;
                if(rotor)rotor.visible=true;
                views.set(k,{body,axle,rotor,role,signature,assembled,face,angle});
            }
            const view=views.get(k);
            view.speed=(grid.outputs.get(k)||0)*.64;
            if(role===4&&assembled){
                const [dx,,dz]=faces[face];
                view.axis=[dx,dz];
                // O torque da corrente por baixo depende da direção real.
                const direction=grid.hydraulicDirections?.get(k)||0;
                view.speed*=direction;
                // As células correntes da passagem inferior coincidem com a
                // direção escolhida pelo simulador. Sem corrente, sem espuma.
                view.contacts=view.speed&&flow&&splash?rotorPlane(device).filter(pos=>{
                    if(pos[1]!==row[1]-1||world.block(...pos)!==23)return false;
                    const vector=flow.through?.(key(pos));
                    return vector&&Math.sign(vector[0]*dz-vector[2]*dx)===direction;
                }).map(([a,b,c])=>{
                    const y=b-row[1],z=(c-row[2])*dx-(a-row[0])*dz;
                    return {y,z,direction:-direction,phase:(Math.abs(a*31+b*17+c*11)%97)/97};
                }):[];
            }
            if(view.rotor&&view.speed)spinning.add(view);
            else spinning.delete(view);
        }
    }
    function animate(dt){
        if(motionAnimated())for(const view of spinning){
            const {role,rotor,speed,assembled}=view;
            const step=dt*speed;
            if(role===1&&!assembled)rotor.rotateY(step);
            else rotor.rotateX(step);
            if(assembled)view.angle=(view.angle+step)%(2*Math.PI);
        }
        splash?.update(dt,spinning);
    }
    return {sync,animate};
}
