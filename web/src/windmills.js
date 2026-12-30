import {solid} from './blocks.js';
import data from '../../assets/living/windmill.json' with {type:'json'};
import models from '../../assets/living/trail_models.json' with {type:'json'};

export const WINDMILL=439;
const LIMIT=64;
const volume=([x,y,z],visit)=>{
    for(let i=x-1;i<=x+1;i++)for(let j=y;j<=y+2;j++)for(let k=z-1;k<=z+1;k++){
        if(visit(i,j,k,[i,j,k].join(','))===false)return false;
    }
    return true;
};
export function validWindmills(rows,edits){
    if(!Array.isArray(rows)||rows.length>LIMIT)return false;
    const used=new Set();
    return rows.every(r=>Array.isArray(r)&&r.length===4&&r.every(n=>Number.isSafeInteger(n)&&Math.abs(n)<1e7)
        &&r[3]>=0&&r[3]<4&&r[1]>-256&&r[1]<510&&edits.get(r.slice(0,3).join(','))===25
        &&volume(r,(x,y,z,k)=>!used.has(k)&&used.add(k)));
}

// A bancada cuida de colisão, interação e gravação no chunk. Só as torres
// próximas precisam de instâncias para telhas e pás.
export function windmills(world,state,model){
    const rows=new Map(),occupied=new Set(),active=new Map();
    function register(row){
        rows.set(row.slice(0,3).join(','),row);
        volume(row,(_x,_y,_z,key)=>occupied.add(key));
    }
    for(const row of state.windmills??[])register(row);
    function mount([x,y,z],px,pz){
        if(rows.size>=LIMIT||y< -254||y>509||!solid(world.block(x,y-1,z)))return false;
        if(!volume([x,y,z],(i,j,k,key)=>{
            const id=world.block(i,j,k);
            return !occupied.has(key)&&(id===0||j===y&&id===31);
        }))return false;
        if(!world.edit(x,y,z,25))return false;
        const turn=(Math.round(Math.atan2(z+.5-pz,px-x-.5)*2/Math.PI)+4)%4;
        register([x,y,z,turn]);
        state.windmills=[...rows.values()];
        return true;
    }
    function clear(key){
        const pair=active.get(key);
        if(!pair)return;
        for(const node of pair){node.removeFromParent();node.dispose()}
        active.delete(key);
    }
    function remove(key){
        const row=rows.get(key);
        if(!row)return;
        clear(key);
        volume(row,(_x,_y,_z,k)=>occupied.delete(k));
        rows.delete(key);
        state.windmills=[...rows.values()];
    }
    function refresh(p){
        for(const [key,[x,y,z,turn]] of rows){
            if((x-p.x)**2+(y-p.y)**2+(z-p.z)**2>4096||world.block(x,y,z)!==25){clear(key);continue}
            if(active.has(key))continue;
            const body=model(data.tower,x+.5,y,z+.5,true);
            const sails=model(models.rotor,...data.hub,true);
            body.add(sails);
            body.rotation.y=turn*Math.PI/2;
            sails.scale.setScalar(data.scale);
            sails.rotation.x=.46;
            body.visible=sails.visible=true;
            active.set(key,[sails,body]);
        }
    }
    return {mount,remove,refresh,has:key=>rows.has(key),reserved:at=>occupied.has(at.join(',')),
        tick(dt){for(const [sails] of active.values())sails.rotation.x=(sails.rotation.x+dt*.62)%(Math.PI*2)}};
}
