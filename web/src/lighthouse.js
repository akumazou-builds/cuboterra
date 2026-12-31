import * as T from 'three';
import {solid} from './blocks.js';
import {forecast} from './weather.js';
import plan from '../../assets/living/lighthouse.json' with {type:'json'};

const key=xyz=>xyz.slice(0,3).join(',');
const module=id=>id===254||id===255;
const directions=[[-1,0,0],[1,0,0],[0,1,0],[0,-1,0],[0,0,1],[0,0,-1]];
const source=plan.nodes.filter(r=>r[3]===2).map(key);

// Circuito da torre. Mesmas seis faces, 12 unidades por bateria e uma
// unidade por lâmpada a cada segundo, na ordem das coordenadas do Godot.
export function supply(world,state,advance,wind=3,outputs=null){
    const nodes=new Map(),changes=[];
    const grid=state.lighthouse;
    outputs?.clear();
    for(const row of plan.nodes){
        const [x,y,z,role]=row,k=key(row);
        if(!module(world.block(x,y,z))){
            if(role===2)grid.charge[source.indexOf(k)]=0;
            continue;
        }
        if(!grid.off||k!==key(plan.switch))nodes.set(k,row);
    }
    for(const [start,first] of nodes){
        nodes.delete(start);
        const group=[first];
        for(const [x,y,z] of group)for(const [dx,dy,dz] of directions){
            const k=[x+dx,y+dy,z+dz].join(',');
            if(nodes.has(k)){group.push(nodes.get(k));nodes.delete(k)}
        }
        group.sort((a,b)=>a[0]-b[0]||a[1]-b[1]||a[2]-b[2]);
        let output=0;
        const batteries=[],lamps=[];
        for(const row of group){
            const [x,y,z,role]=row;
            if(role===1){
                let sky=true;
                for(let h=y+1;h<=511;h++){
                    if(solid(world.block(x,h,z))){sky=false;break}
                }
                if(sky){output+=wind;outputs?.set(key(row),wind)}
            }
            if(role===2)batteries.push(source.indexOf(key(row)));
            if(role===3)lamps.push(row);
        }
        if(advance)for(const i of batteries){
            const delta=Math.max(-grid.charge[i],Math.min(12-grid.charge[i],output-lamps.length));
            grid.charge[i]+=delta;
            output-=delta;
        }
        for(const [x,y,z] of lamps){
            const lit=output-- > 0?255:254;
            if(world.block(x,y,z)!==lit)changes.push([x,y,z,lit]);
        }
    }
    if(changes.length)world.editBatch(changes);
    return world.block(...plan.lamp)===255;
}

