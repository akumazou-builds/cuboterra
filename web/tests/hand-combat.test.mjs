import test from 'node:test';
import assert from 'node:assert/strict';
import {attackSpec,attackRecovery} from '../src/adventure.js';

test('melee follows Godot damage and preferred/secondary timing for known tools',()=>{
    const cases=[[undefined,1,.45],[267,2,1.1],[269,4,1.1],[270,3,1.7],[272,5,1.7],[273,1.5,.8],[275,3.5,.8],[276,4,1],[278,6,1]];
    for(const [id,damage,other] of cases){
        assert.deepEqual(attackSpec(id,2),{hand:0,damage,cooldown:.45});
        assert.deepEqual(attackSpec(id,36),{hand:1,damage:damage*.7,cooldown:other});
    }
});
test('bow keeps native 5 damage and .85 seconds in both hands',()=>{
    assert.deepEqual(attackSpec(361,0),{hand:0,damage:5,cooldown:.85});
    assert.deepEqual(attackSpec(361,36),{hand:1,damage:5,cooldown:.85});
});
test('hand switching or selecting another weapon cannot clear that hand timer',()=>{
    const timers=attackRecovery(),ax=attackSpec(272,36),bow=attackSpec(361,36),sword=attackSpec(278,0);
    assert.ok(timers.ready(ax)&&timers.ready(sword));
    timers.consume(ax);
    assert.equal(timers.ready(bow),false);
    assert.equal(timers.ready(sword),true);
    timers.consume(sword);timers.tick(.45);
    assert.ok(timers.ready(sword));assert.equal(timers.ready(ax),false);
    timers.tick(1.25);
    assert.ok(timers.ready(ax)&&timers.ready(bow));
});
