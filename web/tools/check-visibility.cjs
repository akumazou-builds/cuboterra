const {chromium}=require('playwright'),fs=require('fs'),path=require('path'),{pathToFileURL}=require('url');
(async()=>{
 const tag=process.argv[2];
 if(!tag)throw Error('Informe o prefixo para as capturas em uma pasta de teste.');
 const browser=await chromium.launch({channel:'msedge',headless:true,timeout:10000,args:['--enable-gpu','--use-angle=d3d11','--disable-frame-rate-limit','--disable-gpu-vsync']});
 const timer=setTimeout(()=>browser.close(),50000);
 try {
 const p=await browser.newPage({viewport:{width:1920,height:1080}});
 const errors=[];
 p.on('pageerror',e=>errors.push(e.message.slice(0,180)));
 await p.addInitScript(()=>localStorage.setItem('cuboterra.web.textureSize','64'));
 await p.goto(pathToFileURL(path.resolve(process.argv[3]||path.join(__dirname,'../dist/index.html'))).href);
 const ready=()=>p.waitForFunction(()=>window.cuboterra?.report().ready&&window.cuboterra.report().playing,null,{timeout:18000});
 await ready();
 const gpu=await p.evaluate(()=>{const gl=document.querySelector('canvas').getContext('webgl2');return gl.getParameter(gl.getExtension('WEBGL_debug_renderer_info').UNMASKED_RENDERER_WEBGL)});
 console.log(gpu);
 if(!gpu)throw Error('GPU');
 const result=[];
 for(const key of ['r','p','g']){
 await p.keyboard.press(key);await ready();await p.waitForTimeout(900);
 await p.screenshot({path:tag+key+'.png'});
 for(let j=0;j<1;j++){
 const sample=await p.evaluate(async()=>{
 const next=()=>new Promise(resolve=>requestAnimationFrame(()=>resolve(performance.now())));
 for(let i=0;i<15;i++)await next();
 const frames=[];let last=await next();
 for(let i=0;i<120;i++){const now=await next();frames.push(now-last);last=now}
 return {frames,report:window.cuboterra.report(),heap:performance.memory.usedJSHeapSize};
 });
 if(!sample.report.ready||sample.report.textureSize!==64||sample.report.chunks!==797||sample.report.fov&&sample.report.fov!==74)throw Error('incomplete');
 result.push(sample);
 const f=sample.frames.slice().sort((a,b)=>a-b);
 console.log(key,j,sample.report.chunks,(1000/f[59]).toFixed(1),f[113].toFixed(2),f.filter(v=>v>16.667).length,f.at(-1).toFixed(2),sample.heap,sample.report.visibility,sample.report.triangles,sample.report.fov,sample.report.radius);
 }}
 if(!process.argv[3]){
   const before=await p.evaluate(()=>window.cuboterra.report());
   await p.keyboard.down('F3');await p.keyboard.press('a');await p.keyboard.up('F3');
   await p.waitForFunction(()=>window.cuboterra.report().reloads===1,null,{timeout:2000});
   await ready();
   const after=await p.evaluate(()=>window.cuboterra.report());
   if(after.held!==before.held||after.location!==before.location||after.chunks!==before.chunks||!after.visibility.hidden)throw Error('reload');
   console.log('F3+A OK',after.visibility);
   await p.keyboard.press('F3');
   await p.waitForTimeout(620);
   await p.screenshot({path:tag+'Debug.png'});
   await p.keyboard.press('F5');
   await p.waitForTimeout(320);
   await p.screenshot({path:tag+'Terceira.png'});
 }
 if(errors.length)throw Error(errors.join(' / '));
 fs.writeFileSync(tag+'.json',JSON.stringify({gpu,result}));
 }finally{clearTimeout(timer);await browser.close()}
})()
