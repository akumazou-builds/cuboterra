import test from 'node:test';
import assert from 'node:assert/strict';
import {voxelHorizon} from '../src/horizon.js';
import {height,regionAt,surfaceBlock,SEA,generate,MIN_Y} from '../src/terrain.js';
import {tile} from '../src/mesh.js';

test('a encosta da 121126 usa os blocos e as texturas da Brisa em vez de um plano inclinado',()=>{
    const parts=voxelHorizon(64,0,32,32,6);
    const top=new Map();
    for(const {faces,min,max} of parts){
        for(let i=0;i<faces.length;i+=8){
            const x=faces[i],y=faces[i+1],z=faces[i+2],t=faces[i+3];
            const w=faces[i+4],h=faces[i+5],d=faces[i+6],side=faces[i+7];
            assert.ok(x>=min[0]&&y>=min[1]&&z>=min[2]&&x+w<=max[0]&&y+h<=max[1]&&z+d<=max[2]);
            assert.ok(side===0?h===0:side>=2&&side<=5&&h>0);
            if(side||t>7&&t!==27)continue;
            if(x+64>190||x+w+64<140||z< -90||z> -44)continue;
            for(let a=0;a<w;a++)top.set([64+x+a,z].join(','),[y,t]);
        }
    }
    for(let z=-90;z<=-44;z++)for(let x=140;x<=190;x++){
        const y=height(x,z,121126,32);
        const id=y<SEA?23:surfaceBlock(x,z,y,121126,regionAt(x,z,121126,32));
        assert.deepEqual(top.get([x,z].join(',')),[Math.max(SEA,y)+1,tile(id,0)]);
    }
});

test('trocar a origem mantém o pico e a cobertura base dos chunks completos',()=>{
    for(const size of [32,64]){
        const chunk=generate(10,-4,121126,size);
        for(const origin of [64,128]){
            const parts=voxelHorizon(origin,0,32,size,6);
            let checked=0;
            for(const {faces} of parts)for(let i=0;i<faces.length;i+=8){
                const z=faces[i+2];
                if(faces[i+7]||faces[i+3]>7||z< -64||z>= -48)continue;
                for(let x=origin+faces[i];x<origin+faces[i]+faces[i+4];x++){
                    if(x<160||x>=176)continue;
                    const index=(z&15)*16+(x&15),y=chunk.ground[index];
                    assert.equal(faces[i+1],y+1);
                    // Os veios são aplicados sobre pedra só na geração completa.
                    const id=chunk.blocks[(y-MIN_Y)*256+index];
                    const ore=(id>=8&&id<=12)||id===46||id===47;
                    assert.equal(faces[i+3],tile(ore?3:id,0));
                    checked++;
                }
            }
            assert.equal(checked,256);
        }
    }
});

test('a extensão de 256 chunks tem limite de memória e alcança todos os lados',()=>{
    const parts=voxelHorizon(0,0,256,64,16);
    assert.ok(parts.reduce((n,p)=>n+p.faces.byteLength,0)<8*1024*1024);
    for(const axis of [0,2]){
        assert.ok(parts.some(p=>p.min[axis]<=-4096));
        assert.ok(parts.some(p=>p.max[axis]>=4096));
    }
});
