import { tiles, plant, leaf } from './blocks.js';
import { MIN_Y, MAX_Y, SEA } from './terrain.js';

// Os quatro cantos são sempre enviados na mesma ordem. O shader recupera
// as coordenadas de textura pelo índice do vértice, sem um buffer de UV.
const faces = [
    [0,1,1, 1,1,1, 1,1,0, 0,1,0],
    [0,0,0, 1,0,0, 1,0,1, 0,0,1],
    [0,0,1, 1,0,1, 1,1,1, 0,1,1],
    [1,0,0, 0,0,0, 0,1,0, 1,1,0],
    [1,0,1, 1,0,0, 1,1,0, 1,1,1],
    [0,0,0, 0,0,1, 0,1,1, 0,1,0],
    [0,0,1, 1,0,0, 1,1,0, 0,1,1],
    [0,0,0, 1,0,1, 1,1,1, 0,1,0]
];
const shade = [255,138,226,188,177,208,241,241];
export function tile(id,face) {
    if (id===1) return face===0 ? 0 : face===1 ? 2 : 1;
    if (id===6 && face>1) return 7;
    if (id>=25 && id<=27 && face>1) return tiles[id]+1;
    if (id===52 && face===1) return 46;
    if ((id===13 || id===14) && face<2) return tiles[id]+1;
    return tiles[id] ?? 3;
}

// Oito bytes por vértice. Seis bytes de posição em unidades de 1/16 de
// bloco, um de textura e um de iluminação. Reutilizar os índices na GPU.
class Batch {
    constructor() {
        this.data=new Int16Array(4096);
        this.end=0;
    }
    quad(x,y,z,id,face,light,shadeAtCorner,width=1,length=1,underTree=false,axis=0) {
        if (this.end===this.data.length) {
            const next=new Int16Array(this.end*2);
            next.set(this.data);
            this.data=next;
        }
        const coords=faces[face];
        const end=axis===1?face>=4:axis===2&&face>=2&&face<4;
        const tex=!axis?tile(id,face):end?(id===55?tiles[13]+1:tile(id,0)):tile(id,2);
        // O shader deriva UV do índice. Um canto de avanço gira o veio e preserva o sentido da face.
        const turn=axis&&!end&&(axis===1||face>=4);
        const value=shade[face]*light;
        for (let k=0;k<12;k+=3) {
            const i=turn?(k+3)%12:k;
            const upper=coords[i+1];
            const ao=shadeAtCorner ? shadeAtCorner[i/3] : 1;
            const brightness=Math.round(value*(upper || face===1 ? 1 : .84)*ao);
            this.data[this.end++]=(x+coords[i]*width)*16;
            this.data[this.end++]=(y+upper)*16-(upper ? id===23 ? 2 : id===45 ? 8 : 0 : 0);
            this.data[this.end++]=(z+coords[i+2]*length)*16;
            // O bit baixo da luz no topo de grama marca sombra de folhagem.
            const packed=tex===0 ? (brightness&254) | Number(underTree) : brightness;
            this.data[this.end++]=tex+packed*256;
        }
    }
    finish() { return this.data.slice(0,this.end).buffer; }
}

