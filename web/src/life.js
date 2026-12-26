import * as T from 'three';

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
                if(a[i+3]===24 || a[i+3]===49) {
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
            batch.instanceMatrix.needsUpdate=true;
            if(batch.instanceColor) batch.instanceColor.needsUpdate=true;
        }
    };
}
