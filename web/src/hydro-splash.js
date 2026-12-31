import * as T from 'three';

// Uma única malha instanciada, sem texturas novas ou simulação de partículas.
// A água existente continua sendo desenhada pela malha do terreno.
const DROPS=18,MAX_WHEELS=12,DISTANCE2=26*26;
const colors=['#c6f1f2','#e2f8f4','#89cfdc','#4ca0be'].map(c=>new T.Color(c));
const clamp=(v,a,b)=>Math.max(a,Math.min(b,v));
const fract=x=>x-Math.floor(x);

export function hydroDrop(contact,index,time){
    const {phase,y,z}=contact;
    const lifespan=index<8?.72:.46;
    const t=fract(time/lifespan+index*.381966+phase);
    const lateral=fract(index*.754877+phase);
    const radius=Math.hypot(y,z);
    const theta=radius>.2?Math.atan2(z,y):Math.PI;
    const r=clamp(radius,.68,1.32);
    const x=(lateral-.5)*.65;
    if(index<8){
        // Água conduzida pelas pás por um pequeno arco antes de cair.
        const angle=theta+t*.72;
        const fall=Math.max(0,t-.64)*.38;
        return [x,Math.cos(angle)*r-fall,Math.sin(angle)*r,.045,.085*(1-t*.65),.045,2+(index&1)];
    }
    // Bolhas de espuma e pequenos pingos: sem criar uma cachoeira artificial.
    const side=index&1?1:-1;
    const lift=t*(1-t)*.86;
    const drift=(lateral-.5)*.27*t;
    const yy=Math.cos(theta)*r+lift-t*t*.22;
    const zz=Math.sin(theta)*r+side*.33*t;
    const size=.065*(1-t*.45);
    return [x+drift,yy,zz,size,size*(1+.8*t),size,index%4];
}

export function createHydroSplash(stage,enabled=()=>true){
    const geometry=new T.BoxGeometry(1,1,1);
    const material=new T.MeshBasicMaterial({transparent:true,opacity:.79,depthWrite:false});
    const mesh=new T.InstancedMesh(geometry,material,DROPS*MAX_WHEELS);
    mesh.instanceMatrix.setUsage(T.DynamicDrawUsage);
    mesh.frustumCulled=false;
    mesh.renderOrder=2;
    mesh.count=0;
    mesh.visible=false;
    stage.scene.add(mesh);
    const transform=new T.Object3D();
    let time=0;
    function update(dt,views){
        if(!enabled()){
            mesh.visible=false;mesh.count=0;
            return;
        }
        const p=stage.camera.position;
        time=(time+dt)%1800;
        const near=[];
        for(const view of views){
            if(view.role!==4||!view.assembled||!view.speed||!view.contacts?.length)continue;
            const distance=p.distanceToSquared(view.rotor.position);
            if(distance>DISTANCE2)continue;
            near.push({view,distance});
        }
        near.sort((a,b)=>a.distance-b.distance);
        let n=0;
        for(const {view} of near.slice(0,MAX_WHEELS)){
            const [dx,dz]=view.axis;
            const origin=view.rotor.position;
            for(let i=0;i<DROPS;i++){
                const contact=view.contacts[i%view.contacts.length];
                const [x,y,z,w,h,d,ink]=hydroDrop(contact,i,time);
                transform.position.set(origin.x+dx*x-dz*z,origin.y+y,origin.z+dz*x+dx*z);
                transform.scale.set(w,h,d);
                transform.updateMatrix();
                mesh.setMatrixAt(n,transform.matrix);
                mesh.setColorAt(n,colors[ink]);
                n++;
            }
        }
        mesh.count=n;
        mesh.visible=n>0;
        if(n){mesh.instanceMatrix.needsUpdate=true;mesh.instanceColor.needsUpdate=true}
    }
    return {update};
}
