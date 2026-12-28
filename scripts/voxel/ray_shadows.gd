extends CompositorEffect
## Consultas de raio em hardware para o sol, fontes e água. O renderizador Compatibility
## nunca instancia o efeito nem aloca estruturas de aceleração.

const COMPUTE := """
#version 460
#extension GL_EXT_buffer_reference2 : require
#extension GL_EXT_ray_query : require
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0,rgba16f) uniform image2D result;
layout(set=0,binding=1) uniform sampler2D depth_tex;
layout(set=0,binding=2) uniform accelerationStructureEXT scene;
// Mesma ordem do TLAS. Posições float3 compactas (stride 12), sem padding de vec3.
layout(buffer_reference,std430,buffer_reference_align=4) readonly buffer Points {float xyz[];};
layout(buffer_reference,std430,buffer_reference_align=4) readonly buffer Indices {uint idx[];};
layout(buffer_reference,std430,buffer_reference_align=8) readonly buffer UVs {vec2 uv[];};
layout(buffer_reference,std430,buffer_reference_align=16) readonly buffer Colors {vec4 rgba[];};
struct Mesh {Points vertices; Indices elements; UVs coords; Colors light;};
layout(set=0,binding=3,std430) readonly buffer Materials {Mesh meshes[];};
layout(set=0,binding=5) uniform sampler2D atlas;
layout(set=0,binding=4,std430) readonly buffer Sources { vec4 lights[8]; };
layout(push_constant,std430) uniform View {
    vec4 eye_near;
    vec4 right_far;
    vec4 up;
    vec4 forward;
    vec4 sun;
} pc;
float view_z(ivec2 pixel) {
    float depth=texelFetch(depth_tex,pixel,0).r;
    float n=pc.eye_near.w, f=pc.right_far.w;
    return n*f/(n+depth*(f-n));
}

// Máscara 1 para terreno e 2 só para as superfícies de água.
// A sombra só considera obstáculos antes da fonte.
float trace_scene(vec3 origin, vec3 dir, float limit, uint mask, bool any_hit) {
    rayQueryEXT q;
    uint flags=gl_RayFlagsOpaqueEXT;
    if(any_hit) flags |= gl_RayFlagsTerminateOnFirstHitEXT;
    rayQueryInitializeEXT(q,scene,flags,mask,origin,.009,dir,limit);
    while(rayQueryProceedEXT(q)) {}
    return rayQueryGetIntersectionTypeEXT(q,true)==gl_RayQueryCommittedIntersectionNoneEXT ?
        -1. : rayQueryGetIntersectionTEXT(q,true);
}

float blocked(vec3 origin,vec3 dir,float limit) {
    return trace_scene(origin,normalize(dir),limit,1u,true)>0. ? 1. : 0.;
}

vec3 shadows(ivec2 p,ivec2 size,vec3 look,float z,vec3 color) {
    vec3 delta=z*look;
    float dist=length(delta);
    if(z<.42 || dist>=48.)return color;
    ivec2 x=ivec2(1,0), y=x.yx;
    float l=view_z(max(p-x,ivec2(0))), r=view_z(min(p+x,size-1));
    float u=view_z(max(p-y,ivec2(0))), b=view_z(min(p+y,size-1));
    vec3 dx=look*(abs(r-z)<abs(l-z)?r-z:z-l)+2.*z*pc.right_far.xyz/float(size.x);
    vec3 dy=look*(abs(b-z)<abs(u-z)?b-z:z-u)-2.*z*pc.up.xyz/float(size.y);
    vec3 normal=normalize(cross(dy,dx));
    vec3 hit=pc.eye_near.xyz+delta+normal*(.009+.00022*z);
    vec3 sun=pc.sun.xyz;
    float facing=dot(sun,normal);
    float shade=0.;
    if(pc.sun.w>.001 && facing>.015) {
        if(dist<24.) {
            vec3 axis=normalize(cross(sun,abs(sun.x)<.9?vec3(1,0,0):vec3(0,0,1)));
            vec3 offset=(axis*.010+cross(sun,axis)*.007)*(1.-smoothstep(16.,24.,dist));
            shade=.5*(blocked(hit,sun+offset,52.)+blocked(hit,sun-offset,52.));
        } else shade=blocked(hit,sun,52.);
        shade*=pc.sun.w*(1.-smoothstep(31.,48.,dist))*smoothstep(.015,.22,facing);
        shade*=smoothstep(.012,.115,dot(color,vec3(.23,.66,.11)));
    }
    float direct=0.,potential=0.;
    for(int i=0;i<8;i++) {
        vec4 s=lights[i];
        if(s.w<=0.)break;
        vec3 d=s.xyz-hit;
        float r2=dot(d,d);
        if(r2>=s.w*s.w || r2<.06)continue;
        float radius=sqrt(r2);
        vec3 dir=d/radius;
        float energy=1.-smoothstep(.15,s.w,radius);
        potential=max(potential,energy);
        float incident=dot(normal,dir);
        if(incident<=.001 || energy<=direct)continue;
        float visible=1.-blocked(hit,dir,max(.025,radius-.14));
        direct=max(direct,visible*energy*smoothstep(.0,.24,incident));
    }
    // Não apagar iluminação indireta, sobretudo nas entradas de cavernas.
    float local=max(0.,potential-direct)*(1.-pc.sun.w*.76);
    color*=mix(vec3(1.),vec3(.49,.60,.76),shade*(1.-direct));
    color*=mix(vec3(1.),vec3(.43,.53,.69),local);
    return color*(1.+vec3(.25,.135,.04)*direct);
}

vec3 point(Points v,uint i) {
    uint a=i*3u;
    return vec3(v.xyz[a],v.xyz[a+1u],v.xyz[a+2u]);
}

// A cor vem exclusivamente do material no triângulo atingido, inclusive atrás da câmera.
vec3 radiance(vec3 start,vec3 mirror,float traveled) {
    rayQueryEXT q;
    rayQueryInitializeEXT(q,scene,gl_RayFlagsOpaqueEXT,1u,start,.009,mirror,64.);
    while(rayQueryProceedEXT(q)) {}
    if(rayQueryGetIntersectionTypeEXT(q,true)==gl_RayQueryCommittedIntersectionNoneEXT) {
        vec3 sky=mix(vec3(.013,.025,.059),vec3(.39,.64,.89),pc.sun.w);
        float disk=pow(max(0.,dot(mirror,pc.sun.xyz)),450.);
        return sky*(1.-.54*max(mirror.y,0.))+vec3(2.,1.66,1.2)*disk*pc.sun.w;
    }
    float at=rayQueryGetIntersectionTEXT(q,true);
    vec3 hit=start+at*mirror;
    Mesh m=meshes[rayQueryGetIntersectionInstanceCustomIndexEXT(q,true)];
    uint k=3u*rayQueryGetIntersectionPrimitiveIndexEXT(q,true);
    uint a=m.elements.idx[k], b=m.elements.idx[k+1u], c=m.elements.idx[k+2u];
    vec2 bc=rayQueryGetIntersectionBarycentricsEXT(q,true);
    float w=1.-bc.x-bc.y;
    vec2 uv=m.coords.uv[a]*w+m.coords.uv[b]*bc.x+m.coords.uv[c]*bc.y;
    vec3 light=(m.light.rgba[a]*w+m.light.rgba[b]*bc.x+m.light.rgba[c]*bc.y).rgb;
    vec3 v=point(m.vertices,a);
    vec3 n=normalize(cross(point(m.vertices,b)-v,point(m.vertices,c)-v));
    if(dot(n,mirror)>0.)n=-n;
    float cell=float(textureSize(atlas,0).x)/16.;
    float lod=clamp(log2((traveled+at)*cell*2.*length(pc.up.xyz)/float(imageSize(result).y)),0.,log2(cell)-2.);
    vec3 base=textureLod(atlas,uv,lod).rgb;
    hit+=n*.016;
    float sun=max(0.,dot(n,pc.sun.xyz))*pc.sun.w;
    if(sun>.001)sun*=1.-blocked(hit,pc.sun.xyz,52.);
    vec3 lit=vec3(.12,.14,.19)+light.r*mix(vec3(.12,.17,.30),vec3(.52,.54,.55),pc.sun.w);
    lit+=vec3(.56,.49,.37)*sun;
    for(int i=0;i<8;i++) {
        vec4 s=lights[i];
        if(s.w<=0.)break;
        vec3 d=s.xyz-hit;
        float r=length(d);
        if(r>=s.w || r<.025 || dot(n,d)<=0.)continue;
        lit+=vec3(1.,.59,.23)*(1.-smoothstep(.15,s.w,r))*(1.-blocked(hit,d,max(.025,r-.14)));
    }
    lit*=mix(.36,1.,light.b);
    int tile=int(uv.y*32.)*16+int(uv.x*16.);
    if(tile==28 || tile==365)lit=max(lit,vec3(1.));
    return base*lit*lit;
}

vec3 water(vec3 look,float z,vec3 color) {
    vec3 dir=normalize(look);
    if(dir.y>=-.002)return color;
    float d=trace_scene(pc.eye_near.xyz,dir,min(z*length(look),80.),2u,false);
    if(d<=0.)return color;
    vec3 surface=pc.eye_near.xyz+dir*d;
    float t=pc.forward.w;
    vec2 drift=.009*vec2(sin(surface.x*1.6+t),cos(surface.z*2.1-t*.84));
    vec3 mirror=reflect(dir,normalize(vec3(drift.x,1.,drift.y)));
    if(mirror.y<=.001)return color;
    vec3 start=surface+vec3(0,.018,0);
    float fresnel=pow(1.+dir.y,3.);
    float amount=(.18+.56*fresnel)*(1.-smoothstep(48.,80.,d));
    vec3 reflected=radiance(start,mirror,d);
    return mix(color,reflected,amount);
}

void main() {
    ivec2 p=ivec2(gl_GlobalInvocationID.xy);
    ivec2 size=imageSize(result);
    if(any(greaterThanEqual(p,size)))return;
    vec2 uv=(vec2(p)+.5)/vec2(size)*2.-1.;
    vec3 look=pc.forward.xyz+uv.x*pc.right_far.xyz-uv.y*pc.up.xyz;
    float z=view_z(p);
    vec4 c=imageLoad(result,p);
    c.rgb=shadows(p,size,look,z,c.rgb);
    if(pc.up.w>.5)c.rgb=water(look,z,c.rgb);
    imageStore(result,p,c);
}
"""

