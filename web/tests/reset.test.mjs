import test from 'node:test';
import assert from 'node:assert/strict';
import {createSaveSession,readSave,saveKey,writeSave,resolveSaveSlot} from '../src/saves.js';

const clean=()=>({seed:121126,version:1,slots:Array(41).fill(null),selected:0,creative:false,
    pose:[0,65,0,2,-.1],hp:20,food:20,hour:9,boxes:{},enemies:[],edits:[],free:[],
    villagers:Array(3).fill([0,65,0]),stalls:Array(3).fill({trades:0,line:0,stock:Array(5).fill(1)})});
function store(){
    const map=new Map(),calls=[];
    return {map,calls,getItem(k){return map.get(k)??null},setItem(k,v){calls.push(['set',k]);map.set(k,v)},
        removeItem(k){calls.push(['remove',k]);map.delete(k)}};
}
test('Reset removes only one selected normal world; pre-confirm and cancelled prompt never delete',()=>{
    const db=store(),keys=[saveKey('1',false),saveKey('2',false),saveKey('3',false),saveKey('2',true)];
    const old={...clean(),edits:[['-1,64,-1',15]],bell:2};
    for(const key of keys)writeSave(key,old,db);
    db.setItem('cuboterra.web.textureSize','64');
    const current=keys[1],session=createSaveSession(current,db);
    const before=[...db.map];
    assert.ok(session.canReset);
    assert.equal(session.resetting,false);
    // Opening or cancelling the confirmation does not call reset().
    assert.deepEqual([...db.map],before);
    session.reset();
    assert.equal(session.resetting,true);
    assert.equal(db.getItem(current),null);
    for(const key of [keys[0],keys[2],keys[3]])assert.deepEqual(readSave(key,db),old);
    assert.equal(db.getItem('cuboterra.web.textureSize'),'64');
    const removals=db.calls.filter(([action])=>action==='remove');
    session.reset();
    assert.deepEqual(db.calls.filter(([action])=>action==='remove'),removals);
});
test('Old callback cannot resurrect reset progress; fresh session can save same exact demo slot',()=>{
    const db=store(),key=saveKey('1',true),normal=saveKey('1',false);
    const old={...clean(),edits:[['-1,64,-1',15]],bell:2};
    writeSave(key,old,db);writeSave(normal,old,db);
    const session=createSaveSession(key,db);
    assert.ok(session.write(old));
    const remove=db.removeItem.bind(db);
    db.removeItem=k=>{
        assert.equal(session.resetting,true);
        assert.equal(session.write(old),false);
        remove(k);
    };
    session.reset();
    assert.equal(session.write(old),false);
    assert.equal(db.getItem(key),null);
    assert.deepEqual(readSave(normal,db),old);
    const reopened=createSaveSession(key,db);
    assert.equal(reopened.resetting,false);
    assert.ok(reopened.write(clean()));
    assert.deepEqual(readSave(key,db),clean());
    assert.equal(session.write(old),false);
    assert.deepEqual(readSave(key,db),clean());
});
test('Blocked storage access or removal retains original progress and releases suppression',()=>{
    for(const operation of ['getItem','removeItem']){
        const db=store(),key=saveKey('3',true),old=clean();
        writeSave(key,old,db);
        const session=createSaveSession(key,db),before=db.map.get(key);
        db[operation]=()=>{throw Error('Storage blocked')};
        assert.throws(()=>session.reset(),/Storage blocked/);
        assert.equal(session.resetting,false);
        assert.equal(db.map.get(key),before);
        assert.ok(session.write({...old,hp:7}));
        assert.equal(JSON.parse(db.map.get(key)).hp,7);
    }
});
test('A malformed save slot or settings key can never be reset',()=>{
    const db=store();
    for(const key of ['cuboterra.web.textureSize',saveKey('01',false),saveKey('4',false),saveKey('demo.2',true),saveKey('2x',false)]){
        db.setItem(key,'untouched');
        const session=createSaveSession(key,db);
        assert.equal(session.canReset,false);
        assert.throws(()=>session.reset(),/Invalid world slot/);
        assert.equal(db.getItem(key),'untouched');
    }
    assert.ok(!db.calls.some(([action])=>action==='remove'));
});

test('Missing or invalid query slot resolves to the visible slot I',()=>{
    for(const slot of [null,undefined,'','4','01','demo.1','1x'])assert.equal(resolveSaveSlot(slot),'1');
    for(const slot of ['1','2','3'])assert.equal(resolveSaveSlot(slot),slot);
});
