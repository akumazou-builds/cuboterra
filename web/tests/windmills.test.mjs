import test from 'node:test';
import assert from 'node:assert/strict';
import {windmills,validWindmills,WINDMILL,cellAt} from '../src/windmills.js';
import {recipes,inventory,recipeNeedsBench,limit} from '../src/inventory.js';
import {generate,MIN_Y} from '../src/terrain.js';
import data from '../../assets/living/windmill.json' with {type:'json'};
import square from '../../assets/living/square.json' with {type:'json'};

test('a torre de vento é fabricada na bancada, uma unidade por receita',()=>{
    const inv=inventory();
    const [,n,ingredients]=recipes.find(r=>r[0]===WINDMILL);
    assert.deepEqual(ingredients,[[15,4],[256,4],[258,1]]);
    assert.equal(n,1);
    assert.ok(recipeNeedsBench(WINDMILL));
    assert.equal(limit(WINDMILL),8);
    for(const [id,count] of ingredients)inv.add(id,count);
    assert.ok(inv.exchange(ingredients,WINDMILL,1));
    assert.equal(inv.count(WINDMILL),1);
    assert.ok(!inv.exchange(ingredients,WINDMILL,1));
});

test('o moinho inteiro gira em quatro fachadas, reserva as pás e sai em uma peça',()=>{
    const edits=new Map();
    const world={block:(x,y,z)=>edits.get([x,y,z].join(','))??(y===64?1:0),
        editBatch(changes){for(const [x,y,z,id] of changes)edits.set([x,y,z].join(','),id);return true}};
    for(const [turn,dx,dz] of [[0,1,0],[1,0,-1],[2,-1,0],[3,0,1]]){
        const state={},row=[0,65,0,turn,1];
        let mills=windmills(world,state);
        const mount=(overlap)=>mills.mount([0,65,0],.5+3*dx,.5+3*dz,overlap);
        for(const obstruction of [[-1,14,0],[1,9,0],[0,-1,0]]){
            edits.set(cellAt(row,obstruction).join(','),obstruction[1]<0?0:3);
            assert.equal(mount(),false);
            assert.equal(edits.size,1);
            edits.clear();
        }
        assert.equal(mount(()=>true),false);
        assert.ok(!state.windmills);
        assert.ok(mount());
        assert.deepEqual(state.windmills,[row]);
        assert.equal(edits.size,602);
        assert.ok(validWindmills(state.windmills,edits));
        assert.ok(!validWindmills([row,row],edits));
        assert.ok(!validWindmills([[0,65,0,9,1]],edits));
        assert.ok(!validWindmills([[4,65,0,1,1]],edits));
        mills=windmills(world,state);
        const bench=cellAt(row,[-6,1,-2]);
        assert.equal(world.block(...bench),25);
        assert.deepEqual(mills.origin(bench.join(',')),[0,65,0]);
        assert.ok(mills.reserved(cellAt(row,[1,9,0])));
        assert.equal(mount(),false);
        assert.ok(mills.remove(bench.join(',')));
        assert.deepEqual(state.windmills,[]);
        assert.ok([...edits.values()].every(v=>v===0));
        assert.ok(!mills.reserved(cellAt(row,[1,9,0])));
        edits.clear();
    }
    assert.ok(validWindmills([[0,65,0,1]],new Map([['0,65,0',25]])));
});

test('Moinho das Flores tem bancada e preserva a casa vizinha inteira',()=>{
    const original=new Map(),chunks=new Map();
    for(const [x,y,z,X,Y,Z,v] of square){
        for(let i=Math.max(x,-7);i<=Math.min(X,1);i++)for(let j=Math.max(y,65);j<=Y;j++)
            for(let k=Math.max(28,z);k<=Math.min(36,Z);k++)original.set([i,j,k].join(','),v);
    }
    function block(x,y,z){
        const key=(x>>4)+','+(z>>4);
        if(!chunks.has(key))chunks.set(key,generate(x>>4,z>>4,121126,32));
        return chunks.get(key).blocks[(y-MIN_Y)*256+(x&15)+(z&15)*16];
    }
    assert.equal(block(-15,65,23),25);
    assert.equal(data.full.blocks.length,602);
    for(const [x,y,z,id] of data.full.blocks)assert.equal(block(x-9,y+64,z+25),id,[x,y,z].join(','));
    assert.ok(original.size>160);
    for(const [key,id] of original)if(id)assert.equal(block(...key.split(',').map(Number)),id,key);
});
