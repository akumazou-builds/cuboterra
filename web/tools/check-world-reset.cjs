// Real browser regression: only ephemeral localhost worlds and new browser contexts.
const {chromium,webkit,devices}=require('playwright');
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),http=require('node:http');
const args=process.argv.slice(2).filter(a=>!a.startsWith('--'));
const prefix=args[0],dist=args[1]||path.join(__dirname,'../dist');
const html=fs.readFileSync(path.join(dist,'index.html'));
assert.ok(html.equals(fs.readFileSync(path.join(dist,'iphone.html'))),'desktop and phone HTML must match');
const server=http.createServer((req,res)=>{res.writeHead(200,{'Content-Type':'text/html; charset=utf-8'});res.end(html)});
function witness(index){
    const slots=Array(41).fill(null),box=Array(27).fill(null);
    slots[35]={id:46,n:index===1?7:11,hp:0};
    box[0]={id:263,n:index===1?3:4,hp:0};
    return {seed:121126,version:1,slots,selected:0,creative:false,flying:true,biomeChunks:32,
        location:'voo',pose:[8.5,130.5,8.5,0,0],hp:index===1?12:14,food:7,hour:9,
        boxes:{'9,127,9':box},bell:1,realms:Array(6).fill(0),
        placed:9,collected:7,enemies:[],edits:[['9,127,9',27],['9,127,10',19]],free:[],
        villagers:[[2,65,32],[14,65,32],[8,65,37]],stalls:Array(3).fill({trades:0,line:0,stock:Array(5).fill(4)})};
}
async function run(touch){
    const name=touch?'WebKit':'Edge';
    const browser=await (touch?webkit:chromium).launch({headless:true,timeout:10000,
        ...touch?{}:{channel:'msedge',args:['--enable-gpu','--use-angle=d3d11']}});
    const timer=setTimeout(()=>browser.close(),85000);
    try{
        const p=await browser.newPage(touch?{...devices['iPhone 14'],viewport:{width:844,height:390},deviceScaleFactor:1}:
            {viewport:{width:1280,height:720}});
        const errors=[];
        p.on('pageerror',e=>errors.push(e.message.slice(0,240)));
        p.setDefaultTimeout(7000);
        await p.addInitScript(({touch,worlds})=>{
            if(sessionStorage.resetWitness)return;
            sessionStorage.resetWitness='1';
            localStorage.setItem('cuboterra.web.textureSize','32');
            localStorage.setItem('cuboterra.web.horizonChunks','32');
            localStorage.setItem('cuboterra.web.options.'+(touch?'touch':'desktop'),
                JSON.stringify({radius:2,viewMotion:0,dayMinutes:60,quality:0,master:0,music:0,sfx:0}));
            for(let i=0;i<worlds.length;i++)localStorage.setItem('cuboterra.014.world.'+(i+1),JSON.stringify(worlds[i]));
        },{touch,worlds:[witness(1),witness(2)]});
        const origin='http://127.0.0.1:'+server.address().port;
        const action=sel=>touch?p.locator(sel).tap():p.locator(sel).click();
        const report=()=>p.evaluate(()=>window.cuboterra.report());
        const raw=slot=>p.evaluate(slot=>localStorage.getItem('cuboterra.014.world.'+slot),slot);
        const opts=()=>p.evaluate(touch=>({
            settings:JSON.parse(localStorage.getItem('cuboterra.web.options.'+(touch?'touch':'desktop'))),
            horizon:localStorage.getItem('cuboterra.web.horizonChunks'),texture:localStorage.getItem('cuboterra.web.textureSize')
        }),touch);
        const scene=async()=>{
            await p.waitForFunction(()=>window.cuboterra?.report().playing&&window.cuboterra.report().ready,null,{timeout:22000});
            if(touch&&await p.locator('#begin').isVisible())await action('#begin');
        };
        const menu=async()=>{
            if(!(await p.locator('#pause').isVisible()))await action('#gear');
            await action('[data-panel="journey"]');
            assert.ok(await p.locator('#journey').isVisible());
        };
        const checkVisible=async ids=>{
            for(const id of ids){
                assert.equal(await p.locator('#'+id).count(),1,'duplicate or absent #'+id);
                assert.ok(await p.locator('#'+id).isVisible(),'hidden #'+id);
            }
        };
        const values=async ids=>{
            const found=[];
            for(const id of ids)found.push(await p.inputValue('#'+id));
            return found;
        };
        const slider=async(id,value)=>{
            assert.ok(await p.locator('#'+id).isVisible());
            await p.locator('#'+id).evaluate((el,value)=>{
                el.value=String(value);
                el.dispatchEvent(new Event('input',{bubbles:true}));
                el.dispatchEvent(new Event('change',{bubbles:true}));
            },value);
        };
        const screenshot=async(label,target)=>{
            if(!prefix)return;
            if(target)await p.locator(target).scrollIntoViewIfNeeded();
            await p.screenshot({path:prefix+name+label+'.png',scale:'css'});
        };
        const graphics=['horizonChunks','shader','fov','quality','resolution','radius','pace','cache','textureSize','presets','wave','detailedHorizon','clouds'];
        const checkOldWitness=save=>{
            assert.deepEqual(save.slots[35],{id:46,n:7,hp:0});
            assert.equal(save.hp,12);
            assert.equal(save.food,7);
            assert.equal(save.placed,9);
            assert.equal(save.collected,7);
            assert.equal(save.bell,1);
            assert.equal(save.edits.length,2);
            assert.equal(save.boxes['9,127,9'][0].n,3);
        };
        await p.goto(origin+'/?slot=1&touch='+(touch?1:0));
        await scene();
        const otherRaw=await raw(2);
        assert.equal(await raw(3),null);
        assert.equal((await report()).location,'voo');
        await menu();
        await checkVisible([...graphics,'newBiomes','createSlot','resetSlot']);
        const duplicateIds=await p.evaluate(()=>[...document.querySelectorAll('[id]')].map(el=>el.id)
            .filter((id,i,all)=>all.indexOf(id)!==i));
        assert.deepEqual(duplicateIds,[]);
        await slider('horizonChunks',48);
        await slider('fov',86);
        await p.selectOption('#shader','2');
        await p.selectOption('#textureSize','64');
        await p.waitForFunction(()=>window.cuboterra.report().textureSize===64);
        await p.selectOption('#newBiomes','64');
        assert.deepEqual(await values(['horizonChunks','shader','fov','textureSize','newBiomes']),['48','2','86','64','64']);
        await screenshot('MundoVideo','#horizonChunks');
        if(touch){
            await p.setViewportSize({width:390,height:740});
            await checkVisible([...graphics,'createSlot','resetSlot']);
            await screenshot('MundoRetrato','#horizonChunks');
            await p.setViewportSize({width:844,height:390});
        }
        const expectedOpts=await opts();
        assert.equal(expectedOpts.horizon,'48');
        assert.equal(expectedOpts.settings.shader,2);
        assert.equal(expectedOpts.settings.fov,86);
        assert.equal(expectedOpts.texture,'64');
        // Existing occupied slots remain when creating the third.
        await action('#createSlot');
        await p.waitForURL(url=>url.searchParams.get('slot')==='3');
        await scene();
        await p.waitForFunction(()=>window.cuboterra.report().horizon===48*16,null,{timeout:15000});
        assert.equal((await report()).biomeChunks,64);
        assert.equal((await report()).fov,86);
        assert.equal((await report()).textureSize,64);
        assert.equal(await raw(2),otherRaw);
        checkOldWitness(JSON.parse(await raw(1)));
        await menu();
        await checkVisible([...graphics,'resetSlot']);
        assert.equal(await p.locator('#createSlot').isVisible(),false,'no slot is free');
        assert.deepEqual(await values(['horizonChunks','shader','fov','textureSize']),['48','2','86','64']);
        // The dedicated tabs preserve actual controls as well.
        await action('[data-panel="video"]');
        await checkVisible(['horizonChunks','shader','textureSize']);
        assert.deepEqual(await values(['horizonChunks','shader']),['48','2']);
        await action('[data-panel="effects"]');
        await checkVisible(['presets','wave','detailedHorizon']);
        await action('[data-panel="journey"]');
        await action('#save');
        const freshBefore=await raw(3);
        assert.ok(freshBefore);
        await p.selectOption('#worldSlot','1');
        await p.waitForURL(url=>url.searchParams.get('slot')==='1');
        await scene();
        await menu();
        await checkVisible(['resetSlot','horizonChunks','shader']);
        checkOldWitness(JSON.parse(await raw(1)));
        assert.equal(await p.locator('#resetPrompt').isVisible(),false);
        await action('#resetSlot');
        await checkVisible(['resetPrompt','cancelReset','confirmReset']);
        await screenshot('Confirma','#resetPrompt');
        await action('#cancelReset');
        assert.equal(await p.locator('#resetPrompt').isVisible(),false);
        checkOldWitness(JSON.parse(await raw(1)));
        assert.equal((await report()).location,'voo');
        assert.equal((await report()).health,12);
        // Reset only the active slot. Autosave/pagehide must not resurrect it.
        await action('#resetSlot');
        await action('#confirmReset');
        await p.waitForFunction(()=>{
            const s=window.cuboterra?.report();
            return s?.ready&&s.playing&&s.health===20&&s.location==='inicio'&&s.placed===0&&s.collecting===0&&!s.flying;
        },null,{timeout:22000});
        if(touch&&await p.locator('#begin').isVisible())await action('#begin');
        await menu();
        assert.equal(await p.inputValue('#worldSlot'),'1');
        await action('#save');
        const fresh=JSON.parse(await raw(1));
        assert.equal(fresh.hp,20);
        assert.equal(fresh.food,20);
        assert.equal(fresh.slots[35],null);
        assert.deepEqual(fresh.edits,[]);
        assert.deepEqual(fresh.boxes,{});
        assert.equal(fresh.placed,0);
        assert.equal(fresh.collected,0);
        assert.equal(fresh.bell,0);
        assert.deepEqual(fresh.realms,Array(6).fill(0));
        assert.equal(await raw(2),otherRaw,'slot 2 must be byte-identical');
        // Slot 3 may have received a pagehide save on switching from it, so compare stable contents.
        const third=JSON.parse(await raw(3)),thirdBefore=JSON.parse(freshBefore);
        assert.deepEqual(third.slots,thirdBefore.slots);
        assert.deepEqual(third.edits,thirdBefore.edits);
        assert.equal(third.biomeChunks,64);
        assert.deepEqual(await opts(),expectedOpts,'personal graphics settings must survive');
        assert.deepEqual(await values(['horizonChunks','shader','fov','textureSize']),['48','2','86','64']);
        await p.reload();
        await scene();
        assert.equal((await report()).location,'inicio');
        assert.equal((await report()).health,20);
        assert.equal((await report()).biomeChunks,fresh.biomeChunks);
        await menu();
        await checkVisible(['resetSlot','horizonChunks','shader']);
        assert.deepEqual(await values(['horizonChunks','shader','fov','textureSize']),['48','2','86','64']);
        assert.equal(await raw(2),otherRaw);
        assert.deepEqual(errors,[]);
        console.log('PASS '+name+' world graphics in Mundo and standalone tabs, 64-biome creation, canceled reset, confirmed slot-only reset, preferences and reload');
    }finally{clearTimeout(timer);await browser.close()}
}
(async()=>{
    await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
    for(const touch of process.argv.includes('--desktop')?[false]:process.argv.includes('--phone')?[true]:[false,true])await run(touch);
})().catch(e=>{console.error(e.stack);process.exitCode=1}).finally(()=>server.close());
