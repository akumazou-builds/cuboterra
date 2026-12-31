import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import {circuits,key} from '../src/energy.js';
import {waterworks} from '../src/waterworks.js';
import {energyModels} from '../src/energy-models.js';
import {createHydroSplash,hydroStream,hydroWetPaddles} from '../src/hydro-splash.js';

function canalFixture(){
    const pos=[7,64,7],intake=[7,63,8],left=[4,63,8],right=[10,63,8],edits=new Map([[key(pos),254]]);
    const state={energy:[],lighthouse:{charge:[0,0],off:false}};
    const changes=[],chunkListeners=[];
    const base=(x,y,z)=>y<63||y===63&&(z!==8||x<4||x>10)?3:0;
    const world={edits,revision:0,chunkAt:()=>({blocks:true}),block:(x,y,z)=>edits.get(key([x,y,z]))??base(x,y,z),
        onEdit(listener){changes.push(listener)},onChunk(listener){chunkListeners.push(listener)},
        edit(...row){return this.editBatch([row])},
        editBatch(rows){
            const events=[];
            for(const row of rows){const prev=this.block(...row.slice(0,3));edits.set(key(row),row[3]);events.push([...row,prev]);}
            this.revision++;for(const fn of changes)fn(events);
            return true;
        }};
    const grid=circuits(world,state,{tr:s=>s,say(){}});
    grid.placed(pos);assert.ok(grid.configureDevice(pos,4,0));
    const water=waterworks(world,state);
    function pour(source){assert.ok(water.bucket({id:373},{previous:source},()=>false));}
    function take(source){assert.ok(water.bucket({id:372},{cells:source,id:23},()=>false));}
    function settle(){for(let n=0;n<24;n++)water.update();grid.settle(false,3,water.current);}
    return {pos,intake,left,right,world,grid,water,state,pour,take,settle};
}

test('real bucket-fed canal drives isolated wheel horizontally, reverses, and obeys independent graphics settings',()=>{
    const {pos,intake,left,right,world,grid,water,pour,take,settle}=canalFixture();
    const stage={scene:new T.Scene(),camera:new T.PerspectiveCamera()};
    stage.camera.position.set(7,65,5);
    const views=[];
    function model(parts,x,y,z){
        const view=new T.Object3D();view.position.set(x,y,z);
        view.parts=parts;view.dispose=()=>{};views.push(view);stage.scene.add(view);return view;
    }
    let wave=true,motion=true,shader=1;
    const splash=createHydroSplash(stage,()=>wave&&shader>0,()=>motion);
    const look=energyModels(model,world,grid,{splash,motionAnimated:()=>motion});
    const wake=stage.scene.children.find(v=>v.isInstancedMesh);
    const refresh=()=>{settle();look.sync(water.current)};
    const rotor=()=>views.filter(v=>v.parts.length>20).at(-1);
    const matrix=new T.Matrix4(),out=()=>grid.outputs.get(key(pos)),direction=()=>grid.hydraulicDirections.get(key(pos));
    refresh();look.animate(.1);
    assert.ok(rotor());assert.equal(out(),0);assert.equal(wake.count,0);
    pour(left);refresh();look.animate(.1);
    assert.equal(world.block(...intake),23);
    assert.deepEqual(water.current.through(key(intake)),[1,0,0],'real waterworks center flows through from left to right');
    assert.equal(out(),4,'real stream drives isolated undershot wheel');
    assert.equal(direction(),1);
    assert.ok(wake.visible&&wake.count>=18&&wake.count<=30,'bounded undershot wake geometry');
    const center=rotor().position.y, heights=[];
    for(let i=0;i<wake.count;i++){wake.getMatrixAt(i,matrix);heights.push(matrix.elements[13]-center)}
    assert.ok(Math.min(...heights)<-.6&&Math.max(...heights)<-.38,'all visible water remains below axle; nothing rises to crest');
    wake.getMatrixAt(0,matrix);const first=matrix.clone();
    const angle=rotor().quaternion.clone();
    look.animate(.2);wake.getMatrixAt(0,matrix);
    assert.ok(!first.equals(matrix),'wake actually moves');
    assert.ok(!angle.equals(rotor().quaternion),'wheel rotates');
    // Positive or negative signed motion relative to the rotor's local X axis.
    const q1=angle.clone().invert().multiply(rotor().quaternion).x;
    wave=false;look.animate(.2);
    assert.equal(wake.count,0);assert.equal(wake.visible,false);assert.equal(out(),4,'wave setting is visual only');
    wave=true;shader=0;look.animate(.2);
    assert.equal(wake.count,0,'no shader effects disables splash');
    shader=1;motion=false;
    const still=rotor().quaternion.clone();look.animate(.2);
    assert.ok(still.equals(rotor().quaternion),'mechanical animation setting freezes rotation');
    assert.equal(wake.count,18,'only current/wake remains when mechanical animation is disabled');
    assert.equal(out(),4);
    stage.camera.position.set(80,65,80);look.animate(.2);
    assert.equal(wake.count,0,'far water effect not rendered');
    stage.camera.position.set(7,65,5);motion=true;
    take(left);refresh();look.animate(.2);
    assert.equal(out(),0,'remove only source stops physical current');assert.equal(wake.count,0);
    pour(right);refresh();
    assert.deepEqual(water.current.through(key(intake)),[-1,0,0],'reverse source reverses real waterworks direction');
    assert.equal(out(),4);assert.equal(direction(),-1);
    const before=rotor().quaternion.clone();look.animate(.2);
    const q2=before.clone().invert().multiply(rotor().quaternion).x;
    assert.ok(q1*q2<0,'opposite stream really reverses wheel rotation');
    assert.ok(world.edit(5,63,8,3),'dam placed before intake');refresh();
    // Dam is downstream of the reversed source; source must be removed to
    // ensure no lower path remains. The blocked 3x3 wheel always stops.
    assert.ok(world.edit(6,63,8,3),'solid obstruction in wheel plane');
    refresh();look.animate(.2);
    assert.equal(out(),0);assert.equal(wake.count,0);
    const stalled=rotor().quaternion.clone();look.animate(.2);
    assert.ok(stalled.equals(rotor().quaternion));
});

test('under-wheel streak and downstream wake geometry follows each signed direction without climbing',()=>{
    for(const direction of [-1,1]){
        const contact={y:-1,z:0,phase:0,direction};
        const first=hydroStream(contact,0,0),later=hydroStream(contact,0,.5);
        assert.ok(first[2]*direction<-.7&&later[2]*direction>0,'entry becomes downstream');
        const sampled=Array.from({length:18},(_,i)=>hydroStream(contact,i,.1));
        assert.ok(sampled.every(p=>p&&p[1]<-.38&&p.slice(3,6).every(n=>n>0)));
        for(let i=12;i<18;i++)for(let t=0;t<1;t+=.05)
            assert.ok(hydroStream(contact,i,t)[2]*direction>.1,'foam is downstream only');
        const drip=hydroWetPaddles([contact],0);
        assert.ok(drip.length>0&&drip.every(p=>p[1]<-.72),'only the submerged sector drips');
        for(let phase=0;phase<Math.PI*2;phase+=.2)
            assert.ok(hydroWetPaddles([contact],phase).every(p=>p[1]<-.72),'no wet paddle reaches crest');
    }
    assert.equal(hydroStream({y:0,z:0,phase:0,direction:1},0,0),null);
    assert.deepEqual(hydroWetPaddles([],0),[]);
});
