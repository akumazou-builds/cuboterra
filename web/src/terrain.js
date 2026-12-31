// A ordem dos bytes acompanha scripts/core/ids.gd. Cada plano horizontal
// ocupa 256 bytes. O Y do mundo pode ser negativo, o índice já é relativo.
import squarePlan from '../../assets/living/square.json' with { type: 'json' };
import trailPlan from '../../assets/living/trail_plan.json' with { type: 'json' };
import realms from '../../assets/living/realms.json' with {type:'json'};
import bell from '../../assets/living/bell_mine.json' with {type:'json'};
import galleryPlan from '../../assets/living/gallery_plan.json' with { type: 'json' };
const plans = new Map();
for(const r of [...squarePlan,...trailPlan,...galleryPlan,...bell.boxes,...realms.boxes]){
    for(let x=r[0]>>4;x<=r[3]>>4;x++) for(let z=r[2]>>4;z<=r[5]>>4;z++){
        const key=x+','+z;
        if(!plans.has(key)) plans.set(key,[]);
        plans.get(key).push(r);
    }
}
const inSquare = (x,z,pad) => Math.abs(x-8)<=16+pad && Math.abs(z-35)<=13+pad;
export const MIN_Y = -256, MAX_Y = 511, SEA = 56;
const DEFAULT_SEED = 121126;
const AIR = 0, GRASS = 1, DIRT = 2, STONE = 3, SAND = 4, GRAVEL = 5, SNOW = 6;
const COAL = 8, IRON = 9, GOLD = 10, DIAMOND = 11, COPPER = 12;
const OAK = 13, PINE = 14, PLANKS = 15, LEAVES = 16, NEEDLES = 17, BRICKS = 19;
const WATER = 23, BEDROCK = 28;
const POPPY = 29, DAISY = 30, TALL_GRASS = 31, DEBORITE = 46, PLATINUM = 47;
const CHERRY_LOG = 55, CHERRY_LEAVES = 56, PLASTER = 62, TIMBER = 64, COBBLE = 65, TILE = 66;
const TAU = 2 * Math.PI;
const clamp = t => Math.max(0, Math.min(1, t));
const smooth = t => t * t * (3 - 2 * t);
const mix = (a, b, t) => a + (b - a) * t;
const square = x => x * x;
const wrap = (x, period) => x - period * Math.round(x / period);
// Centro, raios e relevo das ilhas a leste. O ruído do continente recorta
// as enseadas e as cristas, sem outro mapa de ruído ou volume de voxels.
const ISLANDS = [
    [91, -17, 34, 24, 33], [106, -10, 20, 13, 21],
    [75, 34, 17, 14, 25], [123, 73, 31, 26, 38],
    [161, 34, 44, 28, 75], [167, -66, 41, 37, 59],
    [205, -5, 25, 22, 28], [119, -87, 19, 21, 25],
];

function hash(x, z, seed) {
    let h = Math.imul(x, 0x1f1f1f1f) ^ Math.imul(z, 0x6c8e9cf5) ^ seed;
    h = Math.imul(h ^ (h >>> 16), 0x7feb352d);
    h = Math.imul(h ^ (h >>> 15), 0x846ca68b);
    return (h ^ (h >>> 16)) >>> 0;
}

function noise(x, z, scale, seed) {
    const u = x / scale, v = z / scale;
    const a = Math.floor(u), b = Math.floor(v);
    const t = smooth(u - a);
    return mix(mix(hash(a, b, seed), hash(a + 1, b, seed), t),
        mix(hash(a, b + 1, seed), hash(a + 1, b + 1, seed), t),
        smooth(v - b)) / 2147483648 - 1;
}

