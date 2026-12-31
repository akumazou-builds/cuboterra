import * as T from 'three';
import table from './forecast.json' with {type:'json'};

// A região zero começa limpa. Fora da janela exportada a previsão se repete.
export function forecast(x,z,elapsedDays,periods=table.periods){
    const {span,width,days}=table;
    const region=v=>((Math.floor(v/width+.5)+(span>>1))%span+span)%span;
    return Number(periods[Math.floor(elapsedDays/days)%periods.length][region(z)*span+region(x)]);
}

export const windAt=(x,z,days)=>forecast(x,z,days,table.wind);

export function precipitation(stage,world,state,mobile){
    const p=stage.camera.position;
    let mesh,last=-1,kind=0;
    const sample=new T.Object3D();
    const count=mobile?120:320;
    return function update(dt,days){
        state.weatherDays+=dt/(60*days);
        const time=stage.uniforms.clock.value;
        if(time-last<1/30)return;
        last=time;
        kind=forecast(p.x,p.z,state.weatherDays);
        let visible=kind>0&&stage.uniforms.weather.value&&p.y>54&&stage.uniforms.waterline.value===0;
        if(visible)for(let y=1;y<=20;y++)if(world.block(Math.floor(p.x),Math.floor(p.y)+y,Math.floor(p.z))){
            visible=false;
            break;
        }
        if(!visible){if(mesh)mesh.visible=false;return}
        if(!mesh){
            mesh=new T.InstancedMesh(new T.BoxGeometry(),new T.MeshBasicMaterial({
                transparent:true,opacity:.64,depthWrite:false
            }),count);
            mesh.frustumCulled=false;
            stage.scene.add(mesh);
        }
        const snow=kind===4;
        mesh.visible=true;
        mesh.material.color.setHex(snow?0xeffaff:0xadd6fc);
        mesh.count=kind===1?Math.floor(count*.4):count;
        mesh.position.copy(p);
        sample.scale.setScalar(snow?.075:.026);
        if(!snow)sample.scale.y=kind===3?.54:.38;
        for(let i=0;i<mesh.count;i++){
            const fall=time*(snow?1.8:11);
            sample.position.set((i*3.27+fall*.11)%18-9,7-(i*1.71+fall)%14,i*5.91%18-9);
            sample.updateMatrix();
            mesh.setMatrixAt(i,sample.matrix);
        }
        mesh.instanceMatrix.needsUpdate=true;
    };
}
