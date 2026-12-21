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
        entryPoints:[source], bundle:true, write:false, platform:'browser',
        target:'es2022', format:'iife', minify:true,
        define:Object.fromEntries(Object.entries(globals).map(([key,value])=>[key, JSON.stringify(value)]))
    });
    return out.outputFiles[0].text;
}
async function page(path, template, script, data='') {
    const html = (await read(template)).replace('<!--bundle-->', () =>
        '<!-- ' + license + ' -->\n' + data + '<script>' + script.replace(/<\/script/gi,'<\\/script') + '</script>');
    await writeFile('dist/'+path,html);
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
    const atlas = (await read('../scripts/voxel/atlas_data.gd')).match(/PNG_B64 := "([^"]+)"/)[1];
    await page('index.html','src/index.html',await bundle('src/main.js',{
        WORKER_SOURCE:await bundle('src/worker.js'), ATLAS:'data:image/png;base64,'+atlas
    }));
}