// Mesma grade de regiões e mesmas direções de variação de living/terrain.gd.
// A região central conserva a vila e a entrada da mina em ambas as escalas.
const MEADOW=9, DESERT=3, CHERRY=8, SNOWY=5, DENSE=2;
const REGIONS=[MEADOW,1,DESERT,CHERRY,SNOWY,DENSE,0];
const LIFT=[-3,2,5,7,0,18,0,0,4,0], FOREST_BIAS=[-79,44,91,-256,0,-32,0,0,33,0];
export function regionAt(x,z,seed,chunks){
    if(!chunks)return MEADOW;
    const span=chunks*16, rx=Math.floor((x+span/2)/span), rz=Math.floor((z+span/2)/span);
    if(rx===0&&rz===0)return MEADOW;
    const jitter=(hash(rx,rz,seed+617)&1)-(hash(0,0,seed+617)&1);
    return REGIONS[((2*rx+4*rz+jitter)%7+7)%7];
}
function lift(x,z,biome,chunks){
    if(biome===MEADOW)return 0;
    const span=chunks*16,u=(x+span/2)&(span-1),v=(z+span/2)&(span-1);
    const edge=Math.min(64,u,v,span-1-Math.max(u,v));
    return (LIFT[biome]*edge+32)>>6;
}

export function height(x, z, seed = DEFAULT_SEED, chunks=0) {
    const hills = noise(x, z, 60, seed + 1);
    const ridge = Math.abs(noise(x, z, 38, seed + 2));
    const peaks = clamp(noise(x, z, 135, seed + 3) * 1.6 - 0.12);
    const detail = noise(x, z, 14, seed + 4) * 3.4 + noise(x, z, 6, seed + 5);
    let y = 65 + 17 * hills + 95 * square(peaks) * (1 - ridge * 0.82) + detail;

    if (x > 28 && x < 320 && Math.abs(z) < 188) {
        const water = smooth(clamp((x - 28) / 32)) * smooth(clamp((320 - x) / 80))
            * smooth(clamp((188 - Math.abs(z)) / 72));
        let rise = 0;
        for (const [ix, iz, rx, rz, high] of ISLANDS) {
            if (Math.abs(x - ix) > rx + 6 || Math.abs(z - iz) > rz + 6) continue;
            const t = 1 - square((x - ix + detail) / rx) - square((z - iz + hills * 5) / rz);
            if (t > 0) rise = Math.max(rise, t * Math.sqrt(t) * high);
        }
        y = mix(y, 45 + detail + hills * 2 + rise * (1 - ridge * 0.42), water);
    }

    // Clareira inicial. A encosta sustenta a primeira volta da galeria.
    // Os relevos se misturam ao campo de altura antes dos limites da região.
    if (Math.abs(x) < 112 && Math.abs(z) < 112) {
        const bay = square((x - 38) / 29) + square((z + 8) / 32);
        if (bay < 2) y = mix(y, 46 + bay * 11 + detail, smooth(clamp(2 - bay)) * smooth(clamp((60 - x) / 20)));
        const hill = square((x + 26) / 42) + square((z + 45) / 46);
        if (hill < 1.5) y = mix(y, 65 + (1.5 - hill) * 13 + detail, smooth(clamp(1.5 - hill)));
        const meadow = Math.sqrt(square(x - 8) + square(z - 8));
        const lip = smooth(clamp(-z / 8)) * smooth(clamp((17 - Math.abs(x - 8)) / 12));
        const apron = 64 + (9.5 + detail * 0.25) * lip;
        y = mix(apron, y, smooth(clamp((meadow - 13) / 23)));
        if (z < -4 && z > -43) {
            const cover = 74 + (z + 12) * 0.49 - Math.max(0, Math.abs(x - 7) - 8) * 1.4;
            y = mix(y, Math.max(y, cover), smooth(clamp((-z - 4) / 8)) * smooth(clamp((z + 43) / 7)));
        }
        // Terraço do abrigo. A borda acompanha a encosta até a margem do lago.
        const shelf = Math.max(Math.abs(x - 20), Math.abs(z + 8));
        if (shelf < 7) y = mix(66, y, smooth(clamp((shelf - 4) / 3)));
        const lookout = square((x - 34) / 12) + square((z - 12) / 21);
        if (lookout < 1.8) y = mix(y, 73, smooth(clamp(1.33 - Math.sqrt(lookout))));
    }
    const edge = Math.max(Math.abs(x - 8) - 16, Math.abs(z - 35) - 13);
    if (edge < 6) y = mix(64, y, smooth(clamp(edge / 6)));
    return Math.round(y)+lift(x,z,regionAt(x,z,seed,chunks),chunks);
}

