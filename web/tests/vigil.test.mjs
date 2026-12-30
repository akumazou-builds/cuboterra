import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from 'three';
import {addVigil} from '../src/vigil.js';
import vigil from '../../assets/living/vigil.json' with {type:'json'};
import trail from '../../assets/living/trail.json' with {type:'json'};

test('the village celebration displays only earned lamps and never rewards or persists its transient effect',()=>{
    const state={bell:0,realms:[0,0,0,0,0,0]},camera=new T.PerspectiveCamera(),scene=new T.Scene();
    camera.position.set(...trail.home.at).add(new T.Vector3(0,1.62,0));
    const feet=()=>camera.position.clone().add(new T.Vector3(0,-1.62,0)).toArray();
    const models=[],calls=[],setting={checked:true};
    const prior=globalThis.document;
    globalThis.document={getElementById(id){assert.equal(id,'skyLamps');return setting}};
    function model(parts,x,y,z){
        const mesh=new T.InstancedMesh(new T.BoxGeometry(),new T.MeshBasicMaterial(),parts.length);
        mesh.position.set(x,y,z);mesh.visible=false;scene.add(mesh);models.push({mesh,parts});return mesh;
    }
    try{
        const ceremony=addVigil({camera,scene,cue(...args){calls.push(args)}},state,model,feet);
        ceremony.refresh();
        assert.equal(models.length,0);
        assert.equal(ceremony.ring(),false);
        state.bell=3;
        ceremony.refresh();
        assert.equal(models.length,2);
        assert.equal(models[1].parts,vigil.lamps[0][1]);
        for(let i=0;i<5;i++){state.realms[i]=2;ceremony.refresh()}
        assert.equal(models.length,7);
        assert.equal(ceremony.available(),false);
        state.realms[5]=2;
        ceremony.refresh();
        assert.equal(models.length,8);
        const bell=models[7].mesh;
        assert.equal(bell.visible,true);
        assert.equal(models[7].parts,vigil.bell);
        const snapshot=JSON.stringify(state);
        assert.equal(ceremony.ring(),true);
        assert.equal(ceremony.ring(),false);
        assert.equal(calls.length,1);
        assert.deepEqual(calls[0],['vigil',...vigil.at]);
        assert.equal(models.length,9);
        const sparks=models[8].mesh;
        assert.equal(sparks.count,140);
        ceremony.tick(.2);
        assert.notEqual(bell.rotation.z,0);
        assert.equal(sparks.visible,true);
        setting.checked=false;
        ceremony.tick(.1);
        assert.equal(sparks.visible,false);
        setting.checked=true;
        ceremony.tick(.1);
        assert.equal(sparks.visible,true);
        ceremony.tick(vigil.duration);
        assert.equal(ceremony.playing,false);
        assert.equal(bell.rotation.z,0);
        assert.equal(sparks.visible,false);
        assert.equal(JSON.stringify(state),snapshot);
        assert.equal(ceremony.ring(),true);
        camera.position.x+=60;
        ceremony.refresh();
        assert.equal(ceremony.playing,false);
        assert.equal(bell.visible,false);
        assert.equal(ceremony.ring(),false);
        assert.equal(JSON.stringify(state),snapshot);
    }finally{
        if(prior===undefined)delete globalThis.document;else globalThis.document=prior;
        for(const {mesh} of models){mesh.geometry.dispose();mesh.material.dispose()}
    }
});
