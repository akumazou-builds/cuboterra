extends SceneTree

const Ids = preload("res://scripts/core/ids.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _press(action: StringName) -> void:
    var event := InputEventAction.new()
    event.action = action
    event.pressed = true
    root.push_input(event)
    var released := event.duplicate() as InputEventAction
    released.pressed = false
    root.push_input(released)


func _submit(game: Node, text: String) -> String:
    if not game.chat.visible:
        _press("command_chat")
    if not game.chat.visible:
        _check(false, "atalho abre chat")
        return ""
    game.chat.input.text = text
    game.chat.input.text_submitted.emit(game.chat.input.text)
    return game.chat._entries.back()


func _loaded() -> Node:
    var until := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.get("started") == true:
            return current_scene
        await process_frame
    return null


const Biomes = preload("res://scripts/systems/command_locate_biome.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")


func _id(id: int) -> String:
    for key: String in Biomes.CUBOTERRA:
        if int(Biomes.CUBOTERRA[key]) == id:
            return "cuboterra:" + key
    return ""


func _command(cell: Vector2i, key: String, filter: String = "") -> String:
    return "/fillbiome %d 0 %d %d 127 %d %s%s" % [cell.x, cell.y, cell.x, cell.y, key, " replace " + filter if not filter.is_empty() else ""]


func _mesh_uses_biome(chunk: RefCounted, id: int) -> bool:
    var expected := float(id) / 16.0
    for entry: Variant in chunk.section_nodes:
        if not is_instance_valid(entry) or not entry is MeshInstance3D or not is_instance_valid(entry.mesh):
            continue
        for i in entry.mesh.get_surface_count():
            var arrays: Array = entry.mesh.surface_get_arrays(i)
            var colors: Variant = arrays[Mesh.ARRAY_COLOR]
            if colors is PackedColorArray:
                for color: Color in colors:
                    if absf(color.a - expected) < 0.003:
                        return true
    return false


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA biome columns", 1557406479, Ids.MODE_CREATIVE, 0, 4)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _loaded()
    if game == null:
        quit(2)
        return
    var world: Node = game.world
    var start := Vector2i(floori(game.player.global_position.x), floori(game.player.global_position.z))
    var key := Vector2i(start.x >> 4, start.y >> 4)
    var chunk: RefCounted = world.chunks[key]
    var cell := start
    var find_tint := false
    for offset in 256:
        var x := (key.x << 4) + (offset & 15)
        var z := (key.y << 4) + (offset >> 4)
        var block: int = world.get_block(x, int(chunk.top_hard[offset]), z)
        if BlockDB.TINTED[block] == 1:
            cell = Vector2i(x, z)
            find_tint = true
            break
    _check(find_tint, "fixture contém terreno com cor nativa de bioma")
    if not find_tint:
        quit(1)
        return
    var before: int = world.get_biome(cell.x, cell.y)
    var target := Ids.BIOME_CHERRY
    if chunk.biomes.has(target):
        target = Ids.BIOME_LAVENDER
    _check(not chunk.biomes.has(target), "bioma de destino é novo neste chunk")
    var name := _id(target)
    _submit(game, "/gamemode survival")
    _check("Creative" in _submit(game, _command(cell, name)) and world.get_biome(cell.x, cell.y) == before,
        "somente Criativo pode editar bioma")
    _submit(game, "/gamemode creative")
    var revision: int = world.terrain_revision
    var block_snapshot: PackedByteArray = chunk.blocks.duplicate()
    var dirty_keys: Array = world.modified_chunk_keys()
    var partial := "/fillbiome %d 20 %d %d 30 %d %s" % [cell.x, cell.y, cell.x, cell.y, name]
    _check("full biome column" in _submit(game, partial) and world.get_biome(cell.x, cell.y) == before, "altura parcial não finge bioma 3D")
    _check("loaded columns" in _submit(game, _command(Vector2i(899000, 899000), name)), "não gera chunks distantes")
    _check("limit" in _submit(game, "/fillbiome ~ 0 ~ ~1000 127 ~ " + name), "limite antes de percorrer caixa")
    _check("0 columns" in _submit(game, _command(cell, name, name)), "filtro não altera coluna de outro bioma")
    _check("1 columns" in _submit(game, _command(cell, name, _id(before))) and world.get_biome(cell.x, cell.y) == target
        and chunk.biome_revision == 1, "chat altera bioma nativo e agenda nova malha")
    _check(not world.save_biome_columns().is_empty() and chunk.blocks == block_snapshot
        and world.modified_chunk_keys() == dirty_keys and world.terrain_revision == revision,
        "não troca blocos nem suja write de chunk")
    var until := Time.get_ticks_msec() + 10000
    var tint_seen := _mesh_uses_biome(chunk, target)
    while not tint_seen and Time.get_ticks_msec() < until:
        await process_frame
        tint_seen = _mesh_uses_biome(chunk, target)
    _check(tint_seen, "ArrayMesh exibida contém o tint novo de bioma")
    _check(game.save_game(), "salva overlay junto ao manifesto")
    manager.return_to_menu()
    await scene_changed
    if not manager.start_world(id):
        quit(2)
        return
    await scene_changed
    game = await _loaded()
    if game == null:
        quit(2)
        return
    world = game.world
    _check(world.get_biome(cell.x, cell.y) == target and world.save_biome_columns().size() == 1, "reabertura aplica o bioma antes de exibir")
    _submit(game, _command(cell, _id(before)))
    _check(world.get_biome(cell.x, cell.y) == before and world.save_biome_columns().is_empty(), "repor bioma natural remove o overlay")
    quit(int(failures != 0))
