extends "res://tools/check_cbt2_worker.gd"
## Fila real de geração: flag na SceneTree não basta se não chegar ao worker.
const LakeGen = preload("res://scripts/voxel/terrain_generator.gd")
const LAKE_KEYS := [Vector2i(51, -3), Vector2i(51, -4)]
const CENTER_WATER := Vector3i(824, 7, -46)


func _lake_world(layout: int, format_number: int):
    var world = load("res://scripts/voxel/voxel_world.gd").new()
    world.setup(SEED, world_dir, 2, false, 1.0, false, 2, format_number, layout)
    world._last_focus_chunk = LAKE_KEYS[0]
    return world


func _liquid_at(world, pos: Vector3i) -> bool:
    return world.get_block(pos.x, pos.y, pos.z) == Ids.WATER


func _run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/"):
        _check(false, "use diretórios XDG descartáveis em /tmp")
        quit(1)
        return
    var active = _lake_world(1, 1)
    var legacy = _lake_world(0, 1)
    var trial = _lake_world(1, 2)
    var selected := LakeGen.new(SEED, 1.0, false, 2, 1)
    var original := LakeGen.new(SEED, 1.0, false, 2)
    var water_total := 0
    for key: Vector2i in LAKE_KEYS:
        var wet = await _load_worker(active, key)
        var dry = await _load_worker(legacy, key)
        var cbt2 = await _load_worker(trial, key)
        if wet == null or dry == null or cbt2 == null:
            _check(false, "workers não concluíram %s" % str(key))
            await _finish([active, legacy, trial])
            return
        var expected_wet := Chunk.new(key.x, key.y)
        var expected_dry := Chunk.new(key.x, key.y)
        selected.generate_chunk(expected_wet)
        original.generate_chunk(expected_dry)
        _check(wet.blocks == expected_wet.blocks and wet.biomes == expected_wet.biomes,
            "flag viaja pela fila e gera a bacia real em %s" % str(key))
        _check(dry.blocks == expected_dry.blocks and cbt2.blocks == expected_dry.blocks
            and dry.biomes == expected_dry.biomes and cbt2.biomes == expected_dry.biomes,
            "legado e trial não recebem a bacia em %s" % str(key))
        for id_number: int in range(Chunk.VOLUME):
            water_total += int(wet.blocks[id_number] == Ids.WATER and dry.blocks[id_number] != Ids.WATER)
    _check(water_total == 62 and _liquid_at(active, CENTER_WATER)
        and _liquid_at(active, CENTER_WATER - Vector3i.UP) and not _liquid_at(legacy, CENTER_WATER)
        and not _liquid_at(trial, CENTER_WATER), "62 águas-fonte nas duas alturas, apenas no mundo novo CBT1")
    var saved_voxel := Vector3i(823, 8, -41)
    _check(active.set_block(saved_voxel.x, saved_voxel.y, saved_voxel.z, Ids.BRICKS)
        and active.save_modified_chunks() == 1 and _read(LAKE_KEYS[0]).format == 1,
        "edição junto ao lago continua gravada em CBT1")
    active._unload_chunk(LAKE_KEYS[0])
    var reopened = await _load_worker(active, LAKE_KEYS[0])
    _check(reopened != null and _liquid_at(active, CENTER_WATER)
        and active.get_block(saved_voxel.x, saved_voxel.y, saved_voxel.z) == Ids.BRICKS,
        "worker recarrega a edição e a água salva sem regenerar o chunk")
    await _finish([active, legacy, trial])


func _finish(worlds: Array) -> void:
    for world in worlds:
        world.free()
    await process_frame
    print("Worker Lagos do Silêncio: %d verificações, %d falhas" % [count, failed])
    quit(int(failed != 0))
