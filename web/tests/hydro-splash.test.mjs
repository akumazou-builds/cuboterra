import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import {createHydroSplash,hydroStream,hydroWetPaddles} from '../src/hydro-splash.js';
import {energyModels} from '../src/energy-models.js';

test('água passa horizontalmente por baixo da roda nas duas direções e umedece só as pás de saída',()=>{
    const speed=.018;
    for(const direction of [-1,1]){
        const contact={y:-1,z:0,phase:.2,direction};
        for(let i=0;i<18;i++){
            const positions=Array.from({length:100},(_,step)=>hydroStream(contact,i,step/100));
            assert.ok(positions.every(p=>p[1]<-.4&&Math.abs(p[2])<1.3));
            const before=hydroStream(contact,i,.1),after=hydroStream(contact,i,.1+speed);
            if(Math.abs(after[2]-before[2])<.2)assert.ok(direction*(after[2]-before[2])>0);
            if(i>=12)assert.ok(positions.every(p=>direction*p[2]>.19),'esteira sai a jusante');
            else assert.ok(positions.some(p=>p[2]<-1)&&positions.some(p=>p[2]>1));
        }
        const drips=Array.from({length:20},(_,i)=>hydroWetPaddles([contact],i*.23)).flat();
        assert.ok(drips.length>0&&drips.every(p=>p[1]<-.10&&direction*p[2]>.5));
        assert.ok(drips.some(p=>p[1]>-.2),'película perceptível acima da linha de água');
    }
    assert.equal(hydroStream({y:0,z:0,phase:0,direction:1},0,0),null);
    assert.deepEqual(hydroWetPaddles([{y:1,z:0,direction:1}],0),[]);
});
test('espuma instanciada limitada às rodas molhadas próximas, oculta com ondas desligadas',()=>{
    const stage={scene:new T.Scene(),camera:{position:new T.Vector3()}};
    let enabled=true,motion=true;
    const splash=createHydroSplash(stage,()=>enabled,()=>motion);
    const mesh=stage.scene.children[0];
    assert.equal(mesh.isInstancedMesh,true);
    const wet={role:4,assembled:true,speed:2.56,angle:0,contacts:[{y:-1,z:0,phase:.2,direction:1}],axis:[1,0],rotor:{position:new T.Vector3()}};
    const dry={...wet,speed:0};
    const far={...wet,rotor:{position:new T.Vector3(40,0,0)}};
    const noContact={...wet,contacts:[]};
    const wrongContact={...wet,contacts:[{y:0,z:0,phase:.2,direction:1}]};
    splash.update(.1,[dry,far,noContact,wrongContact]);
    assert.equal(mesh.visible,false);
    splash.update(.1,[wet,dry,far,noContact,wrongContact]);
    assert.ok(mesh.count>18&&mesh.count<=30);
    const active=mesh.count;
    const old=new T.Matrix4(),next=new T.Matrix4();
    mesh.getMatrixAt(0,old);
    splash.update(.1,[wet]);
    mesh.getMatrixAt(0,next);
    assert.notDeepEqual(old.elements,next.elements);
    for(let i=0;i<mesh.count;i++){
        mesh.getMatrixAt(i,next);assert.ok(next.elements[13]<-.10);
        if(i<18)assert.ok(next.elements[13]<-.38);
    }
    splash.update(.1,Array(30).fill(wet));
    assert.equal(mesh.count,12*active);
    assert.ok(mesh.count<=360);
    motion=false;splash.update(.1,[wet]);
    assert.equal(mesh.count,18,'a corrente continua apesar da roda parada visualmente');
    enabled=false;splash.update(.1,[wet]);
    assert.equal(mesh.visible,false);
    assert.equal(mesh.count,0);
    enabled=true;splash.update(.1,[wet]);
    assert.equal(mesh.visible,true);
});
test('sentido do rotor segue água confirmada na passagem inferior, e desativar a animação não muda geração',()=>{
    const k='0,70,0',device=[0,70,0,4,1,0,0];
    const grid={statuses:new Map([[k,{row:[0,70,0,4,0]}]]),devices:new Map([[k,device]]),outputs:new Map([[k,4]]),intakes:new Map(),hydraulicDirections:new Map([[k,1]])};
    let motion=false,waterViews=[],called=0;
    let direction=1;
    const actual=new Set(['1,69,0']);
    const world={block:(...pos)=>actual.has(pos.join(','))?23:0};
    const flow={through:k=>actual.has(k)?[0,0,-direction]:null};
    const models=energyModels((parts,x,y,z)=>({rotation:{x:0,y:0},rotateX(a){this.rotation.x+=a},removeFromParent(){},dispose(){}}),world,grid,{
        motionAnimated:()=>motion,splash:{update(dt,rows){called++;waterViews=[...rows]}}
    });
    models.sync(flow);models.animate(.5);
    assert.equal(grid.outputs.get(k),4);
    assert.equal(called,1);
    assert.equal(waterViews[0].rotor.rotation.x,0);
    assert.equal(waterViews[0].contacts[0].y,-1);
    assert.equal(waterViews[0].contacts[0].z,0);
    assert.equal(waterViews[0].contacts[0].direction,-1);
    motion=true;models.animate(.5);
    assert.ok(waterViews[0].rotor.rotation.x>0);
    const angle=waterViews[0].rotor.rotation.x;
    direction=-1;grid.hydraulicDirections.set(k,-1);models.sync(flow);models.animate(.5);
    assert.ok(waterViews[0].rotor.rotation.x<angle);
    assert.equal(waterViews[0].contacts[0].direction,1);
    grid.outputs.set(k,0);models.sync(flow);models.animate(.5);
    assert.equal(waterViews.length,0);
});


test('película permanece nas pás a jusante e os pingos caem de volta, sem atingir o eixo',()=>{
    for(const direction of [-1,1]){
        const c={y:-1,z:0,phase:.2,direction};
        const frames=Array.from({length:200},(_,i)=>hydroWetPaddles([c],i/200*Math.PI*2,i/200)).flat();
        const films=frames.filter(p=>p.length===8),drops=frames.filter(p=>p.length===7);
        assert.ok(films.some(p=>p[1]>-.2)&&drops.length>0);
        assert.ok(films.every(p=>p[1]+Math.abs(p[4]*Math.cos(p[7])/2)+Math.abs(p[5]*Math.sin(p[7])/2)<0));
        assert.ok(drops.every(p=>p[1]+p[4]/2<0&&p[2]*direction>.5));
        assert.ok(Math.min(...drops.map(p=>p[1]))<-.8);
        assert.ok(Math.max(...films.map(p=>p[1]))-(-.63)<=.56);
    }
});
