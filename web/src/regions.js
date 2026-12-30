import { key } from './blocks.js';

// Lotes 2×2 apenas fora da simulação próxima. As posições são inteiras
// locais. Somar o deslocamento em 1/16 de bloco preserva cada vértice.
export function join(parts,attribute,x,z) {
    let size=0;
    for(const data of parts) size+=data[attribute].byteLength;
    const merged=new Int16Array(size/2);
    let dst=0;
    for(const data of parts) {
        const dx=(data.x-x)*256,dz=(data.z-z)*256;
        const src=new Int16Array(data[attribute]);
        for(let j=0;j<src.length;j+=4) {
            merged[dst++]=src[j]+dx;
            merged[dst++]=src[j+1];
            merged[dst++]=src[j+2]+dz;
            merged[dst++]=src[j+3];
        }
    }
    return merged.buffer;
}

export function distantRegions(stage) {
    const entries=new Map(),dirty=new Set();
    function update(chunk,add) {
        const x=chunk.x&~1,z=chunk.z&~1,k=key(x,z);
        if (!entries.has(k)) entries.set(k,{x,z,k,parts:new Set()});
        const group=entries.get(k);
        if (add) group.parts.add(chunk);
        else group.parts.delete(chunk);
        dirty.add(group);
    }
    function flush() {
        if (!dirty.size) return;
        const deadline=performance.now()+2;
        for (const item of dirty) {
            const {x,z,parts,group,k}=item;
            dirty.delete(item);
            if (group) stage.remove(group);
            if (!parts.size) entries.delete(k);
            else item.group=stage.add({x,z,land:join(parts,'land',x,z),
                water:join(parts,'water',x,z),flora:join(parts,'flora',x,z),glass:join(parts,'glass',x,z)},true);
            if (performance.now()>=deadline) break;
        }
    }
    return {update,flush,get empty(){return dirty.size===0}};
}