function mineral(y, h) {
    const n = h & 31;
    if (n < 8) return IRON;
    if (n < 15) return y < -100 ? PLATINUM : COPPER;
    if (n < 23 || y > 32) return COAL;
    if (n < 28 || y > -30) return GOLD;
    return n < 31 || y > -120 ? DIAMOND : DEBORITE;
}

// Um filão por célula de 8³. As células externas geram também as pontas
// de filões que cruzam a fronteira do chunk.
function veins(blocks, x0, z0, seed, ceiling) {
    for (let y = MIN_Y + 8; y < ceiling + 8; y += 8) {
        for (let z = -8; z <= 16; z += 8) {
            for (let x = -8; x <= 16; x += 8) {
                const h = hash(x0 + x, z0 + z, seed ^ Math.imul(y, 103687));
                const a = x + ((h >>> 5) & 7), b = z + ((h >>> 8) & 7);
                if (a < -3 || b < -3 || a > 18 || b > 18) continue;
                const level = y + ((h >>> 11) & 7);
                const id = mineral(level, h);
                const slope = ((h >>> 16) % 3) - 1;
                const length = 1 + ((h >>> 19) & 1);
                for (let i = -length; i <= length; i++) {
                    const X = a + i, Z = b + Math.round(i * slope / 2);
                    const Y = level + (i > 0 ? 1 : 0);
                    if (X < 0 || X >= 16 || Z < -1 || Z >= 16) continue;
                    const index = (Y - MIN_Y) * 256 + Z * 16 + X;
                    if (Z >= 0) {
                        if (blocks[index] === STONE) blocks[index] = id;
                        if (blocks[index - 256] === STONE) blocks[index - 256] = id;
                    }
                    if (Z < 15 && blocks[index + 16] === STONE) blocks[index + 16] = id;
                }
            }
        }
    }
}

function cut(blocks, col, y, roof, ore) {
    let i = (y - MIN_Y) * 256 + col;
    if (ore && blocks[i] === STONE) blocks[i] = ore;
    for (; y < roof; y++) blocks[i += 256] = AIR;
    if (ore && blocks[i + 256] === STONE) blocks[i + 256] = ore;
}

const MYCELIUM = 48, RED_CAP = 49, BROWN_CAP = 50, STEM = 51, CAP = 52;

function grove(blocks, col, u, v, level, y, roof, h, vein, hub) {
    const i = (y-MIN_Y)*256+col, cell = hash(u>>3,v>>3,h);
    const dx = (u&7)-3-((cell>>>3)&1), dz = (v&7)-3-((cell>>>4)&1);
    const r=dx*dx+dz*dz, stem=level+5+cell%3-y, oak=(cell>>>7)%5<2;
    const center=u-dx, across=v-dz, radius=hub?18:13+(h>>>16)%7;
    const extent=square((center+6)/(hub?23:18))+square((across+1.7*Math.sin(center*.19+(h&255)))/radius);
    const tree=(cell&7)>1 && extent<.51 && (!hub||center<=-10);
    const crown=oak?LEAVES:CAP;
    if(blocks[i]===STONE) blocks[i]=MYCELIUM;
    if(stem>=2 && roof-y>=stem+2 && tree && r<=5) {
        if(!r) for(let k=1;k<=stem;k++) blocks[i+256*k]=oak?OAK:STEM;
        if(r<=2 || oak) blocks[i+256*(stem+1)]=crown;
        if(oak && r<=2) blocks[i+256*(stem+2)]=crown;
        if(r>=1) blocks[i+256*stem]=crown;
        if(r>=4 && oak && (dx+dz)%2===0) blocks[i+256*(stem-1)]=crown;
    }
    if((!r&&!tree)||(dx===1&&!dz&&tree)) blocks[i+256]=RED_CAP;
    else if(r>0 && vein%5===0) blocks[i+256]=(vein&24)?TALL_GRASS:BROWN_CAP;
    if(roof-y>10 && vein%14===0) for(let k=0;k<1+(vein>>>12)%3;k++) blocks[(roof-k-MIN_Y)*256+col]=NEEDLES;
}

