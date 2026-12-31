import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import {createHydroSplash,hydroDrop,hydroCarry} from '../src/hydro-splash.js';
import {energyModels} from '../src/energy-models.js';

test('água sobe as pás e cai sem alterar os blocos',()=>{
    for(let i=0;i<18;i++){
        const contact={y:-1,z:0,phase:.23};
        const first=hydroDrop(contact,i,0),next=hydroDrop(contact,i,.125);
        assert.notDeepEqual(first,next);
        assert.ok(Math.abs(first[0])<=.6&&Math.abs(first[1])<=1.9&&Math.abs(first[2])<=1.9);
        assert.ok(first.slice(3,6).every(s=>s>0&&s<.15));
    }
});
test('espuma instanciada limitada às rodas molhadas próximas, oculta com ondas desligadas',()=>{
    const stage={scene:new T.Scene(),camera:{position:new T.Vector3()}};
    let enabled=true;
    const splash=createHydroSplash(stage,()=>enabled);
    const mesh=stage.scene.children[0];
    assert.equal(mesh.isInstancedMesh,true);
    const wet={role:4,assembled:true,speed:2.56,contacts:[{y:-1,z:0,phase:.2}],axis:[1,0],rotor:{position:new T.Vector3()}};
    const dry={...wet,speed:0};
    const far={...wet,rotor:{position:new T.Vector3(40,0,0)}};
    const noContact={...wet,contacts:[]};
    splash.update(.1,[dry,far,noContact]);
    assert.equal(mesh.visible,false);
    splash.update(.1,[wet,dry,far,noContact]);
    assert.ok(mesh.count>18&&mesh.count<=42);
    const active=mesh.count;
    const old=new T.Matrix4(),next=new T.Matrix4();
    mesh.getMatrixAt(active-1,old);
    splash.update(.1,[wet]);
    mesh.getMatrixAt(active-1,next);
    assert.notDeepEqual(old.elements,next.elements);
    splash.update(.1,Array(30).fill(wet));
    assert.equal(mesh.count,12*active);
    assert.ok(mesh.count<=504);
    enabled=false;
    splash.update(.1,[wet]);
    assert.equal(mesh.visible,false);
    assert.equal(mesh.count,0);
    enabled=true;
    splash.update(.1,[wet]);
    assert.equal(mesh.visible,true);
});
test('configuração de pás não muda a geração nem congela os efeitos da água',()=>{
    const k='0,70,0',device=[0,70,0,4,1,0,0];
    const grid={statuses:new Map([[k,{row:[0,70,0,4,0]}]]),devices:new Map([[k,device]]),outputs:new Map([[k,4]]),intakes:new Map()};
    let motion=false,waterViews=[],called=0;
    const actual=new Set(['1,69,0']);
    const world={block:(...pos)=>actual.has(pos.join(','))?23:0};
    const models=energyModels((parts,x,y,z)=>({rotation:{x:0,y:0},rotateX(a){this.rotation.x+=a},removeFromParent(){},dispose(){}}),world,grid,{
        motionAnimated:()=>motion,splash:{update(dt,rows){called++;waterViews=[...rows]}}
    });
    models.sync(actual);models.animate(.5);
    assert.equal(grid.outputs.get(k),4);
    assert.equal(called,1);
    assert.equal(waterViews[0].rotor.rotation.x,0);
    assert.equal(waterViews[0].contacts[0].y,-1);
    assert.equal(waterViews[0].contacts[0].z,0);
    motion=true;models.animate(.5);
    assert.ok(waterViews[0].rotor.rotation.x>0);
    grid.outputs.set(k,0);models.sync(actual);models.animate(.5);
    assert.equal(waterViews.length,0);
});

test('a água realmente sobe mais de dois blocos pela roda, ocupa a largura das pás e abandona a descida',()=>{
    const contacts=[{y:-1,z:0,phase:.22}];
    const ribbons=hydroCarry(contacts,0);
    assert.ok(ribbons.length>=8&&ribbons.length<=12);
    assert.ok(ribbons.some(r=>r[1]>.9));
    assert.ok(ribbons.some(r=>r[1]<-1.1));
    assert.ok(ribbons.every(r=>r[3]>.6&&r[2]<=.2));
    assert.notDeepEqual(ribbons,hydroCarry(contacts,.2));
    let low=Infinity,high=-Infinity;
    for(let i=0;i<=100;i++){
        const p=hydroDrop(contacts[0],0,i/100*1.46);
        low=Math.min(low,p[1]);high=Math.max(high,p[1]);
    }
    assert.ok(high-low>2);
    assert.deepEqual(hydroCarry([],0),[]);
});

test('sem animação de pás as películas ficam presas e só a espuma local continua',()=>{
    const stage={scene:new T.Scene(),camera:{position:new T.Vector3()}};
    const view={role:4,assembled:true,speed:2.56,angle:.1,contacts:[{y:-1,z:0,phase:.2}],axis:[1,0],rotor:{position:new T.Vector3()}};
    let motion=true;
    const splash=createHydroSplash(stage,()=>true,()=>motion);
    const mesh=stage.scene.children[0];
    splash.update(.1,[view]);
    const count=mesh.count;
    const first=new T.Matrix4(),next=new T.Matrix4();
    mesh.getMatrixAt(0,first);
    motion=false;
    splash.update(.2,[view]);
    mesh.getMatrixAt(0,next);
    assert.deepEqual(first.elements,next.elements);
    assert.equal(mesh.count,count-8);
});

test('as duas tomadas inferiores laterais chegam ao topo e uma tomada alta transborda logo',()=>{
    for(const z of [-1,1]){
        const contact={y:-1,z,phase:0};
        const all=Array.from({length:12},(_,i)=>hydroCarry([contact],i*.05)).flat();
        assert.ok(all.some(r=>r[1]>.95),`tomada inferior z=${z}`);
        let high=-Infinity;
        for(let i=0;i<100;i++)high=Math.max(high,hydroDrop(contact,0,i*.0146)[1]);
        assert.ok(high>.95);
    }
    // Um contato pouco depois do topo não inventa um anel inteiro de água.
    const crest=Array.from({length:12},(_,i)=>hydroCarry([{y:1,z:0,phase:0}],i*.05)).flat();
    assert.ok(crest.length>0&&crest.length<=24);
    assert.ok(crest.every(r=>r[1]>.8));
});