var _rd: RenderingDevice
var _pipeline := RID()
var _shader := RID()
var _sampler := RID()
var _tlas := RID()
var _materials := RID()
var _atlas := RID()
var _light_buffer := RID()
var _light_data := PackedFloat32Array()
var _last_data := PackedFloat32Array()
var _lights: Array[Vector3] = []
var _lamp_cell := Vector3.INF
var _reflections := false
var _ripples := false
var _has_water := false
var _built := {}
var _next := {}
var _queue := []
var _dirty := false
var _failed := false
var _closed := false
var _sun := Vector4.ZERO
var _lens := Vector3.ZERO
var _key := Vector2i(2147483647,2147483647)
var _revision := -1
var _height := -9999
var _reported := false


static func supported() -> bool:
    if RenderingServer.get_current_rendering_driver_name() != "vulkan":
        return false
    var device := RenderingServer.get_rendering_device()
    return device != null and RenderingServer.get_video_adapter_type() != RenderingDevice.DEVICE_TYPE_CPU \
            and device.has_feature(RenderingDevice.SUPPORTS_RAY_QUERY)


func _init() -> void:
    # A resolução final do MSAA substitui a cor de um passe anterior.
    effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
    access_resolved_color = true
    access_resolved_depth = true


# Somente o lado da cena acessa nós. As cópias dos vetores são COW.
func sync(world, camera: Camera3D, sunlight: Vector4) -> void:
    var pos := camera.global_position
    var key := Vector2i(floori(pos.x)>>4,floori(pos.z)>>4)
    var height := floori(pos.y)>>3
    var lens := Vector3(camera.near,camera.far,tan(deg_to_rad(camera.fov)*.5))
    # Atualizar a lista estática só quando a câmera trocar de célula ou a
    # geometria mudar. A fonte na mão é independente e acompanha a câmera.
    if pos.floor() != _lamp_cell or _revision != world.geometry_revision:
        _lamp_cell = pos.floor()
        _lights.clear()
        for dz in range(-2,3):
            for dx in range(-2,3):
                var near_chunk = world.chunks.get(key+Vector2i(dx,dz))
                if near_chunk == null or near_chunk.state != 1:
                    continue
                for point: Vector3i in near_chunk.torches:
                    var lamp := Vector3(point)+Vector3(.5,.68,.5)
                    if lamp.distance_squared_to(pos) < 32.*32.:
                        _lights.append(lamp)
        _lights.sort_custom(func(a,b): return pos.distance_squared_to(a)<pos.distance_squared_to(b))
    var lights := PackedFloat32Array()
    lights.resize(32)
    var slot := 0
    if world.portable_light.is_finite():
        var held: Vector3 = world.portable_light
        lights[0] = held.x
        lights[1] = held.y
        lights[2] = held.z
        lights[3] = 7.4
        slot = 4
    for point in _lights:
        if slot >= 32:
            break
        lights[slot] = point.x
        lights[slot+1] = point.y
        lights[slot+2] = point.z
        lights[slot+3] = 7.4
        slot += 4
    var water: bool = world.living and Settings.water_reflections
    var atlas := preload("res://scripts/voxel/texture_atlas.gd").get_texture().get_rid()
    RenderingServer.call_on_render_thread(_view.bind(sunlight,lens,lights,water,Settings.animate_water,atlas))
    if key == _key and height == _height and _revision == world.geometry_revision:
        return
    _revision = world.geometry_revision
    _key = key
    _height = height
    var meshes := {}
    for z in range(key.y-4,key.y+5):
        for x in range(key.x-4,key.x+5):
            var chunk = world.chunks.get(Vector2i(x,z))
            if chunk == null or not chunk.surface_ready or not chunk.root.visible:
                continue
            for section in chunk.section_nodes:
                if section == null:
                    continue
                if absf(section.position.y+8-pos.y)>83.0:
                    continue
                var off: Vector3 = chunk.root.position+section.position
                var uid: int = section.mesh.get_instance_id()
                if not section.shadow_data.is_empty():
                    meshes[uid] = [section.shadow_data,off,1]
                if not section.water_data.is_empty():
                    meshes[~uid] = [section.water_data,off,2]
    RenderingServer.call_on_render_thread(_replace.bind(meshes))


