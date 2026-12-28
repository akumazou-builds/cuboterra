extends SceneTree
## Recria as peças Web a partir das malhas, ícone e parâmetros originais do Godot.
const Cues = preload("res://scripts/audio/elenco_cues_a.gd")
const Visual = preload("res://scripts/entities/brocaco_visual.gd")
const Boss = preload("res://scripts/entities/brocaco.gd")
const Prop = preload("res://scripts/entities/mine_mechanism_visual.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")


func pack_mesh(mesh: ArrayMesh) -> Dictionary:
    var surface := mesh.surface_get_arrays(0)
    var points: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
    var colors: PackedColorArray = surface[Mesh.ARRAY_COLOR]
    var normals: PackedVector3Array = surface[Mesh.ARRAY_NORMAL]
    var vertices := []
    var indices := []
    var cache := {}
    for i in points.size():
        var n := normals[i]
        var color := (colors[i] * (0.84 + 0.13*n.y - 0.05*n.z + 0.06*n.x)).to_html(false)
        var p := Vector3i((points[i] * 1000.0).round())
        var key := [p,color]
        if not cache.has(key):
            cache[key] = cache.size()
            vertices.append_array([p.x,p.y,p.z,color])
        indices.append(cache[key])
    var order = surface[Mesh.ARRAY_INDEX]
    if order != null:
        var indexed := []
        for i in order:
            indexed.append(indices[i])
        indices = indexed
    return {"v":vertices,"i":indices}


func _initialize() -> void:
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
    Atlas.select_size(64)
    var icon := Atlas.display_image().get_region(Atlas._region(Atlas.BROCACO_SEAL))
    var audio := {}
    for name in ["windup","impact","stun","down"]:
        var path := "user://bell_%d_%s.wav" % [OS.get_process_id(),name]
        if Cues.render("brocaco_"+str(name)).save_to_wav(path) != OK:
            quit(2)
            return
        audio[name] = Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(path))
        DirAccess.remove_absolute(path)
    var data := {"meshes":meshes, "audio":audio, "icon":"data:image/png;base64,"+Marshalls.raw_to_base64(icon.save_png_to_buffer()),
        "hp":Boss.MAX_HP, "armor":Boss.ARMORED_DAMAGE_SCALE, "speed":Boss.CHARGE_SPEED,
        "reach":Boss.DRILL_REACH, "width":Boss.CHARGE_HIT_HALF_WIDTH, "radius":Boss.BODY_RADIUS,
        "damage":Boss.CHARGE_DAMAGE, "windup":Boss.WINDUP_TIME, "charge":Boss.CHARGE_TIME,
        "stunned":Boss.STUN_TIME, "recover":Boss.RECOVER_TIME}
    var file := FileAccess.open("res://web/src/bell-models.json",FileAccess.WRITE)
    if file == null:
        quit(1)
        return
    file.store_line(JSON.stringify(data))
    file.close()
    print("Exportadas ",meshes.size()," peças e ícone ",icon.get_size())
    quit()
