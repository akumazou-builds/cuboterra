import test from 'node:test';
import assert from 'node:assert/strict';
import {circuits,key} from '../src/energy.js';
import {extras,recipes,stack,validItem} from '../src/inventory.js';
import {validate} from '../src/saves.js';

const WIND=[15,64,4],LIGHT=[15,64,3],HYDRO=[5,64,10],WATER_LIGHT=[5,64,9],LEGACY=[2,64,2];
const clean=()=>({seed:121126,version:1,slots:Array(41).fill(null),selected:0,creative:false,
    pose:[0,65,0,2,-.1],hp:20,food:20,hour:9,boxes:{},enemies:[],edits:[],free:[],
    villagers:Array(3).fill([0,65,0]),stalls:Array(3).fill({trades:0,line:0,stock:Array(5).fill(1)}),
    lighthouse:{off:false,charge:[0,0]},energy:[]});
function fixture(state=clean()){
    const edits=new Map(state.edits);
    const inactive=new Set();
    const world={edits,chunkAt:(x,z)=>inactive.has((x>>4)+','+(z>>4))?null:{blocks:true},
        block:(x,y,z)=>edits.get(key([x,y,z]))??0,
        editBatch(changes){for(const row of changes)edits.set(key(row),row[3]);return true}};
    const grid=circuits(world,state,{tr:s=>s,say(){}});
    const flow=new Set(),directions=new Map();
    flow.through=k=>flow.has(k)?directions.get(k)??null:null;
    const put=(pos,id)=>edits.set(key(pos),id);
    const out=pos=>grid.outputs.get(key(pos));
    const mount=(pos,role,face=0)=>{put(pos,254);grid.placed(pos);assert.equal(grid.configureDevice(pos,role,face),true)};
    const settle=(wind=3)=>grid.settle(false,wind,flow);
    return {world,state,grid,inactive,flow,directions,put,out,mount,settle};
}

test('dedicated energy parts are distinct registered valid craft outputs; wire recipe unchanged',()=>{
    for(const id of [440,439,442,443]){
        assert.ok(extras[id],'registered part '+id);
        assert.ok(validItem(stack(id)));
        const recipe=recipes.find(row=>row[0]===id);
        assert.ok(recipe&&recipe[1]>=1&&recipe[2].length,'craftable part '+id);
    }
    assert.deepEqual(recipes.find(row=>row[0]===439),[439,1,[[15,3],[256,1],[260,1]]]);
    assert.deepEqual(recipes.find(row=>row[0]===254),[254,2,[[260,1],[20,1],[258,1]]]);
});

test('wind assembly, strict 7x7 front clearance, sky/wind and chunk boundaries',()=>{
    const {grid,world,inactive,put,out,mount,settle}=fixture();
    mount(WIND,1);mount(LIGHT,3);
    settle();
    assert.equal(out(WIND),0);assert.equal(world.block(...LIGHT),254);
    for(let blade=1;blade<=3;blade++){
        assert.equal(grid.installBlade(WIND,blade===2),true);
        settle();
        assert.equal(out(WIND),blade===3?3:0);
        assert.equal(world.block(...LIGHT),blade===3?255:254);
    }
    assert.equal(grid.installBlade(WIND),false);
    assert.equal(grid.devices.get(key(WIND))[5],3);
    assert.equal(grid.devices.get(key(WIND))[6],2);
    assert.equal(grid.detachBlade(WIND),0);
    settle();assert.equal(out(WIND),0);
    assert.equal(grid.installBlade(WIND,true),true);
    settle();assert.equal(out(WIND),3);
    for(let x=-3;x<=3;x++)for(let y=-3;y<=3;y++){
        const cell=[WIND[0]+x,WIND[1]+y,WIND[2]+1];
        assert.equal(world.block(...cell),0,'one physical block');
        put(cell,1);settle();assert.equal(out(WIND),0,'obstruction '+cell);
        put(cell,0);settle();assert.equal(out(WIND),3,'restored '+cell);
    }
    inactive.add('1,0');settle();assert.equal(out(WIND),0,'unloaded neighbor blocks rotor');
    inactive.clear();settle();assert.equal(out(WIND),3);
    put([15,68,4],1);settle();assert.equal(out(WIND),0,'roof cuts wind');
    put([15,68,4],0);settle(0);assert.equal(out(WIND),0,'calm weather');
    settle(5);assert.equal(out(WIND),5,'wind resumes');
});

