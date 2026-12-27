import {Vector3} from 'three';
import {firstBlock,solid} from '../src/blocks.js';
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
    const splashes=[];
    const draw=addAquatic(world,cove,(...pose)=>roots.push(pose),()=>{},[],null,(...sound)=>splashes.push(sound));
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
    assert.ok(splashes.length>0&&splashes.every(([cue,x,y,z,pitch])=>cue==="fish"&&Number.isFinite(x+y+z+pitch)));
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

test('galeria tem piso, dupla, caminho sobre as tábuas e veio de ouro',()=>{
    const world=sample();
    assert.equal(world.block(-67,33,-10),10);
    assert.equal(world.block(-57,32,-13),64);
    assert.equal(world.block(-61,32,-14),15);
    for(const [x,y,z] of [[-57,32,-10],[-61,33,-12],[-53,32,-12]]){
        assert.ok(solid(world.block(x,y-1,z)));
        assert.equal(world.block(x,y,z)+world.block(x,y+1,z),0);
    }
    for(let x=-53;x>=-66;x--){
        assert.ok(solid(world.block(x,31,-12)));
        assert.equal(world.block(x,33,-12)+world.block(x,34,-12),0);
    }
});

test('mira e disparo respeitam a mesma cobertura na grade',()=>{
    const start=new Vector3(-52.5,33.62,-11.5),delta=new Vector3(-8,.54,0);
    const w=sample();
    assert.equal(firstBlock(w,start,delta,1,solid,true),undefined);
    const wall={block:(x,y,z)=>x===-55?3:w.block(x,y,z)};
    const hit=firstBlock(wall,start,delta,1,solid,true);
    assert.deepEqual(hit.cells,[-55,33,-12]);
    assert.deepEqual(hit.previous,[-54,33,-12]);
    assert.equal(firstBlock(wall,start,delta,.1,solid),undefined);
    assert.equal(firstBlock(wall,start,new Vector3(),1,solid),undefined);
});
