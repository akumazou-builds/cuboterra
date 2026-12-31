import * as T from 'three';
import data from './equipment.json' with {type:'json'};
import {pick} from './inventory.js';
import {solid} from './blocks.js';

// Malhas geradas pelo próprio jogo em tools/export_web_gear.gd. Cada vértice
// guarda xyz em décimos de milímetro, UV de 16 bits e o sombreado da face.
function decode([count,base64]){
    const bytes=Uint8Array.from(atob(base64),c=>c.charCodeAt(0));
    const src=new DataView(bytes.buffer);
    const position=new Float32Array(count*3), uv=new Float32Array(count*2), shade=new Float32Array(count);
    for(let i=0;i<count;i++){
        const start=i*12;
        for(let j=0;j<3;j++)position[i*3+j]=src.getInt16(start+j*2,true)/10000;
        for(let j=0;j<2;j++)uv[i*2+j]=src.getUint16(start+6+j*2,true)/65535;
        shade[i]=.32+.68*bytes[start+10]/160;
    }
    // Godot usa sentido horário na face frontal.
    const indices=new Uint16Array(bytes.buffer,count*12);
    for(let i=0;i<indices.length;i+=3){
        const b=indices[i+1]; indices[i+1]=indices[i+2]; indices[i+2]=b;
    }
    const mesh=new T.BufferGeometry();
    mesh.setAttribute('position',new T.BufferAttribute(position,3));
    mesh.setAttribute('uv',new T.BufferAttribute(uv,2));
    mesh.setAttribute('shade',new T.BufferAttribute(shade,1));
    mesh.setIndex(new T.BufferAttribute(indices,1));
    return mesh;
}

function pose(part,values){
    const a=part.matrix.elements;
    for(let i=0;i<12;i++)a[i+Math.floor(i/3)]=values[i]/10000;
    if(part.matrixAutoUpdate)part.matrix.decompose(part.position,part.quaternion,part.scale);
    part.matrixWorldNeedsUpdate=true;
}