test('hydro wheel needs moving water inside 3x3, cannot use distant or obstructed water',()=>{
    const {grid,world,flow,directions,put,out,mount,settle}=fixture();
    mount(HYDRO,4);mount(WATER_LIGHT,3);
    const intake=[5,63,11],corner=[6,65,11],distant=[5,63,12];
    settle();assert.equal(out(HYDRO),0);
    put(intake,23);settle();assert.equal(out(HYDRO),0,'water alone insufficient');
    put(distant,23);flow.add(key(distant));settle();assert.equal(out(HYDRO),0,'distant flow insufficient');
    flow.add(key(intake));directions.set(key(intake),[0,0,1]);settle();assert.equal(out(HYDRO),0,'axial flow lacks torque');
    directions.set(key(intake),[0,-1,0]);settle();assert.equal(out(HYDRO),0,'vertical fall lacks undershot torque');
    directions.set(key(intake),[1,0,0]);settle();assert.equal(out(HYDRO),4);assert.equal(world.block(...WATER_LIGHT),255);
    assert.equal(grid.hydraulicDirections.get(key(HYDRO)),1);
    directions.set(key(intake),[-1,0,0]);settle();assert.equal(grid.hydraulicDirections.get(key(HYDRO)),-1);assert.equal(out(HYDRO),4);
    directions.set(key(intake),[1,0,0]);
    put(corner,1);settle();assert.equal(out(HYDRO),0,'corner obstruction');
    put(corner,0);settle();assert.equal(out(HYDRO),4);
    flow.delete(key(intake));settle();assert.equal(out(HYDRO),0,'stagnant flow');
    flow.add(key(intake));put(intake,1);settle();assert.equal(out(HYDRO),0,'stale flow cache behind dam');
    put(intake,0);put(distant,0);flow.clear();settle();assert.equal(out(HYDRO),0,'dry wheel');
    const crest=[5,65,11];put(crest,23);flow.add(key(crest));directions.set(key(crest),[1,0,0]);
    settle();assert.equal(out(HYDRO),0,'upper through-current cannot drive an undershot wheel');
});

test('strict module roles, paid counts, save roundtrip and legacy compatibility',()=>{
    const {grid,state,world,put,out,mount,settle}=fixture();
    mount(WIND,1);mount(HYDRO,4);mount(LIGHT,3);
    for(const creative of [false,true,false])assert.ok(grid.installBlade(WIND,creative));
    assert.equal(grid.installBlade(HYDRO),false,'hydro rejects wind blades');
    const wire=[1,64,1];mount(wire,0);
    assert.ok(grid.cycle(wire));assert.equal(grid.devices.get(key(wire))[3],2);
    assert.ok(grid.cycle(wire));assert.equal(grid.devices.get(key(wire))[3],0);
    grid.cycle(WIND);assert.equal(grid.devices.get(key(WIND))[3],1,'wind is not a mode of a generic wire');
    put(LEGACY,254);grid.placed(LEGACY);assert.ok(grid.cycle(LEGACY));
    settle();assert.equal(out(LEGACY),3,'old rows preserve complete generators');
    state.edits=[...world.edits];state.slots[0]=stack(439,3);
    const restored=validate(JSON.parse(JSON.stringify(state)));
    const reopened=fixture(restored);
    reopened.settle(3);
    assert.deepEqual(reopened.grid.devices.get(key(WIND)),[...WIND,1,0,3,2]);
    assert.equal(reopened.out(WIND),3);assert.equal(reopened.out(LEGACY),3);
    assert.deepEqual([0,1,2,3].map(()=>reopened.grid.detachBlade(WIND)),[0,1,1,-1]);
    assert.equal(reopened.grid.devices.get(key(WIND))[5],0);
    const invalid=JSON.parse(JSON.stringify(state));
    invalid.electricDevices.find(row=>key(row)===key(WIND))[6]=4;
    assert.throws(()=>validate(invalid),'invalid paid count rejected');
    const removed=reopened.grid.removed(WIND);
    assert.deepEqual(removed,[...WIND,1,0,0,0]);
    assert.equal(reopened.grid.devices.has(key(WIND)),false);
});

