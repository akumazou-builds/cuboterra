import * as T from 'three';
import {graphicsSize} from './preferences.js';

const shared = {
    beacon:{value:new T.Vector4(0,0,0,0)},
    clouds:{value:true},shader:{value:1},weather:{value:true},animateDrops:{value:true},
    horizonEnd:{value:512},mirrorPass:{value:false},
    leaf_wind:{value:true},canopy_light:{value:true},clock:{value:0},day:{value:1},cutout:{value:true},wave:{value:true},heldTorch:{value:false},
    depth:{value:0},waterline:{value:0},wind:{value:true},cloudTime:{value:0},demoFill:{value:false},
    lamps:{value:Array.from({length:6},()=>new T.Vector3())},count:{value:0}
};
const atmosphere = /* glsl */'\
uniform float clock,day,depth,waterline,horizonEnd;\n\
const vec3 sun=vec3(0.61,0.37,-0.70);\n\
vec3 haze(vec3 dir) {\n\
    float warmth=pow(max(0.,dot(dir,sun)),5.);\n\
    vec3 h=mix(vec3(.15,.19,.35),vec3(.79,.91,.98),day);\n\
    h=mix(h,vec3(1.,.87,.70),warmth*day*.68);\n\
    return mix(mix(h,vec3(.076,.075,.115),depth),vec3(.09,.33,.45),waterline);\n\
}\n\
float hash2(vec2 v){vec3 p=fract(v.xyx*vec3(.1031,.11369,.13787)); p+=dot(p,p.yzx+19.19);return fract((p.x+p.y)*p.z);}\n';

