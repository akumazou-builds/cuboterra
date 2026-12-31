// Itens prontos no inventário de um mundo de teste. Nunca abre o perfil do jogador.
const {chromium,webkit,devices}=require('playwright');
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),http=require('node:http');
const wires=process.argv.includes('--fios');
const dist=(!process.argv[3]?.startsWith('--')&&process.argv[3])||path.join(__dirname,'../dist');
const pages=['index.html','iphone.html'].map(f=>fs.readFileSync(path.join(dist,f)));
assert.ok(pages[0].equals(pages[1]));
const server=http.createServer((req,res)=>{
    res.writeHead(200,{'Content-Type':'text/html; charset=utf-8'});
    res.end(pages[Number(req.url==='/iphone.html')]);
});

async function run(touch,beacon){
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
        await p.addInitScript(({beacon,wires})=>{
            if(sessionStorage.inspect){
                const key='cuboterra.014.world.1',save=JSON.parse(localStorage.getItem(key));
                save.pose=beacon?[55.5,72.62,25.5,-1.96,.095]:[11.5,74.121,21,.19,.14];
                save.flying=true;
                save.creative=true;
                localStorage.setItem(key,JSON.stringify(save));
            }
            if(sessionStorage.fixture)return;
            sessionStorage.fixture='1';
            localStorage.setItem('cuboterra.web.textureSize','64');
            const edits=[];
            if(!beacon&&!wires)for(let x=2;x<=14;x++)for(let z=-1;z<=9;z++){
                edits.push([[x,64,z].join(','),1]);
                for(let y=65;y<=81;y++)edits.push([[x,y,z].join(','),0]);
            }
            if(!beacon&&!wires){
                edits.push(['8,75,11',1]);
                for(let y=65;y<=77;y++)edits.push(['8,'+y+',7',64]);
            }
            const slots=Array(41).fill(null);
            if(wires)slots[0]={id:254,n:2,hp:0};
            else if(!beacon)for(const [i,id,n,hp] of [[0,368,1,0],[1,369,1,0],[2,439,5,0]])
                slots[i]={id,n,hp};
            localStorage.setItem('cuboterra.014.world.1',JSON.stringify({
                seed:121126,version:1,slots,selected:0,creative:wires,flying:wires,biomeChunks:32,bell:3,realms:[2,2,2,2,2,2],
                location:'inicio',pose:wires?[78.5,78.5,29.75,Math.PI,0]:beacon?[75.5,63.621,36.5,0,-.04]:[8.5,77.621,11.5,0,-.035],hp:20,food:20,hour:beacon?22:9,boxes:{},enemies:[],edits,free:[],
                villagers:[[2,65,32],[14,65,32],[8,65,37]],stalls:Array(3).fill({trades:0,line:0,stock:Array(5).fill(4)})
            }));
        },{beacon,wires});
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
        const read=()=>p.evaluate(()=>JSON.parse(localStorage.getItem('cuboterra.014.world.1')));
        const lock=async()=>{
            if(touch)return;
            await p.mouse.click(900,500);
            await p.waitForFunction(()=>document.pointerLockElement===document.querySelector('canvas'));
        };
        const use=async()=>{
            if(touch)await p.tap('#useKey');
            else await p.mouse.click(900,500,{button:'right'});
            await p.waitForTimeout(420);
        };
        if(wires){
            await lock();
            await p.waitForTimeout(580);
            const initial=await report();
            console.log(name,'fios',initial.lighthouse,'alvo',initial.hit,errors);
            await snap('Fios');
            assert.equal(initial.hit,254);
            assert.ok(initial.lighthouse.on&&initial.lighthouse.wireParts>0);
            if(touch)await p.tap('#hitKey');
            else await p.mouse.click(900,500);
            await p.waitForFunction(()=>window.cuboterra.report().hit===66);
            await p.waitForTimeout(410);
            const cut=await report();
            assert.ok(!cut.lighthouse.on&&cut.lighthouse.wireParts<initial.lighthouse.wireParts);
            await snap('Corte');
            await use();
            await p.waitForFunction(()=>window.cuboterra.report().lighthouse.on);
            assert.equal((await report()).lighthouse.wireParts,initial.lighthouse.wireParts);
            await snap('Reparo');
            assert.deepEqual(errors,[]);
            console.log('PASS',name,'corte na fachada preserva a alvenaria e reparo religa o motor');
            return;
        }
        if(beacon){
            await lock();
            await p.waitForTimeout(620);
            await snap('Alavanca');
            const first=await report();
            console.log(name,first.lighthouse,'alvo',first.hit,errors);
            assert.equal(first.hit,254);
            assert.ok(first.lighthouse.on);
            await p.waitForTimeout(450);
            assert.notEqual((await report()).lighthouse.angle,first.lighthouse.angle);
            await use();
            const stopped=(await report()).lighthouse;
            assert.ok(stopped.off&&!stopped.on);
            await p.waitForTimeout(320);
            assert.equal((await report()).lighthouse.angle,stopped.angle);
            await snap('Desligado');
            assert.equal((await read()).lighthouse.off,true);
            await p.reload();
            await start();
            await lock();
            assert.equal((await report()).lighthouse.on,false);
            await use();
            assert.equal((await report()).lighthouse.on,true);
            await p.evaluate(()=>{sessionStorage.inspect='1'});
            await p.reload();
            await start();
            // A moldura de madeira corta o facho em diagonal. Fotografe entre pilares.
            await p.waitForFunction(()=>{
                const {angle,range}=window.cuboterra.report().lighthouse;
                return angle>2.8&&angle<3.3&&range>25;
            },null,{timeout:11000});
            console.log(name,'feixe',(await report()).lighthouse);
            await snap('Farol');
            assert.equal((await report()).lighthouse.on,true);
            assert.deepEqual(errors,[]);
            console.log('PASS',name,'alavanca, motor, recarga, religamento');
            return;
        }
        const select=async i=>{
            if(touch)await p.tap('#bar button:nth-child('+i+')');
            else await p.keyboard.press(String(i));
            await p.waitForTimeout(470);
        };
        for(const [index,id,label] of [[1,368,'Maca'],[2,369,'Frutas'],[3,439,'Pa']]){
            await select(index);
            assert.equal((await report()).held,id);
            await snap(label);
        }
        await lock();
        console.log(name,'alvo',(await report()).hit,errors);
        assert.equal((await report()).hit,64);
        for(let n=1;n<=5;n++){
            await use();
            const s=await read();
            console.log(name,'pás',n,s.windmills,s.slots[2]);
            assert.equal(s.windmills?.length,1);
            assert.deepEqual(s.windmills[0],[8,77,7,3,2,Math.min(n,4),Math.min(n,4)]);
            assert.equal(s.slots[2].n,5-Math.min(n,4));
            assert.equal(new Map(s.edits).get('8,77,7'),64);
            if(n===3){
                await p.reload();
                await start();
                await lock();
                assert.deepEqual((await read()).windmills,s.windmills);
                await snap('Recarga');
            }
        }
        await select(4);
        await use();
        assert.equal((await read()).windmills[0][5],3);
        assert.equal((await read()).slots[2].n,2);
        await select(3);
        await use();
        assert.equal((await read()).windmills[0][5],4);
        await p.evaluate(()=>{sessionStorage.inspect='1'});
        await p.reload();
        await start();
        await p.waitForTimeout(440);
        await snap('Eixo');
        if(touch)await p.tap('#packKey');
        else await p.keyboard.press('e');
        const mill=p.locator('#waterEggs button[aria-label="Pá de moinho"]');
        await mill.waitFor({state:'visible'});
        assert.equal(await p.locator('#waterEggs button').count(),13);
        await mill.click();
        await snap('Criativo');
        assert.deepEqual(errors,[]);
        console.log('PASS',name,'tortas, montagem, recarga, limite, devolução e criativo');
    }finally{clearTimeout(timer);await browser.close()}
}

(async()=>{
    await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
    for(const touch of [false,true])await run(touch,process.argv.includes('--farol'));
})().catch(error=>{console.error(error.stack.slice(0,620));process.exitCode=1}).finally(()=>server.close());