func _view(sunlight: Vector4, lens: Vector3, lights: PackedFloat32Array, water: bool, ripples: bool, atlas: RID) -> void:
    _atlas = RenderingServer.texture_get_rd_texture(atlas,true)
    _reflections = water
    _ripples = ripples
    _light_data = lights
    _sun = sunlight
    _lens = lens


func _replace(meshes: Dictionary) -> void:
    if _closed:
        return
    if _next.size()==meshes.size() and _next.has_all(meshes.keys()):
        return
    _next = meshes
    _has_water = meshes.values().any(func(m): return m[2] == 2)
    _queue.clear()
    for id in meshes:
        if not _built.has(id):
            _queue.append(id)
    _dirty = true


func _initialize_gpu() -> bool:
    _rd = RenderingServer.get_rendering_device()
    var source := RDShaderSource.new()
    source.source_compute = COMPUTE
    var spirv := _rd.shader_compile_spirv_from_source(source)
    if not spirv.compile_error_compute.is_empty():
        push_error(spirv.compile_error_compute)
        return false
    _shader = _rd.shader_create_from_spirv(spirv)
    if not _shader.is_valid():
        return false
    _pipeline = _rd.compute_pipeline_create(_shader)
    _light_buffer = _rd.storage_buffer_create(128)
    _sampler = _rd.sampler_create(RDSamplerState.new())
    return _pipeline.is_valid() and _sampler.is_valid()


