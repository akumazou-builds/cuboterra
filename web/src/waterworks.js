// Água natural e de balde: edições locais e chegada de chunks despertam
// fontes próximas. A corrente guarda a procedência para recuar sem apagar
// água natural ou uma construção posterior. Não varre colunas do terreno.
import {solid} from './blocks.js';
const sourceLimit=24,flowLimit=768,rootLimit=768,editBudget=96;
const parse=k=>k.split(',').map(Number);
const xyzk=(x,y,z)=>[x,y,z].join(',');
const chunkk=(x,z)=>(x>>4)+','+(z>>4);
const sides=[[1,0],[-1,0],[0,1],[0,-1]];
const directions=[[1,0,0],[-1,0,0],[0,0,1],[0,0,-1],[0,-1,0]];
const singleDirection=mask=>mask&&!(mask&(mask-1))?directions[Math.log2(mask)]:null;
const validKey=k=>typeof k==='string'&&/^-?\d+,-?\d+,-?\d+$/.test(k)&&
    parse(k).every((n,i)=>Number.isSafeInteger(n)&&Math.abs(n)<1e7&&(i!==1||n>-256&&n<=511));
export function validWater(data,edits){
    const roots=data?.roots??[];
    if(!Array.isArray(data?.sources)||!Array.isArray(data?.flow)||!Array.isArray(roots)||
        data.sources.length>sourceLimit||data.flow.length>flowLimit||roots.length>rootLimit)return false;
    const keys=[...data.sources,...data.flow,...roots];
    return new Set(keys).size===keys.length&&keys.every(validKey)&&
        [...data.sources,...data.flow].every(k=>edits.get(k)===23)&&
        roots.every(k=>!edits.has(k)||edits.get(k)===23);
}

