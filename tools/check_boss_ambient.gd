extends SceneTree
## Ambiente usado pelos materiais 3D nativos (independente do shader voxel).
const SkyCycle = preload("res://scripts/systems/day_night_cycle.gd")
const Models := [
    preload("res://scripts/entities/brocaco_visual.gd"),
    preload("res://scripts/entities/dona_brota_visual.gd"),
    preload("res://scripts/entities/vitral_visual.gd"),
    preload("res://scripts/entities/barao_visual.gd"),
    preload("res://scripts/entities/ferrum_visual.gd"),
    preload("res://scripts/entities/ardelume_visual.gd"),
    preload("res://scripts/entities/odran_visual.gd"),
]
var passed := 0
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    passed += int(ok)
    failed += int(not ok)


func _has_lit_color_model(node: Node) -> bool:
    if node is MeshInstance3D and node.mesh != null:
        for surface in range(node.mesh.get_surface_count()):
            var mat: Material = node.get_active_material(surface)
            if mat is StandardMaterial3D and mat.vertex_color_use_as_albedo and mat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
                var colors: PackedColorArray = node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]
                if colors.size() > 0 and colors[0].get_luminance() > 0.0:
                    return true
    for child: Node in node.get_children():
        if _has_lit_color_model(child):
            return true
    return false


func _run() -> void:
    var env := Environment.new()
    var sky := SkyCycle.new()
    root.add_child(sky)
    sky.setup(null, null, env)
    sky.running = false
    sky.time_of_day = .50
    sky.update_sky(0.0)
    var day := env.ambient_light_energy
    _check(env.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR and env.ambient_light_sky_contribution == 0.0,
        "materiais nativos usam preenchimento ambiente explícito")
    _check(env.ambient_light_color.get_luminance() > .65 and day >= .75,
        "modelo sombreado recebe luz ao meio-dia")
    for script: GDScript in Models:
        var model: Node3D = script.new()
        root.add_child(model)
        _check(_has_lit_color_model(model) and env.ambient_light_color.get_luminance() * day > .45,
            script.resource_path.get_file() + " recebe preenchimento sem trocar o material da malha")
        model.free()
    sky.time_of_day = 0.0
    sky.update_sky(0.0)
    var night := env.ambient_light_energy
    _check(night >= .29 and night < day and env.ambient_light_color.get_luminance() > .50
        and env.ambient_light_color.b > env.ambient_light_color.r, "noite mantém a silhueta legível e fria")
    sky.cloud_cover = 1.0
    sky.update_sky(0.0)
    _check(env.ambient_light_energy < night and env.ambient_light_energy >= .29, "nublado suaviza a luz sem zerar")
    sky.underwater = true
    sky.lightning = .8
    sky.update_sky(0.0)
    _check(env.ambient_light_energy > night and env.ambient_light_color.b > env.ambient_light_color.r,
        "relâmpago também ilumina modelos nativos, mergulho preserva matiz fria")
    print("LUZ DOS CHEFES: %d/%d" % [passed, passed + failed])
    quit(int(failed != 0))
