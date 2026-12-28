import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import {readSave,writeSave} from '../src/saves.js';
import {bellMine} from '../src/bell.js';
import {generate,MIN_Y} from '../src/terrain.js';
import {blockIndex} from '../src/blocks.js';
import {inventory,stack,limit} from '../src/inventory.js';

globalThis.CATALOG={};

test('O save Web da Brisa aceita progresso opcional e rejeita estados inválidos antes de escrever',()=>{
    const data=new Map(),store={getItem:k=>data.get(k),setItem:(k,v)=>data.set(k,v)};
    const old={seed:121126,version:1,slots:Array(41).fill(null),selected:0,creative:false,
        pose:[-72.5,33.62,-11.5,2.16,-.1],hp:20,food:20,hour:9,boxes:{},enemies:[],
        edits:[['-72,32,-8',19]],free:[],villagers:Array(3).fill([0,65,0]),
        stalls:Array(3).fill({trades:0,line:0,stock:Array(5).fill(1)})};
    writeSave('world',old,store);
    assert.deepEqual(readSave('world',store),old);
    const beams={...old,edits:[['-72,32,-8',13],['0,-100,1',64]],axes:[['-72,32,-8',1],['0,-100,1',2]]};
    writeSave('world',beams,store);
    assert.deepEqual(readSave('world',store),beams);
    for(const axes of [[['0,-100,1',3]],[['0,-100,0',2]]])
        assert.throws(()=>writeSave('world',{...beams,axes},store));
    for(const bell of [0,1,2,3]){
        const next={...old,bell};
        writeSave('world',next,store);
        assert.deepEqual(readSave('world',store),next);
    }
    for(const realms of [[0],[0,0,0,0,0,1],[3,1,1,1,1,0]])assert.throws(()=>writeSave('world',{...old,bell:3,realms},store));
    for(const bell of [-1,4,1.2,'3',null])assert.throws(()=>writeSave('world',{...old,bell},store));
    assert.deepEqual(readSave('world',store),{...old,bell:3});
});
function setup(progress=0,creative=false){
    const chunks=new Map(),scene=new T.Scene(),camera=new T.PerspectiveCamera(),sounds=[];
    let barrier,hp=20;
    const world={revision:1,setBarrier(fn){barrier=fn},block(x,y,z){
        const key=[x>>4,z>>4].join(',');
        if(!chunks.has(key))chunks.set(key,generate(x>>4,z>>4,121126).blocks);
        return chunks.get(key)[blockIndex(x,y,z,MIN_Y)]||(barrier(x,y,z)?28:0);
    }};
    const inv=inventory(),state={bell:progress,creative},commits=[];
    const bell=bellMine({camera,scene,cue:k=>sounds.push(k)},world,inv,state,()=>{},()=>commits.push(state.bell),()=>true);
    const tick=(frames=1)=>{while(frames-->0)bell.tick(1/60,d=>hp-=d)};
    const move=(x,z)=>{camera.position.set(x,33.62,z);tick()};
    return {bell,inv,state,commits,block:world.block,camera,tick,move,sounds,health:()=>hp};
}

test('Mina do Sino Partido • chave, esquiva, atordoamento, mochila e selo único',()=>{
    const {bell,inv,commits,block,camera,tick,move,sounds,health}=setup();
    move(-72.5,-11.5);
    for(const x of [-81,-93,-87])for(let y=32;y<35;y++)for(let dz=-1;dz<=1;dz++)
        assert.equal(block(x,y,(x===-87?-21:-12)+dz),28);
    assert.equal(bell.use(),false);
    camera.rotation.set(-.10,2.16,0,'YXZ');
    assert.ok(bell.use());
    assert.equal(block(-81,32,-12),0);
    assert.equal(block(-93,32,-12),28);
    move(-82.5,-11.5);
    assert.equal(bell.report().phase,'windup');
    bell.target().hurt(4);
    assert.equal(bell.report().hp,33);
    move(-82.5,-9.5);
    tick(95);
    assert.equal(bell.report().phase,'stunned');
    assert.equal(health(),20);
    bell.target().hurt(36);
    assert.equal(block(-93,32,-12),0);
    assert.equal(block(-87,32,-21),0);
    assert.deepEqual(sounds,['windup','stun','down']);
    inv.slots.fill(stack(1,64),0,36);
    move(-94.5,-11.5);
    camera.lookAt(-97.5,33.3,-11.5);
    assert.ok(bell.use());
    assert.deepEqual(commits,[1,2]);
    inv.slots[0]=null;
    assert.ok(bell.use());
    assert.deepEqual(commits,[1,2,3]);
    assert.equal(limit(389),1);
    assert.equal(inv.count(389),1);
    assert.equal(bell.use(),false);
    const reload=setup(3);
    reload.move(-84,-11.5);
    assert.equal(reload.bell.target(),null);
    assert.equal(reload.block(-81,32,-12),0);
});
test('Brocaço • acerto, descanso fora da arena e Criativo sem dano',()=>{
    const run=setup(1);
    run.move(-82.5,-11.5);run.tick(78);
    assert.equal(run.health(),14);
    assert.equal(run.bell.report().phase,'recover');
    run.move(-80,-11.5);run.tick(180);
    assert.equal(run.bell.target(),null);
    assert.equal(run.health(),14);
    run.move(-72,-11.5);
    assert.equal(run.bell.report().phase,null);
    const practice=setup(1,true);
    practice.move(-84,-11.5);practice.tick(300);
    assert.equal(practice.health(),20);
    assert.equal(practice.bell.report().phase,'idle');
});
