import * as T from 'three';

// Preserve the native shader arithmetic. Only adapt Godot built-ins, sampler
// annotations, and the output variables to the WebGL2 graphics pipeline.
function shader({ code, uniforms }, textures) {
    const flowers = code.includes('#define FLOWER');
    const blend = code.includes('depth_draw_never');
    const fragmentShader = code
        .replace(/^(?:shader_type|render_mode|varying) .+$/gm, '')
        .replace(/(uniform \w+ \w+)\s*[:=][^;]+;/g,'$1;')
        .replace(/void vertex\(\)\s*\{[^}]+\}/,'')
        .replace('void fragment() {','void main() { vec3 ALBEDO; float ALPHA=1.0;')
        .replace(/\}\s*$/,'gl_FragColor = vec4(ALBEDO,ALPHA);\n}')
        .replaceAll('INV_VIEW_MATRIX','inverse(viewMatrix)');
    return new T.ShaderMaterial({
        uniforms:Object.fromEntries(Object.entries({...uniforms,...textures})
            .map(([key,value])=>[key,{value}])),
        side:flowers || blend ? T.DoubleSide : T.FrontSide, transparent:blend,
        depthWrite:!blend, forceSinglePass:true,
        vertexShader: [
            'attribute vec4 lightData; varying vec4 COLOR; varying vec2 UV;',
            'varying vec3 world_position; varying vec3 VERTEX;',
            flowers ? 'attribute vec4 rowX,rowY,rowZ,tint;' : '',
            'void main(){ vec4 v=vec4(position,1.0); COLOR=lightData; UV=uv;',
            flowers ? 'v.xyz=vec3(dot(rowX,v),dot(rowY,v),dot(rowZ,v)); COLOR*=tint;' : '',
            'world_position=(modelMatrix*v).xyz; VERTEX=(modelViewMatrix*v).xyz;',
            'gl_Position=projectionMatrix*vec4(VERTEX,1.0); }'
        ].join('\n'),
        fragmentShader: 'varying vec3 VERTEX,world_position; varying vec2 UV; varying vec4 COLOR;\n'+fragmentShader
    });
}

export function replay(config, bytes) {
    const [w,h,size] = config.atlas;
    const atlas = new T.DataTexture(new Uint8Array(bytes,0,w*h*4),w,h);
    for (let offset=0,width=w,height=h; offset<size; ) {
        const data = new Uint8Array(bytes,offset,width*height*4);
        atlas.mipmaps.push({width,height,data});
        offset += data.length;
        width = Math.max(1,width>>1);
        height = Math.max(1,height>>1);
    }
    atlas.minFilter = T.NearestMipmapLinearFilter;
    atlas.needsUpdate = true;
    const detail_mask = new T.DataTexture(new Uint8Array(bytes,size,config.mask),35,35,T.RedFormat);
    detail_mask.needsUpdate = true;
    const materials = config.materials.map(m=>shader(m,{atlas,detail_mask}));
    const scene = new T.Scene();
    scene.background = new T.Color(0xacd7f5);
    const ratio = config.width/config.height;
    const fov = config.vertical ? config.fov : Math.atan(Math.tan(config.fov*Math.PI/360)/ratio)*360/Math.PI;
    const camera = new T.PerspectiveCamera(fov,ratio,config.near,config.far);
    camera.position.fromArray(config.origin);
    const matrix = new T.Matrix4().makeBasis(...config.basis.map(v=>new T.Vector3(...v)));
    const base = new T.Quaternion().setFromRotationMatrix(matrix);
    const up = new T.Vector3(0,1,0);
    let offset = (size+config.mask+3)&~3;
    function read(n,type=Float32Array) {
        const result = new type(bytes,offset,n);
        offset += n*type.BYTES_PER_ELEMENT;
        return result;
    }
    for (const [material,origin,n,indexCount,instances] of config.surfaces) {
        const g = instances ? new T.InstancedBufferGeometry() : new T.BufferGeometry();
        g.setAttribute('position',new T.BufferAttribute(read(3*n),3));
        g.setAttribute('uv',new T.BufferAttribute(read(2*n),2));
        const light = read(4*n);
        g.setAttribute('lightData',new T.Uint8BufferAttribute(Uint8Array.from(light,v=>Math.round(v*255)),4,true));
        // Godot usa faces horárias. Three.js espera o sentido inverso.
        const indices = read(indexCount,Uint32Array);
        for (let i=0;i<indexCount;i+=3) {
            const tmp=indices[i];
            indices[i]=indices[i+2];
            indices[i+2]=tmp;
        }
        g.setIndex(new T.BufferAttribute(n<65536 ? new Uint16Array(indices) : indices,1));
        if (instances) {
            g.instanceCount=instances;
            const buffer = new T.InstancedInterleavedBuffer(read(16*instances),16);
            ['rowX','rowY','rowZ','tint'].forEach((name,i)=>
                g.setAttribute(name,new T.InterleavedBufferAttribute(buffer,4,4*i)));
        }
        const mesh = new T.Mesh(g,materials[material]);
        mesh.frustumCulled=false;
        mesh.position.fromArray(origin);
        mesh.updateMatrix();
        mesh.matrixAutoUpdate=false;
        scene.add(mesh);
    }
    if (offset!==bytes.byteLength) throw Error('Geometria incompleta');
    return yaw=>{
        camera.quaternion.setFromAxisAngle(up,yaw).multiply(base);
        return [scene,camera];
    };
}
