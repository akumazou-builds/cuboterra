// Comparação de uma vista fixa da enseada com perfis de navegador descartáveis.
const {webkit,chromium,devices}=require('playwright');
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),http=require('node:http');
const prefix=process.argv[2],touch=!process.argv.includes('--desktop');
const html=fs.readFileSync(path.join(__dirname,'../dist/iphone.html'));
assert.ok(html.equals(fs.readFileSync(path.join(__dirname,'../dist/index.html'))));
const server=http.createServer((_,res)=>{
    res.writeHead(200,{'Content-Type':'text/html; charset=utf-8'});
    res.end(html);
});
(async()=>{
    await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
    const browser=await (touch?webkit:chromium).launch({headless:true,timeout:10000,...touch?{}:{channel:'msedge',args:['--enable-gpu','--use-angle=d3d11']}});
    const timer=setTimeout(()=>browser.close(),50000);
    try{
        const page=await browser.newPage(touch?{...devices['iPhone 14'],viewport:{width:390,height:844},deviceScaleFactor:2}:{viewport:{width:1920,height:1080}});
        const errors=[];
        page.on('pageerror',e=>errors.push(e.message.slice(0,200)));
        page.on('console',m=>{if(m.type()==='error')errors.push(m.text().slice(0,300))});
        await page.addInitScript(()=>{
            const slots=Array(41).fill(null);
            slots[0]={id:260,n:2,hp:0};
            localStorage.setItem('cuboterra.014.world.1',JSON.stringify({
                seed:121126,version:1,slots,selected:0,creative:true,flying:true,biomeChunks:32,bell:3,realms:[2,2,2,2,2,2],
                location:'inicio',pose:[102.5,61.62,19.5,-.61,.085],hp:20,food:20,hour:9.5,boxes:{},enemies:[],edits:[],free:[],
                villagers:[[2,65,32],[14,65,32],[8,65,37]],stalls:Array(3).fill({trades:0,line:0,stock:Array(5).fill(4)})
            }));
        });
        const start=Date.now();
        await page.goto('http://127.0.0.1:'+server.address().port+'/');
        const ready=()=>page.waitForFunction(()=>window.cuboterra?.report().ready,null,{timeout:18000});
        await ready();
        if(touch)await page.tap('#begin');
        const capture=async id=>{
            await page.waitForTimeout(440);
            const {x,y,z,yaw,pitch,radius,chunks,horizon,triangles,calls,held}=await page.evaluate(()=>window.cuboterra.report());
            console.log(id,Date.now()-start,x,y,z,yaw,pitch,radius,chunks,horizon,triangles,calls);
            assert.equal(held,260);
            assert.equal(chunks,touch?113:797);
            if(prefix)await page.screenshot({path:prefix+id+'.png',scale:'css'});
        };
        await capture(touch?'Vertical':'Edge');
        if(touch){
            await page.setViewportSize({width:844,height:390});
            await capture('Horizontal');
        }
        await page.locator('#horizonChunks').evaluate(el=>{el.value='256';el.dispatchEvent(new Event('change'))});
        await page.waitForFunction(()=>window.cuboterra.report().horizon===4096,null,{timeout:7500});
        await capture('256');
        if(touch){
            const stick=await page.locator('#stick').boundingBox();
            await page.mouse.move(stick.x+stick.width/2,stick.y+3);
            await page.mouse.down();
            await page.waitForFunction(()=>window.cuboterra.report().x>113,null,{timeout:11000});
            await page.mouse.up();
        }else{
            await page.keyboard.down('w');
            await page.waitForFunction(()=>window.cuboterra.report().x>113,null,{timeout:11000});
            await page.keyboard.up('w');
        }
        await ready();
        await capture('Travessia');
        assert.deepEqual(errors,[]);
        console.log('PASS',touch?'WebKit':'Edge','enseada 121126 com 32 e 256 chunks de horizonte');
    }finally{clearTimeout(timer);await browser.close()}
})().catch(e=>{console.error(e.stack.slice(0,680));process.exitCode=1}).finally(()=>server.close());
