import assert from 'node:assert/strict';
import test from 'node:test';
import { generate, MIN_Y, SEA } from '../src/terrain.js';
import { mesh } from '../src/mesh.js';
import { join } from '../src/regions.js';

test('a água agrupada mantém uma única face em cada ponto da costa',()=>{
    for(const [x,z] of [[4,2],[5,0],[3,-2],[9,2]]) {
        const ch=generate(x,z);
        const result=mesh(ch,generate(x+1,z),generate(x-1,z),generate(x,z+1),generate(x,z-1),null);
        const water=new Int16Array(result.water);
        const mask=new Uint8Array(256);
        for(let i=0;i<water.length;i+=16) {
            if(water[i+1]!==16*(SEA+1)-2 || water[i+9]!==water[i+1]) continue;
            for(let row=water[i+10]/16;row<water[i+2]/16;row++)
            for(let col=water[i]/16;col<water[i+8]/16;col++) mask[col+16*row]++;
        }
        for(let c=0;c<256;c++) {
            const idx=c+(SEA-MIN_Y)*256;
            assert.equal(mask[c],Number(ch.blocks[idx]===23 && !ch.blocks[idx+256]));
        }
        if(mask.every(Boolean)) assert.equal(water.length,16);
    }
});

test('lotes distantes preservam todos os vértices e não alteram os dados de origem',()=>{
    const parts=[];
    for (const [x,z] of [[-2,2],[-1,2],[-2,3],[-1,3]]) {
        const data=mesh(generate(x,z),generate(x+1,z),generate(x-1,z),generate(x,z+1),generate(x,z-1),null);
        parts.push({x,z,...data});
    }
    for(const field of ['land','water','flora']) {
        const buffer=new Int16Array(join(parts,field,-2,2));
        let i=0;
        for(const part of parts) {
            const a=new Int16Array(part[field]);
            for(let j=0;j<a.length;j+=4,i+=4) {
                assert.equal(buffer[i]-2*256,a[j]+part.x*256);
                assert.equal(buffer[i+1],a[j+1]);
                assert.equal(buffer[i+2]+2*256,a[j+2]+part.z*256);
                assert.equal(buffer[i+3],a[j+3]);
            }
        }
        assert.equal(i,buffer.length);
    }
});
