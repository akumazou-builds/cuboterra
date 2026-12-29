// Uso opcional com Playwright + Edge. Renderiza o rig do jogo fora da partida.
const {chromium}=require('playwright');
const {build}=require('esbuild');
const {writeFile}=require('node:fs/promises');
const path=require('node:path');
process.chdir(path.join(__dirname,'..'));

async function run(){
    const bundle=await build({
        stdin:{contents:`
            import * as T from 'three';
            import {build,guardianTexture} from './src/bell.js';
            import {assemble} from './src/realms.js';
            window.draw=async()=>{
                await guardianTexture(64);
                const renderer=new T.WebGLRenderer({alpha:true,antialias:false,preserveDrawingBuffer:true});
                renderer.setSize(192,192);
                const images=[];
                for(let i=0;i<7;i++){
                    const scene=new T.Scene();
                    const rig=i?assemble(new T.Scene(),i-1):build(new T.Scene());
                    if(i===2)rig.arts.reset(true);
                    const body=rig.body;
                    scene.add(body);
                    body.position.set(0,0,0);
                    body.rotation.y=-.47;
                    body.rotation.x=.16;
                    const bounds=new T.Box3().setFromObject(body,true);
                    const pos=bounds.getCenter(new T.Vector3()),s=bounds.getSize(new T.Vector3());
                    const half=Math.max(s.x,s.y)*.54;
                    const camera=new T.OrthographicCamera(-half,half,half,-half,.01,35);
                    camera.position.copy(pos);camera.position.z-=12;
                    camera.lookAt(pos);
                    renderer.render(scene,camera);
                    images.push(renderer.domElement.toDataURL('image/png').split(',')[1]);
                }
                renderer.dispose();
                return images;
            };
        `,resolveDir:process.cwd()},bundle:true,write:false,define:{CATALOG:'{}'}
    });
    const browser=await chromium.launch({channel:'msedge',headless:true,timeout:10000});
    const timer=setTimeout(()=>browser.close(),20000);
    try{
        const page=await browser.newPage();
        await page.addScriptTag({content:bundle.outputFiles[0].text});
        const images=await page.evaluate(()=>window.draw());
        if(images.length!==7||images.some(i=>i.length<1800))throw Error('Retrato vazio');
        await writeFile('../assets/living/portraits.json',JSON.stringify(images)+'\n');
        console.log('7 retratos',images.map(i=>i.length));
    }finally{clearTimeout(timer);await browser.close()}
}
run().catch(error=>{console.error(error);process.exitCode=1});
