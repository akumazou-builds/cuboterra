const { chromium } = require('playwright');
const { resolve } = require('node:path');
const { pathToFileURL } = require('node:url');
const assert=require('node:assert/strict');
const path=file=>resolve(__dirname,'../dist',file);

async function run() {
    const browser=await chromium.launch({headless:true,channel:'msedge',args:['--enable-gpu','--use-angle=d3d11']});
    try {
        const page=await browser.newPage({viewport:{width:1280,height:720}});
        const errors=[];
        page.on('console',m=>{if(m.type()==='error'){errors.push(m.text());console.error(m.text().slice(0,700))}});
        page.on('pageerror',e=>{errors.push(e.message);console.error(e.message)});
        const state=()=>page.evaluate(()=>window.cuboterra.report());
        const ready=()=>page.waitForFunction(()=>window.cuboterra?.report().ready && window.cuboterra.report().playing,null,{timeout:16000});
        const snap=async name=>{
            await ready();
            await page.waitForTimeout(name==='inicio'?820:180);
            console.log(name,JSON.stringify(await state()));
            await page.screenshot({path:path(name+'.png')});
        };
        await page.goto(pathToFileURL(path('index.html')).href);
        await snap('inicio');
        await page.mouse.click(640,360);
        await page.waitForFunction(()=>document.pointerLockElement===document.querySelector('canvas'),null,{timeout:2600});
        for (const [key,name] of [['i','ilha'],['g','mina'],['v','voo'],['r','clareira']]) {
            await page.keyboard.press(key);
            await snap(name);
            assert.equal((await state()).location,name==='clareira'?'inicio':name);
        }
        await page.keyboard.press('n');
        await page.waitForTimeout(800);
        await snap('noite');
        assert.ok((await state()).day<.3);
        await page.keyboard.press('n');
        await page.keyboard.press('f');
        assert.equal((await state()).flying,true);
        await page.keyboard.down('w');
        await page.waitForTimeout(200);
        await page.keyboard.up('w');
        assert.ok((await state()).z<11);
        await page.keyboard.press('r');
        await page.keyboard.down('ArrowDown');
        await page.waitForFunction(()=>window.cuboterra.report().pitch<-.9,null,{timeout:3000});
        await page.keyboard.up('ArrowDown');
        assert.ok((await state()).hit);
        await page.mouse.click(640,360);
        await ready();
        assert.equal((await state()).collecting,1);
        await page.keyboard.press('3');
        await page.mouse.click(640,360,{button:'right'});
        await ready();
        await snap('edicao');
        assert.equal((await state()).hit,65);
        assert.equal((await state()).placed,1);
        await page.evaluate(()=>document.exitPointerLock());
        await page.waitForFunction(()=>window.cuboterra.report().paused);
        await page.locator('#life').uncheck();
        assert.equal((await state()).activeLife,false);
        await page.setViewportSize({width:820,height:590});
        await page.keyboard.press('Escape');
        await page.keyboard.press('r');
        await page.keyboard.press('F3');
        await snap('resize');
        assert.equal(await page.locator('canvas').evaluate(el=>el.width),820);
        assert.equal(errors.length,0);
        console.log('PASS');
    } finally {
        await browser.close();
    }
}
run().catch(e=>{console.error(e);process.exitCode=1});
