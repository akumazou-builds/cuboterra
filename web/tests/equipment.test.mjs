import test from 'node:test';
import assert from 'node:assert/strict';
import data from '../src/equipment.json' with {type:'json'};
import {names} from '../src/blocks.js';
import {extras} from '../src/inventory.js';

test('o catálogo inteiro tem uma pose por mão e câmera e as páginas 16, 32 e 64',()=>{
    assert.deepEqual(Object.keys(data.items),Object.keys({...names,...extras}));
    for(const [id,frames] of Object.entries(data.items)){
        assert.equal(frames.length,id==='361'?16:1);
        for(const [mesh,material,...transforms] of frames){
            assert.ok(data.meshes[mesh],id);
            assert.equal(material,id>=287&&id<=290?id-286:0);
            assert.ok(data.meshes[transforms.pop()]);
            assert.equal(transforms.length,4);
            for(const t of transforms)assert.ok(t.length===12&&t.every(Number.isInteger));
        }
    }
    for(const size of [16,32,64]){
        const page=Buffer.from(data.pages[size],'base64');
        assert.equal(page.readUInt32BE(16),16*size);
        assert.equal(page.readUInt32BE(20),8*size);
    }
});

test('a hierarquia do avatar não deixa peças soltas nem triângulos sem vértices',()=>{
    const bones=new Set(), pieces=new Set();
    for(const [i,[parent,t,label,mesh,slot]] of data.nodes.entries()){
        assert.ok(parent>=-1&&parent<i);
        assert.ok(t.length===12&&t.every(Number.isFinite));
        assert.ok(mesh===-1||data.meshes[mesh]);
        bones.add(label);
        pieces.add(slot);
    }
    for(const bone of ['head','body','armL','armR','legL','legR','gripR','gripL','viewR','viewL','wristR','wristL'])assert.ok(bones.has(bone));
    for(const slot of [1,2,3,4,5,-1,-2,-4,-5])assert.ok(pieces.has(slot));
    for(const [count,model] of data.meshes){
        const bytes=Buffer.from(model,'base64');
        assert.ok(count>0&&bytes.length>count*12);
        assert.equal((bytes.length-count*12)%6,0);
        for(let i=count*12;i<bytes.length;i+=2)assert.ok(bytes.readUInt16LE(i)<count);
    }
});

test('o arco usa poses de apoio, corda, flecha e malhas específicas para cada câmera',()=>{
    assert.equal(data.bow.length,16);
    assert.equal(data.bow[0][4].length,0);
    assert.equal(data.bow.at(-1)[0],15);
    for(const [i,[frame,joints,view,held,nock]] of data.bow.entries()){
        assert.ok(data.items[361][frame]);
        for(const node of Object.keys(joints))assert.ok(data.nodes[node]);
        for(const t of [...Object.values(joints),view,held,...(i?[nock]:[])])
            assert.ok(t.length===12&&t.every(Number.isInteger));
    }
    for(const f of data.items[361].slice(1))assert.notEqual(f[0],f[6]);
    for(const [mesh] of data.arrow)assert.ok(data.meshes[mesh]);
});

test('tortas e ensopado usam silhuetas distintas nos dois pontos de vista',()=>{
    const models=[368,369,370].map(id=>data.items[id][0]);
    for(const ix of [0,6]){
        const shapes=models.map(f=>data.meshes[f[ix]]);
        assert.equal(new Set(shapes.map(s=>s[1])).size,3);
        assert.ok(shapes[0][0]>shapes[2][0]);
        assert.ok(shapes[1][0]>shapes[2][0]);
    }
});
