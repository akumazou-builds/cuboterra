import test from 'node:test';
import assert from 'node:assert/strict';
import {generate, MIN_Y, SEA} from '../src/terrain.js';
import {waterworks, validWater} from '../src/waterworks.js';
import {circuits, key} from '../src/energy.js';

const WATER=23, AIR=0, STONE=3;
const xyz=(x,y,z)=>[x,y,z].join(',');
const index=(x,y,z)=>(y-MIN_Y)*256+(z&15)*16+(x&15);
function generated(seed=121126){
    const chunks=new Map();
    return (x,y,z)=>{
        const k=key([x>>4,z>>4]);
        if(!chunks.has(k))chunks.set(k,generate(x>>4,z>>4,seed).blocks);
        return chunks.get(k)[index(x,y,z)];
    };
}
// Mimics the actual worker-backed world interface: edits take precedence over
// generated blocks, an unavailable chunk reads as bedrock, and one batch
// produces one revision plus previous block IDs for its edit listener.
function fixture(base=()=>AIR, initial=[], inactive=[]){
    const edits=new Map(initial),off=new Set(inactive),listeners=new Set(),chunkListeners=new Set();
    const world={edits,revision:0,
        chunkAt(x,z){return off.has(x>>4)?null:{blocks:true}},
        block(x,y,z){if(y<=MIN_Y||!this.chunkAt(x,z))return 28;return edits.get(xyz(x,y,z))??base(x,y,z)},
        onEdit(fn){listeners.add(fn);return ()=>listeners.delete(fn)},
        onChunk(fn){chunkListeners.add(fn);return ()=>chunkListeners.delete(fn)},
        edit(...row){return this.editBatch([row])},
        editBatch(changes){
            for(const [x,y,z] of changes)if(!this.chunkAt(x,z)||this.block(x,y,z)===28)return false;
            const events=[];
            for(const [x,y,z,id] of changes){const previous=this.block(x,y,z);edits.set(xyz(x,y,z),id);events.push([x,y,z,id,previous]);}
            this.revision++;
            for(const fn of listeners)fn(events);
            return true;
        },
        load(cx){off.delete(cx);this.revision++;for(const fn of chunkListeners)fn(cx,0)},unload(cx){off.add(cx);this.revision++}};
    return world;
}
function settle(water){for(let n=0;n<24;n++)water.update();}
function bucket(water){
    const full={id:373},empty={id:372};
    return {pour(pos){full.id=373;return water.bucket(full,{previous:pos},()=>false)},
        take(pos){empty.id=372;return water.bucket(empty,{cells:pos,id:WATER},()=>false)}};
}
function channel(min=-3,max=3,y=70,z=0){
    return (x,h,k)=>h<y||h===y&&(x<min||x>max||k!==z)?STONE:AIR;
}

test('generated seed 121126: solid block does not vanish, removing block refills natural water across chunk boundary',()=>{
    const base=generated(),world=fixture(base),state={},water=waterworks(world,state);
    const cell=[64,SEA,10],west=[63,SEA,10],east=[65,SEA,10];
    for(const p of [cell,west,east])assert.equal(world.block(...p),WATER,'fixture needs real generated water');
    assert.ok(world.edit(...cell,STONE));settle(water);
    assert.equal(world.block(...cell),STONE,'water must not replace player structure');
    assert.equal(world.block(...west),WATER);assert.equal(world.block(...east),WATER);
    assert.ok(world.edit(...cell,AIR));settle(water);
    assert.equal(world.block(...cell),WATER,'persistent dry hole in river / canal');
    assert.ok(validWater(state.water,world.edits),'refilled water can be saved');
    const before=world.edits.size;
    settle(water);assert.equal(world.edits.size,before,'idle world does not keep growing edits');
    const reloaded=fixture(base,[...world.edits]);const reopened=waterworks(reloaded,JSON.parse(JSON.stringify(state)));
    settle(reopened);
    assert.equal(reloaded.block(...cell),WATER,'water stays filled after reopening');
    assert.ok(validWater(state.water,world.edits));
});

