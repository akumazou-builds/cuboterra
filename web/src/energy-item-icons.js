import art from '../../assets/living/energy_items.json' with {type:'json'};

const cache=new Map(),urls=new Map();
export function energyItemCanvas(tile){
    if(cache.has(tile))return cache.get(tile);
    const canvas=document.createElement('canvas');
    canvas.width=canvas.height=32;
    const ctx=canvas.getContext('2d');
    art.icons[tile-367].forEach((row,y)=>[...row].forEach((key,x)=>{
        if(key==='.')return;
        ctx.fillStyle=art.palette[key];
        ctx.fillRect(x*2,y*2,2,2);
    }));
    cache.set(tile,canvas);
    return canvas;
}
export function energyItemIcon(tile){
    if(!urls.has(tile))urls.set(tile,energyItemCanvas(tile).toDataURL());
    return urls.get(tile);
}
