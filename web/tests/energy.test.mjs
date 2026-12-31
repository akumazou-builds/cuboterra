import test from 'node:test';
import assert from 'node:assert/strict';
import {circuits,supply,key,validEnergy} from '../src/energy.js';
import {waterworks,validWater} from '../src/waterworks.js';
import {windAt} from '../src/weather.js';
import {limit,recipes,recipeNeedsBench} from '../src/inventory.js';
import plan from '../../assets/living/lighthouse.json' with {type:'json'};

function setup(energy){
    const state={lighthouse:{off:false,charge:[0,0]},energy};
    const edits=new Map(energy.map(row=>[key(row),254]));
    const inactive=new Set();
    const world={edits,revision:0,chunkAt:x=>inactive.has(x>>4)?null:{blocks:true},
        block:(x,y,z)=>edits.get([x,y,z].join(','))??(y<70&&z<10?1:0),
        edit(...row){return this.editBatch([row])},
        editBatch(changes){for(const row of changes)edits.set(key(row),row[3]);this.revision++;return true}};
    return {world,state,inactive,grid:circuits(world,state,{tr:s=>s,say(){}})};
}

test('vento, consumo prioritário, descarga exata e chave de cobre na divisa de chunks',()=>{
    const {state,grid,world}=setup([[17,70,0,3,0],[16,70,0,2,0],[15,70,0,0,0],[14,70,0,1,0]]);
    const lamp=()=>world.block(17,70,0);
    for(let i=1;i<=6;i++){
        grid.settle(true,3);
        assert.equal(state.energy[1][4],2*i);
        assert.equal(lamp(),255);
    }
    assert.ok(grid.toggle([15,70,0]));
    assert.ok(validEnergy(JSON.parse(JSON.stringify(state.energy)),world.edits));
    for(let i=1;i<=12;i++){
        grid.settle(true,3);
        assert.equal(state.energy[1][4],12-i);
        assert.equal(lamp(),255);
    }
    grid.settle(true,3);
    assert.equal(lamp(),254);
    grid.toggle([15,70,0]);
    world.edit(14,75,0,1);
    grid.settle(true,3);
    assert.equal(lamp(),254);
    world.edit(14,75,0,0);
    grid.settle(false,3);
    assert.equal(lamp(),255);
    assert.equal(state.energy[1][4],0);
    assert.equal(windAt(14,0,0),3);
    assert.equal(windAt(14,0,128),3);
});

test('a fonte não gera, água corrente aciona a roda e uma barragem ou o balde seca o canal',()=>{
    const {world,state,grid}=setup([[0,70,0,4,0],[1,70,0,2,0],[2,70,0,3,0]]);
    for(const z of [-1,1])for(let x=-3;x<0;x++)world.edit(x,70,z,1);
    world.edit(-3,70,0,1);
    const water=waterworks(world,state),bucket={id:373};
    const pour=x=>water.bucket(bucket,{previous:[x,70,0]},()=>false);
    const take=x=>water.bucket(bucket,{cells:[x,70,0],id:23},()=>false);
    const power=()=>{grid.settle(true,0,water.flow);return grid.outputs.get('0,70,0')};
    assert.ok(pour(-1));
    assert.equal(power(),0);
    assert.ok(take(-1));
    assert.ok(pour(-2));
    assert.ok(validWater(state.water,world.edits));
    assert.equal(power(),4);
    assert.equal(state.energy[1][4],3);
    assert.equal(world.block(2,70,0),255);
    assert.ok(!take(-1));
    world.edit(-1,70,0,1);
    water.update();
    assert.equal(power(),0);
    assert.equal(state.energy[1][4],2);
    world.edit(-1,70,0,0);
    water.update();
    assert.equal(power(),4);
    assert.ok(take(-2));
    assert.equal(world.block(-1,70,0),0);
    assert.equal(power(),0);
    assert.equal(bucket.id,373);
    assert.ok(recipeNeedsBench(372)&&recipes.some(([id])=>id===372)&&limit(373)===1);
});

test('não há ganho fora da área ativa, módulos quebrados perdem a carga, saves inválidos são rejeitados',()=>{
    const {state,grid,world,inactive}=setup([[0,70,0,2,9],[1,70,0,1,0]]);
    inactive.add(0);
    grid.settle(true,5);
    assert.equal(state.energy[0][4],9);
    inactive.clear();
    for(const row of [[0,70,0,2,13],[0,70,0,4,2],[0,70,0,0,0,2],[0,70,0,2,9,1],[3,70,0,2,9]]){
        assert.ok(!validEnergy([row],world.edits));
    }
    assert.ok(!validEnergy([...state.energy,state.energy[0]],world.edits));
    assert.ok(!validWater({sources:[],flow:['0,70,0']},world.edits));
    grid.removed([0,70,0]);
    grid.placed([0,70,0]);
    assert.deepEqual(state.energy.at(-1),[0,70,0,0,0]);
});

test('um ramal do jogador pode alimentar o farol sem duplicar as baterias da torre',()=>{
    const {state,world}=setup([[70,63,33,1,0]]);
    for(const row of plan.nodes)world.edit(...row.slice(0,3),254);
    const localWind=x=>x===70?5:0;
    assert.ok(supply(world,state,true,localWind));
    assert.deepEqual(state.lighthouse.charge,[2,0]);
    state.lighthouse.off=true;
    assert.ok(!supply(world,state,true,localWind));
    const before=state.lighthouse.charge.slice();
    supply({...world,chunkAt:()=>null},state,true,localWind);
    assert.deepEqual(state.lighthouse.charge,before);
});
