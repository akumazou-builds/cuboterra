import test from 'node:test';
import assert from 'node:assert/strict';
import {inventory,stack,validItem,recipes,foodValue,eatFood,harvestDrop,recipeNeedsBench} from '../src/inventory.js';
import {names,tiles,plant,solid} from '../src/blocks.js';

const cases=[
    [367,187,5,[[71,3]]],
    [368,188,9,[[263,2],[71,2]]],
    [369,189,7,[[266,2],[71,2]]],
    [370,190,8,[[49,1],[50,1],[71,1]]]
];
test('Food item IDs, atlas tiles, recipes and hunger values match Godot',()=>{
    for(const [id,tile,value,cost] of cases){
        assert.ok(names[id]);
        assert.equal(tiles[id],tile);
        assert.equal(foodValue(id),value);
        assert.ok(validItem(stack(id,64)));
        assert.deepEqual(recipes.find(r=>r[0]===id),[id,1,cost]);
        const inv=inventory();
        for(const [ingredient,n] of cost)assert.ok(inv.add(ingredient,n));
        assert.ok(inv.exchange(cost,id,1,false));
        for(const [ingredient,n] of cost)assert.equal(inv.count(ingredient),n);
        assert.ok(inv.exchange(cost,id,1));
        for(const [ingredient] of cost)assert.equal(inv.count(ingredient),0);
        assert.equal(inv.count(id),1);
        assert.equal(inv.exchange(cost,id,1),false);
    }
    assert.ok(recipeNeedsBench(367));
    assert.ok(!recipeNeedsBench(368)&&!recipeNeedsBench(369)&&!recipeNeedsBench(370));
});
test('Only hunger rises and exactly one item is consumed, including offhand',()=>{
    for(const [id,value] of [[263,4],[264,3],[265,8],[266,2],...cases.map(([id,,v])=>[id,v])]){
        const inv=inventory(),slot=36;
        inv.slots[slot]=stack(id,2);
        const state={food:0,hp:11,creative:false};
        assert.ok(eatFood(inv,state,slot));
        assert.deepEqual(state,{food:value,hp:11,creative:false});
        assert.equal(inv.slots[slot].n,1);
        state.food=19;
        assert.ok(eatFood(inv,state,slot));
        assert.equal(state.food,20);
        assert.equal(inv.slots[slot],null);
    }
});
test('Creative, fully fed and non-food use do not spend food',()=>{
    const inv=inventory(),state={food:20,hp:7,creative:false};
    inv.slots[0]=stack(368,2);
    assert.equal(eatFood(inv,state,0),false);
    state.creative=true;state.food=0;
    assert.equal(eatFood(inv,state,0),false);
    assert.equal(inv.slots[0].n,2);
    assert.equal(state.hp,7);
    inv.slots[0]=stack(71,3);
    state.creative=false;
    assert.equal(eatFood(inv,state,0),false);
    assert.equal(inv.slots[0].n,3);
});
test('Berries and wheat are sourced with stable Godot IDs and plant shapes',()=>{
    assert.equal(tiles[266],58);
    assert.equal(tiles[71],244);
    assert.equal(tiles[33],40);
    assert.ok(names[266]&&names[71]&&names[33]);
    assert.ok(validItem(stack(266,64))&&validItem(stack(71,64)));
    assert.ok(plant(33)&&plant(71));
    assert.ok(!solid(33)&&!solid(71));
    assert.deepEqual(harvestDrop(33,1,false),[266,2]);
    assert.deepEqual(harvestDrop(33,1,true),[33,1]);
    assert.deepEqual(harvestDrop(71,1,false),[71,1]);
});