export function createStage(canvas,atlasImage,mask,options,mobile) {
    const canopy=new T.Texture(mask);
    canopy.flipY=canopy.generateMipmaps=false;
    canopy.magFilter=canopy.minFilter=T.NearestFilter;
    canopy.wrapS=canopy.wrapT=T.RepeatWrapping;
    canopy.needsUpdate=true;
    shared.canopy_map={value:canopy};
    const renderer=new T.WebGLRenderer({canvas,antialias:!mobile||options.quality>0,powerPreference:'high-performance'});
    shared.detailEnd={value:options.radius*16};
    shared.activeChunk={value:new T.Vector2()};
    const scene=new T.Scene();
    // O terreno é estático. Evitar propagar uma transformação da raiz
    // para todas as seções em cada quadro.
    scene.matrixAutoUpdate=false;
    const camera=new T.PerspectiveCamera(options.fov,1,.045,410);
    camera.rotation.order='YXZ';
    camera.layers.enable(1);
    let initialized=false;
    function resize() {
        // O WebKit pode parar de apresentar o WebGL se o buffer mudar após o primeiro quadro.
        // Ao girar, o CSS preenche a tela e a projeção preserva a proporção do mundo.
        if(!mobile||!initialized){
            const [width,height]=graphicsSize(innerWidth,innerHeight,devicePixelRatio,options,mobile);
            if(canvas.width!==width||canvas.height!==height)renderer.setSize(width,height,false);
            initialized=true;
        }
        camera.fov=options.fov;
        camera.aspect=innerWidth/innerHeight;
        camera.updateProjectionMatrix();
    }
    resize();
    window.addEventListener('resize',resize);
    const atlas=new T.Texture(atlasImage);
    atlas.flipY=false;
    atlas.magFilter=T.NearestFilter;
    atlas.minFilter=T.NearestMipmapLinearFilter;
    atlas.needsUpdate=true;
    const sky=new T.Mesh(new T.BoxGeometry(2,2,2),new T.ShaderMaterial({
        uniforms:shared,side:T.BackSide,depthWrite:false,
        vertexShader:'varying vec3 ray; void main(){ ray=position; gl_Position=(projectionMatrix*vec4(mat3(viewMatrix)*ray,1.)).xyww; }',
        fragmentShader:atmosphere+SKY
    }));
    sky.renderOrder=2;
    sky.frustumCulled=false;
    scene.add(sky);
    const materials=['land','water','flora','glass'].map((type,i)=>new T.ShaderMaterial({
        defines:{[type.toUpperCase()]:1},uniforms:{...shared,atlas:{value:atlas}},
        vertexShader:VERTEX,fragmentShader:atmosphere+FRAGMENT,side:i>=2 ? T.DoubleSide:T.FrontSide,
        transparent:i===1||i===3,depthWrite:i!==1&&i!==3,forceSinglePass:i===3
    }));
    const distant=materials[0].clone();
    distant.uniforms=materials[0].uniforms;
    distant.defines={LAND:1,DISTANT:1};
    const indices = new Map();
    function batch(buffer,i,far) {
        if (!buffer.byteLength) return;
        const geom=new T.BufferGeometry();
        const data=new T.InterleavedBuffer(new Int16Array(buffer),4);
        geom.setAttribute('position',new T.InterleavedBufferAttribute(data,3,0));
        geom.setAttribute('meta',new T.InterleavedBufferAttribute(data,1,3));
        const quads=data.count/4;
        const capacity=2**Math.ceil(Math.log2(quads));
        if (!indices.has(capacity)) {
            const array = capacity<16384 ? new Uint16Array(capacity*6) : new Uint32Array(capacity*6);
            for (let f=0;f<capacity;f++) {
                const v=4*f;
                array.set([v,v+1,v+2,v,v+2,v+3],f*6);
            }
            indices.set(capacity,new T.BufferAttribute(array,1));
        }
        geom.setIndex(indices.get(capacity));
        geom.setDrawRange(0,6*quads);
        geom.computeBoundingBox();
        geom.boundingSphere=geom.boundingBox.getBoundingSphere(new T.Sphere());
        const part=new T.Mesh(geom,far && i===0 ? distant:materials[i]);
        part.scale.setScalar(1/16);
        part.matrixAutoUpdate=false;
        part.updateMatrix();
        return part;
    }
    function add(chunk,far=false) {
        const group=new T.Group();
        group.position.set(chunk.x*16,0,chunk.z*16);
        group.matrixAutoUpdate=false;
        group.updateMatrix();
        [chunk.land,chunk.water,chunk.flora,chunk.glass].forEach((buf,i)=>{
            if (!buf) return;
            const part=batch(buf,i,far);
            if(part){
                group.add(part);
                if(!far&&i===0){
                    part.userData.terrain=part.material;
                    part.userData.indexCount=part.geometry.drawRange.count;
                    group.userData.land=part;
                }
            }
        });
        scene.add(group);
        return group;
    }
    function remove(group) {
        scene.remove(group);
        for (const part of group.children) {
            part.geometry.setIndex(null); // compartilhado entre chunks
            part.geometry.dispose();
        }
    }
    const mirror=new T.PerspectiveCamera(),target=new T.WebGLRenderTarget(480,270);
    const view=new T.Matrix4();
    const water=materials[1];
    Object.assign(water.uniforms,{mirrorMap:{value:target.texture},mirrorView:{value:view},reflectWater:{value:false}});
    let last=-1;
    function reflect(enabled,mirrorPass){
        const p=camera.position;
        const active=enabled&&p.y>56.88&&p.y<125&&p.x>12&&p.x<350&&Math.abs(p.z)<215;
        water.uniforms.reflectWater.value=active;
        if(!active||shared.clock.value-last<.08)return;
        last=shared.clock.value;
        mirror.copy(camera);mirror.layers.set(0);mirror.position.y=113.75-p.y;mirror.rotation.x=-camera.rotation.x;
        mirror.updateMatrixWorld();
        view.multiplyMatrices(mirror.projectionMatrix,mirror.matrixWorldInverse);
        water.visible=false;shared.mirrorPass.value=true;
        renderer.setRenderTarget(target);
        mirrorPass?.(true);
        renderer.render(scene,mirror);
        mirrorPass?.(false);
        renderer.setRenderTarget(null);
        water.visible=true;shared.mirrorPass.value=false;
    }
    function setAtlas(image) {
        // O WebGL precisa de uma nova alocação quando a dimensão muda.
        atlas.dispose();
        atlas.image=image;
        atlas.needsUpdate=true;
    }
    const landscape=new T.ShaderMaterial({uniforms:distant.uniforms,
        defines:{LAND:1,DISTANT:1,HORIZON:1},
        vertexShader:HORIZON_VERTEX,fragmentShader:atmosphere+FRAGMENT});
    let panorama,detailed=true,farEnd=512;
    // A esfera de uma faixa longa inclui a câmera mesmo quando olhamos
    // para o outro lado. Usar as caixas reais também no passe de reflexo.
    const frustum=new T.Frustum(),vp=new T.Matrix4();
    scene.onBeforeRender=(_renderer,_scene,viewCamera)=>{
        if(!panorama?.visible)return;
        frustum.setFromProjectionMatrix(vp.multiplyMatrices(viewCamera.projectionMatrix,viewCamera.matrixWorldInverse));
        for(const part of panorama.children){
            part.visible=shared.depth.value<.999&&frustum.intersectsBox(part.userData.bounds);
        }
    };
    function configure(detail){
        detailed=detail;
        shared.detailEnd.value=options.radius*16;
        shared.horizonEnd.value=detailed?farEnd:Math.max(24,shared.detailEnd.value-8);
        if(panorama)panorama.visible=detailed;
        shared.shader.value=options.shader;
        const width=[320,480,720][options.quality];
        target.setSize(width,Math.round(width*9/16));
        resize();
    }
    function horizon(data){
        const end=farEnd=data.chunks*16;
        if(shared.horizonEnd.value!==end||!panorama){
            if(detailed)shared.horizonEnd.value=end;
            camera.far=end+450;
            camera.updateProjectionMatrix();
        }
        if(!panorama){
            panorama=new T.Group();
            panorama.visible=detailed;
            scene.add(panorama);
        }
        for(const mesh of panorama.children)mesh.geometry.dispose();
        panorama.clear();
        panorama.position.set(data.x,0,data.z);
        for(const {faces,min,max} of data.parts){
            if(!faces.length)continue;
            const geo=new T.InstancedBufferGeometry();
            geo.setAttribute('position',new T.Float32BufferAttribute([0,0,0,1,0,0,1,1,0,0,1,0],3));
            geo.setIndex([0,1,2,0,2,3]);
            const buffer=new T.InstancedInterleavedBuffer(faces,8);
            geo.setAttribute('baseTile',new T.InterleavedBufferAttribute(buffer,4,0));
            geo.setAttribute('sizeFace',new T.InterleavedBufferAttribute(buffer,4,4));
            geo.instanceCount=faces.length/8;
            const box=new T.Box3(new T.Vector3(...min),new T.Vector3(...max));
            const mesh=new T.Mesh(geo,landscape);
            mesh.frustumCulled=false;
            mesh.userData.bounds=box.expandByScalar(.15).translate(panorama.position);
            mesh.renderOrder=1;
            panorama.add(mesh);
        }
        panorama.updateMatrixWorld(true);
    }
    return {renderer,scene,camera,atlas,add,remove,uniforms:shared,reflect,setAtlas,horizon,configure};
}

