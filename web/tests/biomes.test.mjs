import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import samples from './biomes.json' with {type:'json'};
import {generate,regionAt} from '../src/terrain.js';

test('Normal e Estendido têm os mesmos blocos e mapas de altura do Godot',()=>{
    for(const [size,cx,cz,seed,biome,expected] of samples){
        assert.equal(regionAt(cx*16,cz*16,seed,size),biome);
        const d=generate(cx,cz,seed,size);
        const hash=createHash('sha256').update(d.blocks);
        for(const field of ['top','ground','floor'])hash.update(new Int32Array(d[field]));
        assert.equal(hash.digest('hex'),expected,[size,cx,cz,seed].join(','));
    }
});

test('cada região mede 32 ou 64 chunks, inclusive no lado negativo',()=>{
    for(const size of [32,64])for(const seed of [121126,-8776]){
        const span=size*16;
        for(let i=-6;i<7;i++)for(let j=-6;j<7;j++){
            const at=(u,v)=>regionAt(i*span+u-span/2,j*span+v-span/2,seed,size);
            assert.equal(at(0,0),at(span-1,span-1));
            assert.notEqual(at(0,0),at(span,0));
            assert.notEqual(at(0,0),at(0,span));
        }
    }
});
