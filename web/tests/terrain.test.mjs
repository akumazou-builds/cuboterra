import assert from 'node:assert/strict';
import test from 'node:test';
import { generate, height, MAX_Y, MIN_Y, SEA } from '../src/terrain.js';

const SEED = 121126;
const index = (x, y, z) => (y - MIN_Y) * 256 + (z & 15) * 16 + (x & 15);

function world(seed=SEED) {
    const chunks = new Map();
    return (x, y, z) => {
        const cx = x >> 4, cz = z >> 4;
        const key = cx + ',' + cz;
        if (!chunks.has(key)) chunks.set(key, generate(cx, cz, seed));
        return chunks.get(key).blocks[index(x, y, z)];
    };
}

test('a seed determina o chunk independentemente da ordem de geração', () => {
    const first = generate(-4, 13);
    const other = generate(-4, 13, SEED + 1);
    generate(-4, 12);
    assert.deepEqual(first, generate(-4, 13, SEED));
    assert.notDeepEqual(first.ground, other.ground);
});

test('limites verticais, rocha base e altura do último bloco incluindo água e plantas', () => {
    assert.equal(MIN_Y, -256);
    assert.equal(MAX_Y, 511);
    const materials = new Set();
    for (const [cx, cz] of [[0, 0], [0, -1], [1, -1], [2, -1], [2, 0], [-3, -3], [6, -7]]) {
        const { blocks, ground, top, floor } = generate(cx, cz);
        assert.equal(blocks.length, 768 * 256);
        assert.ok(blocks instanceof Uint8Array);
        for (const field of [top, ground, floor]) {
            assert.ok(field instanceof Int16Array);
            assert.equal(field.length, 256);
        }
        for (let i = 0; i < 256; i++) {
            const x = cx * 16 + (i & 15), z = cz * 16 + (i >> 4);
            assert.equal(ground[i], height(x, z, SEED));
            assert.equal(blocks[i], 28);
            assert.ok(floor[i] <= ground[i] && floor[i] <= top[i]);
            let y = MAX_Y;
            while (y > MIN_Y && !blocks[index(x, y, z)]) y--;
            assert.equal(top[i], y);
            const block = blocks[index(x, y, z)];
            if (block === 23) assert.equal(y, SEA);
            materials.add(block);
        }
    }
    for (const id of [16, 17, 23, 29, 30, 31]) assert.ok(materials.has(id), 'ID ' + id);
});

test('as copas continuam além das bordas negativas de X e Z', () => {
    const block = world();
    assert.equal(block(-32, 87, -29), 16);
    assert.equal(block(-33, 87, -29), 13);
    assert.equal(block(-38, 87, -32), 17);
    assert.equal(block(-38, 87, -33), 14);
});

test('o mirante vê um canal de mar aberto e a cerejeira da ilhota fica cercada de água', () => {
    const block = world();
    assert.equal(block(37, 73, 10), 1);
    assert.equal(block(37, 74, 10), 0);
    assert.equal(block(37, 75, 10), 0);
    for (let x = 50; x <= 123; x++) assert.equal(block(x, SEA, 10), 23);
    for (let d = -13; d <= 13; d++) {
        for (const edge of [-13, 13]) {
            assert.equal(block(74 + edge, SEA, 34 + d), 23);
            assert.equal(block(74 + d, SEA, 34 + edge), 23);
        }
    }
    // A entrada do farol ocupa o antigo tronco. A cerejeira agora fica na enseada.
    assert.equal(block(75,62,40),55);
    assert.equal(block(76,71,40),56);
    assert.equal(block(74,62,34),0);
    assert.equal(block(39, 75, -1), 56);
    assert.equal(block(39, 70, 3), 55);
    for (let x = 36; x <= 39; x++) assert.equal(block(x, 73, 3), 55);
    assert.equal(block(36, 75, 3), 56);
});

test('o abrigo tem telhado, chaminé e acesso livre a partir da clareira', () => {
    const block = world();
    let y = 64;
    for (let z = 0; z >= -8; z--) {
        const next = height(20, z);
        assert.ok(Math.abs(next - y) <= 1);
        assert.equal(block(20, next + 1, z), 0);
        assert.equal(block(20, next + 2, z), 0);
        y = next;
    }
    assert.equal(block(20, y, -8), 15);
    assert.equal(block(20, 74, -8), 66);
    assert.equal(block(22, 75, -10), 19);
});

test('o teleporte da mina tem chão e a vista passa pelos suportes da galeria', () => {
    const block = world();
    assert.equal(block(-49, 31, -11), 3);
    assert.equal(block(-49, 32, -11), 0);
    assert.equal(block(-49, 33, -11), 0);
    for (let step = 0; step <= 56; step++) {
        const t = step / 56;
        assert.equal(block(Math.floor(-48.5 - 4 * t), Math.floor(33.62 + 3.38 * t), Math.floor(-10.5 - 14 * t)), 0);
    }
    assert.equal(block(-51, 39, -16), 64);
    assert.equal(block(-55, 41, -16), 15);
    assert.equal(block(-55, 41, -17), 15);
});

