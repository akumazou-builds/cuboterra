import test from 'node:test';
import assert from 'node:assert/strict';
import art from '../../assets/living/energy_models.json' with {type:'json'};
import icons from '../../assets/living/energy_items.json' with {type:'json'};
import {energyModels} from '../src/energy-models.js';
import {inventory,validItem,stack,recipes,recipeNeedsBench} from '../src/inventory.js';
import {names,tiles} from '../src/blocks.js';

const radius=parts=>Math.max(...parts.flatMap(([x,y,z,w,h,d,a])=>[-1,1].flatMap(s=>[-1,1].map(t=>Math.hypot(y+s*h/2*Math.cos(a)-t*d/2*Math.sin(a),z+s*h/2*Math.sin(a)+t*d/2*Math.cos(a))))));

test('três pás opcionais e roda circular respeitam suas áreas de giro',()=>{
    assert.equal(art.windBlades.length,3);
    assert.ok(art.windBlades.every(b=>b.length>1&&radius(b)<=3.5));
    assert.ok(radius(art.hydroWheel)<=1.5);
    assert.ok(radius(art.hydroWheel)>1.35);
    assert.ok(art.windHub.length>3&&art.machineAxle.length>0&&art.machineBody.length>0);
});

test('catálogo usa a pá de moinho existente, três receitas novas e as imagens distintas',()=>{
    for(const [id,tile] of [[440,367],[442,369],[443,370]]){
        assert.equal(tiles[id],tile);
        assert.ok(names[id]);
        assert.ok(validItem(stack(id,3)));
        const pixels=icons.icons[tile-367];
        assert.equal(pixels.length,16);
        assert.ok(pixels.every(row=>row.length===16));
        assert.ok(pixels.join('').split('').filter(c=>c!=='.').length>30);
        const inv=inventory();
        const [,n,cost]=recipes.find(r=>r[0]===id);
        for(const [ingredient,count] of cost)assert.ok(inv.add(ingredient,count));
        assert.ok(inv.exchange(cost,id,n));
        assert.equal(inv.count(id),n);
        for(const [ingredient] of cost)assert.equal(inv.count(ingredient),0);
    }
    assert.equal(tiles[439],366);
    assert.ok(recipes.some(([id])=>id===439));
    assert.equal(names[441],undefined);
    assert.ok(recipeNeedsBench(440)&&recipeNeedsBench(442)&&!recipeNeedsBench(443));
});

test('render das pás incompletas, eixo parado, rotor eólico e roda giram no eixo local X',()=>{
    const wind=[0,70,0,1,0], hydro=[8,70,0,4,0];
    const windKey='0,70,0', hydroKey='8,70,0';
    const grid={statuses:new Map([[windKey,{row:wind}],[hydroKey,{row:hydro}]]),devices:new Map([[windKey,[0,70,0,1,1,0,0]],[hydroKey,[8,70,0,4,2,0,0]]]), outputs:new Map(), intakes:new Map(),hydraulicDirections:new Map([[hydroKey,1]])};
    const made=[];
    function model(parts,x,y,z){
        const mesh={parts,x,y,z,rotation:{x:0,y:0},removeFromParent(){},dispose(){this.disposed=true},rotateX(a){this.rotation.x+=a},rotateY(a){this.rotation.y+=a}};
        made.push(mesh);return mesh;
    }
    const alive=()=>made.filter(x=>!x.disposed);
    const render=energyModels(model,{block(){return 0}},grid);
    const rotor=()=>alive().find(m=>m.x===1.5&&m.parts.length>=art.windHub.length&&m.parts!==art.machineAxle);
    for(let blades=0;blades<=3;blades++){
        grid.devices.get(windKey)[5]=blades;render.sync();render.animate(1);
        assert.equal(rotor().parts.length,art.windHub.length+art.windBlades.slice(0,blades).flat().length);
        assert.equal(rotor().rotation.x,0);
        assert.equal(rotor().rotation.y,0);
    }
    const wheel=alive().find(m=>m.parts===art.hydroWheel);
    assert.equal(wheel.rotation.y,Math.PI/2);
    assert.equal(wheel.z,-.5);
    const axle=alive().find(m=>m.x===1.5&&m.parts===art.machineAxle);
    grid.outputs.set(windKey,3);grid.outputs.set(hydroKey,4);render.sync();render.animate(1);
    assert.ok(rotor().rotation.x>0&&wheel.rotation.x>0);
    assert.equal(axle.rotation.x,0);
    const angle=rotor().rotation.x;
    grid.outputs.set(windKey,0);render.sync();render.animate(2);
    assert.equal(rotor().rotation.x,angle);
    grid.statuses.delete(windKey);render.sync();assert.ok(axle.disposed);
});
