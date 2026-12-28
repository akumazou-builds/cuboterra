import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import {guardianArts} from '../src/guardian-arts.js';
import {livingRealms} from '../src/realms.js';
import {inventory} from '../src/inventory.js';
import {createPlayer} from '../src/player.js';
import {generate,MIN_Y} from '../src/terrain.js';
import {blockIndex} from '../src/blocks.js';

globalThis.CATALOG={};

test('Seis guardiões na mesma descida, colisão real dos altares e ritual',()=>{
    const chunks=new Map(),world={block(x,y,z){
        const key=[x>>4,z>>4].join(',');
        if(!chunks.has(key))chunks.set(key,generate(x>>4,z>>4,121126).blocks);
        return chunks.get(key)[blockIndex(x,y,z,MIN_Y)];
    }};
    const state={realms:Array(6).fill(0),bell:3},inv=inventory(),camera=new T.PerspectiveCamera(),scene=new T.Scene();
    let commits=0,totalDamage=0;
    const game=livingRealms({camera,scene,cue(){}},world,inv,state,()=>{},()=>commits++);
    function tick(){game.tick(1/60,d=>totalDamage+=d)}
    function use([x,y,z,a,b]){
        camera.position.set(x+a,y+1.62,z+b);
        camera.lookAt(x,y+.45,z);
        tick();
        assert.ok(game.use(),'pedestal '+[x,y,z]);
    }
    const doors=[[-111.5,28,-59.5,0,-2],[-107.5,24,-113.5,-2,0],[-110.5,20,-155.5,1.5,0],
        [-113.5,16,-210.5,0,2],[-121.5,12,-241.5,2,0],[-109.5,8,-287.5,2,0]];
    for(const [i,door] of doors.entries()){
        if(i===5)use([-116.5,8,-287.5,0,2]);
        use(door);
        assert.ok(game.target(),'chefe '+i);
        const before=game.report().hp;
        game.target().hurt(2);
        if(i===3)assert.equal(game.report().hp,before);
        else assert.ok(game.report().hp<before,'ataque direto '+i);
        if(i===1){
            const first=game.target().weak().clone();
            camera.lookAt(first);game.target().hurt(3);
            assert.ok(first.distanceTo(game.target().weak())>.5);
        }
        for(let t=0;t<200&&game.report().phase!==3;t++)tick();
        assert.equal(game.report().phase,3);
        if(i===3){
            camera.lookAt(-111.5,18,-205.5);
            game.target().hurt(50);
            assert.equal(game.report().hp,before);
            camera.lookAt(game.target().weak());
        }
        game.target().hurt(350);
        assert.equal(game.target(),null);
        if(i<5){
            const prize=[...door];
            if(i===1)prize[0]+=5;
            if(i===3)prize[0]+=4;
            use(prize);
            assert.equal(inv.count(390+i),1);
        }
        assert.equal(state.realms[i],2);
    }
    assert.ok(totalDamage>0);
    assert.equal(commits,12);
});

test('Ctrl persiste até parar no ar e o balão acende, recarrega e desce sem carvão',()=>{
    const camera=new T.PerspectiveCamera(),scene=new T.Scene(),inv=inventory();
    const world={block:()=>0,update(){},chunkAt:()=>({blocks:true})};
    const player=createPlayer({camera,scene},world,()=>inv.take(8));
    camera.position.set(1,80,1);
    player.toggle();
    const {keys}=player;
    keys.add('KeyW');keys.add('ControlLeft');player.step(.05);
    keys.delete('ControlLeft');
    const first=camera.position.z;
    player.step(.05);
    assert.ok(first-camera.position.z>1.4);
    keys.clear();player.step(.05);
    keys.add('KeyW');player.step(.05);
    assert.ok(first-camera.position.z<2.2);
    keys.clear();player.toggle();
    assert.equal(player.inflate(),false);
    inv.add(8,2);assert.ok(player.inflate());
    assert.equal(inv.count(8),1);
    assert.ok(player.refuel());assert.equal(player.fuel,60);
    inv.add(8);assert.equal(player.refuel(),false);
    for(let i=0;i<605;i++)player.step(.05);
    assert.equal(inv.count(8),1);assert.equal(player.fuel,30);
    for(let i=0;i<610;i++)player.step(.05);
    assert.equal(player.fuel,0);
    const y=camera.position.y;
    player.step(.05);assert.ok(camera.position.y<y);
    inv.add(8);assert.ok(player.refuel());assert.equal(player.fuel,30);
});

function duel(index,x=0,z=0){
    const root=new T.Group(),body=new T.Group();
    root.position.set(-111.5,8,-287.5);
    root.add(body);
    body.position.set(x,0,z);
    const arts=guardianArts(index,root,body,[]);
    arts.reset(true);
    return {arts,p:root.position.clone().add(new T.Vector3(x,1.62,z))};
}

test('Dona Brota drena ou prende a própria copa e deixa espinhos temporários',()=>{
    const {arts,p}=duel(0);
    arts.prepare(p);
    assert.equal(arts.release(p,true),5);
    arts.prepare(p);
    assert.equal(arts.release(p,false),-13);
    let lost=0;
    const damage=n=>lost+=n;
    arts.tick(.05,p,2,damage);
    assert.equal(lost,3);
    arts.tick(.05,p,2,damage);
    arts.tick(4.2,p,0,damage);
    assert.equal(lost,3);
});

test('O salto evita a ressaca do Barão e dobra o golpe',()=>{
    const {arts,p}=duel(2,0,-4);
    p.z+=3;
    let pullZ=0;
    const pull=(x,z)=>pullZ+=z;
    arts.tick(.05,p,1,null,pull);
    assert.ok(pullZ<0);
    assert.equal(arts.strike(5,p,1),5);
    p.y+=.6;
    pullZ=0;
    arts.tick(.05,p,1,null,pull);
    assert.equal(pullZ,0);
    assert.equal(arts.strike(5,p,1),10);
});

test('Ardelume exige dois golpes na mesma preparação para cancelar o sopro',()=>{
    const {arts,p}=duel(4,-4,0);
    let count=0;
    const strike=()=>arts.strike(4,p,1,()=>count++);
    arts.prepare(p);
    assert.equal(strike(),4);
    arts.prepare(p);
    assert.equal(strike(),4);
    assert.equal(strike(),13);
    assert.equal(count,1);
});

test('Odran dá um único bônus por ordem e pune o salto perdido',()=>{
    const {arts,p}=duel(5,5,0);
    let lost=0;
    const resolve=()=>{arts.prepare(p);arts.release(p,false,n=>lost+=n)};
    resolve();
    assert.equal(arts.strike(3,p,2),19);
    assert.equal(arts.strike(3,p,2),3);
    p.z+=3;
    resolve();
    assert.equal(arts.strike(3,p,2),19);
    assert.equal(lost,0);
    resolve();
    assert.equal(lost,5);
    assert.equal(arts.strike(3,p,2),3);
});
