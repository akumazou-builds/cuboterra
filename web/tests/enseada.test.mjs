import test from 'node:test';
import assert from 'node:assert/strict';
import {addAquatic} from '../src/life.js';
import cove from '../../assets/living/cove.json' with {type:'json'};
import {generate,MIN_Y} from '../src/terrain.js';

function sample(){
    const chunks=new Map();
    return {block(x,y,z){
        const key=(x>>4)+','+(z>>4);
        if(!chunks.has(key))chunks.set(key,generate(x>>4,z>>4,121126).blocks);
        return chunks.get(key)[(y-MIN_Y)*256+(z&15)*16+(x&15)];
    }};
}

test('píer mantém o grupo fixo, com filhotes e nado contínuo após os saltos',()=>{
    const world=sample(),roots=[];
    const draw=addAquatic(world,cove,(...pose)=>roots.push(pose),()=>{});
    const n=cove.shoal.length;
    assert.equal(cove.shoal.filter(([i])=>i===3).length,12);
    assert.equal(cove.shoal.filter(([i])=>!i).length,6);
    const lo=Array(n).fill(Infinity),hi=Array(n).fill(-Infinity);
    for(let step=0;step<260;step++){
        roots.length=0;
        draw({x:55.5+(step<100?0:48),y:58,z:20.5},.05,step*.05,true);
        for(let j=0;j<n;j++){
            const [,cx,cz]=cove.shoal[j];
            const [x,y,z]=roots[j];
            assert.ok(Math.hypot(x-cx-.5,z-cz-.5)<1.51);
            lo[j]=Math.min(lo[j],y);
            hi[j]=Math.max(hi[j],y);
        }
    }
    for(let j=0;j<n;j++)if(cove.shoal[j][0])assert.ok(lo[j]<56.8&&hi[j]>56.95);
});

test('lava na caldeira sem bloquear a rota de mineração',()=>{
    const world=sample();
    let lava=0;
    for(let x=-71;x<=-54;x++){
        assert.notEqual(world.block(x,-98,-12),45);
        for(let z=-24;z<=0;z++)if(world.block(x,-98,z)===45)lava++;
    }
    assert.ok(lava>=60);
});
