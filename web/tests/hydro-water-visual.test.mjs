import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import {circuits,key} from '../src/energy.js';
import {energyModels} from '../src/energy-models.js';
import {createHydroSplash,hydroCarry,hydroDrop} from '../src/hydro-splash.js';

test('moving current drives isolated wheel and bounded visible splash, respecting independent graphics settings',()=>{
    const pos=[7,64,7],intake=[7,63,8],far=[7,63,9],edits=new Map([[key(pos),254]]);
    const state={energy:[],lighthouse:{charge:[0,0],off:false}};
    const world={edits,chunkAt:()=>({blocks:true}),block:(x,y,z)=>edits.get(key([x,y,z]))??0,
        editBatch(changes){for(const row of changes)edits.set(key(row),row[3]);}};
    const grid=circuits(world,state,{tr:s=>s,say(){}});
    grid.placed(pos);assert.ok(grid.configureDevice(pos,4,0));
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
    const droplets=stage.scene.children.find(v=>v.isInstancedMesh);
    const current=new Set();
    const refresh=()=>{grid.settle(false,3,current);look.sync(current)};
    const rotor=()=>views.filter(v=>v.parts.length>20).at(-1);
    const matrix=new T.Matrix4();
    refresh();look.animate(.1);
    assert.ok(rotor());assert.equal(grid.outputs.get(key(pos)),0);assert.equal(droplets.count,0);
    edits.set(key(intake),23);edits.set(key(far),23);current.add(key(far));
    refresh();look.animate(.1);
    assert.equal(grid.outputs.get(key(pos)),0,'nearby still water and farther moving water do not turn rotor');
    assert.equal(droplets.visible,false);
    current.add(key(intake));refresh();look.animate(.1);
    assert.equal(grid.outputs.get(key(pos)),4,'real current powers even isolated wheel');
    assert.ok(droplets.visible&&droplets.count>18&&droplets.count<=42,'bounded raised water carriers and cosmetic splashes instanced');
    const center=rotor().position.y, heights=[];
    for(let i=0;i<droplets.count;i++){droplets.getMatrixAt(i,matrix);heights.push(matrix.elements[13]-center)}
    assert.ok(Math.min(...heights)<-1&&Math.max(...heights)>.8,'actual world-space InstancedMesh includes visible lifting water from bottom to crest');
    droplets.getMatrixAt(0,matrix);const first=matrix.clone();
    const rotation=rotor().quaternion.clone();
    look.animate(.2);droplets.getMatrixAt(0,matrix);
    assert.ok(!first.equals(matrix),'water droplets animate');
    assert.ok(!rotation.equals(rotor().quaternion),'wheel rotates');
    wave=false;look.animate(.2);
    assert.equal(droplets.count,0);assert.equal(droplets.visible,false);
    assert.equal(grid.outputs.get(key(pos)),4,'wave setting is visual only');
    wave=true;shader=0;look.animate(.2);
    assert.equal(droplets.count,0,'no shader effects disables splash');
    shader=1;motion=false;
    const still=rotor().quaternion.clone();look.animate(.2);
    assert.ok(still.equals(rotor().quaternion),'mechanical animation setting freezes rotation');
    assert.ok(droplets.visible,'local splash and attached water remain visible');
    const stationaryCount=droplets.count;
    droplets.getMatrixAt(0,matrix);const stationaryCarrier=matrix.clone();
    look.animate(.3);droplets.getMatrixAt(0,matrix);
    assert.equal(droplets.count,stationaryCount);
    assert.ok(stationaryCarrier.equals(matrix),'mechanical off: carried water stays attached to stationary paddles');
    assert.equal(grid.outputs.get(key(pos)),4);
    stage.camera.position.set(80,65,80);look.animate(.2);
    assert.equal(droplets.count,0,'far water effect not rendered');
    stage.camera.position.set(7,65,5);motion=true;
    edits.set(key(intake),1);refresh();look.animate(.2);
    assert.equal(grid.outputs.get(key(pos)),0,'dam interrupts physical current');
    assert.equal(droplets.count,0);
    const stalled=rotor().quaternion.clone();look.animate(.2);
    assert.ok(stalled.equals(rotor().quaternion));
});

test('broad cyan packets span only the ascending arc, and detached drops rise then fall',()=>{
    const contact={y:-1,z:0,phase:0};
    const sheets=hydroCarry([contact],0);
    assert.ok(sheets.length>0&&sheets.length<=24&&sheets.length%2===0);
    assert.ok(sheets.every(([x,y,z,w,h,d])=>Math.abs(x)<=.01&&z<=.2&&w>.48&&Math.abs(y)<=1.5&&h>0&&d>0));
    assert.ok(Math.min(...sheets.map(s=>s[1]))<-1.1&&Math.max(...sheets.map(s=>s[1]))>.9,'broad water rises by at least 2 blocks, not just foot-level splashes');
    assert.notDeepEqual(sheets,hydroCarry([contact],.2),'carrier position follows wheel phase');
    assert.deepEqual(hydroCarry([],0),[],'no imaginary water without contact');
    const heights=Array.from({length:70},(_,i)=>hydroDrop(contact,0,i*.02)[1]);
    const crest=heights.indexOf(Math.max(...heights));
    assert.ok(crest>5&&crest<heights.length-5,'drop first climbs then releases');
    assert.ok(heights[crest]-heights[0]>1.8,'drop visibly rises to crest');
    assert.ok(heights[crest]-heights.at(-1)>1,'detached water falls to canal');
});

test('a lower corner contact on either side lifts water to the upper paddles',()=>{
    for(const side of [-1,1]){
        const contact={y:-1,z:side,phase:0};
        const packets=hydroCarry([contact],0);
        assert.ok(Math.max(...packets.map(p=>p[1]))>.8,'corner '+side+' fills upper paddles');
        const heights=Array.from({length:100},(_,i)=>hydroDrop(contact,0,i*.014)[1]);
        assert.ok(Math.max(...heights)>.8,'corner '+side+' releases at crest');
    }
});