func _build_mesh(id: int) -> bool:
    var data: Array = _next[id][0]
    var vertices: PackedByteArray = data[0].to_byte_array()
    var indices: PackedByteArray = data[1].to_byte_array()
    var bits := RenderingDevice.BUFFER_CREATION_DEVICE_ADDRESS_BIT | RenderingDevice.BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT
    var v := _rd.vertex_buffer_create(vertices.size(),vertices,bits)
    var i := _rd.index_buffer_create(data[1].size(),RenderingDevice.INDEX_BUFFER_FORMAT_UINT32,indices,false,bits)
    var geo := RDAccelerationStructureGeometry.new()
    geo.flags = RenderingDevice.ACCELERATION_STRUCTURE_GEOMETRY_OPAQUE_BIT
    geo.vertex_buffer = v
    geo.vertex_stride = 12
    geo.vertex_count = data[0].size()
    geo.vertex_format = RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
    geo.index_buffer = i
    geo.index_count = data[1].size()
    var blas := _rd.blas_create([geo],RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT)
    if not blas.is_valid() or _rd.blas_build(blas)!=OK:
        _release([blas,v,i])
        return false
    var buffers := [blas,v,i]
    if _next[id][2] == 1:
        # Somente os atributos adicionais. A posição e o índice vêm do próprio BLAS.
        for values in [data[2],data[3]]:
            var bytes: PackedByteArray = values.to_byte_array()
            var buf := _rd.storage_buffer_create(bytes.size(),bytes,0,RenderingDevice.BUFFER_CREATION_DEVICE_ADDRESS_BIT)
            if not buf.is_valid():
                _release(buffers)
                return false
            buffers.append(buf)
    _built[id] = buffers
    return true


