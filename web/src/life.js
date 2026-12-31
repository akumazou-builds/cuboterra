import * as T from 'three';

// A fauna usa o lote da enseada. A semente da edição WebGL atual é 121126.
export function addAquatic(world,cove,origin,box,released=[],inView=null,cue=null) {
    const homes=[];
    let scan=0,lastCount=-1;
    function openPool(index,x,y,z) {
        for(let u=-1;u<=1;u++)for(let v=-1;v<=1;v++){
            if(world.block(x+u,y,z+v)!==23||(!index&&solidAbove(x+u,y,z+v)))return false;
        }
        return true;
    }
    function add(index,x,y,z,phase,natural=true,juvenile=false){
        const still=!openPool(index,x,y,z);
        if(natural&&still)return false;
        let jump=!!index&&!still;
        if(jump)for(let dx=-1;dx<=1;dx++)for(let dz=-1;dz<=1;dz++){
            if(world.block(x+dx,y+1,z+dz)||world.block(x+dx,y+2,z+dz))jump=false;
        }
        homes.push({index,x:x+.5,y,z:z+.5,phase,still,juvenile,jump});
        return true;
    }
    function refresh(eye) {
        homes.length=0;
        for(let i=released.length-1;i>=0;i--){
            const [index,x,y,z]=released[i];
            if((eye.x-x)**2+(eye.y-y)**2+(eye.z-z)**2>112*112 || !world.chunkAt(x,z)?.blocks)continue;
            if(world.block(x,y,z)!==23){
                released.splice(i,1);
                continue;
            }
            add(index,x,y,z,i*2.39996,false);
        }
        lastCount=released.length;
        if(Math.abs(eye.y-56)>72) return;
        if((eye.x-55.5)**2+(eye.y-58)**2+(eye.z-20.5)**2<=112**2)
            cove.shoal.forEach(([index,x,z],i)=>add(index,x,56,z,i*2.39996+.53,true,!index));
        const order=[0,-1,1,-2,2,-3,3];
        let families=0;
        for(const dx of order)for(const dz of order) {
            if(families>=20)break;
            const x=Math.floor(eye.x/24)+dx,z=Math.floor(eye.z/24)+dz;
            const h=(Math.imul(x,73856093)^Math.imul(z,19349663)^121126)>>>0;
            const a=x*24+4+h%16,b=z*24+4+(h>>>5)%16;
            if((a-eye.x)**2+(b-eye.z)**2+(56-eye.y)**2>80**2 || (a-55.5)**2+(b-20.5)**2+4<196)continue;
            if(add(0,a,56,b,h%12)){
                families++;
                if(families<20&&add(0,a+2,56,b+1,h%12+.9,true,true))families++;
            }
        }
        const limit=homes.length+32;
        const gx=Math.floor(eye.x/7),gz=Math.floor(eye.z/7);

        for(const dx of order) for(const dz of order) {
            if(homes.length>=limit)return;
            const x=gx+dx,z=gz+dz;
            const h=(Math.imul(x,73856093)^Math.imul(z,19349663)^121126)>>>0;
            const kind=(h>>>9)%9;
            const index=kind ? 1+(kind-1)%4 : 3;
            const cx=x*7+1+h%5,cz=z*7+1+(h>>>5)%5;
            if(world.block(cx,56,cz)!==23 || world.block(cx,57,cz)!==0) continue;
            if(add(index,cx,56,cz,(h%628)*.01)&&index===3)
                for(let j=1;j<=2&&homes.length<limit;j++)add(index,cx+j,56,cz,(h%628)*.01+j*1.8);
        }
    }
    function solidAbove(x,y,z) {
        const id=world.block(x,y+1,z);
        return id!==0&&id!==23;
    }
    return function draw(eye,dt,clock,motion) {
        scan-=dt;
        if(scan<=0||lastCount!==released.length) {refresh(eye);scan=1.2;}
        for(const home of homes) {
            if(inView&&!inView(home))continue;
            const {index,phase,y}=home;
            const {pace,beat,rise,scale:base,parts}=cove.aquatic[index];
            const scale=base*(home.juvenile?.59:1);
            const radius=home.still?0:cove.aquatic[index].radius*(home.juvenile?.67:1);
            const t=clock*pace+phase,wave=motion?Math.sin(clock*beat+phase):0;
            const x=home.x+Math.cos(t)*radius,z=home.z+Math.sin(t)*radius;
            if(world.block(Math.floor(x),y,Math.floor(z))!==23 ||
                (!index&&solidAbove(Math.floor(x),y,Math.floor(z)))) continue;
            let height=y+(index?.64:.90)+Math.sin(t*2)*rise,pitch=0;
            if(home.jump&&motion){
                const jump=cove.aquatic[index].jump;
                const u=((clock+phase*1.71)%jump.cycle)/jump.duration;
                if(u>=1&&home.airborne)cue?.('fish',x,height,z,[1,1.24,.95,.82,1.38][index]);
                home.airborne=u<1;
                if(u<1){
                    height+=jump.height*4*u*(1-u);
                    pitch=-.86*(1-2*u)*T.MathUtils.smoothstep(Math.min(u,1-u),0,.11);
                }
            }
            origin(x,height,z,-t,pitch);
            for(const [a,b,c,w,h,d,tint,swing=0,fin=0] of parts||cove.parts) {
                const roll=wave*.5*(index?fin:swing);
                const color=tint==='shell'?'#2f7460':tint==='light'?'#85b665':tint;
                box((a+(index?wave*swing:0))*scale,(b+Math.abs(roll)*(index?.04:.19))*scale,
                    c*scale,w*scale,h*scale,d*scale,color,roll);
            }
        }
    };
}