test('clareira segura e acesso à entrada com minério exposto', () => {
    const block = world();
    for (let x = 6; x <= 10; x++) {
        for (let z = 11; z >= -11; z--) {
            const y = z < -8 ? 63 : 64;
            assert.ok(block(x, y, z));
            assert.equal(block(x, y + 1, z), 0);
            assert.equal(block(x, y + 2, z), 0);
        }
    }
    const exposed = new Set();
    for (let x = 2; x <= 14; x++) {
        for (let z = -6; z >= -10; z--) {
            for (let y = 65; y <= 72; y++) {
                if (!block(x, y - 1, z)) exposed.add(block(x, y, z));
            }
        }
    }
    assert.ok(exposed.has(9) && exposed.has(12));
});

test('é possível descer a pé até o salão profundo usando degraus de um bloco', () => {
    const block = world();
    const queue = [[8, 64, 8]];
    const seen = new Set();
    const directions = [[1, 0], [0, 1], [-1, 0], [0, -1]];
    for (let i = 0; i < queue.length; i++) {
        const [x, y, z] = queue[i];
        if (y <= -225) return;
        for (const [dx, dz] of directions) {
            const X = x + dx, Z = z + dz;
            if (X < -58 || X > 20 || Z < -54 || Z > 28) continue;
            for (let Y = y - 1; Y <= Math.min(64, y + 1); Y++) {
                const key = Y * 128 * 128 + X * 128 + Z;
                if (seen.has(key)) continue;
                const floor = block(X, Y, Z);
                if (!floor || floor === 23 || (floor >= 29 && floor <= 31)) continue;
                if (block(X, Y + 1, Z) || block(X, Y + 2, Z)) continue;
                seen.add(key);
                queue.push([X, Y, Z]);
            }
        }
    }
    assert.fail('A passagem para o subsolo está bloqueada.');
});

test('os salões expõem os sete minérios e reservam os mais raros para o fundo', () => {
    const block = world();
    const exposed = new Set();
    for (let x = -60; x <= -45; x++) {
        for (let z = -25; z <= -5; z++) {
            for (let y = -245; y <= 42; y++) {
                const id = block(x, y, z);
                if (id === 46) assert.ok(y < -110);
                if (id === 47) assert.ok(y < -90);
                const ore = (id >= 8 && id <= 12) || id === 46 || id === 47;
                if (ore && (!block(x, y + 1, z) || !block(x, y - 1, z))) exposed.add(id);
            }
        }
    }
    assert.deepEqual(exposed, new Set([8, 9, 10, 11, 12, 46, 47]));
});

test('os bosques têm luz, vegetação, passagem livre e rocha entre câmaras', () => {
    for(const seed of [121126,42,90817]) {
        const block=world(seed);
        let bulbs=0, stems=0, roots=0, stone=0;
        for(let level=31;level>=-225;level-=64) {
            let previous=level;
            for(let x=-50;x>=-70;x--) {
                const y=[previous,previous+1,previous-1].find(y=>
                    block(x,y,-12) && !block(x,y+1,-12) && !block(x,y+2,-12));
                assert.notEqual(y,undefined,`seed ${seed}, nível ${level}, caminho interrompido em ${x}`);
                previous=y;
            }
            for(let x=-76;x<=-60;x++) for(let z=-28;z<=4;z++) {
                for(let y=level-3;y<level+14;y++) {
                    const id=block(x,y,z);
                    if(id===49) bulbs++;
                    if(id===51) stems++;
                    if(id===13) roots++;
                }
            }
            for(let z=-50;z<21;z++) {
                // A sala do selo ocupa x=-98. A parede nova em x=-101 deve permanecer fechada.
                const id=block(level===31?-101:-98,level+2,z);
                if(level===31&&z>=-28&&z<=-26){
                    assert.equal(id,z===-26?24:0,'saída iluminada para as Raízes');
                }else if(id===3 || id>=8 && id<=12 || id===46 || id===47 || level===31&&id===19&&z>=-14&&z<=-10) stone++;
            }
        }
        assert.equal(block(-98,32,-12),65,'pedestal no interior da sala');
        assert.equal(block(-98,33,-12),0,'espaço para o selo');
        assert.ok(stone===352,'o túnel atravessa duas salas adjacentes');
        assert.ok(bulbs>=8 && stems>0 && roots>0,`bioma incompleto ${seed}: ${bulbs} ${stems} ${roots}`);
    }
});
