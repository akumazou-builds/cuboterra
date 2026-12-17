extends "res://tools/check_brocaco.gd"
## Stress de edição/streaming na cena real, com posições injetadas.
## Caminhada pela galeria é verificada separadamente.
const REGION_FORGE := Vector2i(-1, 4)
const ENTRY_FORGE := Vector3(-85.5, 14.02, 560.5)

var layer: Node3D


func model_snapshot() -> Dictionary:
    var tags := {}
    for key: Vector2i in layer.views:
        var node: MeshInstance3D = layer.views[key]
        var arrays := node.mesh.surface_get_arrays(0)
        tags[key] = [hash(arrays[Mesh.ARRAY_VERTEX]), hash(arrays[Mesh.ARRAY_COLOR]),
            hash(arrays[Mesh.ARRAY_NORMAL]), hash(arrays[Mesh.ARRAY_INDEX])]
    return tags


func has_support(point: Vector3i) -> bool:
    for key: Vector2i in layer.sites_by_chunk:
        for entry: Dictionary in layer.sites_by_chunk[key]:
            if entry.support_cell == point:
                return true
    return false


func wait_for_views() -> bool:
    for i in 260:
        if not layer.views.is_empty():
            return true
        await physics_frame
    return false


func finish_forge() -> void:
    if current_scene != null:
        current_scene.queue_free()
    await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    print("Fornalhas ciclo: %d falhas" % failures)
    quit(int(failures != 0))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        verify(false, "use diretórios XDG descartáveis em /tmp")
        quit(1)
        return
    var save = root.get_node("SaveManager")
    id = save.create_world("Ciclo Fornalhas QA", SEED, Ids.MODE_SURVIVAL, 0, 5)
    var meta: Dictionary = save.load_meta(id)
    meta["player"] = {"pos":[ENTRY_FORGE.x, ENTRY_FORGE.y, ENTRY_FORGE.z], "flying":false}
    if not save.save_meta(id, meta) or not await open_world():
        verify(false, "mundo descartável abriu")
        await finish_forge()
        return
    layer = game.root_grotto
    if (not await wait_for_views() or layer.theme != &"furnace"
            or layer.region != REGION_FORGE or layer.local_name() != "Fornalhas da Terra"):
        verify(false, "cena real encontra as Fornalhas na posição de referência")
        await finish_forge()
        return
    verify(true, "cena real encontra as Fornalhas na posição de referência")
    var original := model_snapshot()
    var key: Vector2i = layer.sites_by_chunk.keys().front()
    var support: Vector3i = layer.sites_by_chunk[key][0].support_cell
    var id_before: int = game.world.get_block(support.x, support.y, support.z)
    var other_views := original.duplicate()
    other_views.erase(key)
    verify(has_support(support) and game.world.set_block(support.x, support.y, support.z, Ids.AIR),
        "remove uma base natural pelo fluxo real de edição")
    await ticks(2)
    var reduced := model_snapshot()
    var unaffected := reduced.duplicate()
    unaffected.erase(key)
    verify(not has_support(support) and unaffected == other_views and reduced != original,
        "retira somente a chaminé editada, sem mudar os outros lotes")
    game.player.frozen = true
    game.player.teleport(ENTRY_FORGE + Vector3.UP * 64.0)
    await ticks(12)
    verify(layer.views.is_empty() and layer.sites_by_chunk.is_empty(), "sair libera todos os lotes do salão")
    game.player.teleport(ENTRY_FORGE)
    game.player.frozen = false
    verify(await wait_for_views() and not has_support(support) and model_snapshot() == reduced,
        "reentrar não migra a chaminé para uma pedra inferior")
    verify(game.world.set_block(support.x, support.y, support.z, id_before), "repõe o mesmo bloco natural")
    await ticks(2)
    verify(model_snapshot() == original and has_support(support), "restaura apenas o sítio previsto sem duplicar geometria")
    verify(not is_instance_valid(game.mobs.encounter_actor) and not game.player.in_water,
        "o salão não instala chefe ou fluido")
    await finish_forge()
