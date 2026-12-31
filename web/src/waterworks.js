// Água despejada pelo balde. Só recalcula por edição ou troca de chunks.
// A malha e a física usam a água normal. A corrente guarda a procedência
// para poder recuar sem apagar água natural ou uma construção posterior.
const sourceLimit=24,flowLimit=768;
const parse=k=>k.split(',').map(Number);
export function validWater(data,edits){
    if(!Array.isArray(data?.sources)||!Array.isArray(data?.flow)||data.sources.length>sourceLimit||data.flow.length>flowLimit)return false;
    const keys=[...data.sources,...data.flow];
    return new Set(keys).size===keys.length&&keys.every(k=>edits.get(k)===23&&
        parse(k).every(n=>Number.isSafeInteger(n)&&Math.abs(n)<1e7));
}

export function waterworks(world,state){
    const data=state.water??={sources:[],flow:[]};
    const flow=new Set(data.flow);
    let revision=-1;
    function update(force=false){
        if(!force&&revision===world.revision)return false;
        revision=world.revision;
        if(!data.sources.length&&!flow.size)return false;
        const next=new Set(),queue=[],changes=[];
        for(const k of flow){
            const [x,,z]=parse(k);
            if(!world.chunkAt(x,z)?.blocks)next.add(k);
        }
        data.sources=data.sources.filter(k=>world.edits.get(k)===23);
        for(const k of data.sources){
            const [x,y,z]=parse(k);
            if(world.chunkAt(x,z)?.blocks)queue.push([x,y,z,0,0]);
        }
        function spread(x,y,z,run,fall){
            const k=[x,y,z].join(','),id=world.block(x,y,z);
            if(y<=-256||id!==0&&!(id===23&&flow.has(k)))return false;
            if(!next.has(k)&&next.size<flowLimit){
                next.add(k);
                if(id===0)changes.push([x,y,z,23]);
                queue.push([x,y,z,run,fall]);
            }
            return true;
        }
        for(const [x,y,z,run,fall] of queue){
            if(fall>=32||spread(x,y-1,z,run,fall+1)||run>=7)continue;
            for(const [a,b] of [[1,0],[-1,0],[0,1],[0,-1]])spread(x+a,y,z+b,run+1,fall);
        }
        for(const k of flow)if(!next.has(k)&&world.block(...parse(k))===23)changes.push([...parse(k),0]);
        if(changes.length&&!world.editBatch(changes))return false;
        const changed=changes.length>0||flow.size!==next.size;
        flow.clear();
        for(const k of next)flow.add(k);
        data.flow=[...flow];
        revision=world.revision;
        return changed;
    }
    function bucket(item,hit,reserved){
        const fill=item.id===372;
        const pos=fill?hit?.cells:hit?.previous;
        if(!pos||reserved(pos))return false;
        const k=pos.join(',');
        if(fill){
            if(hit.id!==23||flow.has(k)||!world.edit(...pos,0))return false;
        }else{
            if(data.sources.length>=sourceLimit||world.block(...pos)!==0&&!flow.has(k)||!world.edit(...pos,23))return false;
            flow.delete(k);
            data.sources.push(k);
        }
        item.id=fill?373:372;
        update(true);
        return true;
    }
    return {bucket,flow,update};
}
