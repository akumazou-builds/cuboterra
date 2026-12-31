import { key, blockIndex } from './blocks.js';
import { MIN_Y, MAX_Y } from './terrain.js';
import {visibility} from './section-visibility.js';
import { distantRegions } from './regions.js';

export function createWorld(stage,fail,saved=[],directions=[],biomeChunks=0,radius=16) {
    const axes=new Map(directions);
    const edits=new Map(saved);
    const url=URL.createObjectURL(new Blob([WORKER_SOURCE],{type:'text/javascript'}));
    const worker=new Worker(url);
    URL.revokeObjectURL(url);
    worker.postMessage({type:'biomes',chunks:biomeChunks});
    worker.onerror=e=>fail(e.message || 'Falha ao gerar terreno');
    const restored=[];
    for(const [pos,id] of edits){
        const [x,y,z]=pos.split(',').map(Number);
        restored.push({k:key(x>>4,z>>4),index:blockIndex(x,y,z,MIN_Y),id,axis:axes.get(pos)});
    }
    if(restored.length)worker.postMessage({type:'edits',items:restored});
    let batch=4,cache=512;
    let chunksFar=0,waiting=false,hx,hz;
    function queueHorizon(){
        if(!chunksFar||waiting)return;
        const {x,z}=stage.camera.position;
        if(hx!==undefined&&Math.max(Math.abs(hx-x),Math.abs(hz-z))<48)return;
        waiting=true;
        worker.postMessage({type:'horizon',chunks:chunksFar,radius,x:64*Math.round(x/64),z:64*Math.round(z/64)});
    }
    function setHorizon(chunks){
        const next=Math.min(256,Math.max(32,Math.round(Number(chunks)||32)));
        if(chunksFar===next)return;
        chunksFar=next;
        hx=hz=undefined;
        queueHorizon();
    }
    const regions=distantRegions(stage),sight=visibility();
    let reloads=0,lastReload=-Infinity;
    function reload(){
        const now=performance.now();
        if(!wanted.size||now-lastReload<1500)return false;
        lastReload=now;
        reloads++;
        for(const k of wanted.keys())dirty.add(k);
        update(stage.camera.position,stage.camera.rotation.y,true);
        return true;
    }
    const chunks=new Map(), pending=new Set(), dirty=new Set();
    const editListeners=new Set(),chunkListeners=new Set();
    let wanted=new Map(), queue=[], cx,cz,band,heading,revision=0;
    function remove(ch) {
        if(ch.group){sight.remove(ch);stage.remove(ch.group)}
        else regions.update(ch,false);
    }
    function pump() {
        while (queue.length && pending.size<batch) {
            const job=queue.pop();
            if (pending.has(job.k)) continue;
            dirty.delete(job.k);
            pending.add(job.k);
            worker.postMessage(job);
        }
    }
    function sort(yaw) {
        heading=yaw;
        const dx=-Math.sin(yaw),dz=-Math.cos(yaw);
        for (const job of queue) {
            const along=dx*(job.x-cx)+dz*(job.z-cz);
            job.cost=job.dist<2.1 ? job.dist : job.dist-.49*along+2;
        }
        queue.sort((a,b)=>b.cost-a.cost);
    }
    function update(pos,yaw,force=false) {
        const x=Math.floor(pos.x/16),z=Math.floor(pos.z/16);
        const b=32*Math.round((pos.y-16)/32)+16;
        if (!force && x===cx && z===cz && b===band) {
            if (queue.length && Math.cos(yaw-heading)<.87) sort(yaw);
            return;
        }
        cx=x;cz=z;band=b;
        stage.uniforms.activeChunk.value.set(cx,cz);
        queueHorizon();
        worker.postMessage({type:'trim',x,z,radius,cache});
        wanted=new Map();
        queue=[];
        for(let i=-radius;i<=radius;i++) for(let j=-radius;j<=radius;j++) {
            const dist=Math.hypot(i,j);
            if (dist>radius) continue;
            const k=key(cx+i,cz+j);
            const job={k,x:cx+i,z:cz+j,band:dist<=5 ? band:null,dist};
            wanted.set(k,job);
            if (!pending.has(k) && (dirty.has(k) || chunks.get(k)?.band!==job.band)) queue.push(job);
        }
        for(const [k,ch] of chunks) if (!wanted.has(k)) {
            remove(ch);
            if(ch.blocks)revision++;
            chunks.delete(k);
            dirty.delete(k);
        }
        sort(yaw);
        pump();
    }
    worker.onmessage=({data})=>{
        if(data.type==='horizon'){
            waiting=false;
            if(data.chunks===chunksFar&&data.radius===radius){
                hx=data.x;hz=data.z;
                stage.horizon(data);
            }
            queueHorizon();
            return;
        }
        const {k,band,anchors,blocks,x,z}=data;
        pending.delete(k);
        const job=wanted.get(k);
        if (job) {
            if (job.band!==band || dirty.has(k)) queue.push(job);
            else {
                if (chunks.has(k)) remove(chunks.get(k));
                if (blocks) {
                    const group=stage.add(data);
                    const column={band,anchors,blocks,x,z,group,part:group.userData.land,ranges:data.ranges,links:data.links};
                    chunks.set(k,column);
                    sight.add(column);
                    revision++;
                    for(const fn of chunkListeners)fn(x,z);
                } else {
                    if(chunks.get(k)?.blocks)revision++;
                    regions.update(data,true);
                    chunks.set(k,data);
                }
            }
        }
        pump();
    };
    function chunkAt(x,z) { return chunks.get(key(Math.floor(x/16),Math.floor(z/16))); }
    let barrier;
    function block(x,y,z) {
        if (y<MIN_Y) return 28;
        if (y>MAX_Y) return 0;
        const id=chunkAt(x,z)?.blocks?.[blockIndex(x,y,z,MIN_Y)] ?? 28;
        return !id&&barrier?.(x,y,z)?28:id;
    }
    function edit(x,y,z,id,axis=0){return editBatch([[x,y,z,id,axis]])}
    function editBatch(changes){
        // Validar antes de escrever. Uma só mensagem e uma atualização da fila
        // para a construção completa, inclusive nas bordas de chunk.
        for(const [x,y,z] of changes){
            if(y<=MIN_Y||y>MAX_Y||!chunkAt(x,z)?.blocks||block(x,y,z)===28)return false;
        }
        const items=[],events=[];
        for(const [x,y,z,id,axis=0] of changes){
            const ch=chunkAt(x,z);
            const index=blockIndex(x,y,z,MIN_Y);
            const previous=ch.blocks[index];
            ch.blocks[index]=id;
            if(previous!==id)events.push([x,y,z,id,previous]);
            const pos=[x,y,z].join(',');
            if(axis)axes.set(pos,axis);else axes.delete(pos);
            edits.set(pos,id);
            items.push({k:key(ch.x,ch.z),index,id,axis});
            dirty.add(key(ch.x,ch.z));
            if ((x&15)===0) dirty.add(key(ch.x-1,ch.z));
            if ((x&15)===15) dirty.add(key(ch.x+1,ch.z));
            if ((z&15)===0) dirty.add(key(ch.x,ch.z-1));
            if ((z&15)===15) dirty.add(key(ch.x,ch.z+1));
        }
        revision++;
        worker.postMessage({type:'edits',items});
        update(stage.camera.position,stage.camera.rotation.y,true);
        if(events.length)for(const fn of editListeners)fn(events);
        return true;
    }
    function configure(settings){
        batch=[2,4,8][settings.pace];
        const changed=radius!==settings.radius||cache!==settings.cache;
        if(radius!==settings.radius)hx=hz=undefined;
        radius=settings.radius;
        cache=settings.cache;
        if(changed&&cx!==undefined)update(stage.camera.position,stage.camera.rotation.y,true);
    }
    return {edits,axes,sight,reload,onEdit(fn){editListeners.add(fn)},onChunk(fn){chunkListeners.add(fn)},get reloads(){return reloads},configure,setHorizon,chunkAt,block,edit,editBatch,setBarrier(fn){barrier=fn},update,flush:regions.flush,get revision(){return revision},
        get total(){return wanted.size},get count(){return chunks.size},get ready(){return regions.empty && !pending.size && !queue.length && wanted.size>0 && chunks.size===wanted.size}};
}
