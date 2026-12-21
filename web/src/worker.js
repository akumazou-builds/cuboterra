import { generate, MIN_Y } from './terrain.js';
import { mesh } from './mesh.js';
import { key } from './blocks.js';

const cache=new Map(), edits=new Map();
function change(chunk,i,id) {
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
        chunk=generate(x,z,121126);
        edits.get(k)?.forEach((id,i)=>change(chunk,i,id));
        cache.set(k,chunk);
    }
    return chunk;
}
onmessage=({data})=>{
    const {x,z,k,band}=data;
    if (data.type==='trim') {
        for (const id of cache.keys()) {
            const [a,b]=id.split(',').map(Number);
            if ((x-a)**2+(z-b)**2>18**2) cache.delete(id);
        }
        return;
    }
    if (data.type==='edit') {
        if (!edits.has(k)) edits.set(k,new Map());
        edits.get(k).set(data.index,data.id);
        if (cache.has(k)) change(cache.get(k),data.index,data.id);
        return;
    }
    const chunk=get(x,z);
    const result=mesh(chunk,get(x+1,z),get(x-1,z),get(x,z+1),get(x,z-1),band);
    const transfers=[result.land,result.water,result.flora];
    if (band!=null) {
        result.blocks=chunk.blocks.slice();
        transfers.push(result.blocks.buffer);
    }
    postMessage({...data,...result},transfers);
};
