import test from 'node:test';
import assert from 'node:assert/strict';
import {inventory,smelting} from '../src/inventory.js';
import {createMarket} from '../src/market.js';
import village from '../../assets/living/village.json' with {type:'json'};
import {generate,MIN_Y} from '../src/terrain.js';
import {tiles,blockIndex} from '../src/blocks.js';
import {readFileSync} from 'node:fs';

test('a vila tem três comerciantes em posições livres e itens localizados',()=>{
    const dictionary=new Map(readFileSync(new URL('../../assets/i18n/front_end.tsv',import.meta.url),'utf8')
        .trimEnd().split(/\r?\n/).map(row=>row.split('\t')).map(([key,...other])=>[key,other]));
    assert.equal(village.people.length,3);
    for (const person of village.people) {
        const [x,y,z]=person.at;
        const {blocks}=generate(x>>4,z>>4);
        assert.notEqual(blocks[blockIndex(x,y-1,z,MIN_Y)],0);
        for(let d=0;d<2;d++)assert.equal(blocks[blockIndex(x,y+d,z,MIN_Y)],0);
        for(const msg of [...person.lines,person.job,...Object.values(village.items)]) {
            assert.equal(dictionary.get(msg)?.filter(Boolean).length,3,msg);
        }
        for(const [cost,n,gain,q] of person.offers) {
            assert.ok(tiles[cost] && tiles[gain] && q>0 && n>0);
        }
    }
});

test('a oferta final exige duas trocas, os estoques só voltam de manhã',()=>{
    const market=createMarket(village.people);
    assert.equal(market.available(0,4),'locked');
    assert.equal(market.trade(0,0),false);
    for(let n=0;n<2;n++)assert.equal(market.trade(0,1),true);
    assert.equal(market.bag[15],24);
    assert.equal(market.bag[260],0);
    assert.equal(market.trade(0,1),false);
    market.bag[260]=9;
    assert.equal(market.trade(0,4),true);
    assert.equal(market.trade(0,1),true);
    assert.equal(market.trade(0,1),true);
    assert.equal(market.available(0,1),'empty');
    assert.equal(market.available(1,4),'locked');
    market.dawn();
    assert.equal(market.available(0,1),'ready');
    assert.equal(market.available(0,4),'ready');
});

test('um bloco gratuito recolhido não vira crédito para o mercado',()=>{
    const market=createMarket(village.people);
    const cell=[4,65,33];
    market.place(cell);
    assert.equal(market.mine(cell,65),0);
    assert.equal(market.bag[65],undefined);
    assert.equal(market.mine([4,64,33],65),1);
});

test('cada profissão negocia lingotes e exige fundição do cobre bruto',()=>{
    for(let i=0;i<village.people.length;i++){
        const inv=inventory(),market=createMarket(village.people,inv);
        inv.add(12,3);inv.add(8);
        assert.equal(market.trade(i,1),false);
        const [id,n,cost]=smelting.find(([item])=>item===260);
        assert.ok(inv.exchange(cost,id,n));
        assert.ok(market.trade(i,1));
        assert.equal(inv.count(12),2);
        const [input,amount]=village.people[i].offers[0];
        inv.add(input,amount);
        assert.ok(market.trade(i,0));
        assert.equal(inv.count(260),1);
    }
});