function galleries(blocks, col, x, z, seed, ground) {
    const a=wrap(x+50,96),b=wrap(z+12,96);
    if(Math.abs(a)>43 || Math.abs(b)>32) return;
    const west=wrap(x+21,192),north=wrap(z+12,192);
    const hub=west===a-29 && north===b;
    const landing=hub ? clamp((55+west)/16)*clamp((-west-4)/12) : 0;
    const step=landing ? 32-Math.floor((Math.PI+Math.atan2(north,-west))*64/TAU) : 0;
    for(let level=31;level>MIN_Y;level-=64) {
        const h=hash(x-a,z-b,seed+level);
        const u=hub?a:a+h%13-6,v=hub?b:b+(h>>>7)%19-9;
        const n=noise(x,z,6,seed+level),wave=Math.sin(u*.19+(h&255));
        const branch=Math.abs(v-wave*4)/(2.7+.7*n);
        let spur=1-branch*branch-square(u/36);
        const radius=13+(h>>>16)%7;
        let room=1-square((u+6)/(hub?23:18))-square((v+1.7*wave)/(hub?18:radius))+n*.11;
        let kind=hub?(31-level)>>6:(h>>>13)%5;
        if(level>0 && kind===2)kind=3;
        const side=Math.abs(v),clear=clamp((side-2)*.25);
        let ceiling=15,relief=0;
        if(kind===1) {
            const ring=Math.abs(Math.sqrt(square((u+5)/16)+square(v/12))-.87);
            room=mix(room,1-square(ring/.39)+n*.29,clear);
            ceiling=8;
            relief=clear*2*Math.cos(u*.21);
        } else if(kind===2) {
            room=1-square((u+6)/23)-square((v+wave*2)/16)+n*.21;
            ceiling=19;
            relief=clear*Math.max(0,1-room)*3;
        } else if(kind===3) {
            const fissure=v-Math.sin(u*.14)*7;
            room=mix(room,1-square(u/28)-square(fissure/6)+n*.24,clear);
            ceiling=24;
            relief=clear*(-4+Math.abs(fissure)*.74);
        } else if(kind===4) {
            const twins=1-square((u+4)/18)-square((side-8)/9)+n*.18;
            room=mix(room,twins,clear);
            if(square(u+6)+square(v-8)<7+n*3)room=spur=-1;
            ceiling=13;
        }
        if(room<=0 && spur<=0) continue;
        let y=level+Math.round(mix(n*1.25+wave*.5,step,landing)+relief);
        const span=Math.max(5*Math.sqrt(Math.max(0,spur)),ceiling*Math.sqrt(Math.max(0,room)));
        const roof=Math.min(ground-5,y+Math.round(span+n*1.7));
        if(roof<=y) continue;
        const vein=hash(x>>1,z>>1,seed-level);
        const end=Math.abs(u)>=28;
        const ore=vein%12===0 || (end && vein%3!==0) ? mineral(y,vein>>>8) : 0;
        const pool=kind===2 && u < -4 && side>3 && room>.22 && square((u+13)/8)+square((side-7)/4)<.91+n*.42;
        if(pool)y=level-2;
        cut(blocks,col,y,roof,ore);
        if(pool)blocks[(y+1-MIN_Y)*256+col]=45;
        else if(kind===2 && room>.1 && roof-y>=5 && side>3 && vein%8===1)
            blocks[(roof-MIN_Y)*256+col]=mineral(level,vein>>>10);
        else if((kind===0||kind===4)&&room>.13 && roof-y>=5 && Math.abs(v)>1 && (!hub||u<=-10) && (hub||h%3!==0))
            grove(blocks,col,u,v,level,y,roof,h,hash(x,z,seed-level),hub);
        else if(room>.2 && roof-y>=4 && !ore && (u&7)===3 && (v&7)===3 && (!hub||u>6))
            blocks[(y+1-MIN_Y)*256+col]=RED_CAP;
    }
}

