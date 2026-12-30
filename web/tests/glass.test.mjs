import assert from 'node:assert/strict';
import test from 'node:test';
import { mesh } from '../src/mesh.js';
import { MIN_Y, MAX_Y } from '../src/terrain.js';
import { solid, tiles } from '../src/blocks.js';
import { distantRegions } from '../src/regions.js';

function chunk(...cells) {
    const blocks=new Uint8Array((MAX_Y-MIN_Y+1)*256);
    const top=new Int16Array(256).fill(MIN_Y), floor=new Int16Array(256).fill(MIN_Y);
    const ground=new Int16Array(256).fill(MIN_Y);
    for (const [x,y,z,id] of cells) {
        const col=z*16+x;
        blocks[(y-MIN_Y)*256+col]=id;
        top[col]=Math.max(top[col],y);
        ground[col]=top[col];
    }
    return {blocks,top,floor,ground};
}

const y=100;
const air=chunk();
const quads=(data,key)=>data[key].byteLength/32;
function faceAt(buffer,axis,value) {
    const data=new Int16Array(buffer);
    let count=0;
    for(let i=0;i<data.length;i+=16) {
        if([0,4,8,12].every(j=>data[i+j+axis]===value*16)) count++;
    }
    return count;
}

test('vidro tem lote transparente proprio, seis faces, altura inteira e textura original',()=>{
    const r=mesh(chunk([7,y,7,20]),air,air,air,air,y);
    assert.equal(tiles[20],24);
    assert.equal(solid(20),true);
    assert.equal(quads(r,'glass'),6);
    for(const field of ['land','water','flora']) assert.equal(quads(r,field),0);
    const data=new Int16Array(r.glass);
    for(let i=0;i<data.length;i+=4) {
        assert.equal(data[i+3]&255,24);
        assert.ok(data[i+1]===16*y||data[i+1]===16*(y+1));
    }
});

test('vidros juntos cullam a face interior, inclusive na fronteira de chunks',()=>{
    const r=mesh(chunk([7,y,7,20],[8,y,7,20]),air,air,air,air,y);
    assert.equal(quads(r,'glass'),10);
    assert.equal(faceAt(r.glass,0,8),0);
    const west=chunk([15,y,7,20]), east=chunk([0,y,7,20]);
    const w=mesh(west,east,air,air,air,y), e=mesh(east,air,west,air,air,y);
    assert.equal(quads(w,'glass'),5);
    assert.equal(quads(e,'glass'),5);
    assert.equal(faceAt(w.glass,0,16),0);
    assert.equal(faceAt(e.glass,0,0),0);
});

test('uma parede opaca conserva a face visivel atraves do vidro inclusive entre chunks',()=>{
    const r=mesh(chunk([7,y,7,20],[8,y,7,3]),air,air,air,air,y);
    assert.equal(quads(r,'glass'),5);
    assert.equal(quads(r,'land'),6);
    assert.equal(faceAt(r.land,0,8),1);
    const west=chunk([15,y,7,20]), east=chunk([0,y,7,3]);
    const w=mesh(west,east,air,air,air,y), e=mesh(east,air,west,air,air,y);
    assert.equal(quads(w,'glass'),5);
    assert.equal(quads(e,'land'),6);
    assert.equal(faceAt(e.land,0,0),1);
});

test('agua e lava continuam nos materiais originais e nao mudam a geometria',()=>{
    const r=mesh(chunk([4,y,4,23],[7,y,7,45],[10,y,10,20]),air,air,air,air,y);
    assert.equal(quads(r,'water'),6);
    assert.equal(quads(r,'land'),6);
    assert.equal(quads(r,'glass'),6);
    const water=new Int16Array(r.water), lava=new Int16Array(r.land);
    assert.ok(water.includes((y+1)*16-2));
    assert.ok(lava.includes((y+1)*16-8));
    assert.equal(water[3]&255,27);
    assert.equal(lava[3]&255,255);
});

test('a regiao distante recebe lote dos vidros com coordenadas corretas',()=>{
    const retained=mesh(chunk([7,y,7,20]),air,air,air,air,y);
    const check=mesh(chunk([0,y,7,20]),air,air,air,air,y);
    let added;
    const regions=distantRegions({add(data,far){assert.equal(far,true);added=data;return {}},remove(){}});
    regions.update({...retained,x:0,z:0},true);
    regions.update({...check,x:1,z:0},true);
    regions.flush();
    const merged=new Int16Array(added.glass), src=new Int16Array(check.glass);
    assert.equal(merged.length,retained.glass.byteLength/2+src.length);
    const offset=retained.glass.byteLength/2;
    for(let i=0;i<src.length;i+=4) {
        assert.equal(merged[offset+i],src[i]+256);
        assert.equal(merged[offset+i+1],src[i+1]);
        assert.equal(merged[offset+i+2],src[i+2]);
        assert.equal(merged[offset+i+3],src[i+3]);
    }
});

test('a bancada do moinho, a fornalha e o baú separam topo e laterais no worker',()=>{
    for(const [id,top] of [[25,29],[26,31],[27,33]]){
        const data=new Int16Array(mesh(chunk([7,y,7,id]),air,air,air,air,y).land);
        const faces=[];
        for(let i=3;i<data.length;i+=16)faces.push(data[i]&255);
        assert.deepEqual(faces.sort(),[top,top,top+1,top+1,top+1,top+1]);
    }
});
