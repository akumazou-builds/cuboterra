import * as T from 'three';
import {solid} from './blocks.js';
import {windAt} from './weather.js';
import {key,moduleAt as module,circuits} from './energy.js';
import {energyModels} from './energy-models.js';
import {createHydroSplash} from './hydro-splash.js';
import {waterworks} from './waterworks.js';
export {supply} from './energy.js';
import plan from '../../assets/living/lighthouse.json' with {type:'json'};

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
    const grid=circuits(world,state,ui);
    const views=energyModels(model,world,grid,{splash:createHydroSplash(stage,ui.waterAnimated,ui.motionAnimated),motionAnimated:ui.motionAnimated});
    const water=waterworks(world,state);
    const wind=(x,z)=>windAt(x,z,state.weatherDays);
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
    let present='',nearby='',on=false,angle=Math.PI/2,elapsed=0,ray=0,range=0,dirty=true,last=-1,near=false;
    function operate(cell){
        if(key(cell)!==key(plan.switch)||!module(world.block(...cell)))return false;
        state.lighthouse.off=!state.lighthouse.off;
        dirty=true;
        ui.say(ui.tr(state.lighthouse.off?'Farol da Sakura · circuito aberto':'Farol da Sakura · circuito fechado'));
        tick(0);
        return true;
    }
    function tick(dt){
        elapsed+=dt;
        const advance=elapsed>=1;
        if(advance)elapsed%=1;
        const tower=!!world.chunkAt(78,35)?.blocks;
        // A fila de restauração pode continuar sem editar nenhum bloco
        // (por exemplo, 96 registros secos num save antigo). Não a deixe
        // depender de uma revisão do terreno para completar.
        const waterWork=last!==world.revision||water.pending;
        if(waterWork){
            if(water.update())dirty=true;
            if(grid.waterChanged(water.current))dirty=true;
        }
        if(last!==world.revision){
            const modules=tower?plan.nodes.map(([x,y,z])=>+module(world.block(x,y,z))).join(''):'';
            if(present!==modules){
                if(tower)updateCables();
                else if(cables)cables.visible=false;
                dirty=true;
            }
            present=modules;
            const connected=state.energy.filter(([x,,z])=>world.chunkAt(x,z)?.blocks).map(key).join('|');
            if(connected!==nearby)dirty=true;
            nearby=connected;
            last=world.revision;
        }
        if(advance||dirty||grid.dirty){
            on=grid.settle(advance,wind,water.current);
            views.sync(water.current);
            dirty=false;
            lens.visible=tower&&module(world.block(...plan.lamp));
            glow.visible=cone.visible=on;
            panel.visible=handle.visible=tower&&module(world.block(...plan.switch));
            handle.rotation.x=state.lighthouse.off ? .7 : -.7;
            if(!on)beacon.set(0,0,0,0);
        }
        views.animate(dt);
        if(!tower){near=false;return}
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
    return {tick,grid,water,operate,support:k=>supports.get(k),isSwitch:cell=>!!cell&&key(cell)===key(plan.switch)&&module(world.block(...cell)),report:()=>({on,angle,range,wireParts:cables?.count??0,off:state.lighthouse.off,charge:state.lighthouse.charge})};
}