// Espirais naturais conectam os cinco andares por degraus. O início da
// primeira galeria em (8, -12) prolonga a entrada da clareira.
function descent(blocks, col, x, z, seed, ground, floor) {
    const dx = wrap(x + 21, 192), dz = wrap(z + 12, 192);
    const distance = Math.sqrt(dx * dx + dz * dz);
    if (distance < 20 || distance > 38) return;
    let angle = Math.atan2(-dz, dx);
    if (angle < 0) angle += TAU;
    const bend = 2.4 * Math.sin(3 * angle) + 1.2 * Math.sin(5 * angle);
    const offset = Math.abs(distance - 29 - bend);
    if (offset > 5.5) return;
    const start = 63 - Math.floor(angle * 64 / TAU);
    for (let y = start; y >= MIN_Y + 4; y -= 64) {
        const width = 4.3 + 1.1 * Math.cos(angle * 7 + y * 0.025);
        if (offset >= width) continue;
        let roof = y + 3 + Math.round(4 * Math.sqrt(1 - square(offset / width)));
        const entrance = x > -24 && x < 24 && z > -55 && z <= -12 && y >= 46;
        if (!entrance) roof = Math.min(roof, ground - 5);
        if (roof <= y) continue;
        if (entrance) floor[col] = Math.min(floor[col], y - 1);
        const vein = hash(x >> 1, z >> 1, seed + y);
        cut(blocks, col, y, roof, vein % 7 === 0 ? mineral(y, vein >>> 8) : 0);
    }
}

function portal(blocks, col, x, z, ground, floor) {
    const dx = Math.abs(x - 8);
    const width = 5.25 + (z + 12) / 9;
    if (dx > width) return;
    const y = z > -9 ? 64 : 63;
    const roof = y + Math.round(7 * Math.sqrt(1 - square(dx / width)));
    cut(blocks, col, y, roof, 0);
    floor[col] = 61;
    for (let Y = roof + 1; Y < ground; Y++) blocks[(Y - MIN_Y) * 256 + col] = STONE;
    // Duas pistas visíveis para a primeira coleta, na face da entrada.
    if (dx >= 4 && z <= -6 && z >= -10) {
        for (let Y = roof + 1; Y <= Math.min(ground, roof + 2); Y++) {
            blocks[(Y - MIN_Y) * 256 + col] = x < 8 ? IRON : COPPER;
        }
    }
}

const DIRECTIONS = [[1, 0], [0, 1], [-1, 0], [0, -1]];
const PINE_RADII = [0, 1, 1, 2, 1, 2, 1, 3];