test('rotor refresh reacts to dependency edits and chunk transitions, not unrelated edits',()=>{
    const state=clean(),edits=new Map(),inactive=new Set(),onEdits=[],onChunks=[];
    let reads=0;
    const world={edits,revision:0,
        chunkAt:(x,z)=>inactive.has((x>>4)+','+(z>>4))?null:{blocks:true},
        block:(x,y,z)=>{reads++;return edits.get(key([x,y,z]))??0},
        onEdit:fn=>onEdits.push(fn),onChunk:fn=>onChunks.push(fn),
        editBatch(changes){
            for(const row of changes)edits.set(key(row),row[3]);
            this.revision++;
            for(const fn of onEdits)fn(changes);
            return true;
        }};
    const grid=circuits(world,state,{tr:s=>s,say(){}});
    const set=(p,id)=>world.editBatch([[...p,id]]);
    const flow=new Set();
    set(WIND,254);grid.placed(WIND);assert.ok(grid.configureDevice(WIND,1,0));
    for(let i=0;i<3;i++)assert.ok(grid.installBlade(WIND));
    grid.settle(false,3,flow);
    assert.equal(grid.outputs.get(key(WIND)),3);
    assert.equal(grid.dirty,false);
    set([99,64,99],1);reads=0;
    assert.equal(grid.waterChanged(flow),false);
    assert.equal(grid.dirty,false);
    assert.equal(reads,0,'unrelated edit does not read rotor area or sky');
    set([18,67,5],1);
    assert.equal(grid.waterChanged(flow),true);
    grid.settle(false,3,flow);assert.equal(grid.outputs.get(key(WIND)),0);
    set([18,67,5],0);
    assert.equal(grid.waterChanged(flow),true);
    grid.settle(false,3,flow);assert.equal(grid.outputs.get(key(WIND)),3);
    inactive.add('1,0');world.revision++;
    assert.equal(grid.waterChanged(flow),true);
    grid.settle(false,3,flow);assert.equal(grid.outputs.get(key(WIND)),0);
    inactive.clear();world.revision++;for(const fn of onChunks)fn(1,0);
    assert.equal(grid.waterChanged(flow),true);
    grid.settle(false,3,flow);assert.equal(grid.outputs.get(key(WIND)),3);
});

test('obstruction can predate body and blade assembly, only rotation/power are blocked',()=>{
    const {grid,put,out,mount,settle}=fixture();
    const obstruction=[WIND[0]+3,WIND[1]+3,WIND[2]+1];
    put(obstruction,1);
    mount(WIND,1);
    for(let i=0;i<3;i++)assert.ok(grid.installBlade(WIND));
    settle();assert.equal(grid.devices.get(key(WIND))[5],3);
    assert.equal(out(WIND),0);
    put(obstruction,0);settle();assert.equal(out(WIND),3);
    put(obstruction,1);settle();assert.equal(out(WIND),0);
});

test('isolated hydro wheel reports moving water independent of demand or charge',()=>{
    const {grid,flow,directions,put,out,mount,settle}=fixture();
    mount(HYDRO,4,1);
    const flowCell=[HYDRO[0]+1,HYDRO[1]-1,HYDRO[2]];
    const wrongFace=[HYDRO[0],HYDRO[1]-1,HYDRO[2]+1];
    put(wrongFace,23);flow.add(key(wrongFace));
    settle();
    assert.equal(out(HYDRO),0,'flow behind a different face does not touch wheel');
    put(flowCell,23);flow.add(key(flowCell));directions.set(key(flowCell),[0,0,1]);
    settle();
    assert.equal(out(HYDRO),4);
    assert.equal(grid.statuses.get(key(HYDRO)).demand,0);
    assert.equal(grid.statuses.get(key(HYDRO)).reserve,0);
    assert.equal(grid.intakes.get(key(HYDRO)),1<<1,'current touches the oriented wheel');
    flow.delete(key(flowCell));settle();
    assert.equal(out(HYDRO),0,'still water stops the unloaded wheel');
});
