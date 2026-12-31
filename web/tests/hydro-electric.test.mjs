import test from 'node:test';
import assert from 'node:assert/strict';
import {circuits,hydraulicIntakes,key} from '../src/energy.js';
import {energyModels} from '../src/energy-models.js';

function setup(){
    const hydro=[15,70,0,4,0],battery=[14,70,0,2,4],lamp=[13,70,0,3,0];
    const state={lighthouse:{off:false,charge:[0,0]},energy:[hydro,battery,lamp]};
    const edits=new Map(state.energy.map(row=>[key(row),254]));
    const inactive=new Set();
    const world={edits,chunkAt:x=>inactive.has(x>>4)?null:{blocks:true},
        block:(x,y,z)=>edits.get(key([x,y,z]))??0,
        editBatch(changes){for(const row of changes)edits.set(key(row),row[3]);return true}};
    const grid=circuits(world,state,{tr:s=>s,say(){}});
    return {world,state,grid,inactive,hydro,battery,lamp};
}

test('hidrelétrica usa somente corrente real na face ativa; a tomada muda mesmo com saldo igual',()=>{
    const {world,grid,inactive,hydro,battery}=setup(),k=key(hydro);
    const wetEast='16,70,0',wetSouth='15,70,1';
    const flow=new Set(['17,70,0']);
    world.edits.set(wetEast,23);world.edits.set(wetSouth,23);world.edits.set('17,70,0',23);
    grid.settle(false,0,flow);
    assert.equal(grid.outputs.get(k),0,'água parada ou distante não fornece energia');
    assert.equal(grid.waterChanged(flow),false);
    flow.add(wetEast);
    inactive.add(1); // Cache de água pode sobreviver ao descarregamento de um chunk.
    assert.equal(hydraulicIntakes(world,...hydro.slice(0,3),flow),0);
    assert.equal(grid.waterChanged(flow),false);
    inactive.clear();
    assert.equal(grid.waterChanged(flow),true);
    assert.equal(grid.dirty,true);
    grid.settle(false,0,flow);
    assert.equal(grid.outputs.get(k),4);
    assert.equal(grid.intakes.get(k),2);
    assert.equal(battery[4],4,'recalcular uma tomada não avança o relógio de energia');
    assert.equal(grid.waterChanged(flow),false);
    flow.delete(wetEast);flow.add(wetSouth);
    assert.equal(grid.waterChanged(flow),true,'nova direção precisa girar a carcaça');
    grid.settle(false,0,flow);
    assert.equal(grid.outputs.get(k),4);
    assert.equal(grid.intakes.get(k),1);
    world.edits.set(wetSouth,1); // Mesmo uma corrente velha não pode atravessar a barragem.
    assert.equal(grid.waterChanged(flow),true);
    grid.settle(false,0,flow);
    assert.equal(grid.outputs.get(k),0);
    assert.equal(battery[4],4);
});

test('roda voltada para a face molhada, não a primeira face de ar',()=>{
    const {world,grid,hydro}=setup(),created=[];
    function model(parts,x,y,z){
        const view={x,y,z,rotation:{y:0},removeFromParent(){},dispose(){this.disposed=true},rotateX(){}};
        created.push(view);
        return view;
    }
    const look=energyModels(model,world,grid);
    world.edits.set('16,70,0',23);
    world.edits.set('15,70,1',23);
    const flow=new Set(['16,70,0']);
    grid.settle(false,0,flow);look.sync();
    const east=created.find(v=>v.x>hydro[0]+1&&v.y===70.5&&v.z===.5&&!v.disposed);
    assert.ok(east,'a roda está a leste, de frente para a corrente, apesar do sul livre');
    flow.clear();flow.add('15,70,1');
    assert.equal(grid.waterChanged(flow),true);
    grid.settle(false,0,flow);look.sync();
    assert.equal(east.disposed,true);
    assert.ok(created.some(v=>v.x===15.5&&v.y===70.5&&v.z>1&&!v.disposed));
});