function tree(blocks, top, X, Z, y, h, trunk) {
    const cherry = trunk === CHERRY_LOG;
    const leaf = cherry ? CHERRY_LEAVES : trunk === PINE ? NEEDLES : LEAVES;
    const high = y + (trunk === OAK ? 4 : 6) + ((h >>> 17) & 3);
    // Coordenadas relativas à raiz. Um galho que atravessa a borda é
    // reconstruído no chunk vizinho mesmo sem o tronco presente na memória.
    function place(u, Y, v, id) {
        const x = X + u, z = Z + v;
        if (x < 0 || x > 15 || z < 0 || z > 15) return;
        const col = x + z * 16, i = (Y - MIN_Y) * 256 + col;
        const old = blocks[i];
        if (old && (id === leaf || !(old === LEAVES || old === NEEDLES || old === CHERRY_LEAVES
            || (old >= POPPY && old <= TALL_GRASS)))) return;
        blocks[i] = id;
        if (Y > top[col]) top[col] = Y;
    }
    function disk(u, Y, v, radius, drape = false) {
        for (let a = -radius; a <= radius; a++) {
            for (let b = -radius; b <= radius; b++) {
                const d = a * a + b * b;
                if (d > radius * radius + 1) continue;
                place(u + a, Y, v + b, leaf);
                if (drape && d >= 4 && (hash(u + a, v + b, h) & 3) === 0) {
                    place(u + a, Y - 1, v + b, leaf);
                }
            }
        }
    }
    for (let Y = y + 1; Y <= high; Y++) place(0, Y, 0, trunk);
    if (trunk === PINE) {
        // Patamares alternados, com dois blocos livres junto à raiz.
        const levels = high - y >= 8 ? PINE_RADII.length : PINE_RADII.length - 2;
        for (let i = 0; i < levels; i++) disk(0, high + 1 - i, 0, PINE_RADII[i]);
        return;
    }
    const dir = (h >>> 20) & 3;
    const [dx, dz] = DIRECTIONS[dir];
    for (let i = 0; i < (cherry ? 3 : 2); i++) {
        const side = i === 0 ? 1 : i === 1 ? -1 : 0;
        const u = side ? dx * side : -dz, v = side ? dz * side : dx;
        const length = i === 0 && cherry ? 3 : 2;
        const base = high - (i === 0 ? 2 : 1);
        for (let j = 1; j <= length; j++) place(u * j, base, v * j, trunk);
        const a = u * length, b = v * length;
        place(a, base + 1, b, trunk);
        disk(a, base + 1, b, cherry ? 2 : 1, cherry);
        disk(a, base + 2, b, 1);
    }
    disk(0, high - 1, 0, 2);
    disk(0, high, 0, 2);
    disk(0, high + 1, 0, 1);
    if (cherry) disk(-dx, high + 2, -dz, 1);
}

// A paisagem distante usa as mesmas raízes e espécies dos chunks ativos.
export function forestRoots(x0, z0, seed, chunks, emit, margin=5) {
    // Galho de três blocos mais dois de copa. No horizonte basta a raiz.
    const end=15+margin;
    for (let gz = Math.floor((z0 - margin) / 6); gz <= Math.floor((z0 + end) / 6); gz++) {
        for (let gx = Math.floor((x0 - margin) / 6); gx <= Math.floor((x0 + end) / 6); gx++) {
            const h = hash(gx, gz, seed + 97);
            const x = gx * 6 + 1 + (h & 3), z = gz * 6 + 1 + ((h >>> 2) & 3);
            if (x < x0 - margin || x > x0 + end || z < z0 - margin || z > z0 + end) continue;
            if (inSquare(x,z,4)) continue;
            if (Math.abs(x - 20) <= 7 && Math.abs(z + 8) <= 7) continue;
            const dx = Math.abs(x - 8);
            if (dx <= 8 && z >= -18 && z <= 14) continue;
            const lookout = gx === 6 && (gz === 0 || gz === 3);
            const islet = gx === 12 && gz === 5;
            if (x >= 29 && x <= 48 && z >= -2 && z <= 24 && !lookout) continue;
            const biome=regionAt(x,z,seed,chunks);
            if(biome===DESERT)continue;
            const edge = dx <= 15 && z >= -12 && z <= 0;
            if (!lookout && !islet && ((h >>> 6) & 255) > (edge ? 144 : 105 + FOREST_BIAS[biome] + 115 * noise(x, z, 31, seed + 22))) continue;
            const y = height(x, z, seed, chunks);
            if (y <= SEA + 1 || y > 112) continue;
            let pine = lookout ? gz === 3 : y > 87 || ((h >>> 15) & 7) === 0;
            let cherry = lookout || islet || (x < 0 && x >= -8 && z >= -6 && z <= 1) || (h >>> 29) === 0;
            if(biome!==MEADOW){
                pine=biome===SNOWY || (biome===DENSE && (h&4)!==0);
                cherry=biome===CHERRY;
            }
            emit(x, z, y, h, pine ? PINE : cherry ? CHERRY_LOG : OAK);
        }
    }
}