export function waterworks(world,state){
    const data=state.water??={sources:[],flow:[]};
    data.roots??=[];
    const flow=new Set(data.flow),roots=new Set(data.roots),fedFlow=new Set();
    const incoming=new Map(),outgoing=new Map();
    const ready=new Set(),waiting=new Map();
    let revision=-1,writing=false;
    const loaded=(x,z)=>!!world.chunkAt(x,z)?.blocks;
    const inside=y=>y>-256&&y<=511;
    // Água guardada só para retomar uma borda descarregada não gera até
    // confirmar novamente uma alimentação ativa. Uma fonte continua fonte
    // para o balde, mas pode mover a roda quando efetivamente escoa.
    const fed=(x,y,z)=>loaded(x,z)&&world.block(x,y,z)===23&&fedFlow.has(xyzk(x,y,z));
    const current={has(k){
        if(!validKey(k))return false;
        const [x,y,z]=parse(k);
        if(!loaded(x,z)||world.block(x,y,z)!==23)return false;
        if(flow.has(k))return fedFlow.has(k);
        if(fed(x,y-1,z))return true;
        const below=world.block(x,y-1,z);
        return (solid(below)||below===23&&!flow.has(xyzk(x,y-1,z)))&&
            sides.some(([a,b])=>fed(x+a,y,z+b));
    },
    // Derived only from accepted, fed edges in the bounded water queue.
    // Never infer direction from the mere presence of adjacent water.
    direction(k){
        if(!current.has(k))return null;
        return singleDirection(outgoing.get(k)??incoming.get(k)??0)?.slice()??null;
    },
    through(k){
        if(!current.has(k))return null;
        const d=singleDirection((incoming.get(k)??0)&(outgoing.get(k)??0)&15);
        if(!d)return null;
        const [x,y,z]=parse(k),[a,b,c]=d;
        return loaded(x-a,z-c)&&loaded(x+a,z+c)&&world.block(x-a,y-b,z-c)===23&&world.block(x+a,y+b,z+c)===23?d.slice():null;
    }};
    function sync(){data.flow=[...flow];data.roots=[...roots]}
    function defer(k,chunk){
        if(!waiting.has(chunk))waiting.set(chunk,new Set());
        waiting.get(chunk).add(k);
    }
    function touch(x,y,z){
        if(!inside(y))return;
        const k=xyzk(x,y,z);
        if(loaded(x,z))ready.add(k);
        else defer(k,chunkk(x,z));
    }
    function chunkReady(cx,cz){
        const k=cx+','+cz,cells=waiting.get(k);
        if(!cells)return;
        waiting.delete(k);
        for(const cell of cells)ready.add(cell);
    }
    world.onChunk?.(chunkReady);
    world.onEdit?.(changes=>{
        if(writing)return;
        let changed=false;
        for(const [x,y,z,id,old] of changes){
            if(id===old)continue;
            const k=xyzk(x,y,z);
            if(id!==23){
                changed=flow.delete(k)||changed;
                fedFlow.delete(k);
                incoming.delete(k);outgoing.delete(k);
                changed=roots.delete(k)||changed;
                if(data.sources.includes(k))data.sources=data.sources.filter(a=>a!==k);
            }
            // Abrir/tampar um vão ou mexer na água também pode alterar o
            // apoio abaixo. Trocas elétricas 254/255 não despertam rios.
            if(id===0||old===0||id===23||old===23){
                touch(x,y,z);
                touch(x,y+1,z);
            }
        }
        if(changed)sync();
    });
    // Migração de saves antigos: apenas as próprias edições de ar/água,
    // indexadas uma vez por chunk. Nenhum acesso ao terreno não editado.
    for(const [k,id] of world.edits)if(id===0||id===23&&!flow.has(k))touch(...parse(k));

    function update(force=false){
        if(!force&&revision===world.revision&&!ready.size)return false;
        // Os mundos de teste antigos não possuem eventos de chegada. No jogo
        // real as chaves só retornam da fila quando seu chunk é publicado.
        if(!world.onChunk)for(const k of waiting.keys()){
            const [cx,cz]=parse(k);
            if(loaded(cx*16,cz*16))chunkReady(cx,cz);
        }
        revision=world.revision;
        data.sources=data.sources.filter(k=>world.edits.get(k)===23);
        const sources=new Set(data.sources),nextRoots=new Set(roots);
        const next=new Set(),queue=[],changes=new Map(),promoted=new Set(),processed=[];
        const stable=(x,y,z)=>{
            const k=xyzk(x,y,z);
            return promoted.has(k)||loaded(x,z)&&world.block(x,y,z)===23&&!flow.has(k);
        };
        const open=(x,y,z)=>inside(y)&&loaded(x,z)&&!promoted.has(xyzk(x,y,z))&&
            (world.block(x,y,z)===0||world.block(x,y,z)===23&&flow.has(xyzk(x,y,z)));
        const support=(x,y,z)=>solid(world.block(x,y-1,z))||stable(x,y-1,z);
        function canSpread(x,y,z){
            return open(x,y-1,z)||support(x,y,z)&&sides.some(([a,b])=>open(x+a,y,z+b));
        }
        function addRoot(x,y,z){
            const k=xyzk(x,y,z);
            if(!sources.has(k)&&!nextRoots.has(k)&&nextRoots.size<rootLimit&&
                stable(x,y,z)&&canSpread(x,y,z))nextRoots.add(k);
        }
        for(const k of nextRoots){
            const [x,y,z]=parse(k);
            if(sources.has(k)||world.edits.has(k)&&world.edits.get(k)!==23||
                loaded(x,z)&&!stable(x,y,z))nextRoots.delete(k);
        }
        function promote(x,y,z){
            if(!open(x,y,z)||nextRoots.size>=rootLimit||!support(x,y,z)||
                sides.filter(([a,b])=>stable(x+a,y,z+b)).length<2)return false;
            const k=xyzk(x,y,z);
            promoted.add(k);
            nextRoots.add(k);
            next.delete(k);
            if(world.block(x,y,z)!==23)changes.set(k,[x,y,z,23]);
            return true;
        }
        // Drenar somente depois que os chunks limítrofes estiverem presentes:
        // preservar o fluxo conhecido junto a uma fronteira ainda ausente,
        // sem permitir que uma corrente órfã expanda a área molhada.
        const held=[];
        function hold(k){
            if(!flow.has(k)||next.has(k))return;
            const [x,y,z]=parse(k);
            if(loaded(x,z)&&world.block(x,y,z)!==23)return;
            next.add(k);held.push(k);
        }
        for(const k of flow){
            const [x,,z]=parse(k);
            if(!loaded(x,z)||sides.some(([a,b])=>!loaded(x+a,z+b)))hold(k);
        }
        for(const k of held){
            const [x,y,z]=parse(k);
            hold(xyzk(x,y-1,z));hold(xyzk(x,y+1,z));
            for(const [a,b] of sides)hold(xyzk(x+a,y,z+b));
        }
        // No máximo 96 edições por passagem. Nas bordas o mesmo ponto
        // fica aguardando o evento do lado ausente.
        for(const k of ready){
            if(processed.length>=editBudget)break;
            ready.delete(k);processed.push(k);
            const [x,y,z]=parse(k);
            if(!loaded(x,z)){defer(k,chunkk(x,z));continue}
            for(const [a,b] of sides){
                if(!loaded(x+a,z+b))defer(k,chunkk(x+a,z+b));
                else addRoot(x+a,y,z+b);
            }
            addRoot(x,y+1,z);
            addRoot(x,y,z);
            promote(x,y,z);
        }
        for(const k of [...sources,...nextRoots]){
            const [x,y,z]=parse(k);
            if(loaded(x,z)&&stable(x,y,z))queue.push([x,y,z,0,0]);
        }
        const visited=new Set(),parents=new Map();
        function spread(x,y,z,run,fall,parent,direction){
            if(!open(x,y,z))return false;
            if(promote(x,y,z)){
                queue.push([x,y,z,0,0]);
                return false; // água estável passa a apoiar a corrente lateral.
            }
            const k=xyzk(x,y,z);
            if(!next.has(k)&&next.size>=flowLimit)return true;
            if(!visited.has(k)){
                visited.add(k);
                parents.set(k,[parent,direction]);
                next.add(k);
                if(world.block(x,y,z)===0)changes.set(k,[x,y,z,23]);
                queue.push([x,y,z,run,fall]);
            }
            return true;
        }
        for(const [x,y,z,run,fall] of queue){
            const parent=xyzk(x,y,z);
            if(fall>=32||spread(x,y-1,z,run,fall+1,parent,4)||run>=7||!support(x,y,z))continue;
            for(let i=0;i<sides.length;i++){
                const [a,b]=sides[i];
                spread(x+a,y,z+b,run+1,fall,parent,i);
            }
        }
        for(const k of flow)if(!next.has(k)&&!promoted.has(k)&&world.block(...parse(k))===23)
            changes.set(k,[...parse(k),0]);
        if(changes.size){
            writing=true;
            let written;
            try{written=world.editBatch([...changes.values()])}
            finally{writing=false}
            if(!written){
                for(const k of processed)ready.add(k);
                revision=-1;
                return false;
            }
        }
        const nextFed=new Set([...visited].filter(k=>next.has(k)));
        const nextIncoming=new Map(),nextOutgoing=new Map();
        for(const [child,[parent,direction]] of parents){
            if(!nextFed.has(child))continue;
            const [x,y,z]=parse(parent);
            if(!loaded(x,z)||world.block(x,y,z)!==23)continue;
            if(!nextFed.has(parent)&&!sources.has(parent)&&!nextRoots.has(parent)&&!promoted.has(parent))continue;
            const bit=1<<direction;
            nextIncoming.set(child,bit);
            nextOutgoing.set(parent,(nextOutgoing.get(parent)??0)|bit);
        }
        const changedMap=(a,b)=>a.size!==b.size||[...a].some(([k,v])=>b.get(k)!==v);
        const changed=changes.size>0||flow.size!==next.size||[...next].some(k=>!flow.has(k))||
            fedFlow.size!==nextFed.size||[...nextFed].some(k=>!fedFlow.has(k))||
            changedMap(incoming,nextIncoming)||changedMap(outgoing,nextOutgoing);
        flow.clear();
        for(const k of next)flow.add(k);
        fedFlow.clear();
        for(const k of nextFed)fedFlow.add(k);
        incoming.clear();outgoing.clear();
        for(const [k,v] of nextIncoming)incoming.set(k,v);
        for(const [k,v] of nextOutgoing)outgoing.set(k,v);
        roots.clear();
        // Uma fonte já estável e totalmente fechada não ocupa a fila global.
        // Será redescoberta quando o jogador abrir outra face.
        for(const k of nextRoots){
            const [x,y,z]=parse(k);
            if(!loaded(x,z)||sides.some(([a,b])=>!loaded(x+a,z+b))||
                stable(x,y,z)&&canSpread(x,y,z))roots.add(k);
        }
        sync();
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
            roots.delete(k);
            data.sources=data.sources.filter(a=>a!==k);
            touch(...pos);
        }else{
            if(data.sources.length>=sourceLimit||world.block(...pos)!==0&&!flow.has(k)||!world.edit(...pos,23))return false;
            roots.delete(k);flow.delete(k);fedFlow.delete(k);incoming.delete(k);outgoing.delete(k);
            data.sources.push(k);
            touch(...pos);
        }
        item.id=fill?373:372;
        update(true);
        return true;
    }
    return {bucket,flow,current,update,get pending(){return ready.size>0}};
}
