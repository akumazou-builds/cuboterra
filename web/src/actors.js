import rabbit from '../../assets/living/rabbit.json' with {type:'json'};
const rabbitParts=rabbit.map(([x,y,z,w,h,d,color,rz])=>[x,y,z,w,h,d,color==='fur'?0:parseInt(color,16),rz]);
import * as T from 'three';
import { height } from './terrain.js';
import { solid } from './blocks.js';

const outfits=[
    [0x358880,0xf1ac6d,0x582f2a,0xea9d62],
    [0x4b658f,0xc88861,0x3f302e,0x9e512e],
    [0xb1566c,0xffcf9d,0x62382d,0xd89a50],
    [0xa73827,0xd49468,0x6b3625,0xcf894a]
];
const grass=new Set([1,2,4,5,65]);

// Escolher um pouso com dois blocos de espaço livre. Nenhum teste de
// terreno é feito por quadro, apenas no pouso ou no início de uma ação.
function landing(world,x,z) {
    x=Math.floor(x);z=Math.floor(z);
    if(!world.chunkAt(x,z)?.blocks) return;
    const floor=height(x,z);
    for(let y=floor+1;y>=floor-2;y--) {
        const id=world.block(x,y,z);
        if(!solid(id)) continue;
        if(grass.has(id) && !solid(world.block(x,y+1,z)) && !solid(world.block(x,y+2,z))) {
            return new T.Vector3(x+.5,y+1,z+.5);
        }
        return;
    }
}

function startMove(a,p,world,t,flee) {
    const base=flee?Math.atan2(a.pos.x-p.x,a.pos.z-p.z):a.yaw+1.7;
    const distance=a.bird ? 5 : flee?2:1;
    for(const turn of [0,.7,-.7,1.5,-1.5,Math.PI]) {
        const yaw=base+turn;
        const end=landing(world,a.pos.x+Math.sin(yaw)*distance,a.pos.z+Math.cos(yaw)*distance);
        if(!end || Math.abs(end.y-a.pos.y)>1 || end.distanceToSquared(a.home)>64 || end.distanceToSquared(p)<2) continue;
        const arc=a.bird?2.3:.52;
        let clear=true;
        for(let i=1;i<distance*3;i++) {
            const f=i/(distance*3);
            const x=Math.floor(a.pos.x+(end.x-a.pos.x)*f),z=Math.floor(a.pos.z+(end.z-a.pos.z)*f);
            const y=Math.floor(a.pos.y+(end.y-a.pos.y)*f+4*f*(1-f)*arc);
            if(solid(world.block(x,y,z)) || solid(world.block(x,y+1,z))) {clear=false;break}
        }
        if(!clear) continue;
        a.yaw=Math.atan2(end.x-a.pos.x,end.z-a.pos.z);
        a.move={from:a.pos.clone(),end,start:t,duration:a.bird?1.65:.41,arc};
        return;
    }
    a.next=t+.75;
}

