extends CompositorEffect
## Consultas de raio em hardware para o sol. O renderizador Compatibility
## nunca instancia o efeito nem aloca estruturas de aceleração.

const COMPUTE := """
#version 460
#extension GL_EXT_ray_query : require
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0,rgba16f) uniform image2D result;
layout(set=0,binding=1) uniform sampler2D depth_tex;
layout(set=0,binding=2) uniform accelerationStructureEXT scene;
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

float blocked(vec3 origin,vec3 dir) {
    rayQueryEXT q;
    rayQueryInitializeEXT(q,scene,gl_RayFlagsTerminateOnFirstHitEXT | gl_RayFlagsOpaqueEXT,
        255,origin,.005,normalize(dir),22.0);
    while(rayQueryProceedEXT(q)) {}
    return rayQueryGetIntersectionTypeEXT(q,true)==gl_RayQueryCommittedIntersectionNoneEXT ? 0.0 : 1.0;
}

void main() {
    ivec2 p=ivec2(gl_GlobalInvocationID.xy);
    ivec2 size=imageSize(result);
    if(any(greaterThanEqual(p,size))) return;
    float z=view_z(p);
    if(z<0.55 || z>48.0) return;
    vec2 uv=(vec2(p)+0.5)/vec2(size)*2.0-1.0;
    vec3 delta=z*(pc.forward.xyz+uv.x*pc.right_far.xyz-uv.y*pc.up.xyz);
    float distance_to_eye=length(delta);
    if(distance_to_eye>=48.0) return;
    vec3 look=delta/z;
    // Usa a amostra da mesma face nas descontinuidades do mapa de profundidade.
    ivec2 x=ivec2(1,0), y=x.yx;
    float l=view_z(max(p-x,ivec2(0))), r=view_z(min(p+x,size-1));
    float u=view_z(max(p-y,ivec2(0))), b=view_z(min(p+y,size-1));
    vec3 dx=look*(abs(r-z)<abs(l-z)?r-z:z-l)+2.0*z*pc.right_far.xyz/float(size.x);
    vec3 dy=look*(abs(b-z)<abs(u-z)?b-z:z-u)-2.0*z*pc.up.xyz/float(size.y);
    vec3 normal=normalize(cross(dy,dx));
    vec3 sun=normalize(pc.sun.xyz);
    float facing=dot(sun,normal);
    if(facing<=.015) return;
    vec3 hit=pc.eye_near.xyz+delta+normal*(.007+.00022*z);
    float shade;
    // Um disco solar estável evita ruído temporal ao mover a câmera.
    if(distance_to_eye<26.0) {
        vec3 axis=normalize(cross(sun,abs(sun.x)<.9?vec3(1,0,0):vec3(0,0,1)));
        vec3 side=cross(sun,axis);
        vec3 offset=(axis*.012+side*.008)*(1.-smoothstep(17.,26.,distance_to_eye));
        float a=blocked(hit,sun+offset), b=blocked(hit,sun-offset);
        shade=a;
        if(a!=b) {
            vec3 perp=cross(sun,offset);
            shade=.25*(a+b+blocked(hit,sun+perp)+blocked(hit,sun-perp));
        }
    } else {
        shade=blocked(hit,sun);
    }
    if(shade>0.0) {
        float k=shade*pc.sun.w*(1.0-smoothstep(31.0,48.0,distance_to_eye))*smoothstep(.015,.22,facing);
        vec4 c=imageLoad(result,p);
        // Preserva a luz ambiente e a cor das faces já escuras.
        k*=smoothstep(.012,.115,dot(c.rgb,vec3(.23,.66,.11)));
        // A profundidade é opaca. Atenua a sombra do leito no espelho da água.
        if (pc.eye_near.y>57. && hit.y<57.) {
            k*=1.-.9*smoothstep(.02,.13,min(c.g,c.b)-c.r);
        }
        c.rgb*=mix(vec3(1.0),vec3(.52,.63,.77),k);
        imageStore(result,p,c);
    }
}
"""

var _rd: RenderingDevice
var _pipeline := RID()
var _shader := RID()
var _sampler := RID()
var _tlas := RID()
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
    return device != null and device.has_feature(RenderingDevice.SUPPORTS_RAY_QUERY)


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
    RenderingServer.call_on_render_thread(_view.bind(sunlight,lens))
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
                if section == null or section.shadow_data.is_empty():
                    continue
                if absf(section.position.y+8-pos.y)>83.0:
                    continue
                meshes[section.mesh.get_instance_id()] = [section.shadow_data,chunk.root.position+section.position]
    RenderingServer.call_on_render_thread(_replace.bind(meshes))


func _view(sunlight: Vector4, lens: Vector3) -> void:
    _sun = sunlight
    _lens = lens


func _replace(meshes: Dictionary) -> void:
    if _closed:
        return
    if _next.size()==meshes.size() and _next.has_all(meshes.keys()):
        return
    _next = meshes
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
    _built[id] = [blas,v,i]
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
    for id in _built:
        var inst := RDAccelerationStructureInstance.new()
        inst.blas = _built[id][0]
        inst.mask = 255
        # RayQuery não usa shaders de hit. O TLAS do Godot 4.8 ainda
        # exige uma faixa não vazia (quantidade 1, deslocamento 0).
        inst.hit_sbt_range = 1 << 32
        inst.transform = Transform3D(Basis.IDENTITY, _next[id][1])
        instances.append(inst)
    return _tlas.is_valid() and _rd.tlas_build(_tlas,instances) == OK


static func _uniform(kind: int, slot: int, ids: Array) -> RDUniform:
    var u := RDUniform.new()
    u.uniform_type = kind
    u.binding = slot
    for id: RID in ids:
        u.add_id(id)
    return u


func _render_callback(_type: int, render_data: RenderData) -> void:
    if _closed or _failed or _sun.w<.001 or _lens.x<=0.0:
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
    var pose: Transform3D = render_data.get_render_scene_data().get_cam_transform()
    var params := PackedFloat32Array()
    var right := pose.basis.x*_lens.z*float(size.x)/size.y
    for value: Vector4 in [Vector4(pose.origin.x,pose.origin.y,pose.origin.z,_lens.x),
            Vector4(right.x,right.y,right.z,_lens.y),Vector4(pose.basis.y.x,pose.basis.y.y,pose.basis.y.z,0.0)*_lens.z,
            Vector4(-pose.basis.z.x,-pose.basis.z.y,-pose.basis.z.z,0.0),_sun]:
        params.append_array(PackedFloat32Array([value.x,value.y,value.z,value.w]))
    var uniforms: Array[RDUniform] = [
        _uniform(RenderingDevice.UNIFORM_TYPE_IMAGE,0,[buffers.get_color_layer(0)]),
        _uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,1,[_sampler,buffers.get_depth_layer(0)]),
        _uniform(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE,2,[_tlas])]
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
        print("[Cuboterra] Ray query Vulkan ativo · ", _built.size()," malhas · ",size)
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
    _release([_pipeline,_shader,_sampler])
    _rd = null