func _update_structures() -> bool:
    if _dirty:
        _release([_tlas])
        _tlas = RID()
        for id in _built.keys():
            if not _next.has(id):
                _release(_built[id])
                _built.erase(id)
        _dirty = false
    for j in mini(6,_queue.size()):
        if not _build_mesh(_queue.pop_back()):
            return false
    if _built.is_empty():
        return true
    if not _tlas.is_valid():
        _tlas = _rd.tlas_create(_next.size(),RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_BUILD_BIT)
    var instances: Array[RDAccelerationStructureInstance] = []
    var addresses := PackedInt64Array()
    for id in _built:
        var inst := RDAccelerationStructureInstance.new()
        inst.blas = _built[id][0]
        inst.mask = _next[id][2]
        inst.id = instances.size()
        if inst.mask == 1:
            for index in range(1,5):
                var address := _rd.buffer_get_device_address(_built[id][index])
                if address == 0:
                    push_error("O Vulkan não expôs o endereço do material RT.")
                    return false
                addresses.append(address)
        else:
            addresses.resize(addresses.size()+4)
        # RayQuery não usa shaders de hit. O TLAS do Godot 4.8 ainda
        # exige uma faixa não vazia (quantidade 1, deslocamento 0).
        inst.hit_sbt_range = 1 << 32
        inst.transform = Transform3D(Basis.IDENTITY, _next[id][1])
        instances.append(inst)
    _release([_materials])
    _materials = _rd.storage_buffer_create(addresses.size()*8,addresses.to_byte_array())
    return _materials.is_valid() and _tlas.is_valid() and _rd.tlas_build(_tlas,instances) == OK


static func _uniform(kind: int, slot: int, ids: Array) -> RDUniform:
    var u := RDUniform.new()
    u.uniform_type = kind
    u.binding = slot
    for id: RID in ids:
        u.add_id(id)
    return u


func _render_callback(_type: int, render_data: RenderData) -> void:
    if _closed or _failed or _lens.x<=0.0:
        return
    if _rd == null and not _initialize_gpu():
        _failed = true
        return
    if _dirty or not _queue.is_empty():
        if not _update_structures():
            push_error("Não foi possível construir a geometria de ray tracing.")
            _failed = true
            return
    if not _tlas.is_valid():
        return
    var buffers: RenderSceneBuffersRD = render_data.get_render_scene_buffers()
    var size := buffers.get_internal_size()
    var reflect_now := _reflections and _has_water
    if _light_data != _last_data:
        _rd.buffer_update(_light_buffer,0,128,_light_data.to_byte_array())
        _last_data = _light_data
    var pose: Transform3D = render_data.get_render_scene_data().get_cam_transform()
    var params := PackedFloat32Array()
    var right := pose.basis.x*_lens.z*float(size.x)/size.y
    for value: Vector4 in [Vector4(pose.origin.x,pose.origin.y,pose.origin.z,_lens.x),
            Vector4(right.x,right.y,right.z,_lens.y),Vector4(pose.basis.y.x,pose.basis.y.y,pose.basis.y.z,0.0)*_lens.z,
            Vector4(-pose.basis.z.x,-pose.basis.z.y,-pose.basis.z.z,0.0),_sun]:
        params.append_array(PackedFloat32Array([value.x,value.y,value.z,value.w]))
    params[11] = 1. if reflect_now else 0.
    params[15] = float(Time.get_ticks_msec()%3600000)/1000. if _ripples else 0.
    var uniforms: Array[RDUniform] = [
        _uniform(RenderingDevice.UNIFORM_TYPE_IMAGE,0,[buffers.get_color_layer(0)]),
        _uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,1,[_sampler,buffers.get_depth_layer(0)]),
        _uniform(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE,2,[_tlas]),
        _uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,3,[_materials]),
        _uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,4,[_light_buffer]),
        _uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,5,[_sampler,_atlas])]
    var bindings := UniformSetCacheRD.get_cache(_shader,0,uniforms)
    if not bindings.is_valid():
        _failed = true
        return
    var list := _rd.compute_list_begin()
    _rd.compute_list_bind_compute_pipeline(list,_pipeline)
    _rd.compute_list_bind_uniform_set(list,bindings,0)
    _rd.compute_list_set_push_constant(list,params.to_byte_array(),params.size()*4)
    _rd.compute_list_dispatch(list,(size.x+7)>>3,(size.y+7)>>3,1)
    _rd.compute_list_end()
    if not _reported and _queue.is_empty():
        print("[Cuboterra] Ray query Vulkan · ",RenderingServer.get_video_adapter_name()," · sol, luzes e água por triângulo · ", _built.size()," malhas · ",size)
        _reported = true


func _release(ids: Array) -> void:
    for id: RID in ids:
        if id.is_valid():
            _rd.free_rid(id)


func close() -> void:
    RenderingServer.call_on_render_thread(_dispose)


func _dispose() -> void:
    _closed = true
    if _rd == null:
        return
    _release([_tlas])
    for item in _built.values():
        _release(item)
    _built.clear()
    _release([_pipeline,_shader,_sampler,_light_buffer,_materials])
    _rd = null
