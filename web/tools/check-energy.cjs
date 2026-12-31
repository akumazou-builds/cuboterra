// Itens prontos no inventário de um mundo de teste. Nunca abre o perfil do jogador.
const {chromium,webkit,devices}=require('playwright');
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),http=require('node:http');

const dist=(!process.argv[3]?.startsWith('--')&&process.argv[3])||path.join(__dirname,'../dist');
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
            const map=new Map(),energy=[];
            for(let x=3;x<=13;x++)for(let z=4;z<=11;z++){
                map.set([x,70,z].join(','),15);
                for(let y=71;y<81;y++)map.set([x,y,z].join(','),0);
            }
            for(const [x,role] of [[6,1],[7,0],[9,3],[10,0],[11,4]]){
                map.set([x,71,8].join(','),254);
                energy.push([x,71,8,role,0]);
            }
            map.set('8,71,7',15);
            for(const x of [10,12])for(let z=5;z<8;z++)map.set([x,71,z].join(','),65);
            map.set('11,71,5',65);
            map.set('11,71,6',23);
            const slots=Array(41).fill(null);
            slots[0]={id:254,n:1,hp:0};
            slots[3]={id:260,n:1,hp:0};
            slots[2]={id:373,n:1,hp:0};
            localStorage.setItem('cuboterra.014.world.1',JSON.stringify({
                seed:121126,version:1,slots,selected:0,creative:true,flying:true,biomeChunks:32,bell:3,realms:[2,2,2,2,2,2],
                location:'inicio',pose:[8.5,71.7,13.2,0,-.04],hp:20,food:20,hour:9,boxes:{},enemies:[],edits:[...map],free:[],
                energy,water:{sources:['11,71,6'],flow:[]},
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
        const select=async i=>{
            if(touch)await p.tap('#bar button:nth-child('+i+')');
            else await p.keyboard.press(String(i));
            await p.waitForTimeout(470);
        };
        await lock();
        await p.waitForTimeout(450);
        const initial=await report();
        console.log(name,'initial',initial.hit,initial.flow,errors);
        assert.equal(initial.hit,15);
        assert.ok(initial.flow===1);
        await use();
        const node=async()=> (await report()).energy.find(row=>row[0]===8);
        assert.equal((await node())[3],0);
        await select(2);
        await use();
        assert.equal((await node())[3],1);
        await use();
        await p.waitForFunction(()=>window.cuboterra.report().energy.some(r=>r[0]===8&&r[4]===12));
        await snap('Bateria');
        assert.equal((await node())[3],2);
        console.log(name,'battery',await node(),await p.locator('#tip').textContent());
        await select(3);
        await use();
        assert.equal((await read()).slots[2].id,372);
        assert.ok((await report()).flow>1);
        await use();
        assert.equal((await read()).slots[2].id,373);
        await select(2);
        assert.equal((await report()).flow,1);
        await p.reload();
        await start();
        await lock();
        assert.equal((await node())[4],12);
        await p.waitForTimeout(380);
        await snap('Recarga');
        for(const role of [3,4,0]){
            await use();
            assert.equal((await node())[3],role);
            if(role===4)await snap('Roda');
        }
        await select(4);
        await use();
        assert.equal((await node())[5],1);
        assert.equal((await read()).slots[3].n,1);
        await snap('Chave');
        await use();
        assert.equal((await node()).length,5);
        assert.deepEqual(errors,[]);
        console.log('PASS',name,'ligação, bateria, água, recarga, cinco funções');
    }finally{clearTimeout(timer);await browser.close()}
}

(async()=>{
    await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
    for(const touch of [false,true])await run(touch);
})().catch(error=>{console.error(error.stack.slice(0,620));process.exitCode=1}).finally(()=>server.close());
