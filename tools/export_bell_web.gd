extends SceneTree
## Recria as peças Web a partir das malhas, ícone e parâmetros originais do Godot.
const Cues = preload("res://scripts/audio/elenco_cues.gd")
const Visual = preload("res://scripts/entities/brocaco_visual.gd")
const Boss = preload("res://scripts/entities/brocaco.gd")
const Prop = preload("res://scripts/entities/mine_mechanism_visual.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")


func pack_mesh(mesh: ArrayMesh) -> Dictionary:
    var surface := mesh.surface_get_arrays(0)
    var points: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
    var colors: PackedColorArray = surface[Mesh.ARRAY_COLOR]
    var normals: PackedVector3Array = surface[Mesh.ARRAY_NORMAL]
    var texcoords: Variant = surface[Mesh.ARRAY_TEX_UV]
    var uv := []
    var vertices := []
    var indices := []
    var cache := {}
    for i in points.size():
        var n := normals[i]
        var color := (colors[i] * (0.84 + 0.13*n.y - 0.05*n.z + 0.06*n.x)).to_html(false)
        var p := Vector3i((points[i] * 1000.0).round())
        var pixel := Vector2i((texcoords[i]*4096.).round()) if texcoords != null else Vector2i.ZERO
        var key := [p,color,pixel]
        if not cache.has(key):
            cache[key] = cache.size()
            if texcoords != null:
                uv.append_array([pixel.x,pixel.y])
            vertices.append_array([p.x,p.y,p.z,color])
        indices.append(cache[key])
    var order = surface[Mesh.ARRAY_INDEX]
    if order != null:
        var indexed := []
        for i in order:
            indexed.append(indices[i])
        indices = indexed
    return {"v":vertices,"i":indices,"uv":uv}


const GUARDIANS := [
    [preload("res://scripts/entities/dona_brota_visual.gd"),preload("res://scripts/entities/dona_brota.gd"),"eruption"],
    [preload("res://scripts/entities/vitral_visual.gd"),preload("res://scripts/entities/vitral_boss.gd"),"refraction"],
    [preload("res://scripts/entities/barao_visual.gd"),preload("res://scripts/entities/barao_boss.gd"),"wave"],
    [preload("res://scripts/entities/ferrum_visual.gd"),preload("res://scripts/entities/ferrum_boss.gd"),"pulse"],
    [preload("res://scripts/entities/ardelume_visual.gd"),preload("res://scripts/entities/ardelume_boss.gd"),"sweep"],
    [preload("res://scripts/entities/odran_visual.gd"),preload("res://scripts/entities/odran_boss.gd"),"ring"]
]


func pack_guardian(i: int) -> Dictionary:
    var source: Array = GUARDIANS[i]
    var actor = source[0].new()
    root.add_child(actor)
    var combat: Dictionary = source[1].get_script_constant_map()
    var pattern: String = source[2]
    var data := {"parts":[],"poses":[],"meshes":[], "hp":combat.MAX_HP, "windup":combat.WINDUP_TIME,
        "exposed":combat.EXPOSED_TIME,"damage":combat[pattern.to_upper()+"_DAMAGE"]}
    var instances: Array = actor.find_children("*","MeshInstance3D",true,false)
    var cache := {}
    for node: MeshInstance3D in instances:
        if not cache.has(node.mesh):
            cache[node.mesh] = cache.size()
            data.meshes.append(pack_mesh(node.mesh))
        data.parts.append(cache[node.mesh])
    for phase in ["idle","windup",pattern,"exposed"]:
        for frame in 12:
            actor.set_pose(0.04,StringName(phase),0.85*frame/11.0)
        var pose := []
        for node: MeshInstance3D in instances:
            var t: Transform3D = node.global_transform
            var q := t.basis.get_rotation_quaternion()
            var s := t.basis.get_scale()
            for value in [t.origin.x,t.origin.y,t.origin.z,q.x,q.y,q.z,q.w,s.x,s.y,s.z]:
                pose.append(roundi(float(value)*10000.0))
        data.poses.append(pose)
    if i < 5:
        var icon := Atlas.display_image().get_region(Atlas._region(Atlas.BROTA_SEAL+i))
        data.icon = "data:image/png;base64," + Marshalls.raw_to_base64(icon.save_png_to_buffer())
    actor.free()
    return data


func _initialize() -> void:
    export_all.call_deferred()


func export_all() -> void:
    Visual._build_meshes()
    Prop._build_pedestal_meshes()
    var meshes := {}
    var parts := ["body","face","drill","leg","lamp"]
    for i in parts.size():
        meshes[parts[i]] = pack_mesh(Visual._shared_meshes[i])
    meshes.plinth = pack_mesh(Prop._plinth_mesh)
    meshes.key = pack_mesh(Prop._key_mesh)
    meshes.seal = pack_mesh(Prop._seal_mesh)
    meshes.bell = pack_mesh(Prop.bell_mesh())
    meshes.gate = pack_mesh(Prop.gate_mesh())
    meshes.palace = pack_mesh(preload("res://scripts/entities/odran_visual.gd").PalaceVisual._make_portico())
    var ritual = preload("res://scripts/entities/odran_ritual_visual.gd")
    ritual._make()
    for i in 4:
        meshes[["stone","arch","closed","opened"][i]] = pack_mesh(ritual._parts[i])
    Atlas.select_size(64)
    var icon := Atlas.display_image().get_region(Atlas._region(Atlas.BROCACO_SEAL))
    var audio := {}
    var warnings := ["dona_brota_warn","vitral_warn","barao_warn","ferrum_warn","ardelume_warn","odran_warn"]
    for name in ["windup","impact","stun","down"] + warnings:
        var path := "user://bell_%d_%s.wav" % [OS.get_process_id(),name]
        if Cues.render(name if name in warnings else "brocaco_"+str(name)).save_to_wav(path) != OK:
            quit(2)
            return
        audio[name] = Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(path))
        DirAccess.remove_absolute(path)
    var data := {"meshes":meshes, "audio":audio, "icon":"data:image/png;base64,"+Marshalls.raw_to_base64(icon.save_png_to_buffer()),
        "hp":Boss.MAX_HP, "armor":Boss.ARMORED_DAMAGE_SCALE, "speed":Boss.CHARGE_SPEED,
        "reach":Boss.DRILL_REACH, "width":Boss.CHARGE_HIT_HALF_WIDTH, "radius":Boss.BODY_RADIUS,
        "damage":Boss.CHARGE_DAMAGE, "windup":Boss.WINDUP_TIME, "charge":Boss.CHARGE_TIME,
        "stunned":Boss.STUN_TIME, "recover":Boss.RECOVER_TIME}
    data.guardians = []
    data.orders = preload("res://scripts/entities/duel_arts.gd").ORDERS
    for i in GUARDIANS.size():
        var guardian := pack_guardian(i)
        guardian.sound = warnings[i]
        guardian.tip = preload("res://scripts/living/descent.gd").DATA.pages[i+1].tip
        print(GUARDIANS[i][2]," peças ",guardian.parts.size())
        data.guardians.append(guardian)
    var file := FileAccess.open("res://web/src/bell-models.json",FileAccess.WRITE)
    if file == null:
        quit(1)
        return
    file.store_line(JSON.stringify(data))
    file.close()
    print("Exportadas ",meshes.size()," peças e ícone ",icon.get_size())
    quit()
