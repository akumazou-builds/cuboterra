import * as T from 'three';
import { replay } from './replay.js';

const config = SCENE;
const status = document.querySelector('small');
const button = document.querySelector('button');
const section = document.querySelector('section');
const frame = () => new Promise(resolve=>requestAnimationFrame(()=>resolve(performance.now())));
function fail(error) {
    window.failure = String(error);
    section.hidden=false;
    status.textContent=String(error);
    console.error(error);
}
async function start() {
    const canvas = document.querySelector('canvas');
    const renderer = new T.WebGLRenderer({canvas,antialias:true, powerPreference:'high-performance'});
    renderer.setSize(config.width,config.height,false);
    const gl = renderer.getContext();
    const extension = gl.getExtension('WEBGL_debug_renderer_info');
    const gpu = gl.getParameter(extension ? extension.UNMASKED_RENDERER_WEBGL : gl.RENDERER);
    const msaa = gl.getParameter(gl.SAMPLES);
    const data = document.querySelector('#geometry');
    const raw = Uint8Array.from(atob(data.textContent),c=>c.charCodeAt(0));
    data.remove();
    const stream = new Blob([raw]).stream().pipeThrough(new DecompressionStream('gzip'));
    const bytes = await new Response(stream).arrayBuffer();
    const digest = await crypto.subtle.digest('SHA-256',bytes);
    const sha256 = Array.from(new Uint8Array(digest),v=>v.toString(16).padStart(2,'0')).join('');
    if (sha256!==config.sha256) throw Error('A cena falhou na verificação de integridade.');
    const pose = replay(config,bytes);
    renderer.debug.onShaderError = (gl,program,vertex,fragment)=>{
        throw Error(gl.getShaderInfoLog(vertex)+'\n'+gl.getShaderInfoLog(fragment));
    };
    const info = renderer.info.render;
    function draw(yaw) {
        renderer.render(...pose(yaw));
        if (info.calls!==config.surfaces.length || info.triangles!==config.triangles || gl.isContextLost())
            throw Error('A placa não reproduziu a cena completa.');
    }
    draw(0);
    const device = {gpu,msaa,sha256,engine:'Three.js r'+T.REVISION,seed:config.seed,
        width:canvas.width,height:canvas.height,calls:info.calls,triangles:info.triangles};
    status.textContent='16 chunks · 1920 × 1080 · MSAA '+msaa+'× · '+info.triangles.toLocaleString('pt-BR')+' triângulos';
    async function run() {
        if (button.disabled) return;
        button.disabled=true;
        section.hidden=true;
        const samples=[];
        for (let i=0;i<config.warm+10;i++) {
            await frame();
            draw(0);
        }
        for(let stage=0;stage<2;stage++) {
            const ms=[],counts=[];
            let last=await frame();
            for(let i=0;i<config.frames;i++) {
                if (document.hidden) throw Error('Mantenha a aba em primeiro plano e repita o teste.');
                draw(stage ? config.sweep*Math.sin(2*Math.PI*i/config.frames) : 0);
                counts.push([info.calls,info.triangles]);
                const now=await frame();
                ms.push(now-last);
                last=now;
            }
            samples.push({ms,counts});
        }
        draw(0);
        const fps=samples.map(row=>(1000*row.ms.length/row.ms.reduce((a,b)=>a+b)).toFixed(1));
        status.textContent='Parado '+fps[0]+' FPS · Giro '+fps[1]+' FPS · MSAA '+msaa+'× · A taxa da tela pode limitar o resultado.';
        button.disabled=false;
        section.hidden=false;
        button.textContent='Repetir';
        return {...device,samples};
    }
    window.benchmark={device,run,reset(){section.hidden=true;draw(0)}};
    button.hidden=false;
    button.onclick=()=>run().catch(fail);
}
start().catch(fail);
