import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import {createHydroSplash,hydroDrop} from '../src/hydro-splash.js';
import {energyModels} from '../src/energy-models.js';

test('água atravessa as pás com trajetória curta e muda de posição sem alterar os blocos',()=>{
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
    assert.equal(mesh.count,18);
    const old=new T.Matrix4(),next=new T.Matrix4();
    mesh.getMatrixAt(0,old);
    splash.update(.1,[wet]);
    mesh.getMatrixAt(0,next);
    assert.notDeepEqual(old.elements,next.elements);
    splash.update(.1,Array(30).fill(wet));
    assert.equal(mesh.count,216);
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
