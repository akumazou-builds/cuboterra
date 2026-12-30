import test from 'node:test';
import assert from 'node:assert/strict';
import {windmills,validWindmills,WINDMILL} from '../src/windmills.js';
import {recipes,inventory,recipeNeedsBench,limit} from '../src/inventory.js';
import {generate,MIN_Y} from '../src/terrain.js';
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

test('o moinho respeita obstáculos, mantém o rumo e sai com a base',()=>{
    const edits=new Map([['1,67,0',3]]);
    const world={block:(x,y,z)=>edits.get([x,y,z].join(','))??(y===64?1:0),
        edit(x,y,z,id){edits.set([x,y,z].join(','),id);return true}};
    const state={};
    let mills=windmills(world,state);
    assert.equal(mills.mount([0,65,0],3,0),false);
    assert.ok(!state.windmills);
    edits.clear();
    assert.ok(mills.mount([0,65,0],3,.5));
    assert.deepEqual(state.windmills,[[0,65,0,0]]);
    assert.ok(validWindmills(state.windmills,edits));
    assert.ok(!validWindmills([[0,65,0,1],[0,65,0,2]],edits));
    assert.ok(!validWindmills([[0,65,0,9]],edits));
    assert.ok(!validWindmills([[4,65,0,1]],edits));
    mills=windmills(world,state);
    assert.ok(mills.has('0,65,0'));
    assert.ok(mills.reserved([1,66,0]));
    assert.equal(mills.mount([1,65,0],5,0),false);
    mills.remove('0,65,0');
    assert.deepEqual(state.windmills,[]);
    assert.ok(!mills.reserved([1,66,0]));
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
    assert.ok(original.size>160);
    for(const [key,id] of original)if(id)assert.equal(block(...key.split(',').map(Number)),id,key);
});
