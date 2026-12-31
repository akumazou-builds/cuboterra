import test from 'node:test';
import assert from 'node:assert/strict';
import {generate,MIN_Y} from '../src/terrain.js';
import {supply} from '../src/lighthouse.js';
import {wireSurface} from '../src/wire-surface.js';
import plan from '../../assets/living/lighthouse.json' with {type:'json'};

test('o farol usa o terreno e consome energia da rede física nas duas escalas',()=>{
    for(const size of [32,64]){
        const chunk=generate(4,2,121126,size);
        const index=(x,y,z)=>(y-MIN_Y)*256+(z&15)*16+(x&15);
        const world={block:(x,y,z)=>chunk.blocks[index(x,y,z)],
            editBatch:changes=>{for(const [x,y,z,id] of changes)chunk.blocks[index(x,y,z)]=id}};
        const state={lighthouse:{off:false,charge:[0,0]}};
        for(const row of plan.nodes)assert.equal(world.block(...row),254);
        assert.ok(supply(world,state,true));
        assert.equal(world.block(...plan.base),255);
        assert.deepEqual(state.lighthouse.charge,[3,0]);
        state.lighthouse.off=true;
        assert.ok(!supply(world,state,false));
        assert.equal(world.block(...plan.base),254);
        state.lighthouse.off=false;
        world.editBatch([[71,65,33,3],[72,65,33,3]]);
        assert.ok(supply(world,state,true));
        assert.deepEqual(state.lighthouse.charge,[0,0]);
        assert.ok(!supply(world,state,true));
        world.editBatch([[71,65,33,0],[78,73,33,0]]);
        assert.ok(!supply(world,state,true));
        assert.equal(world.block(...plan.base),255);
        world.editBatch([[78,73,33,254]]);
        assert.ok(supply(world,state,true));
    }
});

test('fios de cobre seguem o suporte sem alterar a simulação, os aparelhos ou as paredes editadas',()=>{
    const chunk=generate(4,2,121126,32);
    const index=(x,y,z)=>(y-MIN_Y)*256+(z&15)*16+(x&15);
    const view=wireSurface(chunk,4,2);
    assert.equal(wireSurface(chunk,3,2),chunk);
    assert.equal(plan.wires.length,plan.nodes.filter(r=>!r[3]).length);
    for(const [x,y,z,wall,wire] of plan.wires){
        assert.ok(wire.length>0);
        assert.equal(view.blocks[index(x,y,z)],wall);
        assert.equal(chunk.blocks[index(x,y,z)],254);
        assert.ok(plan.nodes.some(([a,b,c,role])=>a===x&&b===y&&c===z&&role===0));
        assert.ok(wire.every(part=>Math.min(...part.slice(3,6))<.2));
    }
    for(const [x,y,z,role] of plan.nodes)if(role!==0)assert.equal(view.blocks[index(x,y,z)],254);
    const k=index(78,78,33);
    assert.equal(view.blocks[k],66);
    for(const id of [0,15,62,255]){
        chunk.blocks[k]=id;
        assert.equal(wireSurface(chunk,4,2).blocks[k],id);
    }
});
