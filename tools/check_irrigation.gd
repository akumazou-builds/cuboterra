extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Work = preload("res://scripts/systems/village_work.gd")
const Town = preload("res://scripts/voxel/villages.gd")
const Gen = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const SEED := 1557406479
const CROP := Vector3i(15, 112, -7)
var failures := 0
var checks := 0
var game
var irrig
var gardener = {"who": {"index": 1}, "work_queue": []}
var source := CROP + Vector3i(4, -1, 4)


func _initialize() -> void:
    _run.call_deferred()


func check(ok: bool, label: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func read(p: Vector3i) -> int:
    return game.world.get_block(p.x, p.y, p.z)


func put(p: Vector3i, id: int) -> bool:
    return game.world.set_block(p.x, p.y, p.z, id)


func _ready_world() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.started


func _wait_world() -> bool:
    await scene_changed
    var deadline := Time.get_ticks_msec() + 25000
    while not _ready_world() and Time.get_ticks_msec() < deadline:
        await process_frame
    return _ready_world()


func _scheduler() -> void:
    irrig = Work.new()
    irrig.game = game
    irrig.plots[1] = {"apiary": false, "entry": CROP, "tasks": [[CROP, CROP + Vector3i.LEFT]]}


func _static_generation() -> void:
    var new_gen := Gen.new(SEED, 1.0, false, 2, 1, 1, 1)
    var old_gen := Gen.new(SEED, 1.0, false, 2, 1, 1)
    var plan := Town.plan(new_gen, Vector2i.ZERO)
    var farm: Array
    for entry: Array in plan.plots.values():
        if plan.roles[entry[2]] == "Fazenda":
            farm = entry
            break
    if farm.is_empty():
        check(false, "semente contém fazenda")
        return
    var axis: Vector2i = farm[1]
    var side := Vector3i(axis.y, 0, -axis.x)
    for direction in [-3, 3]:
        var cell: Vector3i = farm[0] + side * direction + Vector3i.DOWN
        var key := Vector2i(cell.x >> 4, cell.z >> 4)
        var old := Chunk.new(key.x, key.y)
        var current := Chunk.new(key.x, key.y)
        old_gen.generate_chunk(old)
        new_gen.generate_chunk(current)
        var slot: int = (cell.x & 15) + ((cell.z & 15) << 4) + (cell.y << 8)
        check(current.blocks[slot] == Ids.WATER and current.blocks[slot - 256] == Ids.DIRT
            and current.blocks[slot + 256] == Ids.AIR, "fazenda nova tem fonte contida no lado %d" % direction)
        check(old.blocks[slot] == Ids.DIRT and old.blocks[slot + 256] == Ids.WHEAT,
            "geração anterior conserva plantio no lado %d" % direction)


func _run() -> void:
    var dir := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not dir.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(dir + "/"):
        quit(2)
        return
    _static_generation()
    var saves := root.get_node("SaveManager")
    var session := root.get_node("Game")
    var key: String = saves.create_world("QA irrigação", SEED, Ids.MODE_CREATIVE, 0, 3)
    check(saves.load_meta(key).get("farm_water_layout") == 1, "metadados novos habilitam irrigação da geração")
    if not session.start_world(key) or not await _wait_world():
        quit(2)
        return
    game = current_scene
    game.world.set_process(false)
    _scheduler()
    check(game.world.generator.farm_water_layout == 1 and game.world.is_simulation_active(CROP.x, CROP.z)
        and game.world.is_simulation_active(source.x, source.z), "mundo real e chunks dos dois lados prontos")
    check(put(CROP + Vector3i.DOWN, Ids.DIRT) and read(CROP) == Ids.AIR, "canteiro de teste")
    var crops: Dictionary = game.meta.get_or_add("village_crops", {})
    crops[str(CROP)] = game.play_time + 120.0
    check(put(source, Ids.WATER) and Work.has_irrigation(game.world, CROP), "fonte diagonal a 4 blocos através da borda do chunk")
    irrig.start(gardener)
    check(read(CROP) == Ids.AIR and crops.has(str(CROP)), "água não pula o tempo da safra")
    check(put(source, Ids.AIR), "fonte retirada")
    game.play_time += 121.0
    irrig.start(gardener)
    check(read(CROP) == Ids.AIR and crops.has(str(CROP)), "água removida impede safra e preserva o prazo")
    var outside := source + Vector3i.RIGHT
    check(put(outside, Ids.WATER), "instala fonte a cinco blocos")
    irrig.start(gardener)
    check(read(CROP) == Ids.AIR and crops.has(str(CROP)), "fonte a cinco blocos não irriga")
    check(put(outside, Ids.AIR), "retira fonte distante")
    var deep := source + Vector3i.DOWN
    check(put(deep, Ids.WATER) and not Work.has_irrigation(game.world, CROP), "água dois blocos abaixo do plantio não irriga")
    check(put(deep, Ids.AIR), "retira fonte embaixo do solo")
    check(game.save_game(), "grava mundo com plantio seco pendente")
    if not session.start_world(key) or not await _wait_world():
        quit(2)
        return
    game = current_scene
    game.world.set_process(false)
    _scheduler()
    crops = game.meta.get_or_add("village_crops", {})
    check(read(CROP) == Ids.AIR and crops.has(str(CROP)), "safra seca ainda pendente após reabrir")
    check(put(source + Vector3i.UP, Ids.WATER), "irrigação um bloco acima do solo")
    irrig.start(gardener)
    check(read(CROP) == Ids.WHEAT and not crops.has(str(CROP)) and gardener.work_queue.size() == 1, "água restaurada retoma safra e libera colheita")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.4).timeout
    print("IRRIGAÇÃO %d/%d" % [checks - failures, checks])
    quit(int(failures > 0))
