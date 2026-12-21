const { chromium } = require('playwright');
const { createServer } = require('node:http');
const { once } = require('node:events');
const { readFileSync,writeFileSync } = require('node:fs');
const { resolve } = require('node:path');
const path=file=>resolve(__dirname,'../dist',file);
async function main() {
    const normal=process.argv.includes('--normal');
    const html=readFileSync(path('index.html'));
    const server=createServer((req,res)=>{
        if(req.url!=='/') return res.writeHead(204).end();
        res.writeHead(200,{'Content-Type':'text/html;charset=utf-8'});
        res.end(html);
    });
    server.listen(0,'127.0.0.1');
    await once(server,'listening');
    let browser;
    try {
        browser=await chromium.launch({channel:'msedge',headless:true,
            args:['--enable-gpu','--use-angle=d3d11',...(normal ? [] : ['--disable-frame-rate-limit','--disable-gpu-vsync'])]});
        const page=await browser.newPage({viewport:{width:1920,height:1080}});
        await page.goto('http://127.0.0.1:'+server.address().port);
        const ready=()=>page.waitForFunction(()=>window.cuboterra?.report().ready && window.cuboterra.report().playing,null,{timeout:15000});
        await ready();
        const result=await page.evaluate(()=>{
            const gl=document.querySelector('canvas').getContext('webgl2');
            const ext=gl.getExtension('WEBGL_debug_renderer_info');
            return {gpu:gl.getParameter(ext.UNMASKED_RENDERER_WEBGL),msaa:gl.getParameter(gl.SAMPLES),
                width:gl.drawingBufferWidth,height:gl.drawingBufferHeight,loadedMs:performance.now(),samples:[]};
        });
        console.log(result);
        if (!/RX 7600/.test(result.gpu) || result.msaa!==4) throw Error('GPU/MSAA diferente');
        for(const key of ['r','i','v']) {
            await page.keyboard.press(key);
            await ready();
            const sample=await page.evaluate(async ()=>{
                const next=()=>new Promise(resolve=>requestAnimationFrame(()=>resolve(performance.now())));
                for(let i=0;i<40;i++) await next();
                const ms=[];
                let last=await next();
                for(let i=0;i<120;i++) {
                    const now=await next();
                    ms.push(now-last);
                    last=now;
                }
                return {...window.cuboterra.report(),ms};
            });
            if (!sample.ready || !sample.activeLife || sample.chunks!==797) throw Error('Cena incompleta');
            console.log(sample.location,120000/sample.ms.reduce((a,b)=>a+b),sample.calls,sample.triangles);
            result.samples.push(sample);
            if(normal) await page.screenshot({path:path('vista-'+key+'.png')});
        }
        result.browser=browser.version();
        result.uncapped=!normal;
        writeFileSync(path(normal?'live-normal.json':'live.json'),JSON.stringify(result));
    } finally {
        await browser?.close();
        server.close();
    }
}
main().catch(e=>{console.error(e);process.exitCode=1});
