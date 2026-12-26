import test from 'node:test';
import assert from 'node:assert/strict';
import {inventory,stack,smelting,smelt} from '../src/inventory.js';

test('Fornalha recebe minério e combustível, protege a saída e deixa retirar com Shift',()=>{
    const inv=inventory(),oven=[null,null,null],hand=inv.hand(oven);
    inv.slots[9]=stack(12,2);inv.slots[10]=stack(8,3);inv.slots[11]=stack(260,4);
    for(const i of [9,10,11])hand.click(i,false,true);
    assert.deepEqual(oven,[stack(12,2),stack(8,3),null]);
    assert.equal(inv.slots[11].n,4);
    const copper=smelting.find(([item])=>item===260);
    assert.equal(smelt(oven,copper),true);
    assert.deepEqual(oven,[stack(12,1),stack(8,2),stack(260,1)]);
    hand.click(43,false,true);
    assert.equal(inv.slots[11].n,5);
    assert.equal(oven[2],null);
    oven[2]=stack(260,64);
    assert.equal(smelt(oven,copper),false);
    assert.equal(oven[0].n,1);
});

test('Direito pega a metade maior de 9, distribui e guarda o saldo sem duplicar',()=>{
    const inv=inventory(),hand=inv.hand();
    inv.slots[9]=stack(3,9);
    hand.click(9,true);
    assert.equal(hand.held.n,5);
    assert.equal(hand.visible(9).n,4);
    assert.equal(inv.slots[9].n,9);
    hand.click(10,true);
    hand.click(10,true);
    assert.equal(hand.held.n,3);
    hand.click(11);
    assert.equal(hand.held,null);
    assert.deepEqual(inv.slots.slice(9,12).map(item=>item.n),[4,2,3]);
    hand.click(11,true);
    hand.cancel();
    assert.equal(inv.count(3),9);
});

test('Shift viaja entre baú e mochila e respeita o espaço restante',()=>{
    const inv=inventory(),chest=Array(27).fill(null),hand=inv.hand(chest);
    chest[0]=stack(260,8);
    for(let i=0;i<36;i++)inv.slots[i]=stack(260,64);
    inv.slots[20].n=61;
    hand.click(41,false,true);
    assert.equal(chest[0].n,5);
    hand.click(41,false,true);
    assert.equal(chest[0].n,5);
    hand.click(20,false,true);
    assert.equal(chest[0].n,64);
    assert.equal(chest[1].n,5);
    assert.equal(inv.slots[20],null);
    assert.equal(hand.held,null);
});

test('Shift entre barra e mochila preserva durabilidade e direito não troca itens diferentes',()=>{
    const inv=inventory(),hand=inv.hand();
    inv.slots[2]=stack(267);
    inv.slots[2].hp=7;
    inv.slots[10]=stack(3,4);
    hand.click(2,false,true);
    assert.equal(inv.slots[9].hp,7);
    hand.click(10,true);
    hand.click(9,true);
    assert.equal(hand.held.n,2);
    assert.equal(inv.slots[9].hp,7);
    hand.click(10);
    hand.click(9,false,true);
    assert.equal(inv.slots[0].hp,7);
    assert.equal(inv.count(3),4);
});
