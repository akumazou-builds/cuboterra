import test from 'node:test';
import assert from 'node:assert/strict';
import {destination,nextObjective,readDescent,waypoint} from '../src/descent.js';
import map from '../../assets/living/descent.json' with {type:'json'};
import images from '../../assets/living/portraits.json' with {type:'json'};
import {generate,MIN_Y} from '../src/terrain.js';

test('o diário acompanha chave, seis selos e dois altares sem alterar o save',()=>{
    const state={bell:0,realms:Array(6).fill(0)};
    for(const bell of [0,1,2,3]){
        state.bell=bell;
        assert.equal(readDescent(state)[0],bell);
        assert.equal(nextObjective(readDescent(state)),bell===3?1:0);
    }
    const prizes=[[-112,28,-60],[-103,24,-114],[-111,20,-156],[-110,16,-211],[-122,12,-242]];
    for(let i=0;i<5;i++){
        state.realms[i]=1;
        const before=structuredClone(state);
        const states=readDescent(state);
        assert.equal(states[i+1],2);
        assert.equal(nextObjective(states),i+1);
        assert.deepEqual(destination(i+1,states[i+1]),prizes[i]);
        assert.deepEqual(state,before);
        state.realms[i]=2;
    }
    assert.equal(nextObjective(readDescent(state)),6);
    assert.deepEqual(destination(6,0),[-117,8,-288]);
    state.realms[5]=1;
    assert.deepEqual(destination(6,readDescent(state)[6]),[-110,8,-288]);
    state.realms[5]=2;
    assert.deepEqual(readDescent(state),Array(7).fill(3));
    assert.equal(nextObjective([3,1,2,1,1,1,0]),2);
});

test('a bússola segue a espiral e os dois cotovelos do tesouro',()=>{
    assert.deepEqual(waypoint([8.5,65,11.5],0,0),[8.5,64,-11.5]);
    assert.deepEqual(waypoint([-52.5,32,-11.5],0,0),[-63.5,32,-11.5]);
    assert.deepEqual(waypoint([-98.5,32,-11.5],1,1),[-98.5,32,-26.5]);
    assert.deepEqual(waypoint([-102,32,-26.5],1,1),[-111.5,32,-26.5]);
    assert.deepEqual(waypoint([-111.5,32,-26.5],1,1),[-111.5,28,-59.5]);
    assert.deepEqual(waypoint([-111.5,24,-110],2,2),[-102.5,24,-113.5]);
    for(const width of [32,64])for(const [x,y,z] of [...map.approach,...map.turns]){
        const {blocks}=generate(x>>4,z>>4,121126,width);
        const n=(y-MIN_Y)*256+(z&15)*16+(x&15);
        assert.equal(blocks[n]+blocks[n+256],0,'passagem em '+[width,x,y,z]);
    }
});

test('os sete guardiões têm retratos distintos nas duas edições',()=>{
    assert.equal(new Set(images).size,7);
    for(const encoded of images){
        const bytes=Buffer.from(encoded,'base64');
        assert.equal(bytes.readUInt32BE(16),192);
        assert.equal(bytes.readUInt32BE(20),192);
        assert.equal(bytes[25],6);
    }
});
