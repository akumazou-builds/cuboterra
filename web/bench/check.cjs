const { resolve } = require('node:path');
const { readFileSync } = require('node:fs');
const { createHash } = require('node:crypto');
const assert = require('node:assert/strict');
const read = name=>readFileSync(resolve(__dirname,'../dist',name));
const scene=JSON.parse(read('scene.json'));
const sha=createHash('sha256').update(read('scene.bin')).digest('hex');
const table=[];
function summarize(name,view,sample) {
    const ms=sample.ms.slice().sort((a,b)=>a-b);
    const n=ms.length;
    assert.ok(ms.every(v=>Number.isFinite(v) && v>0));
    table.push({teste:name,vista:view,quadros:n,
        fps:(n*1000/ms.reduce((a,b)=>a+b)).toFixed(1),
        p50:ms[Math.floor(n*.5)].toFixed(2),p95:ms[Math.floor(n*.95)].toFixed(2)});
}
for (const name of ['native','livre','normal']) {
    const result=JSON.parse(read(name+'.json'));
    assert.equal(result.samples.length,2);
    if (name!=='native') {
        assert.equal(result.msaa,4);
        assert.equal(result.sha256,sha);
        assert.equal(result.width,scene.width);
        assert.equal(result.height,scene.height);
        assert.equal(result.seed,scene.seed);
    }
    result.samples.forEach((s,i)=>{
        assert.equal(s.ms.length,scene.frames);
        assert.equal(s.counts.length,scene.frames);
        for(const counts of s.counts) assert.deepEqual(counts,[scene.surfaces.length,scene.triangles]);
        summarize(name,i?'giro':'fixa',s);
    });
}
for(const name of ['live','live-normal']) {
    const result=JSON.parse(read(name+'.json'));
    assert.equal(result.samples.length,3);
    assert.equal(result.msaa,4);
    assert.equal(result.width,1920);
    assert.equal(result.height,1080);
    for(const sample of result.samples) {
        assert.equal(sample.ms.length,120);
        assert.ok(sample.activeLife && sample.chunks===797 && sample.ready && !sample.paused);
        summarize(name,sample.location,sample);
    }
}
console.log('Seed',scene.seed,'· SHA-256',sha);
console.table(table);
