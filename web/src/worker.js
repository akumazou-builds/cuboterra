import { generate, MIN_Y } from './terrain.js';
import {wireSurface} from './wire-surface.js';
import {voxelHorizon} from './horizon.js';
import {columnLinks} from './section-visibility.js';
import { mesh } from './mesh.js';
import { key } from './blocks.js';

let biomeChunks=0;
const cache=new Map(), edits=new Map();
let capacity=Infinity,budget=Infinity,chunkBytes=0;
function shrink(){
    while(cache.size>capacity)cache.delete(cache.keys().next().value);
}
function change(chunk,i,id,axis) {
    if(axis)(chunk.axes??=new Map()).set(i,axis);
    else chunk.axes?.delete(i);
    const col=i&255, y=(i>>8)+MIN_Y;
    chunk.blocks[i]=id;
    chunk.floor[col]=Math.min(chunk.floor[col],y-1);
    if (id) chunk.top[col]=Math.max(chunk.top[col],y);
    while (chunk.top[col]>MIN_Y && !chunk.blocks[(chunk.top[col]-MIN_Y)*256+col]) chunk.top[col]--;
}
function get(x,z) {
    const k=key(x,z);
    let chunk=cache.get(k);
    if (!chunk) {
        chunk=generate(x,z,121126,biomeChunks);
        edits.get(k)?.forEach(([id,axis],i)=>change(chunk,i,id,axis));
        chunkBytes=chunk.blocks.byteLength+chunk.top.byteLength+chunk.ground.byteLength+chunk.floor.byteLength;
        capacity=Math.max(5,Math.floor(budget/chunkBytes));
        cache.set(k,chunk);
        shrink();
    }
    return chunk;
}
onmessage=({data})=>{
    const {x,z,k,band}=data;
    if(data.type==='biomes'){
        biomeChunks=data.chunks;
        return;
    }
    if(data.type==='horizon'){
        const {chunks,radius}=data;
        const parts=voxelHorizon(x,z,chunks,biomeChunks,radius);
        postMessage({type:'horizon',x,z,parts,chunks,radius},parts.map(a=>a.faces.buffer));
        return;
    }
    if (data.type==='trim') {
        budget=data.cache*1048576;
        if(chunkBytes){
            capacity=Math.max(5,Math.floor(budget/chunkBytes));
            shrink();
        }
        for (const id of cache.keys()) {
            const [a,b]=id.split(',').map(Number);
            if ((x-a)**2+(z-b)**2>(data.radius+2)**2) cache.delete(id);
        }
        return;
    }
    if(data.type==='edits'||data.type==='edit'){
        for(const row of data.items??[data]){
            const {k,index,id,axis}=row;
            if(!edits.has(k))edits.set(k,new Map());
            edits.get(k).set(index,[id,axis]);
            if(cache.has(k))change(cache.get(k),index,id,axis);
        }
        return;
    }
    const chunk=get(x,z);
    const result=mesh(wireSurface(chunk,x,z),get(x+1,z),get(x-1,z),get(x,z+1),get(x,z-1),band,band!=null);
    const transfers=[result.land,result.water,result.flora,result.glass];
    if (band!=null) {
        result.links=columnLinks(chunk.blocks,band);
        for(const [,link] of result.links)if(link.length>6)transfers.push(link.buffer);
        result.blocks=chunk.blocks.slice();
        transfers.push(result.blocks.buffer);
    }
    postMessage({...data,...result},transfers);
};
