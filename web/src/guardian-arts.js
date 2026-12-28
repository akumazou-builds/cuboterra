import * as T from 'three';
import model from './bell-models.json' with {type:'json'};

// As coordenadas de combate são locais à sala. O mesmo volume marca e aplica cada perigo.
const facets=[[-.69,1.4,-.45],[0,1.96,-.4],[.69,1.4,-.45]];
const block=new T.BoxGeometry();
function box(parent,color){
    const m=new T.Mesh(block,new T.MeshBasicMaterial({color}));
    parent.add(m);m.visible=false;
    return m;
}

export function guardianArts(i,root,body,pieces){
    let marker;
    const jewels=i===1?facets.map(pos=>{
        const node=box(body,0x4b627b);
        node.position.set(...pos);node.rotation.z=Math.PI/4;
        return node;
    }):[];
    const point=new T.Vector3(),front=new T.Vector3(),offset=new T.Vector3();
    function weak(){
        if(i===1&&marker)return marker.getWorldPosition(point);
        if(i===3)return pieces[3].localToWorld(point.set(0,0,-.14));
    }
    function aimed(camera){
        const v=offset.copy(weak()).sub(camera.position),t=camera.getWorldDirection(front).dot(v);
        return t>0&&v.lengthSq()-t*t<=(i===1?.29:.245)**2;
    }
    const ray=i===1?box(root,0xff4ce8):null;
    const fields=Array.from({length:i===0?3:i===4?6:0},()=>box(root,i===0?0x83ba38:0xed541f));
    const origin=new T.Vector3(),delta=new T.Vector3();
    let step,meter,order,charged,timer,delay,info,notice;
    const def=model.guardians[i];
    function place(){
        if(i!==1)return;
        marker=jewels[step%3];
        for(const m of jewels){
            m.visible=true;
            m.material.color.setHex(m===marker?0xfff787:0x4b627b);
            m.scale.setScalar(m===marker?.39:.26);
        }
    }
    function reset(active){
        step=meter=timer=delay=notice=0;
        charged=false;order=-1;
        if(marker)marker.visible=false;
        if(ray)ray.visible=false;
        for(const m of fields)m.visible=false;
        if(active)place();
    }
    function say(text){info=text;notice=1.1}
    function patch(x,z,size,time){
        const m=fields.find(f=>!f.visible);
        if(!m)return;
        m.visible=true;m.userData.left=time;
        m.position.set(x,.065,z);m.scale.set(2*size,.09,2*size);
    }
    function airborne(p){return p.y-root.position.y-1.62>.16}
    function prepare(p){
        meter=0;
        origin.copy(p).sub(root.position);
        order=(order+1)%3;
    }
    function release(p,caught,damage){
        if(i===0){
            patch(origin.x,origin.z,.83,4.1);
            if(caught){say('Dona Brota roubou seiva!');return 5}
            if(Math.hypot(origin.x,origin.z)<=2.15){say('Raízes presas na própria copa!');return -13}
        }
        if(i===4)for(const d of [1.8,3.3,4.8])patch(-4-d,0,.62,2.15);
        if(i===5){
            const dist=Math.hypot(p.x-root.position.x-5,p.z-root.position.z);
            charged=[dist<2.4,dist>2.6,airborne(p)][order];
            if(!charged)damage(5);
            say(charged?'Ordem cumprida · golpe real carregado':'Sentença de Odran!');
        }
        return 0;
    }
    function strike(amount,p,phase,interrupt,camera){
        delta.copy(p).sub(root.position).sub(body.position);
        delta.y=0;delta.normalize();
        if(i===1){
            if(timer<=0&&delta.lengthSq()){
                timer=.86;ray.visible=true;
                ray.position.copy(delta).multiplyScalar(2.25);ray.position.y=.48;
                ray.rotation.y=Math.atan2(delta.x,delta.z);
                ray.scale.set(.12,.09,4.5);
            }
            if(aimed(camera)){
                step++;place();say('Prisma quebrado · acerte a próxima luz');
                return amount*2.6;
            }
            return amount*.48;
        }
        if(i===2&&airborne(p)){say('Golpe de maré!');return amount*2}
        if(i===3)return phase===3&&aimed(camera)?amount*2.8:0;
        if(i===4&&phase===1&&++meter===2){
            interrupt();say('Sopro interrompido!');return amount+9;
        }
        if(i===5&&charged){charged=false;return amount+16}
        return amount;
    }
    function tick(dt,p,phase,damage,pull){
        delay-=dt;notice-=dt;
        delta.copy(p).sub(root.position);delta.y-=1.62;
        if(marker)marker.rotateY(dt*2.7);
        for(const m of fields){
            if(!m.visible)continue;
            m.userData.left-=dt;
            if(m.userData.left<=0)m.visible=false;
            else if(delay<=0&&Math.abs(delta.y-.065)<.45&&Math.max(Math.abs(delta.x-m.position.x),Math.abs(delta.z-m.position.z))<m.scale.x/2){
                delay=.85;damage(3);
            }
        }
        if(i===1&&timer>0){
            timer-=dt;ray.scale.x=.12+.64*(1-Math.max(timer,0)/.86);
            if(timer<=0){
                ray.visible=false;
                delta.sub(ray.position).applyQuaternion(ray.quaternion.clone().invert());
                if(Math.abs(delta.x)<.38&&Math.abs(delta.z)<2.25&&Math.abs(delta.y+.48)<.72)damage(5);
            }
        }
        if(i===2&&phase===1&&!airborne(p)){
            delta.sub(body.position);delta.y=0;
            if(delta.length()>1.45){delta.normalize();pull?.(-delta.x*dt*3.4,-delta.z*dt*3.4)}
        }
    }
    function hint(phase,left){
        if(i===5&&phase===1)return 'Odran ordena · '+model.orders[order]+' · '+left.toFixed(1)+' s';
        if(notice>0)return info;
        if(i===3&&phase===3)return 'Peito aberto · acerte o núcleo laranja!';
        if(i===4&&phase===1)return 'Interrompa o sopro · '+meter+'/2 golpes';
        return def.tip;
    }
    return {prepare,release,reset,strike,tick,hint,weak};
}