const SKY=/* glsl */`
varying vec3 ray;
uniform float cloudTime;
uniform bool clouds;
void main(){
    vec3 d=normalize(ray);
    vec3 horizon=haze(d);
    float up=max(0.,d.y);
    float dotSun=max(0.,dot(d,sun));
    vec3 color=mix(horizon,mix(vec3(.028,.036,.118),vec3(.20,.55,.86),day),smoothstep(.0,.88,pow(up,.74)));
    if(up>.02 && depth<.999 && waterline<.5) {
        vec2 cell=d.xz/up*120.;
        float star=step(.998,hash2(floor(cell)))*(1.-smoothstep(.04,.27,length(fract(cell)-.5)));
        color+=star*(1.-day);
        vec2 light=vec2(dot(d,normalize(cross(sun,vec3(0,1,0)))),d.y-sun.y);
        float disk=1.-smoothstep(.037,.039,max(abs(light.x),abs(light.y)));
        color+=vec3(1.,.75,.45)*pow(dotSun,28.)*.28;
        color=mix(color,mix(vec3(.8,.93,1.),vec3(1.,1.,.84),day),disk*step(.9,dotSun));
        vec2 p=(cameraPosition.xz+d.xz/up*110.+vec2(cloudTime*1.1,0.))/26.;
        vec2 q=floor(p*4.)/4.;
        float cloudMask=hash2(floor(q*.51))*0.62+hash2(floor(q))*0.26+hash2(floor(q*2.))*.12;
        vec3 cloud=mix(vec3(.22,.25,.40),mix(vec3(.91,.93,.98),vec3(1.,.995,.95),step(.69,cloudMask)),day);
        if(clouds)color=mix(color,cloud,step(.61,cloudMask)*smoothstep(.04,.26,up)*.93);
    }
    gl_FragColor=vec4(mix(color,horizon,max(depth,waterline)),1.);
}
`;

