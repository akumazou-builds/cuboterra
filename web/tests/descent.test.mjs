import test from 'node:test';
import assert from 'node:assert/strict';
import {PerspectiveCamera,Scene} from 'three';
import {createPlayer} from '../src/player.js';
import {homeward,destination,nextObjective,readDescent,waypoint} from '../src/descent.js';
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

// Segue a seta com os mesmos controles do jogo, sobre os blocos da seed de demonstração.
function walker(width){
    const cache=new Map(),camera=new PerspectiveCamera();
    const world={
        update(){},chunkAt:()=>({blocks:true}),
        block(x,y,z){
            const key=(x>>4)+','+(z>>4);
            if(!cache.has(key))cache.set(key,generate(x>>4,z>>4,121126,width).blocks);
            return cache.get(key)[(y-MIN_Y)*256+(z&15)*16+(x&15)];
        }
    };
    return (start,guide,dest,radius)=>{
        const player=createPlayer({camera,scene:new Scene()},world);
        player.keys.add('KeyW');
        const p=camera.position;
        p.set(start[0],start[1]+1.62,start[2]);
        let last,at;
        for(let t=0;t<9600;t++){
            const pos=[p.x,p.y-1.62,p.z];
            if(Math.hypot(...pos.map((v,i)=>v-dest[i]))<=radius)return pos;
            if(t%12===0){
                assert.notEqual(world.block(Math.floor(p.x),Math.floor(p.y-1.2),Math.floor(p.z)),23,
                    'entrou na água em '+pos);
                at=guide(pos);
                camera.rotation.y=Math.atan2(p.x-at[0],p.z-at[2]);
                if(t%180===0){
                    if(last)assert.ok(p.distanceTo(last)>.5,'preso em '+pos+' mirando '+at);
                    last=p.clone();
                }
            }
            player.step(1/60);
        }
        assert.fail('não chegou a '+dest+' de '+start+' via '+at);
    };
}

for(const width of [32,64])test('ida e volta da chave e saída do Jardim a pé, biomas de '+width,()=>{
    const walk=walker(width),home=[8,65,29];
    const key=walk([8.5,65,11.5],p=>waypoint(p,0,0),[-75.5,33,-9.5],2.45);
    walk(key,p=>homeward(p,false),home,9);
    let shortcut=false;
    walk([-111.5,8,-287.5],p=>{
        if(Math.abs(p[0]+86.5)<1&&Math.abs(p[2]+20.5)<1)shortcut=true;
        return homeward(p,true);
    },home,9);
    assert.ok(shortcut,'a volta deve atravessar o atalho do sino');
});

test('da clareira a cada altar e do Jardim aos pedestais pendentes',()=>{
    for(const i of [6,5,4,3,2,1]){
        const walk=walker(32);
        const altar=destination(i,1);
        walk([8.5,65,11.5],p=>waypoint(p,i,1),[altar[0]+.5,altar[1],altar[2]+.5],2.65);
        const s=i===6?0:2;
        const [x,y,z]=destination(i,s);
        const goal=[x+.5,y,z+.5];
        const pos=walk([8.5,65,11.5],p=>waypoint(p,i,s),goal,2.65);
        walk(pos,p=>homeward(p,true),[8,65,29],9);
        if(i<6)walk([-111.5,8,-287.5],p=>waypoint(p,i,s),goal,2.65);
    }
});
