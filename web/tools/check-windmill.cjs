// Itens prontos no inventário de um mundo de teste. Nunca abre o perfil do jogador.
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
            if(sessionStorage.inspect){
                const key='cuboterra.014.world.1',save=JSON.parse(localStorage.getItem(key));
                save.pose=[13.5,69.621,22.5,.24,.22];
                save.flying=true;
                save.creative=true;
                localStorage.setItem(key,JSON.stringify(save));
            }
            if(sessionStorage.fixture)return;
            sessionStorage.fixture='1';
            localStorage.setItem('cuboterra.web.textureSize','64');
            const edits=[];
            for(let x=2;x<=14;x++)for(let z=-1;z<=9;z++){
                edits.push([[x,64,z].join(','),1]);
                for(let y=65;y<=81;y++)edits.push([[x,y,z].join(','),0]);
            }
            const slots=Array(41).fill(null);
            for(const [i,id,n,hp] of [[0,368,1,0],[1,369,1,0],[2,439,1,0]])
                slots[i]={id,n,hp};
            localStorage.setItem('cuboterra.014.world.1',JSON.stringify({
                seed:121126,version:1,slots,selected:0,creative:false,biomeChunks:32,bell:3,realms:[2,2,2,2,2,2],
                location:'inicio',pose:[8.5,66.621,11.5,0,-.47],hp:20,food:20,hour:9,boxes:{},enemies:[],edits,free:[],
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
        await p.goto('http://127.0.0.1:'+server.address().port+'/'+(touch?'iphone':'index')+'.html');
        await start();
        const select=async i=>{
            if(touch)await p.tap('#bar button:nth-child('+i+')');
            else await p.keyboard.press(String(i));
            await p.waitForTimeout(470);
        };
        for(const [index,id,label] of [[1,368,'Maca'],[2,369,'Frutas'],[3,439,'Kit']]){
            await select(index);
            assert.equal((await report()).held,id);
            await snap(label);
        }
        if(touch)await p.tap('#useKey');
        else{
            await p.mouse.click(900,500);
            await p.waitForFunction(()=>document.pointerLockElement===document.querySelector('canvas'));
            await p.mouse.click(900,500,{button:'right'});
        }
        await p.waitForTimeout(550);
        await snap('Base');
        const read=()=>p.evaluate(()=>JSON.parse(localStorage.getItem('cuboterra.014.world.1')));
        const s=await read();
        console.log(name,'base',s.windmills,'alvo',(await report()).hit);
        assert.equal(s.windmills?.length,1);
        assert.equal(s.slots[2],null);
        assert.equal(new Map(s.edits).get(s.windmills[0].slice(0,3).join(',')),65);
        await p.reload();
        await start();
        await p.waitForTimeout(470);
        assert.deepEqual((await read()).windmills,s.windmills);
        assert.equal((await report()).hit,65);
        await snap('Recarga');
        await p.evaluate(()=>{sessionStorage.inspect='1'});
        await p.reload();
        await start();
        await p.waitForTimeout(440);
        await snap('Torre');
        if(touch)await p.tap('#packKey');
        else await p.keyboard.press('e');
        const mill=p.locator('#waterEggs button[aria-label="Moinho de vento"]');
        await mill.waitFor({state:'visible'});
        assert.equal(await p.locator('#waterEggs button').count(),11);
        await mill.click();
        await snap('Criativo');
        assert.deepEqual(errors,[]);
        console.log('PASS',name,'duas tortas e moinho, colocação, consumo e recarga');
    }finally{clearTimeout(timer);await browser.close()}
}

(async()=>{
    await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
    for(const touch of [false,true])await run(touch);
})().catch(error=>{console.error(error.stack.slice(0,620));process.exitCode=1}).finally(()=>server.close());
