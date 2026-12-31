import plan from '../../assets/living/lighthouse.json' with {type:'json'};
import {blockIndex} from './blocks.js';
import {MIN_Y} from './terrain.js';

// Vista exclusiva para construir a malha. A simulação e a mira continuam
// encontrando o condutor. As conexões finas são desenhadas em um único lote.
const mounts=plan.wires.map(([x,y,z,wall])=>[blockIndex(x,y,z,MIN_Y),wall]);
export function wireSurface(chunk,cx,cz){
    if(cx!==(plan.switch[0]>>4)||cz!==(plan.switch[2]>>4))return chunk;
    const blocks=chunk.blocks.slice();
    for(const [i,wall] of mounts)if(blocks[i]===254)blocks[i]=wall;
    return {...chunk,blocks};
}
