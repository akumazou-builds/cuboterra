// A fixture representa uma partida após Odran. Nunca abre o perfil do jogador.
const {chromium,webkit,devices}=require('playwright');
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),http=require('node:http');
const dist=process.argv[3]||path.join(__dirname,'../dist');
const pages=['index.html','iphone.html'].map(f=>fs.readFileSync(path.join(dist,f)));
assert.ok(pages[0].equals(pages[1]));
const server=http.createServer((req,res)=>{
    res.writeHead(200,{'Content-Type':'text/html; charset=utf-8'});
    res.end(pages[Number(req.url==='/iphone.html')]);
});

async function run(touch){
    const name=touch?'WebKit':'Edge';
    const browser=await (touch?webkit:chromium).launch({
        headless:true,timeout:10000,...touch?{}:{channel:'msedge',args:['--enable-gpu','--use-angle=d3d11']}
    });
    const timer=setTimeout(()=>browser.close(),50000);
    try{
        const p=await browser.newPage(touch?{...devices['iPhone 14'],viewport:{width:844,height:390},deviceScaleFactor:2}:
            {viewport:{width:1920,height:1080}});
        const errors=[];
        p.setDefaultTimeout(6500);
        p.on('pageerror',error=>errors.push(error.message.slice(0,220)));
        await p.addInitScript(()=>{
            if(sessionStorage.fixture)return;
            sessionStorage.fixture='1';
            localStorage.setItem('cuboterra.web.textureSize','64');
            const slots=Array(41).fill(null);
            for(const [i,id,n,hp] of [[0,361,1,90],[1,362,12,0],[2,269,1,80],[36,371,1,120]])
                slots[i]={id,n,hp};
            localStorage.setItem('cuboterra.014.world.1',JSON.stringify({
                seed:121126,version:1,slots,selected:0,creative:false,biomeChunks:32,bell:3,realms:[2,2,2,2,2,2],
                location:'vila',pose:[8.5,66.621,20.8,Math.PI,.36],hp:20,food:20,hour:9,boxes:{},enemies:[],edits:[],free:[],
                villagers:[[2,65,32],[14,65,32],[8,65,37]],stalls:Array(3).fill({trades:0,line:0,stock:Array(5).fill(4)})
            }));
        });
        const report=()=>p.evaluate(()=>window.cuboterra.report());
        const snap=async label=>{
            if(process.argv[2])await p.screenshot({path:process.argv[2]+name+label+'.png',scale:'css'});
        };
        const start=async()=>{
            await p.waitForFunction(()=>window.cuboterra?.report().ready,null,{timeout:20000});
            if(touch)await p.tap('#begin');
            assert.equal((await report()).mobile,touch);
            assert.deepEqual((await report()).realms.progress,[2,2,2,2,2,2]);
        };
        const hold=async selector=>{
            const b=await p.locator(selector).boundingBox();
            assert.ok(b,selector);
            await p.mouse.move(b.x+b.width/2,b.y+b.height/2);
            await p.mouse.down();
        };
        const swap=async()=>{
            if(touch){await p.tap('#packKey');await p.tap('#swapKey')}
            else await p.keyboard.press('k');
        };
        await p.goto('http://127.0.0.1:'+server.address().port+'/'+(touch?'iphone':'index')+'.html');
        await start();
        if(touch)await p.tap('#trailKey');
        else await p.keyboard.press('j');
        await p.waitForSelector('#trackGoal:visible');
        assert.match(await p.innerText('#trackGoal'),/Tocar o sino/);
        await snap('Diario');
        if(touch)await p.tap('#trackGoal');
        else await p.click('#trackGoal');
        assert.equal((await report()).ringing,true);
        await p.waitForTimeout(1770);
        await snap('Festa');
        if(touch)await hold('#guardKey');
        else await p.keyboard.down('x');
        assert.equal((await report()).blocking,true);
        if(touch)await p.mouse.up();
        else await p.keyboard.up('x');
        assert.equal((await report()).blocking,false);
        if(touch)await hold('#useKey');
        else{
            await p.mouse.click(900,500);
            await p.mouse.down({button:'right'});
        }
        await p.waitForTimeout(480);
        assert.equal((await report()).drawing,true);
        await snap('Arco');
        await p.mouse.up({button:touch?'left':'right'});
        assert.equal(await p.innerText('#bar button:nth-child(2) small'),'11');
        if(touch)await p.tap('#bar button:nth-child(3)');
        else await p.keyboard.press('3');
        await swap();
        assert.equal((await report()).secondary,true);
        assert.equal((await report()).held,269);
        await p.waitForTimeout(300);
        await snap('Mao');
        if(touch){await p.tap('#gear');await p.tap('#save')}
        else await p.evaluate(()=>document.getElementById('save').click());
        await p.reload();
        await start();
        assert.equal((await report()).secondary,true);
        assert.equal((await report()).held,269);
        assert.equal((await report()).ringing,false);
        assert.equal(await p.innerText('#bar button:nth-child(2) small'),'11');
        await swap();
        assert.equal((await report()).secondary,false);
        assert.equal((await report()).held,269);
        await p.evaluate(()=>{
            const key='cuboterra.014.world.1',save=JSON.parse(localStorage.getItem(key));
            save.pose=[-75.5,33.621,-7.5,0,-.16];
            save.bell=0;save.realms.fill(0);save.selected=0;save.secondary=false;
            save.location='sino';
            localStorage.setItem('cuboterra.014.world.2',JSON.stringify(save));
        });
        await p.goto('http://127.0.0.1:'+server.address().port+'/?slot=2');
        await p.waitForFunction(()=>window.cuboterra?.report().ready,null,{timeout:17000});
        if(touch)await p.tap('#begin');
        await p.waitForFunction(()=>document.getElementById('bellHint').textContent.includes('Chave'));
        await snap('Chave');
        const aim=await report();
        console.log(name,'chave',aim.x,aim.y,aim.z,aim.yaw,aim.pitch,aim.hit,aim.held);
        if(touch){
            assert.match(await p.innerText('#bellHint'),/Usar/);
            await p.tap('#useKey');
        }else{
            await p.mouse.click(900,500);
            await p.waitForFunction(()=>document.pointerLockElement===document.querySelector('canvas'));
            await p.mouse.click(900,500,{button:'right'});
        }
        assert.equal((await report()).bell.progress,1);
        assert.equal(await p.innerText('#bar button:nth-child(2) small'),'11');
        console.log('PASS',name,'chave com arco e escudo, sem gastar disparo');
        assert.deepEqual(errors,[]);
        console.log('PASS',name,'praça, sino, escudo, arco, troca de mão e recarga');
    }finally{clearTimeout(timer);await browser.close()}
}

(async()=>{
    await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
    for(const touch of [false,true])await run(touch);
})().catch(error=>{console.error(error.stack.slice(0,620));process.exitCode=1}).finally(()=>server.close());
