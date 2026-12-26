import * as T from 'three';
import cove from '../../assets/living/cove.json' with {type:'json'};
import {solid} from './blocks.js';

export const watchCount=mask=>(mask&1)+((mask>>1)&1)+((mask>>2)&1);

export function addCove({scene,camera},world,state,{say,tr,commit}){
    const batch=new T.InstancedMesh(new T.BoxGeometry(),new T.MeshBasicMaterial(),128);
    const pivot=new T.Object3D(),piece=new T.Object3D(),matrix=new T.Matrix4(),ink=new T.Color();
    const pier=new T.Vector3(55.5,58,20.5),p=camera.position;
    const ray=new T.Vector3(),look=new T.Vector3(),cell=new T.Vector3();
    batch.frustumCulled=false;
    batch.instanceMatrix.setUsage(T.DynamicDrawUsage);
    batch.visible=false;
    scene.add(batch);
    let elapsed=0,clock=0,warm=0,hint=false,watch=0;
    function origin(x,y,z,yaw=0,pitch=0){
        pivot.position.set(x,y,z);
        pivot.rotation.set(0,yaw,pitch);
        pivot.updateMatrix();
    }
    function box(x,y,z,w,h,d,color,roll=0){
        piece.position.set(x,y,z);
        piece.scale.set(w,h,d);
        piece.rotation.z=roll;
        piece.updateMatrix();
        batch.setMatrixAt(batch.count,matrix.multiplyMatrices(pivot.matrix,piece.matrix));
        batch.setColorAt(batch.count++,ink.set(color));
    }
    function spot(i){
        if(state.turtles&(1<<i))return;
        ray.copy(pivot.position).sub(p);
        ray.y+=.25;
        const length=ray.length();
        if(length>12||camera.getWorldDirection(look).dot(ray)/length<.992)return;
        const steps=Math.ceil(3*length);
        for(let n=1;n<steps;n++){
            cell.copy(p).addScaledVector(ray,n/steps).floor();
            if(solid(world.block(cell.x,cell.y,cell.z)))return;
        }
        state.turtles|=1<<i;
        say(state.turtles===7?tr('Volte à enseada à noite para ver as lanternas.'):
            tr(cove.turtles[i][0])+'   ·   '+watchCount(state.turtles)+' / 3');
        commit();
    }
    function swim(motion){
        cove.turtles.forEach(([,cx,cz,shell,light],i)=>{
            const t=clock*.49+i*2.1,x=cx+Math.cos(t)*.94,z=cz+Math.sin(t)*1.16;
            if(world.block(Math.floor(x),56,Math.floor(z))!==23||world.block(Math.floor(x),57,Math.floor(z)))return;
            origin(x,56.99+Math.sin(t*3)*.055,z,-t);
            if(watch<=0)spot(i);
            for(const [a,b,c,w,h,d,tint,side=0] of cove.parts){
                const roll=motion?side*Math.sin(t*5)*.5:0;
                box(a,b+Math.abs(roll)*.19,c,w,h,d,tint==='shell'?shell:tint==='light'?light:tint,roll);
            }
        });
        if(watch<=0)watch=.15;
        if(!motion)return;
        for(let i=0;i<6;i++){
            const f=(clock*.24+i*.39)%1;
            if(f>.28)continue;
            const u=f/.28,x=49+i*1.85+u*3,z=11.8+Math.sin(i*7.1)*1.1;
            if(world.block(Math.floor(x),56,Math.floor(z))!==23)continue;
            origin(x,56.8+4.8*u*(1-u),z,0,Math.atan2(4.8*(1-2*u),3));
            box(0,0,0,.58,.24,.21,0xfb883b);
            box(-.32,0,0,.13,.35,.1,0xffd673);
            box(-.06,0,0,.16,.25,.22,0xfff2ce);
            box(.18,.04,.11,.054,.054,.054,0x211822);
        }
    }
    return function tick(dt,animals,motion,lamps,day){
        elapsed+=dt;
        if(elapsed<1/30)return;
        const step=elapsed;
        elapsed=0;
        batch.visible=false;
        if(p.distanceToSquared(pier)>46**2)return;
        batch.count=0;
        if(animals){
            if(!hint&&p.distanceToSquared(pier)<20&&state.turtles!==7){
                say(tr('No píer da ponte, mire nas três tartarugas.'));
                hint=true;
            }
            if(motion)clock+=step;
            watch-=step;
            swim(motion);
        }
        if(lamps&&!day&&state.turtles===7){
            warm+=step;
            for(let i=0;i<16;i++){
                const f=(i*.618+warm*.032)%1;
                origin(45+i*1.44+Math.sin(warm*.32+i),57.3+f*12,6+Math.cos(i*3.81)*5,f);
                box(0,0,0,.56,.76,.56,i%3?0xffaf45:0xff8063);
                box(0,-.12,0,.58,.24,.58,0xfff3ae);
                box(0,.42,0,.62,.1,.62,0xac4834);
            }
        }
        if(!batch.count)return;
        batch.visible=true;
        batch.instanceMatrix.needsUpdate=batch.instanceColor.needsUpdate=true;
    };
}