test('source at one end of channel flows, cannot be bucketed in transit, and drains after removing the only source',()=>{
    const world=fixture(channel(-2,0)),state={},water=waterworks(world,state),b=bucket(water);
    assert.ok(b.pour([-2,70,0]));settle(water);
    assert.equal(world.block(-1,70,0),WATER);assert.ok(water.flow.has('-1,70,0'));
    assert.equal(b.take([-1,70,0]),false,'moving water is not a bucket source');
    assert.ok(b.take([-2,70,0]));settle(water);
    for(const x of [-2,-1,0])assert.equal(world.block(x,70,0),AIR,'single-source channel drains');
    assert.ok(validWater(state.water,world.edits));
});

test('two supported water sources regenerate center and can be used indefinitely without erasing solid support',()=>{
    const world=fixture(channel(-2,0)),state={},water=waterworks(world,state),b=bucket(water);
    assert.ok(b.pour([-2,70,0]));settle(water);
    assert.ok(b.pour([0,70,0]));settle(water);
    for(let n=0;n<3;n++){
        assert.equal(world.block(-1,70,0),WATER);
        assert.equal(water.flow.has('-1,70,0'),false,'renewed center is a source, not current');
        assert.ok(b.take([-1,70,0]),'infinite-source center must fill a bucket');
        settle(water);
        assert.equal(world.block(-1,70,0),WATER,'both adjacent sources refill center');
    }
    assert.equal(world.block(-1,69,0),STONE);
    assert.ok(validWater(state.water,world.edits));
});

test('natural still water does not generate; downstream current powers turbine, dam stops and re-opening restores it',()=>{
    const y=70,z=0;
    const base=(x,h,k)=>h===y&&x===-3&&k===z?WATER:h<y||h===y&&(x< -3||x>2||k!==z)?STONE:AIR;
    const energy=[[0,y,z,4,0],[1,y,z,2,0],[2,y,z,3,0]],state={energy,lighthouse:{off:false,charge:[0,0]}};
    const world=fixture(base,[...energy.map(r=>[key(r),254]),['-2,70,0',STONE],['-1,70,0',WATER]]);
    const water=waterworks(world,state),grid=circuits(world,state,{tr:s=>s,say(){}});
    function power(advance=false){grid.settle(advance,0,water.flow);return grid.outputs.get('0,70,0')}
    assert.equal(power(),0,'adjacent still water cannot spin rotor');
    assert.ok(world.edit(-1,70,0,STONE));settle(water);assert.equal(power(),0);
    assert.ok(world.edit(-2,70,0,AIR));settle(water);assert.equal(power(),0,'solid block still separates current from rotor');
    assert.ok(world.edit(-1,70,0,AIR));settle(water);
    assert.equal(world.block(-1,70,0),WATER,'open canal carries natural water');
    assert.equal(power(true),4,'flow reaches turbine face');
    assert.equal(state.energy[1][4],3,'one lamp + three battery units');
    assert.equal(world.block(2,70,0),255);
    assert.ok(world.edit(-2,70,0,STONE));settle(water);
    assert.equal(world.block(-1,70,0),AIR,'dam drains downstream current');
    assert.equal(power(),0,'generation stops before another battery tick');
    assert.equal(state.energy[1][4],3,'zero-time settle does not consume charge');
    assert.ok(world.edit(-2,70,0,AIR));settle(water);
    assert.equal(power(),4,'opening upstream restores current and generation');
});

test('isolated falling stream reaches lower level and does not remain a source once upstream is removed',()=>{
    const world=fixture((x,y,z)=>y<67||y<=71&&(x!==0||z!==0)?STONE:AIR),state={},water=waterworks(world,state),b=bucket(water);
    assert.ok(b.pour([0,71,0]));settle(water);
    for(let y=67;y<=70;y++){assert.equal(world.block(0,y,0),WATER);assert.ok(water.flow.has(`0,${y},0`));}
    assert.equal(b.take([0,69,0]),false);
    assert.ok(b.take([0,71,0]));settle(water);
    for(let y=67;y<=71;y++)assert.equal(world.block(0,y,0),AIR);
    assert.ok(validWater(state.water,world.edits));
});

