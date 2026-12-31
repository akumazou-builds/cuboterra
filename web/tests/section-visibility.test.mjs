import test from 'node:test';
import assert from 'node:assert/strict';
import {generate} from '../src/terrain.js';
import {mesh} from '../src/mesh.js';
import {portals,visibility} from '../src/section-visibility.js';

const fakePart=()=>({
    visible:true,userData:{indexCount:36,terrain:{}},
    geometry:{setDrawRange(start,count){this.range=[start,count]},clearGroups(){this.groups=[]},addGroup(...args){this.groups.push(args)}}
});

test('a visibilidade começa nos olhos e abre ao escavar, inclusive em coordenadas negativas',()=>{
    const graph=visibility(),part=fakePart(),p={x:-14.5,y:-14.5,z:-14.5};
    const start=new Uint8Array(4096).fill(3),tunnel=start.slice(),index=256+16;
    start.fill(0,index+1,index+16);
    start[index+4]=20;
    start[index+5]=23;
    start[index+6]=56;
    const first={x:-1,z:-1,links:[[-1,portals(start)]],ranges:[]};
    const end={x:1,z:-1,links:[[-1,portals(new Uint8Array(4096))]],ranges:[[-1,0,36]],part};
    graph.add(first);
    graph.add(end);
    tunnel.fill(0,index,index+16);
    const middle=()=>({x:0,z:-1,links:[[-1,portals(tunnel)]],ranges:[]});
    tunnel[index+7]=3;
    const blocked=middle();
    graph.add(blocked);
    graph.update(p);
    assert.equal(part.visible,false);
    graph.mirror(true);
    assert.equal(part.visible,true);
    graph.mirror(false);
    assert.equal(part.visible,false);
    graph.remove(blocked);
    tunnel[index+7]=0;
    graph.add(middle());
    graph.update(p);
    assert.equal(part.visible,true);
    assert.deepEqual(part.geometry.range,[0,36]);
    start[index+2]=3;
    graph.remove(first);
    graph.add({...first,links:[[-1,portals(start)]]});
    graph.update(p);
    assert.equal(part.visible,false);
    graph.update({...p,x:-9.5});
    assert.equal(part.visible,true);
    graph.update(p,false);
    assert.equal(part.visible,true);
});

test('a parede é desenhada, a sala fechada não atravessa a seção e não se conecta ao longo das bordas',()=>{
    const cells=new Uint8Array(4096).fill(3);
    cells[15]=cells[16]=0;
    const info=portals(cells);
    assert.equal(info[0]&2,0);
    assert.equal(info[1]&1,0);
    cells[382]=0;
    assert.equal(portals(cells)[382+6]&63,0);
    const graph=visibility(),part=fakePart();
    graph.add({x:1,z:0,links:[[0,portals(new Uint8Array(4096).fill(3))]],ranges:[[0,0,36]],part});
    graph.update({x:1,y:1,z:1});
    assert.equal(part.visible,true);
});

test('as faixas preservam todos os quads, materiais e eixos da mina e da vila',()=>{
    for(const [cx,cz,band] of [[-4,-1,48],[0,0,80],[-1,1,80]]){
        const chunks=[[0,0],[1,0],[-1,0],[0,1],[0,-1]].map(([x,z])=>generate(cx+x,cz+z,121126,32));
        const a=mesh(...chunks,band),b=mesh(...chunks,band,true);
        const sorted=buf=>{
            const q=[];
            for(let i=0;i<buf.byteLength;i+=32)q.push(Buffer.from(buf,i,32).toString('hex'));
            return q.sort();
        };
        assert.deepEqual(sorted(a.land),sorted(b.land));
        for(const attr of ['water','glass','flora','anchors'])assert.deepEqual(a[attr],b[attr]);
        let cursor=0;
        for(const [,first,count] of b.ranges){
            assert.equal(first,cursor);
            cursor+=count;
        }
        assert.equal(cursor,b.land.byteLength/32*6);
    }
});
