import assert from 'node:assert/strict';
import test from 'node:test';
import {generate,MIN_Y} from '../src/terrain.js';
import {solid} from '../src/blocks.js';
import {inventory} from '../src/inventory.js';
import {locations} from '../src/player.js';
import {claim,visits} from '../src/trail.js';
import {watchCount} from '../src/cove.js';
import cove from '../../assets/living/cove.json' with {type:'json'};
import trail from '../../assets/living/trail.json' with {type:'json'};

test('visitas em qualquer ordem, inclusive após recarregar, sem crédito na praça',()=>{
    let state={lanterns:visits(0,locations.vila)};
    assert.equal(state.lanterns,0);
    const inv=inventory();
    assert.equal(claim(state,locations.vila,inv),false);
    for(const [name,mask] of [['jardim',4],['moinho',5],['moinho',5],['farol',7]]){
        state.lanterns=visits(state.lanterns,locations[name]);
        state=JSON.parse(JSON.stringify(state));
        assert.equal(state.lanterns,mask);
    }
    assert.equal(claim(state,locations.farol,inv),false);
    assert.equal(claim(state,locations.vila,inv),true);
    assert.equal(claim(state,locations.vila,inv),false);
    assert.equal(inv.count(258),12);
});

test('a entrega não consome progresso nem adiciona parte dos lingotes sem espaço',()=>{
    const state={lanterns:7},inv=inventory();
    for(let i=0;i<36;i++) inv.slots[i]={id:3,n:64};
    inv.slots[10]={id:258,n:62};
    const before=JSON.stringify(inv.slots);
    assert.equal(claim(state,locations.vila,inv),false);
    assert.equal(JSON.stringify(inv.slots),before);
    assert.equal(state.lanterns,7);
    inv.slots[11]=null;
    assert.equal(claim(state,locations.vila,inv),true);
    assert.equal(inv.count(258),74);
});

test('ponte, jardim e moinho são acessíveis a pé, com cristais sobre cobre',()=>{
    const chunks=new Map();
    function block(x,y,z){
        const cx=x>>4,cz=z>>4,k=cx+','+cz;
        if(!chunks.has(k))chunks.set(k,generate(cx,cz,121126));
        return chunks.get(k).blocks[(y-MIN_Y)*256+(x&15)+(z&15)*16];
    }
    function step(x,y,z){
        assert.ok(solid(block(x,y,z))&&!solid(block(x,y+1,z))&&!solid(block(x,y+2,z)),[x,y,z].join());
    }
    for(let x=-12;x<=8;x++)step(x,64,25);
    for(let z=-10;z>=-20;z--)step(-47,31,z);
    let y=64;
    for(let x=24;x<=76;x++){
        const next=[y,y-1,y+1].find(h=>solid(block(x,h,34))&&!solid(block(x,h+1,34)));
        assert.notEqual(next,undefined,'ponte '+x);
        step(x,next,34);
        y=next;
    }
    for(const [x,y,z] of trail.crystals){
        assert.equal(block(x,y,z),12);
        assert.equal(block(x,y+1,z),0);
    }
    assert.equal(block(...trail.hub),64);
    for(let i=0;i<10;i++){
        // Visada da câmera até o eixo das pás, livre da copa da cerejeira.
        assert.equal(block(3-i,Math.floor(66.62+.65*i),25),0);
    }
});

test('o píer desce da ponte sem barreiras e os cascos nadam sobre água',()=>{
    const chunks=[generate(3,0),generate(3,1)];
    const cell=(x,y,z)=>chunks[z>>4].blocks[(y-MIN_Y)*256+(x&15)+(z&15)*16];
    for(let z=31;z>=20;z--){
        const y=z===31?61:57+Math.max(0,Math.floor((z-23)/2));
        for(let x=54;x<=56;x++){
            assert.ok(solid(cell(x,y,z)));
            assert.equal(cell(x,y+1,z),0);
            assert.equal(cell(x,y+2,z),0);
        }
    }
    for(const [,cx,cz] of cove.turtles){
        for(let k=0;k<32;k++){
            const x=Math.floor(cx+.94*Math.cos(k*.2)),z=Math.floor(cz+1.16*Math.sin(k*.2));
            assert.equal(cell(x,56,z),23);
            assert.equal(cell(x,57,z),0);
        }
    }
    assert.deepEqual([0,1,2,3,4,5,6,7,15].map(watchCount),[0,1,1,2,1,2,2,3,3]);
});