test('natural refill survives dormant neighbor and chunk reactivation, without overwriting solid structures',()=>{
    // Only the layer west of x=16 is natural source; source and target are in
    // different chunks. The target is carved, then source chunk loads later.
    const base=(x,y,z)=>y<70||y===70&&z!==0?STONE:y===70&&x===15&&z===0?WATER:AIR;
    const world=fixture(base,[['16,70,0',STONE]], [0]),state={},water=waterworks(world,state);
    assert.ok(world.edit(16,70,0,AIR));settle(water);
    assert.equal(world.block(16,70,0),AIR,'inactive chunk is not read as water');
    world.load(0);settle(water);
    assert.equal(world.block(16,70,0),WATER,'activation resumes pending source refill');
    assert.ok(world.edit(16,70,0,STONE));settle(water);
    world.unload(0);settle(water);world.load(0);settle(water);
    assert.equal(world.block(16,70,0),STONE,'streaming must not erase construction');
});

test('generator ignores distant flow and moving water from a dormant chunk; no battery charge on a no-time refresh',()=>{
    const energy=[[16,70,0,4,0],[17,70,0,2,0]],state={energy,lighthouse:{off:false,charge:[0,0]}};
    const world=fixture(()=>AIR,[...energy.map(r=>[key(r),254]),['15,70,0',WATER],['20,70,0',WATER]]);
    const grid=circuits(world,state,{tr:s=>s,say(){}}),out=()=>grid.outputs.get('16,70,0');
    grid.settle(true,0,new Set(['20,70,0']));assert.equal(out(),0,'distant current is not adjacent');
    const moving=new Set(['15,70,0']);
    grid.settle(false,0,moving);assert.equal(out(),4);assert.equal(state.energy[1][4],0);
    world.unload(0);
    grid.settle(true,0,moving);assert.equal(out(),0,'inactive chunk stale current must not generate');
    assert.equal(state.energy[1][4],0);
    world.load(0);grid.settle(true,0,moving);assert.equal(out(),4);assert.equal(state.energy[1][4],4);
});

test('pre-fix save containing a natural-water AIR edit heals when reopened without replacing unrelated edits',()=>{
    const base=generated();const cell=[64,SEA,10],construction=[65,SEA,10];
    assert.equal(base(...cell),WATER);assert.equal(base(...construction),WATER);
    const world=fixture(base,[[cell.join(','),AIR],[construction.join(','),STONE]]),state={water:{sources:[],flow:[]}};
    const water=waterworks(world,state);settle(water);
    assert.equal(world.block(...cell),WATER,'existing dry hole should heal in old saves');
    assert.equal(world.block(...construction),STONE,'user construction preserved');
    assert.ok(validWater(state.water,world.edits));
});

test('two sources separated by a waterfall do not turn unsupported current into an infinite source',()=>{
    const base=(x,y,z)=>y<67||y===70&&(x< -1||x>1||z!==0)||y<70&&y>=67&&(x!==0||z!==0)?STONE:AIR;
    const world=fixture(base),state={},water=waterworks(world,state),b=bucket(water);
    assert.ok(b.pour([-1,70,0]));settle(water);
    assert.ok(b.pour([1,70,0]));settle(water);
    assert.equal(world.block(0,70,0),WATER);
    assert.equal(world.block(0,69,0),WATER);
    assert.ok(water.flow.has('0,70,0'),'unsupported center must remain moving water');
    assert.equal(b.take([0,70,0]),false,'cannot bucket the waterfall itself');
    assert.ok(validWater(state.water,world.edits));
});

test('bounded migration reports pending work and eventually heals a natural hole after over 96 unrelated edits',()=>{
    const initial=[];
    for(let x=1000;x<1200;x++)initial.push([`${x},70,0`,AIR]);
    initial.push(['0,70,0',AIR]);
    const base=(x,y,z)=>y<70?STONE:y===70&&z===0&&[-1,0,1].includes(x)?WATER:AIR;
    const world=fixture(base,initial),state={},water=waterworks(world,state);
    assert.equal(water.pending,true);
    const before=world.revision;
    assert.equal(water.update(),false,'first bounded batch of dry edits creates no hydraulic work');
    assert.equal(world.revision,before,'no irrelevant edit-generated revision');
    assert.equal(water.pending,true,'scheduler must continue even without a new revision');
    settle(water);
    assert.equal(water.pending,false);
    assert.equal(world.block(0,70,0),WATER,'queued old hole is eventually processed');
    assert.ok(validWater(state.water,world.edits));
});