// Um lote para as asas e outro para todas as partículas próximas.
export function addLife({scene,camera,uniforms},world) {
    const wings=new T.InstancedMesh(new T.PlaneGeometry(.19,.23),
        new T.ShaderMaterial({
            side:T.DoubleSide,
            vertexShader:'varying vec2 p; varying vec3 tint; void main(){p=uv;tint=instanceColor;gl_Position=projectionMatrix*modelViewMatrix*instanceMatrix*vec4(position,1.);}',
            fragmentShader:'varying vec2 p; varying vec3 tint;void main(){vec2 q=floor(p*6.); if(q.x+q.y<2.||q.y-q.x>4.||q.x-q.y>4.||(q.y==2.&&q.x>=4.))discard; vec3 c=mix(tint,vec3(.16,.09,.13),float(q.x==0.||q.y==5.||q.x==5.||q.y==0.)*.86); if(q.x==4.&&q.y==4.) c=vec3(1.);gl_FragColor=vec4(c,1.);}'
        }),48);
    const particles=new T.InstancedMesh(new T.PlaneGeometry(1,1),new T.ShaderMaterial({
        transparent:true,depthWrite:false,side:T.DoubleSide,
        vertexShader:'varying vec2 p; varying vec3 tint;void main(){p=uv;tint=instanceColor; gl_Position=projectionMatrix*modelViewMatrix*instanceMatrix*vec4(position,1.);}',
        fragmentShader:'varying vec2 p;varying vec3 tint;void main(){float glow=step(1.01,tint.r);float r=length(p-.5); float a=mix(.95,(1.-smoothstep(.06,.50,r))*.62+step(r,.125),glow);gl_FragColor=vec4(tint,a);}'
    }),160);
    for (const batch of [wings,particles]) {
        batch.count=0;
        batch.frustumCulled=false;
        batch.layers.set(1);
        scene.add(batch);
    }
    const dummy=new T.Object3D(),color=new T.Color(),flowers=[],trees=[],lamps=[];
    let revision=-1,lastX,lastZ,lastHeight;
    function find(x,z) {
        const band = Math.floor(camera.position.y/4);
        if (revision===world.revision && x===lastX && z===lastZ && lastHeight===band) return;
        lastHeight=band;
        revision=world.revision;lastX=x;lastZ=z;
        flowers.length=trees.length=lamps.length=0;
        for(let dx=-2;dx<=2;dx++) for(let dz=-2;dz<=2;dz++) {
            const ch=world.chunkAt((x+dx)*16,(z+dz)*16);
            if(!ch) continue;
            const a=ch.anchors;
            for(let i=0;i<a.length;i+=4) {
                const px=a[i]+.5+ch.x*16,pz=a[i+2]+.5+ch.z*16;
                const distance=(camera.position.x-px)**2+(camera.position.z-pz)**2;
                if(distance>38*38) continue;
                if(a[i+3]===24 || a[i+3]===49 || a[i+3]===255) {
                    lamps.push({x:px,y:a[i+1]+.79,z:pz,distance:distance+(a[i+1]-camera.position.y)**2});
                    continue;
                }
                if(a[i+3]===50) continue;
                const hash=Math.abs(Math.sin(px*27.41+pz*11.763));
                const tree=a[i+3]===56;
                if (!tree && hash<.77) continue;
                (tree?trees:flowers).push({x:px,y:a[i+1],z:pz,h:hash*51,distance});
            }
        }
        flowers.sort((a,b)=>a.distance-b.distance);
        trees.sort((a,b)=>a.distance-b.distance);
        lamps.sort((a,b)=>a.distance-b.distance);
        uniforms.count.value=Math.min(lamps.length,uniforms.lamps.value.length);
        for(let i=0;i<uniforms.count.value;i++) {
            const l=lamps[i];
            uniforms.lamps.value[i].set(l.x,l.y,l.z);
        }
    }
    function put(batch,r,g,b) {
        dummy.updateMatrix();
        batch.setMatrixAt(batch.count,dummy.matrix);
        batch.setColorAt(batch.count++,color.setRGB(r,g,b));
    }
    return function update(t,enabled,pollen) {
        find(Math.floor(camera.position.x/16),Math.floor(camera.position.z/16));
        wings.visible=enabled && uniforms.depth.value<.8;
        particles.visible=(enabled || pollen) && uniforms.depth.value<.8;
        if(!particles.visible) return;
        wings.count=particles.count=0;
        const day=uniforms.day.value>.5;
        for(let i=0;enabled && i<Math.min(day?24:92,flowers.length);i++) {
            const {x,y,z,h}=flowers[i];
            const theta=h+t*.76;
            const radius=.5+.48*Math.sin(theta*.68);
            dummy.position.set(x+radius*Math.cos(theta),y+1.14+radius*.72+.18*Math.cos(theta*3.),z+radius*Math.sin(theta));
            if(day) {
                dummy.scale.set(1,1,1);
                for(const sign of [-1,1]) {
                    dummy.rotation.set(-Math.PI/2,sign*(.66+.6*Math.cos(t*16+h)),-theta,'ZXY');
                    dummy.translateX(sign*.094);
                    put(wings,...(h%3>1.5 ? [1,.61,.12] : [.23,.85,1]));
                    dummy.translateX(-sign*.094);
                }
            } else {
                dummy.quaternion.copy(camera.quaternion);
                dummy.scale.setScalar(.38+.2*Math.sin(t*3+h));
                put(particles,1.35,1,.31);
            }
        }
        if(day && pollen && camera.position.y>60 && camera.position.y<95) {
            for(let i=0;i<32;i++) {
                const a=t*.48+i*2.7;
                dummy.position.set(Math.floor(camera.position.x/16)*16+(i*17.3+a*.7)%24-4,
                    65.4+Math.sin(a*.8)*.42+i*3.4%2,
                    Math.floor(camera.position.z/16)*16+(i*13.25+Math.sin(a)+24)%24-4);
                if(dummy.position.distanceToSquared(camera.position)>180) continue;
                dummy.quaternion.copy(camera.quaternion);
                dummy.scale.setScalar(.027+.01*Math.sin(a*3));
                put(particles,1,.91,.63);
            }
        }
        for(let i=0;enabled && i<Math.min(50,trees.length);i++) {
            const {x,y,z,h}=trees[i];
            const f=(t*.17+h)%1;
            dummy.position.set(x+f*1.8+Math.sin(t+h)*.54,y-4.8*f,z+Math.sin(h+t*.82)*.64);
            dummy.rotation.set(t+h,t*.58,h);
            dummy.scale.set(.093,.066,1);
            put(particles,day?1:.68,day?.68:.45,day?.8:.59);
        }
        for(const batch of [wings,particles]) {
            if(!batch.count)continue;
            batch.instanceMatrix.needsUpdate=batch.instanceColor.needsUpdate=true;
        }
    };
}