// Blocos coloridos de todas as figuras compartilham geometria, material
// e uma única chamada de desenho. A pose é atualizada a 30 Hz.
export function addActors({scene,camera,uniforms,cue},world,people) {
    const geo=new T.BoxGeometry();
    const tones=[];
    for(let i=0;i<geo.attributes.normal.count;i++) {
        const tone=.8+.15*geo.attributes.normal.getY(i)+.09*geo.attributes.normal.getX(i);
        tones.push(tone,tone,tone);
    }
    geo.setAttribute('color',new T.Float32BufferAttribute(tones,3));
    const batch=new T.InstancedMesh(geo,new T.MeshBasicMaterial({vertexColors:true}),400);
    batch.count=0;
    batch.frustumCulled=false;
    batch.instanceMatrix.setUsage(T.DynamicDrawUsage);
    batch.layers.set(1);
    scene.add(batch);
    const root=new T.Object3D(),part=new T.Object3D(),matrix=new T.Matrix4(),ink=new T.Color();
    const residents=people.map(person=>new T.Vector3(...person.at).add(new T.Vector3(.5,0,.5)));
    const animals=[[5,4],[11,3],[10,26],[5,30],[35,12],[75,39],[3,5],[14,4],[12,27],[6,34],[32,10]]
        .map(([x,z],i)=>({bird:i<6,home:new T.Vector3(x+.5,height(x,z)+1,z+.5),pos:null,
            next:i*.8,alert:0,phase:i*2.7,yaw:i*2.33,move:null}));
    function origin(pos,yaw) {
        root.position.copy(pos);
        root.rotation.y=yaw;
        root.updateMatrix();
    }
    function box(x,y,z,w,h,d,color,rx=0,rz=0) {
        part.position.set(x,y,z);
        part.rotation.set(rx,0,rz);
        part.scale.set(w,h,d);
        part.updateMatrix();
        matrix.multiplyMatrices(root.matrix,part.matrix);
        batch.setMatrixAt(batch.count,matrix);
        batch.setColorAt(batch.count++,ink.setHex(color));
    }
    function human(pos,i,t,dist) {
        const [cloth,skin,hair,accent]=outfits[i%outfits.length];
        origin(pos,Math.atan2(camera.position.x-pos.x,camera.position.z-pos.z));
        const head=1.53+.013*Math.sin(t*2+i);
        const wave=dist<42 ? Math.max(0,Math.sin(t*1.6+i)) : 0;
        for(const s of [-1,1]) {
            box(s*.122,.36,0,.225,.55,.28,0x36414b);
            box(s*.122,.10,.035,.245,.2,.36,0x583628);
            const lift=s>0?wave:0;
            box(s*(.346+lift*.12),1.05+lift*.14,0,.18,.38,.26,cloth,0,s*(.09+lift*1.3));
            box(s*(.377+lift*.22),.78+lift*.59,.022,.16,.19,.21,skin);
        }
        box(0,.94,0,.52,.67,.32,cloth);
        box(0,.84,.17,.36,.49,.055,accent);
        box(0,.804,.01,.55,.084,.36,0x67412e);
        box(0,.805,.208,.1,.078,.04,0xffdf8b);
        box(0,1.235,0,.53,.106,.36,0xffecba);
        box(0,head,0,.52,.50,.50,skin);
        box(0,head+.19,-.015,.57,.17,.56,hair);
        box(0,head,-.22,.55,.46,.12,hair);
        for(const s of [-1,1]) {
            box(s*.265,head+.04,-.04,.06,i===1?.26:.48,.35,hair);
            box(s*.118,head+.01,.254,.056,(t+i)%4<.13?.012:.077,.02,0x31262c);
            box(s*.161,head-.069,.254,.075,.032,.016,0xe18a71);
        }
        box(0,head-.108,.255,.094,.024,.019,0x884334);
        if(i===1) {
            box(0,head-.192,.224,.45,.12,.11,hair);
            box(0,head+.276,.04,.64,.106,.65,cloth);
        } else if(i===0) {
            box(0,head+.26,0,.82,.075,.79,0xffcf7b);
            box(0,head+.365,0,.52,.16,.52,0xe9af53);
            box(0,head+.316,0,.54,.052,.54,cloth);
        } else if(i===3) {
            box(0,head+.26,0,.59,.095,.55,0x642e25);
            box(0,head+.355,0,.52,.135,.49,cloth);
            box(0,head-.192,.22,.38,.12,.10,hair);
            box(-.36,.86,.26,.061,.061,.53,0x673523);
            box(-.36,.86,.46,.104,.155,.13,0x475261);
            box(-.36,.74,.46,.078,.12,.205,0x81919d);
            box(-.36,.665,.46,.054,.048,.218,0xd7e5df);
        } else {
            box(0,head+.29,-.205,.32,.24,.30,hair);
            box(.24,head+.16,.13,.14,.14,.14,0xff91b7);
            box(.24,head+.16,.21,.067,.067,.03,0xffdc76);
        }
    }
    function animal(a,t) {
        const fleeing=a.pos.distanceToSquared(camera.position)<10;
        if(!a.move && t>=a.alert && (fleeing || t>=a.next)) {
            startMove(a,camera.position,world,t,fleeing);
            a.alert=t+.8;
        }
        if(a.move) {
            const {from,end,start,duration,arc}=a.move;
            const f=Math.min(1,(t-start)/duration);
            a.pos.lerpVectors(from,end,f);
            a.pos.y+=arc*4*f*(1-f);
            if(f>=1) {
                if(a.bird)cue?.('bird',a.pos.x,a.pos.y,a.pos.z,.91+(a.phase%5)*.04);
                a.move=null;a.next=t+(a.bird?9:3)+a.phase%3;a.alert=t+.4}
        }
        const time=t+a.phase;
        origin(a.pos,a.yaw);
        if(a.bird) {
            const peck=a.move?0:Math.max(0,Math.sin(time*2))**4*Math.abs(Math.sin(time*8));
            const wing=a.move?Math.sin(time*25):0;
            const blue=a.phase%4<2?0x3c7188:0x9f523b;
            box(0,.202,0,.264,.22,.376,blue);
            box(0,.19,.139,.226,.18,.15,0xffdf99);
            box(0,.345-.172*peck,.154,.23,.22,.23,blue);
            box(0,.317-.235*peck,.3,.103,.066,.11,0xffb642);
            box(0,.226,-.236,.14,.062,.19,blue,.28);
            box(0,.269,-.29,.126,.029,.087,0x91acb0);
            box(0,.435-.172*peck,.13,.19,.056,.21,0x284158);
            for(const s of [-1,1]) {
                box(.079*s,.369-.174*peck,.27,.035,.04,.018,0x191c2b);
                box(s*(a.move?.25:.14),.231+wing*.091,0,a.move?.286:.067,.073,.29,0x24475f,0,s*wing);
                box(.114*s,.342-.174*peck,.17,.024,.049,.11,0xffe2af);
                box(.121*s,.373-.174*peck,.215,.024,.046,.044,0x221924);
                box(s*(a.move?.267:.151),.258+wing*.091,-.041,a.move?.135:.062,.041,.14,0x91acb0,0,s*wing);
                box(.064*s,.056,0,.037,.104,.053,0xe3924c);
            }
        } else {
            const fur=a.phase%4<2?0xffe4c3:0xba8763;
            const ear=a.move?.65:.14+.1*Math.sin(time*4);
            for(const [x,y,z,w,h,d,color,rz] of rabbitParts)
                box(x,y,z,w,h,d,color||fur,rz?-ear:0,rz);
        }
    }
    const dir=new T.Vector3(),offset=new T.Vector3();
    function focus() {
        camera.getWorldDirection(dir);
        let target=-1,best=.87;
        for(let i=0;i<residents.length;i++) {
            const pos=residents[i];
            offset.copy(pos);offset.y+=1.35;offset.sub(camera.position);
            const dist=offset.length();
            if(dist>5.5 || dist<.1) continue;
            const align=offset.dot(dir)/dist;
            if(align<=best) continue;
            let hidden=false;
            for(let step=.2;step<dist;step+=.2) {
                const f=step/dist;
                if(solid(world.block(Math.floor(camera.position.x+offset.x*f),Math.floor(camera.position.y+offset.y*f),
                    Math.floor(camera.position.z+offset.z*f)))) {hidden=true;break}
            }
            if(!hidden) {target=i;best=align}
        }
        return target;
    }
    let last=-1,animalTime=0;
    const jobs=residents.map(v=>v.clone());
    const homes=[[.5,32.5],[16.5,32.5],[8.5,40.5],[3.5,32.5]];
    function update(t,enabled,hour=9,motion=true) {
        if(t-last<1/30) return;
        const step=Math.min(.12,t-last)*1.45;
        if(motion)animalTime+=step/1.45;
        last=t;
        batch.count=0;
        for(let i=0;i<residents.length;i++) {
            const pos=residents[i],dist=pos.distanceToSquared(camera.position);
            if(dist<38**2){
                const atHome=hour<5||hour>=19;
                const working=hour>=7&&hour<12||hour>=14&&hour<18;
                const [x,z]=atHome?homes[i]:working?[jobs[i].x,jobs[i].z]:[6.5+i*2,29.5];
                const dx=x-pos.x,dz=z-pos.z;
                const length=Math.hypot(dx,dz);
                if(length>.12&&dist>4){
                    const nx=pos.x+dx/length*step,nz=pos.z+dz/length*step;
                    const free=(a,b)=>![65,66].some(y=>solid(world.block(Math.floor(a),y,Math.floor(b))));
                    if(free(nx,pos.z))pos.x=nx;
                    if(free(pos.x,nz))pos.z=nz;
                }
                human(pos,i,t,dist);
            }
        }
        if(enabled && uniforms.day.value>.5) for(const a of animals) {
            if(a.home.distanceToSquared(camera.position)>26**2) continue;
            if(!a.pos) a.pos=landing(world,a.home.x,a.home.z);
            if(a.pos) animal(a,animalTime);
        }
        batch.visible=!!batch.count;
        if(!batch.visible) return;
        const light=.37+.63*uniforms.day.value;
        batch.material.color.setRGB(light,light,light*.85+.15);
        batch.instanceMatrix.needsUpdate=batch.instanceColor.needsUpdate=true;
    }
    return {focus,update,residents};
}