export function equipment(stage,world,slots,player,settings){
    const {camera,scene,renderer,atlas,uniforms}=stage;
    const loader=new T.TextureLoader(), light={value:1};
    function texture(png){
        const map=loader.load('data:image/png;base64,'+png);
        map.flipY=map.generateMipmaps=false;
        map.minFilter=map.magFilter=T.NearestFilter;
        return map;
    }
    const textures=data.textures.map(texture);
    let size=atlas.image.width/16;
    const materials=[texture(data.pages[size]),...textures].map(map=>new T.ShaderMaterial({
        uniforms:{map:{value:map},light},
        vertexShader:`attribute float shade;
            varying float tone;
            varying vec2 st;
            void main(){
                st=uv; tone=shade;
                gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);
            }`,
        fragmentShader:`uniform sampler2D map;
            uniform float light;
            varying float tone;
            varying vec2 st;
            void main(){
                vec4 ink=texture2D(map,st);
                if(ink.a<.5) discard;
                gl_FragColor=vec4(ink.rgb*sqrt(tone*light),1.);
            }`
    }));
    const meshes=[], get=i=>meshes[i]??=decode(data.meshes[i]);
    const overlay=new T.Scene(), lens=new T.PerspectiveCamera(74,1,.025,4);
    const outside=camera.clone(), last=camera.position.clone(), direction=new T.Vector3();
    const rig={}, nodes=[], wear=[];
    for(const [parent,t,name,mesh,slot] of data.nodes){
        const mat=slot>0&&slot<=4?1+slot:1;
        const node=mesh<0?new T.Group():new T.Mesh(get(mesh),materials[mat]);
        pose(node,t);
        (nodes[parent]??(name==='body'?scene:overlay)).add(node);
        if(name)rig[name]=node;
        if(slot)wear.push([node,slot]);
        nodes.push(node);
    }
    const hands=['R','L'].map((s,i)=>{
        const item=new T.Mesh(), held=new T.Mesh();
        // A projeção do arco contém cisalhamento. Preservar a base completa
        // impede que a decomposição em rotação e escala desvie a corda.
        item.matrixAutoUpdate=held.matrixAutoUpdate=false;
        rig['wrist'+s].add(item);
        rig['grip'+s].add(held);
        return {item,held,view:rig['view'+s],arm:rig['arm'+s],leg:rig['leg'+s],side:1-i*2,id:0,raise:0};
    });
    function dress(hand,id,frame){
        const pattern=data.items[id]?.[frame];
        const {item,held,side}=hand;
        item.visible=held.visible=!!pattern;
        if(!pattern)return;
        item.geometry=get(pattern[0]);
        held.geometry=get(pattern[6]);
        item.material=held.material=materials[pattern[1]?1+pattern[1]:0];
        pose(item,pattern[side>0?2:4]);
        pose(held,pattern[side>0?3:5]);
    }
    let roll=0;
    let mode=0, swing=0, gait=0, step=0, guard=0, equipped=-1;
    // Poses relativas aos pulsos, amostradas do jogador pelo exportador Godot.
    const arrow=new T.Group();
    for(const [index,t] of data.arrow){
        const part=new T.Mesh(get(index),materials[0]);
        pose(part,t);
        arrow.add(part);
    }
    overlay.add(arrow);
    let drawing=false, draw=0, lastPose=null;
    function cancelDraw(){drawing=false;draw=0}
    rig.body.visible=false;
    function render(dt,id,blocking,secondary=false,support){
        if(size!==atlas.image.width/16){
            size=atlas.image.width/16;
            const map=materials[0].uniforms.map;
            map.value.dispose();
            map.value=texture(data.pages[size]);
        }
        const off=support||0;
        if(id!==361||blocking)cancelDraw();
        draw=T.MathUtils.clamp(draw+dt*(drawing?2.5:-10),0,1);
        const stance=id===361&&!blocking&&(!off||drawing||draw>0)
            ?data.bow[draw>0?1+Math.round(T.MathUtils.smoothstep(draw,.31,1)*14):0]:null;
        if(lastPose!==stance && lastPose){
            for(const i in lastPose[1])pose(nodes[i],data.nodes[i][1]);
            if(!stance)hands[0].frame=-1;
        }
        lastPose=stance;
        let mask=0;
        for(let i=0;i<4;i++)if(slots[i+37]?.id===287+i)mask|=1<<i;
        if(mask!==equipped){
            for(const [part,index] of wear){
                const bit=Math.abs(index)===5?1:Math.abs(index)-1;
                part.visible=!!(mask&(1<<bit))===(index>0);
            }
            equipped=mask;
        }
        const p=camera.position,distance=Math.hypot(last.x-p.x,last.z-p.z);
        last.copy(p);
        // Mesma passada do Godot. Deslocamentos instantâneos e voo não contam.
        const walking=dt>0&&player.grounded&&distance<.6&&distance>.08*dt;
        if(walking)step=(step+3.1*distance)%(Math.PI*2);
        const target=walking?Math.min(1,distance/(dt*4.8)):0;
        gait+=T.MathUtils.clamp(target-gait,-7*dt,7*dt);
        const smoothing=Math.min(1,dt*13);
        const animate=settings.animateHands||mode!==0;
        guard+=(Number(blocking&&(off===371||id===371))-guard)*smoothing;
        swing=animate?Math.max(0,swing-dt*(id===361?2.5:pick(id)?1/.33:3.6)):0;
        const t=1-swing,ease=T.MathUtils.smoothstep, mining=pick(id)&&swing>0;
        const pull=mining?ease(t,0,.23)*(1-ease(t,.23,.49)):0;
        const strike=mining?ease(t,.23,.49)*(1-ease(t,.53,1)):0;
        const recoil=mining?ease(t,.53,.72)*(1-ease(t,.72,1)):0;
        rig.wristR.rotation.x=.36*pull-.84*strike;
        rig.gripR.rotation.x=.50*recoil-.34*pull-.87*strike;
        const pulse=Math.sin(swing*Math.PI), walk=Math.sin(step)*gait;
        const sway=animate?walk*settings.viewMotion*.01:0;
        roll=mode===0&&sway?-.009*sway:0;
        light.value=Math.max(.54,1-uniforms.depth.value*.36-(1-uniforms.day.value)*.26);
        for(const h of hands){
            const k=h.side, right=k>0, next=right?(id||0):off;
            const frame=right&&stance?stance[0]:0;
            if(next!==h.id||frame!==h.frame){
                if(next!==h.id)h.raise=.16;
                h.frame=frame; h.id=next;
                dress(h,next,frame);
            }
            h.raise=animate?Math.max(0,h.raise-dt):0;
            const hit=right&&!mining?pulse:0, block=next===371?guard:0;
            h.view.visible=right||!!off;
            const reach=Math.min(1,camera.aspect/1.33);
            h.view.position.set(k*(.47*reach+.025*sway-.15*hit-.25*block),-.44+.023*Math.abs(sway)+.12*hit+.23*block-h.raise,-.68);
            h.view.rotation.set(.29+.65*hit,.22*k+.4*hit,-.27*k+.09*sway,'YXZ');
            h.arm.rotation.set((next ? .43 : .05)+.54*walk*k+.86*hit+.82*block,0,k*(mask&2 ? .105 : .06),'YXZ');
            if(right&&mining){
                h.view.position.x-=(.142*pull+.315*strike)*reach;
                h.view.position.y+=.11*pull+.038*strike;
                h.view.position.z+=.15*pull-.065*strike+.10*recoil;
                h.view.rotation.x+=.34*pull+.65*strike;
                h.view.rotation.y+=.11*pull+.22*strike;
                h.view.rotation.z*=1-strike-.52*pull;
                h.arm.rotation.x=h.arm.rotation.x*(1-pull-strike)+2.25*pull+(1.57+camera.rotation.x)*strike;
            }
            h.leg.rotation.x=-.6*walk*k;
        }
        arrow.visible=!!(drawing&&stance?.[4].length);
        hands[1].held.visible=hands[1].item.visible=!!off&&!stance;
        if(stance){
            hands[1].view.visible=true;
            for(const i in stance[1])pose(nodes[i],stance[1][i]);
            pose(hands[0].item,stance[2]);
            pose(hands[0].held,stance[3]);
            if(arrow.visible)pose(arrow,stance[4]);
        }
        if(mode){
            // Mantém a câmera dos comandos nos olhos. Só a câmera de exibição
            // recua até o primeiro obstáculo ou se vira para o rosto.
            outside.copy(camera,false);
            camera.getWorldDirection(direction).multiplyScalar(mode===1?-1:1);
            let dist=0;
            for(let i=1;i<=36;i++){
                const t=i*.1;
                if(solid(world.block(Math.floor(p.x+t*direction.x),Math.floor(p.y+t*direction.y),Math.floor(p.z+t*direction.z))))break;
                dist=t;
            }
            if(dist>1.0){
                rig.body.scale.x=(settings.hand===1)!==secondary?-1:1;
                rig.body.visible=true;
                rig.body.position.copy(p);rig.body.position.y-=1.62;
                rig.body.rotation.y=camera.rotation.y;
                rig.head.rotation.x=camera.rotation.x;
                outside.position.addScaledVector(direction,dist-.18);
                outside.lookAt(p.x,p.y-.5,p.z);
                world.sight.update(outside.position,!world.customAtlas);
                renderer.render(scene,outside);
                return;
            }
        }
        rig.body.visible=false;
        // O giro só existe no desenho. A mira, os saltos e o save usam a câmera neutra.
        camera.rotation.z=roll;
        world.sight.update(camera.position,!world.customAtlas);
        renderer.render(scene,camera);
        camera.rotation.z=0;
        camera.updateMatrixWorld();
        overlay.scale.x=(settings.hand===1)!==secondary?-1:1;
        if(lens.aspect!==camera.aspect){lens.aspect=camera.aspect;lens.updateProjectionMatrix()}
        renderer.autoClear=false;
        renderer.clearDepth();
        renderer.render(overlay,lens);
        renderer.autoClear=true;
    }
    return {render,get roll(){return roll},cancelDraw,beginDraw(){drawing=true},releaseDraw(){drawing=false},
        get drawing(){return drawing},action(){swing=1},cycle(){mode=(mode+1)%3;return mode}};
}