export function mesh(chunk, east, west, south, north, band, split=false) {
    const land=new Batch(), water=new Batch(), flora=new Batch(), glass=new Batch();
    const sections=new Map(),ranges=[];
    const anchors=[];
    const {blocks,floor,top,ground}=chunk;
    const sides=new Uint8Array(6);
    const corners=new Float32Array(4);
    const ocean=new Uint8Array(256);
    const ceiling = band==null ? -Infinity : band+64;
    const bottom = band==null ? Infinity : band-64;
    for (let col=0;col<256;col++) {
        const x=col&15, z=col>>4;
        const right=x===15 ? east.top[col-15] : top[col+1];
        const left=x===0 ? west.top[col+15] : top[col-1];
        const front=z===15 ? south.top[x] : top[col+16];
        const back=z===0 ? north.top[x+240] : top[col-16];
        const low=Math.max(MIN_Y,Math.min(floor[col],
            x===15 ? east.floor[col-15] : floor[col+1],
            x===0 ? west.floor[col+15] : floor[col-1],
            z===15 ? south.floor[x] : floor[col+16],
            z===0 ? north.floor[x+240] : floor[col-16]));
        const minY=Math.max(MIN_Y,Math.min(bottom,low));
        for (let y=top[col];y>=minY;y--) {
            if (y<low && y>ceiling) y=ceiling;
            if (y<minY) break;
            const i=(y-MIN_Y)*256+col;
            const id=blocks[i];
            if (!id) continue;
            const axis=chunk.axes?.get(i)||0;
            const depth=Math.max(0,ground[col]-y);
            // A sombra acompanha o relevo e as copas. Calculada na malha,
            // sem mapa de sombras por quadro nem busca no mundo por pixel.
            const cover=Math.min(1,Math.max(0,(top[col]-y-1)/4));
            const light=(1-Math.min(.76,depth*.075))*(1-.27*cover);
            if (id===255) anchors.push(x,y,z,id);
            if (id===56 && (col*7+y)%4===0 && !blocks[i-256]) anchors.push(x,y,z,id);
            if (plant(id)) {
                flora.quad(x,y,z,id,6,light);
                flora.quad(x,y,z,id,7,light);
                if (id!==31) anchors.push(x,y,z,id);
                continue;
            }
            sides[0]=y===MAX_Y ? 0 : blocks[i+256];
            sides[1]=y===MIN_Y ? 28 : blocks[i-256];
            sides[2]=z===15 ? south.blocks[i-240] : blocks[i+16];
            sides[3]=z===0 ? north.blocks[i+240] : blocks[i-16];
            sides[4]=x===15 ? east.blocks[i-15] : blocks[i+1];
            sides[5]=x===0 ? west.blocks[i+15] : blocks[i-1];
            for (let f=0;f<6;f++) {
                const adj=sides[f];
                if (adj && !(adj===45 && id!==45) && !plant(adj) && !(adj===23 && id!==23) && !(adj===20 && id!==20) && !(leaf(adj) && !leaf(id))) continue;
                // Vidro: o interior entre blocos iguais fica oculto, mas a face
                // opaca atras do vidro precisa ser desenhada. O atlas conserva o alfa.
                let batch=id===20 ? glass : id===23 ? water : land;
                if(split&&batch===land){
                    const sy=y>>4;
                    if(!sections.has(sy))sections.set(sy,new Batch());
                    batch=sections.get(sy);
                }
                if (f===0 && id===23 && y===SEA) {
                    ocean[col]=1;
                } else if (f===0 && id!==23 && y>=ground[col]-2) {
                    const a=left>y+1 ? .19 : 0, b=right>y+1 ? .19 : 0;
                    const c=front>y+1 ? .15 : 0, d=back>y+1 ? .18 : 0;
                    corners[0]=1-a-c;corners[1]=1-b-c;corners[2]=1-b-d;corners[3]=1-a-d;
                    const underTree=id===1 && top[col]>y+1 && leaf(blocks[(top[col]-MIN_Y)*256+col]);
                    batch.quad(x,y,z,id,f,light,corners,1,1,underTree,axis);
                } else batch.quad(x,y,z,id,f,light,null,1,1,false,axis);
            }
        }
    }
    // A água usa coordenadas mundiais no shader. Um retângulo de qualquer
    // tamanho conserva o mesmo padrão de ondas e a mesma linha da costa.
    for (let c=0;c<256;c++) if (ocean[c]) {
        const x=c&15,z=c>>4;
        let w=1,h=1;
        while(x+w<16 && ocean[c+w]) w++;
        outer:while(z+h<16) {
            for(let i=0;i<w;i++) if(!ocean[c+h*16+i]) break outer;
            h++;
        }
        for(let j=0;j<h;j++) ocean.fill(0,c+j*16,c+j*16+w);
        water.quad(x,SEA,z,23,0,1,null,w,h);
    }
    if(!split)return {land:land.finish(),water:water.finish(),flora:flora.finish(),glass:glass.finish(),anchors};
    // Cada quad permanece inteiro e com a mesma orientação. Só os opacos
    // próximos ganham faixas verticais no mesmo buffer de vértices.
    let size=0;
    for(const part of sections.values())size+=part.end;
    const merged=new Int16Array(size);
    let pos=0;
    for(const sy of [...sections.keys()].sort((a,b)=>a-b)){
        const part=sections.get(sy);
        merged.set(part.data.subarray(0,part.end),pos);
        ranges.push([sy,pos/16*6,part.end/16*6]);
        pos+=part.end;
    }
    return {land:merged.buffer,water:water.finish(),flora:flora.finish(),glass:glass.finish(),anchors,ranges};
}
