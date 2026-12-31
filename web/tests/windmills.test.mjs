import test from 'node:test';
import assert from 'node:assert/strict';
import {windmills,validWindmills,WINDMILL,cellAt} from '../src/windmills.js';
import {recipes,inventory,recipeNeedsBench,limit} from '../src/inventory.js';
import {generate,MIN_Y} from '../src/terrain.js';
import data from '../../assets/living/windmill.json' with {type:'json'};
import square from '../../assets/living/square.json' with {type:'json'};

test('a bancada fabrica só uma pá por receita',()=>{
    const inv=inventory();
    const [,n,ingredients]=recipes.find(r=>r[0]===WINDMILL);
    assert.deepEqual(ingredients,[[15,3],[256,1],[260,1]]);
    assert.equal(n,1);
    assert.ok(recipeNeedsBench(WINDMILL));
    assert.equal(limit(WINDMILL),8);
    for(const [id,count] of ingredients)inv.add(id,count);
    assert.ok(inv.exchange(ingredients,WINDMILL,1));
    assert.equal(inv.count(WINDMILL),1);
    assert.ok(!inv.exchange(ingredients,WINDMILL,1));
});

test('quatro cliques no mesmo apoio, quatro fachadas, sem alterar a construção',()=>{
    for(const [turn,dx,dz] of [[0,1,0],[1,0,-1],[2,-1,0],[3,0,1]]){
        const edits=new Map([['0,77,0',64]]),state={};
        const world={block:(x,y,z)=>edits.get([x,y,z].join(','))??0};
        const at=[0,77,0],face=[dx,77,dz],k=at.join(',');
        let rotor;
        const model=parts=>rotor={size:parts.length,rotation:{},removeFromParent(){},dispose(){}};
        let mills=windmills(world,state,model);
        edits.set([dx,79,dz].join(','),3);
        assert.equal(mills.mount(at,face),false);
        edits.delete([dx,79,dz].join(','));
        assert.equal(mills.mount(at,[0,78,0]),false);
        for(let n=1;n<=4;n++){
            assert.ok(mills.mount(at,face));
            assert.equal(mills.mount(at,[-dx,77,-dz]),false);
            assert.deepEqual(state.windmills,[[0,77,0,turn,2,n,n]]);
            assert.equal(edits.size,1);
            assert.ok(validWindmills(state.windmills,edits));
            assert.equal(validWindmills([...state.windmills,...state.windmills],edits),false);
            mills=windmills(world,JSON.parse(JSON.stringify(state)),model);
            mills.refresh({x:1,z:1,y:76});
            assert.equal(rotor.size,n*8+2);
            const start=rotor.rotation.x;
            mills.tick(1);
            assert.equal(start!==rotor.rotation.x,n===4);
            assert.ok(mills.reserved(face));
            if(n<4)mills=windmills(world,state,model);
        }
        assert.equal(mills.mount(at,face),false);
        for(let n=4;n>0;n--){
            assert.equal(mills.refund(k),n);
            assert.ok(mills.detach(k));
        }
        assert.ok(!mills.reserved(face));
        assert.equal(world.block(...at),64);
        assert.ok(mills.mount(at,face,true));
        assert.equal(mills.refund(k),0);
    }
    assert.ok(validWindmills([[0,65,0,1]],new Map([['0,65,0',25]])));
    assert.ok(!validWindmills([[0,65,0,1,2,5,5]],new Map()));
    const row=[0,65,0,1,1],old=new Map(data.full.blocks.map(b=>[cellAt(row,b).join(','),b[3]]));
    assert.ok(validWindmills([row],old));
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