const VERTEX=/* glsl */`
attribute float meta;
uniform float clock;
uniform bool wind;
uniform vec3 lamps[6];
uniform int count;
varying float glow;
varying vec3 wp;
varying vec2 tileUV;
varying float brightness;
flat varying float tile;
flat varying float covered;
uniform sampler2D canopy_map;
uniform bool leaf_wind,canopy_light;
${CANOPY_CODE}
void main(){
    int c=gl_VertexID%4;
    tileUV=vec2(c==1||c==2?1.:0.,c<2?1.:0.);
    tile=mod(meta,256.);
    brightness=mod(floor(meta/256.),256.)/255.;
    wp=(modelMatrix*vec4(position,1.)).xyz;
    covered=mod(floor(meta/256.),2.);
    #ifdef LAND
    if(leaf_wind && (tile==20.||tile==21.||tile==185.||tile==74.||tile==75.))
        wp.xz+=branch_wind(wp,clock,distance(wp,cameraPosition));
    #endif
    glow=0.;
    #ifndef DISTANT
    if (distance(wp,cameraPosition)<44.) {
        for(int i=0;i<count;i++) {
            vec3 v=wp-lamps[i];
            glow=max(glow,1.-smoothstep(0.,55.,dot(v,v)));
        }
    }
    #endif
    #ifdef FLORA
    if(wind && c>=2 && tile!=28.) wp.x+=.05*sin(clock*2.+wp.z*.6+wp.x);
    #endif
    gl_Position=projectionMatrix*viewMatrix*vec4(wp,1.);
}
`;

// O quadrado unitário percorre somente planos horizontais e verticais.
// O mesmo círculo de chunks do mundo corta o miolo sem deformar o relevo.
const HORIZON_VERTEX=`
uniform float detailEnd;
uniform vec2 activeChunk;
attribute vec4 baseTile,sizeFace;
varying vec3 wp;
varying vec2 tileUV;
varying float brightness,glow;
flat varying float tile,covered;
void main(){
    vec3 origin=(modelMatrix*vec4(baseTile.xyz,1.)).xyz;
    vec3 span=sizeFace.xyz;
    vec2 delta=floor((origin.xz+span.xz*.5)/16.)-activeChunk;
    float radius=detailEnd/16.;
    if(dot(delta,delta)<=radius*radius){
        gl_Position=vec4(2.,2.,2.,1.);
        return;
    }
    float u=position.x,v=position.y,f=sizeFace.w;
    vec3 corner=f==0.?vec3(u,0.,1.-v):
                f==2.?vec3(u,v,1.):f==3.?vec3(1.-u,v,0.):
                f==4.?vec3(1.,v,1.-u):vec3(0.,v,u);
    wp=origin+span*corner;
    tile=baseTile.w;
    if(tile==27.)wp.y-=.125;
    tileUV=vec2(u,1.-v)*(f==0.?span.xz:f<4.?span.xy:span.zy);
    brightness=f==0.?1.:(f==2.?.886:f==3.?.737:f==4.?.694:.816)*mix(.84,1.,v);
    glow=covered=0.;
    gl_Position=projectionMatrix*viewMatrix*vec4(wp,1.);
}`;

