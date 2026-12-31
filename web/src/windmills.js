import {solid} from './blocks.js';
import data from '../../assets/living/windmill.json' with {type:'json'};
import models from '../../assets/living/trail_models.json' with {type:'json'};

export const WINDMILL=439;
const LIMIT=64;
const fronts=[[1,0],[0,-1],[-1,0],[0,1]];
const key=cell=>cell.slice(0,3).join(',');
const large=row=>row[4]===1;
export function cellAt([x,y,z,turn],[a,b,c]){
    const [dx,dz]=fronts[turn];
    return [x+a*dx-c*dz,y+b,z+a*dz+c*dx];
}
function visit(row,piece,gap){
    if(large(row)){
        for(const block of data.full.blocks)piece(cellAt(row,block),block[3]);
        for(const offset of data.full.swept)gap(cellAt(row,offset));
    }else{
        // As instalações de quatro campos são as miniaturas da versão anterior.
        const [x,y,z]=row;
        piece([x,y,z],25);
        for(let i=x-1;i<=x+1;i++)for(let j=y;j<=y+2;j++)for(let k=z-1;k<=z+1;k++){
            if(i!==x||j!==y||k!==z)gap([i,j,k]);
        }
    }
}
export function validWindmills(rows,edits){
    if(!Array.isArray(rows)||rows.length>LIMIT)return false;
    const used=new Set();
    let valid=true;
    function reserve(cell){
        const k=key(cell);
        if(used.has(k))valid=false;
        used.add(k);
    }
    for(const r of rows){
        if(!Array.isArray(r)||!(r.length===4||r.length===5&&large(r))||
            !r.every(n=>Number.isSafeInteger(n)&&Math.abs(n)<1e7)||
            r[3]<0||r[3]>3||r[1]<=-256||r[1]+(large(r)?16:2)>511)return false;
        visit(r,(cell,id)=>{
            if(edits.get(key(cell))!==id)valid=false;
            reserve(cell);
        },reserve);
        if(!valid)return false;
    }
    return true;
}

export function windmills(world,state,model){
    const rows=new Map(),occupied=new Set(),owners=new Map(),active=new Map();
    function register(row){
        rows.set(key(row),row);
        visit(row,cell=>{owners.set(key(cell),row);occupied.add(key(cell))},cell=>occupied.add(key(cell)));
    }
    for(const row of state.windmills??[])register(row);

    function mount([x,y,z],px,pz,overlaps=()=>false){
        if(rows.size>=LIMIT||y<=-255||y+16>511)return false;
        const turn=(Math.round(Math.atan2(z+.5-pz,px-x-.5)*2/Math.PI)+4)%4;
        const row=[x,y,z,turn,1];
        // Aponte para a soleira. O prédio cresce para longe do jogador.
        for(let i=-8;i<=0;i++)for(let j=-4;j<=4;j++){
            const [a,,c]=cellAt(row,[i,0,j]);
            for(let b=y;b<=y+16;b++){
                const id=world.block(a,b,c);
                if(occupied.has([a,b,c].join(','))||id!==0&&!(b===y&&[29,30,31].includes(id)))return false;
            }
        }
        for(const offset of data.full.swept){
            const p=cellAt(row,offset);
            if(occupied.has(key(p))||world.block(...p)!==0)return false;
        }
        const edits=[];
        for(const block of data.full.blocks){
            const [a,b,c]=cellAt(row,block);
            if(overlaps(a,b,c)||b===y&&!solid(world.block(a,b-1,c)))return false;
            edits.push([a,b,c,block[3]]);
        }
        if(!world.editBatch(edits))return false;
        register(row);
        state.windmills=[...rows.values()];
        return true;
    }
    function clear(k){
        const pair=active.get(k);
        if(!pair)return;
        for(const node of pair){node.removeFromParent();node.dispose()}
        active.delete(k);
    }
    function remove(k){
        const row=owners.get(k);
        if(!row)return false;
        const edits=[];
        let intact=true;
        visit(row,(cell,id)=>{
            if(world.block(...cell)!==id)intact=false;
            edits.push([...cell,0]);
        },()=>{});
        if(!intact||!world.editBatch(edits))return false;
        clear(key(row));
        visit(row,cell=>{owners.delete(key(cell));occupied.delete(key(cell))},cell=>occupied.delete(key(cell)));
        rows.delete(key(row));
        state.windmills=[...rows.values()];
        return true;
    }
    function refresh(p){
        for(const [k,row] of rows){
            const [x,y,z,turn]=row;
            if((x-p.x)**2+(y-p.y)**2+(z-p.z)**2>10000||world.block(x,y,z)!==(large(row)?65:25)){
                clear(k);continue;
            }
            if(active.has(k))continue;
            if(large(row)){
                const [dx,dz]=fronts[turn];
                const [a,b,c]=cellAt(row,data.full.hub);
                const sails=model(models.rotor,a+.5+dx*.76,b+.5,c+.5+dz*.76,true);
                sails.rotation.order='YXZ';
                sails.rotation.y=turn*Math.PI/2;
                sails.rotation.x=.46;
                sails.visible=true;
                active.set(k,[sails]);
            }else{
                const body=model(data.tower,x+.5,y,z+.5,true);
                const sails=model(models.rotor,...data.hub,true);
                body.add(sails);
                body.rotation.y=turn*Math.PI/2;
                sails.scale.setScalar(data.scale);
                sails.rotation.x=.46;
                body.visible=sails.visible=true;
                active.set(k,[sails,body]);
            }
        }
    }
    return {mount,remove,refresh,origin:k=>owners.get(k)?.slice(0,3),reserved:at=>occupied.has(key(at)),
        tick(dt){for(const [sails] of active.values())sails.rotation.x=(sails.rotation.x+dt*.38)%(Math.PI*2)}};
}
