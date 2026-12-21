const { chromium } = require('playwright');
const { pathToFileURL } = require('node:url');
const { writeFileSync } = require('node:fs');
const { resolve } = require('node:path');
const uncapped = process.argv.includes('--uncapped');
const name = uncapped ? 'livre' : 'normal';
const local = file => resolve(__dirname,'../dist',file);

async function test() {
    const browser = await chromium.launch({
        channel:'msedge',headless:true,
        args:['--enable-gpu','--use-angle=d3d11',
            ...(uncapped ? ['--disable-frame-rate-limit','--disable-gpu-vsync'] : [])]
    });
    try {
        const page = await browser.newPage({viewport:{width:1920,height:1080},deviceScaleFactor:1});
        page.on('pageerror',e=>console.error(e.message));
        page.on('console',m=>{if(m.type()==='error')console.error(m.text().slice(0,1000))});
        await page.goto(pathToFileURL(local('comparar.html')).href);
        await page.waitForFunction(()=>window.benchmark || window.failure,null,{timeout:20000});
        const device=await page.evaluate(()=>window.failure || window.benchmark.device);
        console.log(device);
        if (typeof device==='string' || /swiftshader|llvmpipe/i.test(device.gpu) || device.msaa!==4)
            throw Error('Renderizador ou MSAA incompatível.');
        await page.evaluate(()=>window.benchmark.reset());
        await page.screenshot({path:local('web-'+name+'.png')});
        if (process.argv.includes('--preview')) return;
        const result = await Promise.race([
            page.evaluate(()=>window.benchmark.run()),
            new Promise((_,reject)=>setTimeout(()=>reject(Error('Tempo esgotado')),14000).unref())
        ]);
        result.browser=browser.version();
        result.uncapped=uncapped;
        writeFileSync(local(name+'.json'),JSON.stringify(result));
        console.log(name,result.samples.map(s=>1000*s.ms.length/s.ms.reduce((a,b)=>a+b)));
    } finally {
        await browser.close();
    }
}
test().catch(e=>{console.error(e);process.exitCode=1});