const FRAGMENT=/* glsl */`
uniform sampler2D atlas;
#ifdef WATER
uniform sampler2D mirrorMap;
uniform mat4 mirrorView;
uniform bool reflectWater;
#endif
uniform bool cutout,wave,heldTorch,demoFill,mirrorPass;
uniform float shader;
uniform vec4 beacon;
varying float glow;
varying vec3 wp;
varying vec2 tileUV;
varying float brightness;
flat varying float tile;
flat varying float covered;
uniform sampler2D canopy_map;
uniform bool leaf_wind,canopy_light;
${CANOPY_CODE}
void main(){
    if(mirrorPass && (wp.y<56.87 || tile==28.)) discard;
    vec3 ray=wp-cameraPosition;
    float dist=length(ray);
    vec3 direction=ray/max(.01,dist);
    float alpha=1.;
    vec3 col;
    #ifdef HORIZON
    if(tile==27.){
    #endif
    #if defined(WATER) || defined(HORIZON)
        float t=wave && shader>.5 ? clock : 0.;
        vec2 px=floor(wp.xz*12.)/12.;
        float ripple=sin(px.x*1.26+t*1.2+sin(px.y*.9))*sin(px.y*3.3-t*.87);
        float waves=hash2(floor(vec2(px.x*1.6,px.y*4.)+ripple*.32));
        float fresnel=pow(1.-abs(direction.y),3.);
        float flash=pow(max(0.,dot(reflect(direction,vec3(0,1,0)),sun)),18.);
        col=mix(vec3(.04,.72,.69),vec3(.06,.41,.69),.5+.34*sin(wp.z*.11+wp.x*.04)+.14*cos(wp.x*.14-wp.z*.09));
        col=mix(col,haze(direction),.09+.45*fresnel)+ripple*.024+waves*.023;
        col+=vec3(1.,.97,.85)*smoothstep(.92-.23*flash,1.,waves)*smoothstep(.32,.89,ripple)*(.39+flash);
        alpha=mix(.61,.90,fresnel);
        col*=mix(vec3(.18,.29,.47),vec3(1.),day);
        #ifdef WATER
        if(reflectWater && abs(wp.y-56.875)<.01){
            vec4 clip=mirrorView*vec4(wp,1.);
            vec2 st=clip.xy/max(.001,clip.w)*.5+.5+vec2(.003,.009)*ripple;
            float edge=min(min(st.x,st.y),min(1.-st.x,1.-st.y));
            col=mix(col,texture2D(mirrorMap,st).rgb,(.12+.56*fresnel)*smoothstep(.0,.07,edge));
        }
        #else
        alpha=1.;
        #endif
    #endif
    #ifdef HORIZON
    }else{
    #endif
    #ifndef WATER
        float widthPx=float(textureSize(atlas,0).x);
        float cell=widthPx/16.;
        vec2 mappedUV=tileUV;
        #ifdef HORIZON
        mappedUV=fract(tileUV);
        #endif
        vec2 uv=(vec2(mod(tile,16.),floor(tile/16.))*cell+.5+(cell-1.)*mappedUV)/widthPx;
        float lod=clamp(log2(max(length(dFdx(tileUV)),length(dFdy(tileUV)))*(cell-1.))-.2,0.,log2(cell));
        vec4 tex=textureLod(atlas,uv,lod);
        #ifdef FLORA
        if (tex.a<.38) discard;
        #endif
        #ifdef GLASS
        // Assim como no Godot, a moldura desenhada e o centro claro
        // usam o alfa do atlas; gelo e agua nao entram neste material.
        alpha=tex.a;
        if (alpha<.005) discard;
        #endif
        col=tex.rgb;
        bool leaf=tile==20.||tile==21.||tile==185.||tile==74.||tile==75.;
        #ifndef DISTANT
        if(leaf && cutout && dist<32. && leaf_opening(textureLod(canopy_map,fract(uv*16.),0.).rgb,int(tile))<.65*(1.-smoothstep(14.,32.,dist))) discard;
        #endif
        float variation=sin(wp.x*.36+wp.z*.23)*.05+cos(wp.z*.4-wp.x*.29)*.04;
        if(leaf || tile==0.) col*=(tile==0.?vec3(.99,1.07,.98):vec3(1.06,1.08,.94))+vec3(variation,variation,0.);
        if(tile==185.) col=mix(col,vec3(1.,.68,.79),.19)+vec3(.13,.07,.095)+variation*.55;
        float held=heldTorch ? 1.-smoothstep(0.,55.,dist*dist) : 0.;
        float sky=brightness;
        vec3 lit=mix(vec3(.27,.36,.58),vec3(1.09,1.025,.96),day)*sky;
        float fill=demoFill ? (1.-smoothstep(1.,14.,dist))*(.36+.64*max(depth,1.-day)) : 0.;
        lit=max(lit,vec3(.12,.13,.18)+vec3(.076,.09,.11)*depth+vec3(.89,.66,.41)*fill);
        if(shader>.5 && canopy_light && tile==0. && covered>.5 && dist<36.) lit+=filtered_sun(wp,sun,leaf_wind?clock:0.,dist,day);
        lit+=vec3(1.,.54,.19)*max(glow,held)*mix(.96,.41,day*(1.-depth));
        col=pow(max(vec3(0.),col*lit),vec3(.93));
        if(tile==28.||tile==254.) col=max(col,tex.rgb);
        if(beacon.w>0.){
            vec3 offset=wp-vec3(78.5,83.5,35.5);
            float along=dot(offset,beacon.xyz);
            float radius=.6+max(0.,along)*.071;
            float falloff=max(0.,1.-along/beacon.w);
            if(along>0.&&along<beacon.w)
                col+=tex.rgb*vec3(1.6,1.17,.52)*falloff*(1.-smoothstep(.32,1.,length(offset-beacon.xyz*along)/radius));
            col+=tex.rgb*vec3(1.,.61,.24)*max(0.,1.-length(offset)*.19);
        }
        if(tile==255.) col=tex.rgb*vec3(1.2,1.04+.16*sin(clock*1.7+wp.x*2.1+wp.z*.86),.83)+vec3(.16,.038,.006);
        if((tile>=10. && tile<=14.) || tile==41. || tile==42.) {
            float peak=max(max(tex.r,tex.g),tex.b);
            float facet=max(smoothstep(.59,.89,peak),smoothstep(.115,.32,peak-min(tex.r,min(tex.g,tex.b))));
            col=max(col,tex.rgb*(.18+.41*facet));
        } else if(tile>=43. && tile<=47.) {
            float cap=(tile==47. || tile==44.) ? smoothstep(.46,.80,tex.g) : 0.;
            col=max(col,tex.rgb*(.36+.56*cap));
        }
    #endif
    #ifdef HORIZON
    }
    #endif
    if(shader<.5)col=mix(col,vec3(dot(col,vec3(.299,.587,.114))),.11);
    if(shader>1.5)col=clamp((col-.42)*1.09+.43,0.,1.);
    float fog=smoothstep(min(48.,horizonEnd*.48),horizonEnd,length(vec3(ray.x,clamp(ray.y,-96.,96.),ray.z)));
    fog=mix(fog,smoothstep(10.,83.,dist),depth);
    fog=mix(fog,smoothstep(1.,17.,dist),waterline);
    gl_FragColor=vec4(mix(col,haze(direction),fog),alpha);
}
`;