function lodge(put) {
    // Fachada para o sul. A varanda e as janelas abertas dão vista para a água.
    for (let z = -12; z <= -4; z++) {
        for (let x = 16; x <= 24; x++) {
            const dx = Math.abs(x - 20), dz = Math.abs(z + 8);
            const roof = 74 - dx;
            put(x, roof, z, TILE);
            if (dx > 3 || dz > 3) continue;
            put(x, 66, z, PLANKS);
            put(x, 67, z, AIR);
            if (dx < 3 && dz < 3) continue;
            for (let y = 67; y < roof; y++) {
                if (z === -5 && dx <= 1 && y <= 69) continue;
                if (dx === 3 && dz <= 1 && (y === 68 || y === 69)) continue;
                const beam = (dx === 3 && dz === 3) || y === 70 || (!dx && y > 70);
                put(x, y, z, beam ? TIMBER : y === 67 ? COBBLE : PLASTER);
            }
        }
    }
    for (let y = 67; y <= 75; y++) put(22, y, -10, BRICKS);
    put(22, 76, -10, COBBLE);
    for (let x = 17; x <= 23; x++) {
        const door = Math.abs(x - 20) <= 1;
        put(x, 66, -4, door ? COBBLE : GRASS);
        put(x, 67, -4, door ? AIR : x % 2 ? POPPY : DAISY);
    }
}

function mineFrame(put, x, y, z) {
    for (let u = -3; u <= 3; u++) {
        put(x + u, y + 6, z, TIMBER);
        if (Math.abs(u) === 2) put(x + u, y + 5, z, PLANKS);
        if (Math.abs(u) !== 3) continue;
        put(x + u, y + 1, z, COBBLE);
        for (let v = 2; v <= 5; v++) put(x + u, y + v, z, PINE);
    }
    const beam=x+(x%2===0 ? 3 : -3);
    put(beam,y+1,z+1,COBBLE);
    put(beam,y+2,z+1,24);
}

function structures(blocks, top, x0, z0) {
    // Só visitar os chunks que interceptam uma construção. As coordenadas
    // globais permitem gerar cada pedaço da passarela em qualquer ordem.
    if (z0 !== -16 && z0 !== -32) return;
    if (x0 !== 0 && x0 !== 16 && x0 !== -64 && x0 !== -48) return;
    function put(x, y, z, id) {
        const X = x - x0, Z = z - z0;
        if (X < 0 || X > 15 || Z < 0 || Z > 15) return;
        const col = X + 16 * Z;
        blocks[(y - MIN_Y) * 256 + col] = id;
        if (id && y > top[col]) top[col] = y;
    }
    if (x0 === 16) {
        if (z0 === -16) {
            lodge(put);
            put(18,67,-4,24);
            put(22,67,-4,24);
        }
    } else if (x0 === 0) {
        mineFrame(put, 9, 63, -14);
        mineFrame(put, 10, 61, -19);
        mineFrame(put, 9, 60, -24);
    } else {
        mineFrame(put, -51, 33, -16);
        mineFrame(put, -52, 35, -22);
        put(-55,42,-20,24);
        for (let z = -24; z <= -13; z++) {
            for (let x = -56; x <= -54; x++) put(x, 41, z, PLANKS);
            if (z !== -22 && z !== -16) continue;
            for (let y = 34; y <= 40; y++) put(-56, y, z, TIMBER);
            put(-54, 40, z, TIMBER);
        }
    }
}

