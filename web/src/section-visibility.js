import {leaf,solid} from './blocks.js';
import {MIN_Y} from './terrain.js';

// Mesma ordem do Godot: -X, +X, -Z, +Z, -Y, +Y. Transparências não vedam passagens.
const opaque=Uint8Array.from({length:256},(_,id)=>Number(solid(id)&&!leaf(id)&&id!==20));
const step=[-1,1,-16,16,-256,256];
const edges=Uint8Array.from({length:4096},(_,i)=>
    ((i&15)===0)|(((i&15)===15)<<1)|(((i&240)===0)<<2)|(((i&240)===240)<<3)|((i<256)<<4)|((i>=3840)<<5));
const queue=new Uint16Array(4096);
const closed=new Uint8Array(6),air=new Uint8Array(6).fill(63);

// Um byte por voxel apenas nas seções mistas. A máscara da câmera vem
// do espaço onde seus olhos estão, mesmo em salas na mesma seção.
export function portals(blocks,offset=0){
    let count=0;
    for(let i=0;i<4096;i++)count+=opaque[blocks[offset+i]];
    if(!count)return air;
    if(count===4096)return closed;
    const out=new Uint8Array(4102);
    for(let i=0;i<4096;i++)if(opaque[blocks[offset+i]])out[i+6]=255;
    for(let start=0;start<4096;start++){
        if(out[start+6])continue;
        let end=1,mask=0;
        queue[0]=start;
        out[start+6]=128;
        for(let head=0;head<end;head++){
            const i=queue[head],edge=edges[i];
            mask|=edge;
            for(let d=0;d<6;d++){
                if(edge&(1<<d))continue;
                const j=i+step[d];
                if(!out[j+6]){
                    out[j+6]=128;
                    queue[end++]=j;
                }
            }
        }
        for(let j=0;j<end;j++)out[queue[j]+6]=128|mask;
        for(let d=0;d<6;d++)if(mask&(1<<d))out[d]|=mask;
    }
    return out;
}

export function columnLinks(blocks,band){
    const links=[];
    for(let y=Math.max(MIN_Y>>4,(band>>4)-4);y<=Math.min(31,(band>>4)+4);y++)
        links.push([y,portals(blocks,(y-(MIN_Y>>4))*4096)]);
    return links;
}

const id=(x,y,z)=>x*67108864+z*64+y;
const axis=[0,0,2,2,1,1],delta=[-67108864,67108864,-64,64,-1,1];
export function traverse(links,origin,mask,lo,hi){
    const first=id(...origin),seen=new Map([[first,mask]]),todo=[origin];
    for(let head=0;head<todo.length;head++){
        const pos=todo[head],k=id(...pos),exits=seen.get(k);
        for(let d=0;d<6;d++){
            if(!(exits&(1<<d)))continue;
            const a=axis[d],sign=d%2?1:-1,v=pos[a]+sign;
            if(v<lo[a]||v>hi[a]||(pos[a]-origin[a])*sign<0)continue;
            const target=k+delta[d];
            if(!seen.has(target)){
                const q=pos.slice();
                q[a]=v;
                todo.push(q);
            }
            seen.set(target,(seen.get(target)??0)|(links.get(target)?.[d^1]??63));
        }
    }
    return seen;
}

// Faixas contíguas compartilham os mesmos buffers e uma única chamada.
// O espelho de água usa uma segunda câmera e precisa da geometria completa.
function apply(part,runs){
    const g=part.geometry;
    part.visible=runs.length>0;
    if(!part.visible)return;
    if(runs.length===1){
        part.material=part.userData.terrain;
        g.setDrawRange(...runs[0]);
    }else{
        g.clearGroups();
        for(const run of runs)g.addGroup(...run,0);
        part.material=[part.userData.terrain];
        g.setDrawRange(0,Infinity);
    }
}

export function visibility(){
    const columns=new Set(),links=new Map(),clipped=new Map();
    let dirty=true,eye,exits,hidden=0,total=0;
    function add(column){
        columns.add(column);
        for(const [y,data] of column.links)links.set(id(column.x,y,column.z),data);
        dirty=true;
    }
    function remove(column){
        columns.delete(column);
        for(const [y] of column.links)links.delete(id(column.x,y,column.z));
        clipped.delete(column.part);
        dirty=true;
    }
    function update(p,enabled=true){
        const x=Math.floor(p.x),y=Math.floor(p.y),z=Math.floor(p.z);
        const origin=[x>>4,y>>4,z>>4],k=id(...origin);
        const data=links.get(k),voxel=data?.[6+(x&15)+((z&15)<<4)+((y&15)<<8)];
        const mask=!enabled||voxel===255||data?.length===6&&!data[0]?-1:(voxel??63)&63;
        if(!dirty&&k===eye&&mask===exits)return;
        eye=k;exits=mask;dirty=false;
        hidden=total=0;
        const lo=origin.slice(),hi=origin.slice();
        for(const c of columns){
            lo[0]=Math.min(lo[0],c.x);hi[0]=Math.max(hi[0],c.x);
            lo[2]=Math.min(lo[2],c.z);hi[2]=Math.max(hi[2],c.z);
            for(const [sy] of c.ranges){
                lo[1]=Math.min(lo[1],sy);
                hi[1]=Math.max(hi[1],sy);
            }
        }
        // Durante um teleporte as colunas antigas podem ficar a quilômetros da câmera.
        const seen=mask>=0&&hi[0]-lo[0]<=12&&hi[2]-lo[2]<=12&&hi[1]-lo[1]<=48
            ?traverse(links,origin,mask,lo,hi):null;
        for(const {x,z,part,ranges} of columns){
            if(!part)continue;
            const runs=[];
            let cut=false;
            for(const [sy,first,count] of ranges){
                total++;
                if(seen&&!seen.has(id(x,sy,z))){cut=true;hidden++;continue}
                const prev=runs.at(-1);
                if(prev&&prev[0]+prev[1]===first)prev[1]+=count;
                else runs.push([first,count]);
            }
            if(cut||clipped.has(part))apply(part,runs);
            if(cut)clipped.set(part,runs);else clipped.delete(part);
        }
    }
    function mirror(on){
        for(const [part,runs] of clipped)apply(part,on?[[0,part.userData.indexCount]]:runs);
    }
    return {add,remove,update,mirror,stats:()=>({hidden,total})};
}
