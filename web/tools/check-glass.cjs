// Browser-only glass witness. Starts a new browser context and local ephemeral origin.
const {chromium,webkit,devices}=require('playwright');
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),http=require('node:http');
const args=process.argv.slice(2).filter(a=>!a.startsWith('--'));
const prefix=args[0],dist=args[1]||path.join(__dirname,'../dist');
const html=fs.readFileSync(path.join(dist,'index.html'));
assert.ok(html.equals(fs.readFileSync(path.join(dist,'iphone.html'))),'desktop and phone HTML must be identical');
const server=http.createServer((req,res)=>{res.writeHead(200,{'Content-Type':'text/html; charset=utf-8'});res.end(html)});
function witness(glass){
    const edits=[];
    // Empty sky fixture spanning a chunk seam; same contrasting brick/snow wall
    // in every phase. Glass at z=0, backdrop at z=-2, one air cell in between.
    for(let x=-6;x<=5;x++)for(let y=125;y<=135;y++){
        edits.push([[x,y,-2].join(','),x<0?19:6]);
        if(glass)edits.push([[x,y,0].join(','),20]);
    }
    return {seed:121126,version:1,slots:Array(41).fill(null),selected:0,creative:true,
        flying:true,biomeChunks:32,location:'voo',pose:[.01,130.5,4.5,0,0],hp:20,food:20,hour:9,
        boxes:{},bell:0,realms:Array(6).fill(0),enemies:[],edits,free:[],
        villagers:[[2,65,32],[14,65,32],[8,65,37]],stalls:Array(3).fill({trades:0,line:0,stock:Array(5).fill(4)})};
}
async function sample(page,bytes){
    return await page.evaluate(async encoded=>{
        const image=new Image();
        image.src='data:image/png;base64,'+encoded;
        await image.decode();
        const c=document.createElement('canvas');c.width=image.width;c.height=image.height;
        const ctx=c.getContext('2d');ctx.drawImage(image,0,0);
        const data=ctx.getImageData(0,0,c.width,c.height).data;
        const samples=[];
        for(let fy of [.44,.50,.56])for(let fx of [.32,.38,.62,.68]){
            const rgb=[0,0,0];
            const cx=Math.round(fx*c.width),cy=Math.round(fy*c.height);
            const half=Math.max(5,Math.floor(Math.min(c.width,c.height)*.027));
            let n=0;
            for(let y=cy-half;y<cy+half;y++)for(let x=cx-half;x<cx+half;x++){
                const i=(y*c.width+x)*4;
                for(let k=0;k<3;k++)rgb[k]+=data[i+k];
                n++;
            }
            samples.push(rgb.map(v=>v/n));
        }
        const mean=a=>[0,1,2].map(k=>a.reduce((sum,v)=>sum+v[k],0)/a.length);
        return {samples,left:mean(samples.filter((_,i)=>i%4<2)),right:mean(samples.filter((_,i)=>i%4>=2))};
    },bytes.toString('base64'));
}
const distance=(a,b)=>Math.hypot(...a.map((v,i)=>v-b[i]));
async function run(touch){
    const name=touch?'WebKit':'Edge';
    const browser=await (touch?webkit:chromium).launch({headless:true,timeout:10000,...touch?{}:{channel:'msedge',args:['--enable-gpu','--use-angle=d3d11']}});
    const timer=setTimeout(()=>browser.close(),65000);
    try{
        const p=await browser.newPage(touch?{...devices['iPhone 14'],viewport:{width:844,height:390},deviceScaleFactor:1}:{viewport:{width:960,height:540}});
        const errors=[];
        p.on('pageerror',e=>errors.push(e.message.slice(0,240)));
        await p.addInitScript(({touch,baseline,through})=>{
            if(sessionStorage.glassWitness)return;
            sessionStorage.glassWitness='1';
            localStorage.setItem('cuboterra.web.textureSize','64');
            localStorage.setItem('cuboterra.web.options.'+(touch?'touch':'desktop'),JSON.stringify({radius:2,viewMotion:0,dayMinutes:60,quality:0,master:0,music:0,sfx:0,weather:false,detailedHorizon:false}));
            localStorage.setItem('cuboterra.014.world.1',JSON.stringify(baseline));
            localStorage.setItem('cuboterra.014.world.2',JSON.stringify(through));
        },{touch,baseline:witness(false),through:witness(true)});
        const capture=async(slot,expected)=>{
            await p.goto('http://127.0.0.1:'+server.address().port+'/?slot='+slot+(touch?'&touch=1':'&touch=0'));
            await p.waitForFunction(()=>window.cuboterra?.report().playing,null,{timeout:22000});
            if(touch)await p.tap('#begin');
            await p.waitForFunction(id=>{
                const s=window.cuboterra?.report();
                return s?.ready&&s.hit===id&&s.flying&&Math.abs(s.y-130.5)<.1&&Math.abs(s.yaw)<.05;
            },expected,{timeout:10000});
            // Keep HUD out of samples. This is a visual test fixture only.
            await p.evaluate(()=>document.getElementById('screen').hidden=true);
            await p.waitForTimeout(280);
            const bytes=await p.locator('canvas').first().screenshot({scale:'css'});
            if(prefix)fs.writeFileSync(prefix+name+(slot===1?'SemVidro':'ComVidro')+'.png',bytes);
            return await sample(p,bytes);
        };
        // Confirm that the near block is glass, not air, via independent game target.
        const raw=await capture(1,6);
        const through=await capture(2,20);
        const rawContrast=distance(raw.left,raw.right);
        const visibleContrast=distance(through.left,through.right);
        const changed=through.samples.reduce((s,v,i)=>s+distance(v,raw.samples[i]),0)/through.samples.length;
        console.log(name,JSON.stringify({rawContrast,visibleContrast,contrastRatio:visibleContrast/rawContrast,changed}));
        assert.ok(rawContrast>=25,'fixture must present contrasting backgrounds');
        assert.ok(visibleContrast>=rawContrast*.4,'glass must preserve contrasting backdrop');
        assert.ok(changed>=1,'glass must affect visible color, not disappear');
        assert.deepEqual(errors,[]);
        console.log('PASS '+name+' glass witness with solid targeting and real backdrop colors');
    }finally{clearTimeout(timer);await browser.close()}
}
(async()=>{
    await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
    for(const touch of process.argv.includes('--desktop')?[false]:process.argv.includes('--phone')?[true]:[false,true])await run(touch);
})().catch(e=>{console.error(e.stack);process.exitCode=1}).finally(()=>server.close());
