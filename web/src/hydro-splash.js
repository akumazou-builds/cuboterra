import * as T from 'three';

// Uma única malha instanciada, sem texturas novas ou simulação de partículas.
// A água existente continua sendo desenhada pela malha do terreno.
const DROPS=18,RIBBONS=24,MAX_WHEELS=12,DISTANCE2=26*26;
const colors=['#c6f1f2','#e2f8f4','#52d4e9','#258ebf','#41c5e8','#a6f4f6'].map(c=>new T.Color(c));
const clamp=(v,a,b)=>Math.max(a,Math.min(b,v));
const fract=x=>x-Math.floor(x);
const tau=Math.PI*2;
const posAngle=x=>(x%tau+tau)%tau;
const contactAngle=({y,z})=>Math.hypot(y,z)>.2?Math.atan2(z,y):Math.PI;
function releaseArc(theta){
    let arc=posAngle(-.52-theta);
    // Água chegando perto do topo transborda logo; uma tomada no lado
    // inferior pode descer brevemente antes de subir, igual à roda Godot.
    if(arc>Math.PI&&Math.cos(theta)>.5)arc=.16;
    return clamp(arc,.16,4.10);
}

// Doze pás na mesma fase angular da malha. Duas lâminas de água ficam na
// concavidade da pá depois de cruzar a corrente, até vertê-la junto ao topo.
export function hydroCarry(contacts,angle){
    const ribbons=[];
    for(let p=0;p<12;p++){
        const a=angle+p*tau/12;
        if(!contacts.some(contact=>{
            const begin=contactAngle(contact);
            return posAngle(a-begin)<=releaseArc(begin);
        }))continue;
        const radial=(r,t,w,h,d)=>[0,r*Math.cos(a)-t*Math.sin(a),r*Math.sin(a)+t*Math.cos(a),w,h,d,a];
        ribbons.push(radial(1.225,.13,.66,.27,.115),radial(1.335,.16,.675,.09,.12));
    }
    return ribbons;
}

export function hydroDrop(contact,index,time){
    const {phase,y,z}=contact;
    const lifespan=index<8?1.46:.46;
    const t=fract(time/lifespan+index*.381966+phase);
    const lateral=fract(index*.754877+phase);
    const radius=Math.hypot(y,z);
    const theta=contactAngle(contact);
    const r=clamp(radius,.68,1.32);
    const x=(lateral-.5)*.65;
    if(index<8){
        // As pás carregam água desde o contato até próximo do topo; só
        // depois as gotas se desprendem, despencando de volta ao canal.
        const carried=Math.min(1,t/.7);
        const angle=theta+carried*releaseArc(theta);
        const fall=Math.pow(Math.max(0,t-.7)/.3,2)*1.65;
        const rr=Math.max(1.18,r);
        return [x,Math.cos(angle)*rr-fall,Math.sin(angle)*rr,.079,.12*(1-t*.45),.079,2+(index&1)];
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

export function createHydroSplash(stage,enabled=()=>true,motion=()=>true){
    const geometry=new T.BoxGeometry(1,1,1);
    const material=new T.MeshBasicMaterial({transparent:true,opacity:.79,depthWrite:false});
    const mesh=new T.InstancedMesh(geometry,material,(DROPS+RIBBONS)*MAX_WHEELS);
    mesh.instanceMatrix.setUsage(T.DynamicDrawUsage);
    mesh.frustumCulled=false;
    mesh.renderOrder=2;
    mesh.count=0;
    mesh.visible=false;
    stage.scene.add(mesh);
    const transform=new T.Object3D();
    const yawAxis=new T.Vector3(0,1,0);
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
            // A malha usa eixo local X e a mesma orientação das pás.
            const yaw=Math.atan2(-dz,dx);
            const ribbons=hydroCarry(view.contacts,view.angle||0);
            for(let i=0;i<ribbons.length;i++){
                const [x,y,z,w,h,d,a]=ribbons[i];
                transform.position.set(origin.x+dx*x-dz*z,origin.y+y,origin.z+dz*x+dx*z);
                transform.quaternion.setFromAxisAngle(yawAxis,yaw);
                transform.rotateX(a);
                transform.scale.set(w,h,d);
                transform.updateMatrix();
                mesh.setMatrixAt(n,transform.matrix);
                mesh.setColorAt(n,colors[4+i%2]);
                n++;
            }
            // A opção das pás mantém as lâminas anexas e só oculta a água
            // que seria jogada para cima por um rotor visualmente parado.
            for(let i=motion()?0:8;i<DROPS;i++){
                const contact=view.contacts[i%view.contacts.length];
                const [x,y,z,w,h,d,ink]=hydroDrop(contact,i,time);
                transform.position.set(origin.x+dx*x-dz*z,origin.y+y,origin.z+dz*x+dx*z);
                transform.quaternion.identity();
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