export function lighthouse(stage,world,state,model,ui){
    const pivot=new T.Vector3(78.5,83.5,35.5);
    const lens=model(plan.lens,...pivot.toArray(),true);
    const glow=model(plan.glow,...pivot.toArray());
    const panel=model(plan.control,75.5,63.5,33.5,true);
    const handle=model([[0,0,.17,.11,.12,.42,0,'#473440'],[0,0,.39,.56,.16,.16,0,'#ed6841']],75.5,63.5,34.19,true);
    const supports=new Map(plan.wires.map(row=>[key(row),row[3]]));
    let cables;
    function updateCables(){
        if(cables){cables.removeFromParent();cables.dispose();cables=null}
        const parts=[];
        for(const [x,y,z,,run] of plan.wires){
            if(world.block(x,y,z)===254)parts.push(...run);
        }
        if(parts.length){
            cables=model(parts,0,0,0,true);
            cables.visible=true;
        }
    }
    const outputs=new Map();
    const turbines=plan.nodes.filter(r=>r[3]===1).map(([x,y,z])=>({
        x,y,z,k:key([x,y,z]),rotor:model(plan.turbine,x+.5,y+1,z+.5,true)
    }));
    const cone=new T.Mesh(new T.CylinderGeometry(4.65,.34,1,24,1,true),new T.ShaderMaterial({
        transparent:true,depthWrite:false,side:T.DoubleSide,blending:T.AdditiveBlending,
        vertexShader:`varying vec3 radial,view;
        varying float fade;
        void main(){
            vec4 v=modelViewMatrix*vec4(position,1.);
            radial=mat3(modelViewMatrix)*vec3(position.x,0.,position.z);
            view=v.xyz;
            fade=1.-uv.y;
            gl_Position=projectionMatrix*v;
        }`,
        fragmentShader:`varying vec3 radial,view;
        varying float fade;
        void main(){
            float edge=abs(dot(normalize(radial),normalize(view)));
            float a=(.025+.30*smoothstep(0.,.87,edge))*pow(clamp(fade,0.,1.),1.25);
            gl_FragColor=vec4(1.,.76,.36,a);
        }`
    }));
    cone.visible=false;
    stage.scene.add(cone);
    const dir=new T.Vector3(),beacon=stage.uniforms.beacon.value;
    let present='',on=false,angle=Math.PI/2,elapsed=0,ray=0,range=0,dirty=true,last=-1,near=false;
    function operate(cell){
        if(key(cell)!==key(plan.switch)||!module(world.block(...cell)))return false;
        state.lighthouse.off=!state.lighthouse.off;
        dirty=true;
        ui.say(ui.tr(state.lighthouse.off?'Farol da Sakura · circuito aberto':'Farol da Sakura · circuito fechado'));
        tick(0);
        return true;
    }
    function tick(dt){
        if(!world.chunkAt(78,35)?.blocks){
            if(last!==-1){
                lens.visible=panel.visible=handle.visible=glow.visible=cone.visible=on=false;
                for(const t of turbines)t.rotor.visible=false;
                if(cables)cables.visible=false;
                beacon.set(0,0,0,0);last=-1;near=false;
            }
            return;
        }
        elapsed+=dt;
        const advance=elapsed>=1;
        if(last!==world.revision){
            // Uma edição longe da torre não deve apagar uma lâmpada já paga
            // pela bateria até o próximo segundo da simulação.
            const modules=plan.nodes.map(([x,y,z])=>+module(world.block(x,y,z))).join('');
            if(last===-1||present!==modules){
                updateCables();
                dirty=true;
            }
            present=modules;
            last=world.revision;
        }
        if(advance||dirty){
            if(advance)elapsed%=1;
            const wind=forecast(71,33,state.weatherDays)===2?5:3;
            // A prévia só é necessária se a topologia ou a chave mudar.
            on=supply(world,state,advance,wind,outputs);
            last=world.revision;dirty=false;
            lens.visible=module(world.block(...plan.lamp));
            glow.visible=cone.visible=on;
            panel.visible=handle.visible=module(world.block(...plan.switch));
            handle.rotation.x=state.lighthouse.off ? .7 : -.7;
            if(!on)beacon.set(0,0,0,0);
        }
        for(const {x,y,z,k,rotor} of turbines){
            rotor.visible=module(world.block(x,y,z))&&world.block(x,y+1,z)===0;
            if(rotor.visible)rotor.rotation.y=(rotor.rotation.y+dt*(outputs.get(k)||0)*.64)%(Math.PI*2);
        }
        const close=stage.camera.position.distanceToSquared(panel.position)<42;
        if(close&&!near&&panel.visible)ui.say(ui.tr('Farol da Sakura · Use a alavanca de cobre na entrada.'));
        near=close;
        if(!on)return;
        angle=(angle+dt*Math.PI*2/plan.period)%(Math.PI*2);
        dir.set(-Math.sin(angle),0,-Math.cos(angle));
        glow.rotation.y=lens.rotation.y=angle;
        ray-=dt;
        if(ray<=0){
            ray=.065;
            range=plan.range;
            for(let i=2;i<plan.range*2;i++){
                const x=Math.floor(pivot.x+dir.x*i*.5),z=Math.floor(pivot.z+dir.z*i*.5);
                if(!world.chunkAt(x,z)?.blocks)break;
                const id=world.block(x,83,z);
                if(id!==20&&solid(id)){range=i*.5;break}
            }
            const len=Math.max(.02,range-.84);
            cone.scale.set(len/65,len,len/65);
        }
        cone.visible=range>1.14;
        cone.position.copy(pivot).addScaledVector(dir,(range+.84)/2);
        cone.rotation.set(-Math.PI*.5,angle,0,'YXZ');
        beacon.set(dir.x,dir.y,dir.z,range);
    }
    return {tick,operate,support:k=>supports.get(k),isSwitch:cell=>!!cell&&key(cell)===key(plan.switch)&&module(world.block(...cell)),report:()=>({on,angle,range,wireParts:cables?.count??0,off:state.lighthouse.off,charge:state.lighthouse.charge})};
}
