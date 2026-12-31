import { build } from 'esbuild';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { gzipSync } from 'node:zlib';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';

process.chdir(fileURLToPath(new URL('.',import.meta.url)));
await mkdir('dist', { recursive:true });
const read = path => readFile(path,'utf8');
const license = 'Cuboterra · código, modelos e texturas originais do projeto.\nThree.js\n'+await read('node_modules/three/LICENSE');
async function bundle(source, globals={}) {
    const out = await build({
        absWorkingDir:process.cwd(), entryPoints:[source], bundle:true, write:false, platform:'browser',
        target:'es2022', format:'iife', minify:true,
        define:Object.fromEntries(Object.entries(globals).map(([key,value])=>[key, JSON.stringify(value)]))
    });
    return out.outputFiles[0].text;
}
async function page(path, template, script, data='') {
    const styles=template==='src/index.html'?'<style>'+await read('src/touch.css')+'</style>':'';
    const html = (await read(template)).replace('<!--touch-style-->',()=>styles).replace('<!--bundle-->', () =>
        '<!-- ' + license + ' -->\n' + data + '<script>' + script.replace(/<\/script/gi,'<\\/script') + '</script>');
    await writeFile('dist/'+path,html);
    // Uma única página responsiva. O alias segue toda compilação do site.
    if(path==='index.html')await writeFile('dist/iphone.html',html);
    console.log(path, Buffer.byteLength(html),'bytes');
}
if (process.argv.includes('--bench')) {
    const config = JSON.parse(await read('dist/scene.json'));
    const data = await readFile('dist/scene.bin');
    config.sha256 = createHash('sha256').update(data).digest('hex');
    const packed = gzipSync(data, {level:3}).toString('base64');
    await page('comparar.html','bench/index.html',await bundle('bench/browser.js',{SCENE:config}),
        '<script type="application/octet-stream" id="geometry">'+packed+'</script>');
} else {
    const data = await read('../scripts/voxel/atlas_data.gd');
    const canopy = (await read('../scripts/voxel/world_shaders.gd')).match(/const CANOPY_CODE := """([\s\S]*?)"""/)[1];
    const extra=Object.fromEntries([16,32,64].map(size=>[size,'data:image/png;base64,'+
        data.match(new RegExp('const BRISA_'+size+' := "([^"]+)"'))[1]]));
    const atlases = Object.fromEntries([16,32,64].map(size=>{
        const name = size===32 ? 'PNG_B64' : 'PNG_'+size;
        const encoded = data.match(new RegExp('const '+name+' := "([^"]+)"'))?.[1];
        if(!encoded) throw new Error('Atlas ausente '+size);
        const png = Buffer.from(encoded,'base64');
        if(png.readUInt32BE(16)!==size*16 || png.readUInt32BE(20)!==size*16) throw new Error('Grade inválida '+size);
        return [size,'data:image/png;base64,'+encoded];
    }));
    const translations=Object.fromEntries((await read('../assets/i18n/front_end.tsv')).trimEnd()
        .split(/\r?\n/).slice(1).map(line=>line.split('\t')).map(([pt,...text])=>[pt,text]));
    const sources=await Promise.all(['src/index.html','src/main.js','src/touch.js','src/preferences.js','src/market-ui.js','src/blocks.js',
        'src/inventory.js','src/energy.js','src/energy-models.js','src/lighthouse.js','src/adventure.js','src/bell.js','src/player.js','../assets/living/village.json',
        'src/descent.js','../assets/living/descent.json','../assets/living/realms.json',
        'src/realms.js','src/guardian-arts.js','src/trail.js','../assets/living/trail.json','src/cove.js','../assets/living/cove.json'].map(read));
    const nature={};
    for(const key of ['water','fish','turtle','bird','dive','bone','vigil'])
        nature[key]=(await readFile('../assets/audio/brisa/'+key+'.wav')).toString('base64');
    const catalog=Object.fromEntries(Object.entries(translations).filter(([pt])=>sources.some(s=>s.includes(pt))));
    await page('index.html','src/index.html',await bundle('src/main.js',{CATALOG:catalog,
        NATURE_AUDIO:nature,EXTRA_STRIP:extra,CANOPY_CODE:canopy,CANOPY_MASK:'data:image/png;base64,'+data.match(/const CANOPY_MASK := "([^"]+)"/)[1],
        WORKER_SOURCE:await bundle('src/worker.js'), ATLASES:atlases
    }));
}