test('stable source touching rotor can drive it only while water actually exits another face; the source remains bucketable',()=>{
    const base=(x,y,z)=>y===70&&x===-1&&z===0?WATER:y<70||y===70&&(x< -3||x>1||z!==0)?STONE:AIR;
    const energy=[[0,70,0,4,0],[1,70,0,2,0]],state={energy,lighthouse:{off:false,charge:[0,0]}};
    const world=fixture(base,[...energy.map(r=>[key(r),254]),['-2,70,0',STONE]]);
    const water=waterworks(world,state),grid=circuits(world,state,{tr:s=>s,say(){}});
    settle(water);
    const power=()=>{grid.settle(false,0,water.current);return grid.outputs.get('0,70,0')};
    assert.equal(power(),0,'closed source touching rotor is still');
    assert.ok(world.edit(-2,70,0,AIR));settle(water);
    assert.equal(world.block(-2,70,0),WATER);
    assert.equal(water.flow.has('-1,70,0'),false,'source stays collectable');
    assert.ok(water.current.has('-1,70,0'),'confirmed outgoing flow wakes source current');
    assert.equal(power(),4,'actual outflow at source face drives rotor');
    assert.ok(world.edit(-2,70,0,STONE));settle(water);
    assert.equal(world.block(-1,70,0),WATER,'dam preserves source itself');
    assert.equal(water.current.has('-1,70,0'),false);
    assert.equal(power(),0,'source face is stagnant behind dam');
});

test('preserved orphan water in active chunk cannot power turbine when upstream source chunk unloads',()=>{
    const energy=[[17,70,0,4,0],[18,70,0,2,0]],state={energy,lighthouse:{off:false,charge:[0,0]}};
    const world=fixture(channel(14,18),energy.map(r=>[key(r),254]));
    const water=waterworks(world,state),grid=circuits(world,state,{tr:s=>s,say(){}}),b=bucket(water);
    assert.ok(b.pour([14,70,0]));settle(water);
    const power=()=>{grid.settle(false,0,water.current);return grid.outputs.get('17,70,0')};
    assert.equal(world.block(16,70,0),WATER);
    assert.equal(power(),4);
    world.unload(0);settle(water);
    assert.equal(world.block(16,70,0),WATER,'boundary flow visually held until source chunk returns');
    assert.ok(water.flow.has('16,70,0'),'held flow stays tracked for bucket and drainage semantics');
    assert.equal(water.current.has('16,70,0'),false);
    assert.equal(power(),0,'orphan held flow is not verified current, cannot generate');
    world.load(0);settle(water);
    assert.equal(power(),4,'upstream reload revalidates actual current');
});

test('actual bounded channel feeds undershot wheel from either direction, including a fresh save',()=>{
    const body=[0,70,0],k=key(body),base=channel(-4,4,69,1);
    const state={energy:[],lighthouse:{off:false,charge:[0,0]}},world=fixture(base);
    const water=waterworks(world,state),grid=circuits(world,state,{tr:s=>s,say(){}}),b=bucket(water);
    assert.ok(world.edit(...body,254));grid.placed(body);assert.ok(grid.configureDevice(body,4,0));
    function result(w=water,g=grid){
        settle(w);g.settle(false,0,w.current);
        return [g.outputs.get(k),g.hydraulicDirections.get(k)];
    }
    assert.ok(b.pour([-4,69,1]));
    assert.deepEqual(result(),[4,1]);
    assert.deepEqual(water.current.through('0,69,1'),[1,0,0]);
    assert.equal(water.current.through('-4,69,1'),null,'source itself is not through-flow');
    assert.equal(water.current.through('3,69,1'),null,'terminal reach has no outgoing flow');
    assert.ok(world.edit(0,69,1,STONE));
    assert.deepEqual(result(),[0,0]);
    assert.ok(world.edit(0,69,1,AIR));
    assert.deepEqual(result(),[4,1]);
    assert.ok(b.take([-4,69,1]));
    assert.deepEqual(result(),[0,0]);
    assert.ok(b.pour([4,69,1]));
    assert.deepEqual(result(),[4,-1]);
    assert.deepEqual(water.current.through('0,69,1'),[-1,0,0]);
    const reopened=JSON.parse(JSON.stringify(state)),world2=fixture(base,[...world.edits]);
    const water2=waterworks(world2,reopened),grid2=circuits(world2,reopened,{tr:s=>s,say(){}});
    assert.deepEqual(result(water2,grid2),[4,-1],'vectors are recomputed on load without changing save schema');
});