export function surfaceBlock(x,z,y,seed,biome,cliff=isCliff(x,z,y,seed)){
    if(y<=SEA+1)return y<SEA-3?GRAVEL:SAND;
    if(biome===DESERT)return SAND;
    if(biome===SNOWY||y>111)return SNOW;
    return cliff?STONE:GRASS;
}
const isCliff=(x,z,y,seed)=>y>89&&Math.abs(noise(x,z,19,seed+9))<.42;

export function generate(cx, cz, seed = DEFAULT_SEED, chunks=0) {
    const biome=regionAt(cx*16,cz*16,seed,chunks);
    const x0 = cx * 16, z0 = cz * 16;
    const blocks = new Uint8Array((MAX_Y - MIN_Y + 1) * 256);
    const top = new Int16Array(256), ground = new Int16Array(256), floor = new Int16Array(256);
    let low = MAX_Y, high = MIN_Y;
    for (let c = 0; c < 256; c++) {
        const h = height(x0 + (c & 15), z0 + (c >> 4), seed, chunks);
        ground[c] = h;
        high = Math.max(high, h);
        low = Math.min(low, h);
    }
    blocks.fill(BEDROCK, 0, 256);
    blocks.fill(STONE, 256, (low - MIN_Y + 1) * 256);
    for (let c = 0; c < 256; c++) {
        const x = x0 + (c & 15), z = z0 + (c >> 4), y = ground[c];
        const h = hash(x, z, seed);
        const surface = (y - MIN_Y) * 256 + c;
        for (let Y = low + 1; Y < y; Y++) blocks[(Y - MIN_Y) * 256 + c] = STONE;
        const shore = y <= SEA + 1;
        const cliff=isCliff(x,z,y,seed);
        blocks[surface] = surfaceBlock(x,z,y,seed,biome,cliff);
        if (!cliff && y <= 111) {
            blocks[surface - 256] = blocks[surface - 512] = shore || biome===DESERT ? SAND : DIRT;
        }
        for (let Y = y + 1; Y <= SEA; Y++) blocks[(Y - MIN_Y) * 256 + c] = WATER;
        floor[c] = y - 6;
        galleries(blocks, c, x, z, seed, y);
        descent(blocks, c, x, z, seed, y, floor);
        if (z >= -11 && z <= 0 && Math.abs(x - 8) < 7) portal(blocks, c, x, z, y, floor);
        top[c] = Math.max(y, SEA);
        while (!blocks[(top[c] - MIN_Y) * 256 + c]) top[c]--;
        if (inSquare(x,z,0)) continue;
        if (blocks[surface] !== GRASS || (Math.abs(x - 8) <= 2 && z <= 11 && z >= -16)
            || (x >= 33 && x <= 40 && z >= 9 && z <= 13)
            || (Math.abs(x - 20) <= 1 && z >= -4 && z <= 0)) continue;
        const meadow = Math.abs(x - 8) <= 8 && z > -6 && z < 16;
        if ((h & 255) < (meadow ? 60 : 23)) {
            blocks[surface + 256] = ((h >>> 8) & 3) === 0 ? TALL_GRASS : (h >>> 10) & 1 ? DAISY : POPPY;
            top[c]++;
        }
    }
    veins(blocks, x0, z0, seed, high);
    forestRoots(x0,z0,seed,chunks,(x,z,y,h,trunk)=>tree(blocks,top,x-x0,z-z0,y,h,trunk));
    structures(blocks, top, x0, z0);
    const plan=plans.get(cx+','+cz);
    if (plan) {
        for (const [ax,ay,az,bx,by,bz,id] of plan) {
            for(let x=Math.max(x0,ax); x<=Math.min(x0+15,bx); x++) {
                for(let z=Math.max(z0,az); z<=Math.min(z0+15,bz); z++) {
                    const col = (x-x0) + 16*(z-z0);
                    for(let y=ay;y<=by;y++) blocks[(y-MIN_Y)*256+col] = id;
                    if(id) top[col] = Math.max(top[col],by);
                    else while(!blocks[(top[col]-MIN_Y)*256+col]) top[col]--;
                }
            }
        }
    }
    return { blocks, top, ground, floor };
}
