import * as T from 'three';

// Uma roda por baixo (undershot): a corrente continua horizontal sob a
// máquina. Não há caçambas que carreguem água ao topo. A malha do terreno
// desenha o rio; a única malha instanciada acrescenta reflexos e espuma.
const STREAKS=18,DRIPS=12,MAX_WHEELS=12,DISTANCE2=26*26;
const colors=['#c1e2e4','#e0edeb','#70becd','#408fa7','#5299b0','#afdae0'].map(c=>new T.Color(c));
const fract=x=>x-Math.floor(x);
const tau=Math.PI*2;
export function hydroStream(contact,index,time){
    const {y,z,phase,direction}=contact;
    if(y!==-1||Math.abs(direction)!==1)return null;
    const t=fract(time*(index<12?1.28:.92)+index*.381966+phase);
    const lane=fract(index*.754877+phase);
    const x=(lane-.5)*.69;
    const waterline=y+.37;
    if(index<12){
        // Traço contínuo: entra antes da pá, passa por baixo e sai do outro lado.
        const zz=z+direction*(t*2.50-1.25);
        return [x,waterline+.013+(index%3)*.012,zz,.09+(index%3)*.025,.026,.23+(index%3)*.09,2+index%2];
    }
    // A esteira atrás das pás e espuma baixa avançam na MESMA direção.
    const zz=z+direction*(.22+1.05*t);
    const height=t*(1-t)*.34;
    return [x,waterline+.035+height,zz,.075,.04+(1-t)*.03,.15+.12*t,index%2];
}

export function hydroWetPaddles(contacts,angle){
    // Pingos presos apenas à parte inferior que tocou a corrente. Nenhuma
    // água acompanha a subida da roda, mesmo com a animação de pás ligada.
    if(!contacts.length)return [];
    const drips=[];
    for(let p=0;p<12;p++){
        const a=angle+p*tau/12;
        const y=1.2*Math.cos(a),z=1.2*Math.sin(a);
        if(y>-.72||!contacts.some(c=>c.y===-1&&Math.abs(z-c.z)<=.89))continue;
        drips.push([0,y-.07,z,.19,.075,.07,5]);
    }
    return drips;
}

export function createHydroSplash(stage,enabled=()=>true,motion=()=>true){
    const geometry=new T.BoxGeometry(1,1,1);
    const material=new T.MeshBasicMaterial({transparent:true,opacity:.75,depthWrite:false});
    const mesh=new T.InstancedMesh(geometry,material,(STREAKS+DRIPS)*MAX_WHEELS);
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
            if(view.role!==4||!view.assembled||!view.speed||!view.contacts?.some(c=>c.y===-1&&Math.abs(c.direction)===1))continue;
            const distance=p.distanceToSquared(view.rotor.position);
            if(distance>DISTANCE2)continue;
            near.push({view,distance});
        }
        near.sort((a,b)=>a.distance-b.distance);
        let n=0;
        for(const {view} of near.slice(0,MAX_WHEELS)){
            const [dx,dz]=view.axis;
            const origin=view.rotor.position;
            const yaw=Math.atan2(-dz,dx);
            const contacts=view.contacts.filter(c=>c.y===-1&&Math.abs(c.direction)===1);
            function draw(part){
                if(!part)return;
                const [x,y,z,w,h,d,ink]=part;
                transform.position.set(origin.x+dx*x-dz*z,origin.y+y,origin.z+dz*x+dx*z);
                transform.quaternion.setFromAxisAngle(yawAxis,yaw);
                transform.scale.set(w,h,d);
                transform.updateMatrix();
                mesh.setMatrixAt(n,transform.matrix);
                mesh.setColorAt(n,colors[ink]);
                n++;
            }
            for(let i=0;i<STREAKS;i++)draw(hydroStream(contacts[i%contacts.length],i,time));
            if(motion())for(const part of hydroWetPaddles(contacts,view.angle||0))draw(part);
        }
        mesh.count=n;
        mesh.visible=n>0;
        if(n){mesh.instanceMatrix.needsUpdate=true;mesh.instanceColor.needsUpdate=true}
    }
    return {update};
}
