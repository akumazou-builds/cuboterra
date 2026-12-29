import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import {createPlayer} from '../src/player.js';
import {stack,inventory,validItem,miningTime,yieldCount} from '../src/inventory.js';

test('Encantar pela mochila preserva a pilha, o custo e os limites por ferramenta',()=>{
    const inv=inventory();
    inv.slots[0]=stack(269);
    inv.add(260,15);
    const base=miningTime(inv.slots[0],3);
    const wrong=miningTime(inv.slots[0],13);
    for(let i=1;i<=5;i++)assert.ok(inv.enchant(0,'efficiency'));
    assert.equal(inv.count(260),0);
    assert.equal(inv.enchant(0,'efficiency',true),false);
    assert.equal(inv.enchant(0,'fortune'),false);
    assert.equal(miningTime(inv.slots[0],3),base/2.75);
    assert.equal(miningTime(inv.slots[0],13),wrong);
    assert.ok(inv.enchant(0,'fortune',true));
    assert.ok(inv.enchant(0,'unbreaking',true));
    const box=Array(27).fill(null);
    inv.transfer(0,41,1,box);
    const restored=JSON.parse(JSON.stringify(box[0]));
    assert.ok(validItem(restored));
    assert.deepEqual(restored.runes,{efficiency:5,fortune:1,unbreaking:1});
    assert.equal(yieldCount(restored,8,false),1);
    assert.equal(yieldCount(restored,12,true),1);
    assert.equal(validItem({...restored,id:278}),false);
    for(const level of [0,-1,1.5,4,'3'])assert.equal(validItem({...restored,runes:{fortune:level}}),false);
    for(const id of [270,275]){
        inv.slots[0]=stack(id);
        assert.equal(inv.enchant(0,'fortune',true),false);
        assert.equal(inv.enchant(0,'efficiency',true),true);
    }
});

for(const hz of [30,60,120])test('Vão de quatro blocos com corrida a '+hz+' Hz',()=>{
    function cross(sprint,edge,release){
        const camera=new T.PerspectiveCamera(),scene=new T.Scene();
        const world={block:(x,y,z)=>y===109&&(z>=9||z<5)?3:0,update(){},chunkAt:()=>({blocks:true})};
        const p=createPlayer({camera,scene},world),dt=1/hz;
        const pos=camera.position;
        pos.set(8.5,111.62,12.5);
        p.step(dt);
        p.keys.add('KeyW');
        if(sprint)p.keys.add('ControlLeft');
        let start=0,above=false;
        for(let i=0;i<2*hz;i++){
            if(!start&&pos.z<=9+edge){start=pos.z;p.keys.add('Space')}
            p.step(dt);
            p.keys.delete('ControlLeft');
            p.keys.delete('Space');
            if(start&&release)p.keys.clear();
            if(pos.y>112)above=true;
            if(above&&pos.z<5&&Math.abs(pos.y-111.62)<.001)return start-pos.z;
            if(pos.y<111)return 0;
        }
        return 0;
    }
    assert.equal(cross(false,.45,false),0);
    for(const reach of [cross(true,.55,false),cross(true,-.31,true)]){
        assert.ok(reach>=4.4&&reach<=4.95,'alcance '+reach);
    }
});
