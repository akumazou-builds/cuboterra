extends SceneTree
## Comparação real em disco entre a revisão anterior e a cena com Jardins de Lumélia.
## Copie este mesmo script nos dois checkouts. Compartilhe um único perfil /tmp:
##   p=$(mktemp -d /tmp/p5-lumelia-save.XXXXXX); mkdir "$p/data" "$p/config"
##   export XDG_DATA_HOME="$p/data" XDG_CONFIG_HOME="$p/config"
##   godot --headless --path BASE --script res://tools/check_lumelia_save.gd -- --prime-baseline
##   godot --headless --path CANDIDATO --script res://tools/check_lumelia_save.gd
##   godot --headless --path BASE --script res://tools/check_lumelia_save.gd -- --verify-previous-reader
## O manifesto de prova fora dos mundos nunca é lido pelo jogo. Remova o perfil ao terminar.
const Ids = preload("res://scripts/core/ids.gd")
const Saves = preload("res://scripts/core/save_manager.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const SEED := 1557406479
const FEET := Vector3(-469.5, 9.001, 323.5)
const PROOF := "user://qa_lumelia_baseline.json"
const THEME := &"lumelia"
const CASES := ["normal", "pre_lakes", "trial"]

var saves: Node
var flow: Node
var game
var passed := 0
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func check(ok: bool, title: String) -> bool:
    print("PASS " if ok else "FAIL ", title)
    passed += int(ok)
    failed += int(not ok)
    return ok


func _hash(data: PackedByteArray) -> String:
    var h := HashingContext.new()
    h.start(HashingContext.HASH_SHA256)
    h.update(data)
    return h.finish().hex_encode()


func _json(path: String) -> Dictionary:
    if not FileAccess.file_exists(path):
        return {}
    var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
    return value if value is Dictionary else {}


func _registry_hash() -> String:
    # Todos os IDs e registros de blocos/itens, não apenas os da área amostrada.
    var ids_script: Script = load("res://scripts/core/ids.gd")
    return _hash(JSON.stringify([ids_script.get_script_constant_map(), Blocks.DEFS, Items.ITEMS], "", true, true).to_utf8_buffer())


func _cells() -> Array[Vector2i]:
    var center := Vector2i(floori(FEET.x / 16.0), floori(FEET.z / 16.0))
    var keys: Array[Vector2i] = []
    for dx in range(-1, 2):
        for dz in range(-1, 2):
            keys.append(center + Vector2i(dx, dz))
    return keys


func _terrain_hashes(lake_layout: int, path := "", format := Storage.FORMAT_CBT1) -> Dictionary:
    var hashes := {}
    var generator := Terrain.new(SEED, 1.0, false, 2, lake_layout)
    for key: Vector2i in _cells():
        var chunk := Chunk.new(key.x, key.y)
        generator.generate_chunk(chunk)
        hashes[str(key)] = _hash(chunk.blocks)
        if not path.is_empty() and not Storage.write_chunk(path, key.x, key.y, chunk.blocks, format):
            return {}
    return hashes


func _disk(path: String, format: int) -> Dictionary:
    var hashes := {}
    for key: Vector2i in _cells():
        var read := Storage.read_checked(path, key.x, key.y, format == Storage.FORMAT_CBT2)
        if read.error != OK or read.format != format or read.blocks.size() != Storage.VOLUME:
            return {}
        hashes[str(key)] = {
            "file": FileAccess.get_sha256(Storage.chunk_path(path, key.x, key.y)),
            "blocks": _hash(read.blocks),
        }
    return hashes


func _files(path: String) -> Dictionary:
    var root_files: PackedStringArray = DirAccess.get_files_at(path)
    var root_dirs: PackedStringArray = DirAccess.get_directories_at(path)
    var files := {}
    # Inclui os chunks que a simulação anterior gravou em torno da amostra.
    for name: String in DirAccess.get_files_at(path.path_join("chunks")):
        files[name] = FileAccess.get_sha256(path.path_join("chunks").path_join(name))
    return {"files": Array(root_files), "dirs": Array(root_dirs), "chunks": files}


func _live_blocks() -> Dictionary:
    var hashes := {}
    for key: Vector2i in _cells():
        var chunk = game.world.chunks.get(key)
        if chunk == null or chunk.state != 1 or chunk.modified:
            return {}
        hashes[str(key)] = _hash(chunk.blocks)
    return hashes


func _maps_match(live: Dictionary, disk: Dictionary) -> bool:
    if live.size() != _cells().size() or live.size() != disk.size():
        return false
    for key: String in live:
        if not disk.has(key) or live[key] != disk[key]["blocks"]:
            return false
    return true


func _stable_metadata(meta: Dictionary) -> Dictionary:
    # Somente campos naturalmente voláteis. Chaves novas em qualquer nível falham.
    var copy := meta.duplicate(true)
    for field: String in ["time_of_day", "last_played", "play_time", "weather", "day"]:
        if copy.has(field):
            copy[field] = "<campo existente variável>"
    if copy.get("player") is Dictionary:
        for field: String in ["pos", "health", "hunger", "air"]:
            if copy.player.has(field):
                copy.player[field] = "<campo existente variável>"
    return copy


func _protocol(meta: Dictionary, kind: String) -> bool:
    var trial := kind == "trial"
    if int(meta.get("seed", 0)) != SEED or int(meta.get("cave_layout", 0)) != 2 \
            or int(meta.get("mode", -1)) != Ids.MODE_SURVIVAL:
        return false
    if trial:
        return int(meta.get("version", 0)) == 4 and Saves.chunk_format(meta) == Storage.FORMAT_CBT2 \
            and meta.get("cbt2_trial") == true and not meta.has("silent_lakes_layout")
    return int(meta.get("version", 0)) == 3 and Saves.chunk_format(meta) == Storage.FORMAT_CBT1 \
        and not meta.has("chunk_format") and not meta.has("cbt2_trial") \
        and (meta.get("silent_lakes_layout") == 1 if kind == "normal" else not meta.has("silent_lakes_layout"))


func _negotiate(id: String, kind: String) -> bool:
    var base: String = saves.world_path(id)
    var trial := kind == "trial"
    return not base.is_empty() and base.begins_with((Saves.TRIALS_DIR if trial else Saves.WORLDS_DIR) + "/") \
        and _protocol(_json(base.path_join("world.json")), kind) \
        and _protocol(_json(base.path_join("world.json.bak")), kind) \
        and not _protocol(_json(base.path_join("world.json")), "normal" if trial else "trial")


func _create(kind: String) -> String:
    var label := "qa_lumelia_%s_%d" % [kind, OS.get_process_id()]
    var id: String
    if kind == "trial":
        id = saves.create_cbt2_trial_world(label, SEED, Ids.MODE_SURVIVAL, 0, 2)
    else:
        id = saves.create_world(label, SEED, Ids.MODE_SURVIVAL, 0, 2)
    if id.is_empty():
        return ""
    var meta: Dictionary = saves.load_meta(id)
    if kind == "pre_lakes":
        # Reconstitui o manifesto v3/layout2 anterior aos Lagos, sem dados de jogador real.
        meta.erase("silent_lakes_layout")
    meta["player"] = {"pos": [FEET.x, FEET.y, FEET.z], "flying": false}
    return id if saves.save_meta(id, meta) else ""


func _switch_to(id: String) -> bool:
    if is_instance_valid(game) and current_scene == game:
        flow.return_to_menu()
        await scene_changed
    if not flow.start_world(id):
        return false
    await scene_changed
    game = current_scene
    for _frame in 1800:
        if game.started:
            return true
        await physics_frame
    return false


func _sites() -> Dictionary:
    var sites := {}
    var cave: Node3D = game.root_grotto
    if cave == null or cave.theme != THEME or cave.local_name() != "Jardins de Lumélia":
        return sites
    for key: Vector2i in cave.views:
        var view: MeshInstance3D = cave.views[key]
        if not is_instance_valid(view) or not view.visible or view.mesh == null or view.mesh.get_surface_count() == 0:
            continue
        var origin := Vector3i(key.x << 4, 0, key.y << 4)
        for site: Dictionary in cave.sites_by_chunk.get(key, []):
            var cell := origin + Vector3i(site.cell)
            var support: Vector3i = site.support_cell
            if game.world.get_block(cell.x, cell.y, cell.z) != Ids.AIR or game.world.is_solid(cell.x, cell.y, cell.z) \
                    or not game.world.is_solid(support.x, support.y, support.z):
                return {}
            sites[str(cell)] = [support, site.get("variant", 0), site.support, site.get("kind", 0)]
    return sites


func _steady(expect_visual: bool) -> Dictionary:
    # Cascalho e água preexistentes assentam pela simulação normal do leitor original.
    # Não injeta muro artificial, água, gravidade nem material na área amostrada.
    var cave: Node3D = game.root_grotto
    var previous := {}
    var frames := 0
    for _frame in 1200:
        var current := _sites() if expect_visual else {}
        if _all_loaded() and (not current.is_empty() if expect_visual else cave != null and cave.theme != THEME) \
                and game.world._resume_jobs.is_empty() and game.world._water_pending.is_empty() \
                and game.world._falling_blocks.is_empty() and current == previous:
            frames += 1
            if frames >= 30:
                return {"sites": current}
        else:
            frames = 0
        previous = current
        await physics_frame
    return {}


func _all_loaded() -> bool:
    for key: Vector2i in _cells():
        var chunk = game.world.chunks.get(key)
        if chunk == null or chunk.state != 1:
            return false
    return true


func _prime() -> void:
    var reference := {"seed": SEED, "registry": _registry_hash(), "worlds": {}}
    for kind: String in CASES:
        var id := _create(kind)
        if not check(not id.is_empty(), "%s: cria manifesto descartável" % kind):
            return
        var path: String = saves.world_path(id)
        var created_fields := _world_static_metadata(saves.load_meta(id))
        var format := Storage.FORMAT_CBT2 if kind == "trial" else Storage.FORMAT_CBT1
        var lake := int(kind == "normal")
        var raw := _terrain_hashes(lake, path, format)
        if not check(raw.size() == _cells().size() and await _switch_to(id), "%s: cena anterior lê nove chunks naturais" % kind):
            return
        if not check(not (await _steady(false)).is_empty() and game.save_game() and game.save_game(),
                "%s: cena anterior não tem Lumélia e grava duas cópias do manifesto" % kind):
            return
        var disk := _disk(path, format)
        if not check(_negotiate(id, kind) and _maps_match(_live_blocks(), disk),
                "%s: mesmo protocolo em memória, disco e backup após assentar terreno natural" % kind):
            return
        reference.worlds[kind] = {"id": id, "raw": raw, "disk": disk,
            "created": created_fields, "files": _files(path),
            "meta": _stable_metadata(saves.load_meta(id)), "entities": saves.load_entities(id)}
    check(Storage.atomic_write_bytes(PROOF, JSON.stringify(reference, "  ", true, true).to_utf8_buffer()),
        "emite prova de referência exclusivamente no perfil descartável")


func _check_save(id: String, kind: String, old: Dictionary, path: String, format: int) -> bool:
    return _negotiate(id, kind) and _disk(path, format) == old.disk and _files(path) == old.files \
        and _maps_match(_live_blocks(), old.disk) and _stable_metadata(saves.load_meta(id)) == old.meta \
        and _stable_metadata(_json(path.path_join("world.json.bak"))) == old.meta \
        and saves.load_entities(id) == old.entities and game.player.global_position.distance_to(FEET) < 2.0


func _world_static_metadata(meta: Dictionary) -> Dictionary:
    var copy := _stable_metadata(meta)
    for field: String in ["name", "created", "player"]:
        copy.erase(field)
    return copy


func _check_new_normal(old: Dictionary) -> void:
    var label := "qa_lumelia_fresh_%d" % OS.get_process_id()
    var id: String = saves.create_world(label, SEED, Ids.MODE_SURVIVAL, 0, 2)
    if not check(not id.is_empty(), "criação do candidato não exige migração nem opção nova"):
        return
    var path: String = saves.world_path(id)
    var meta: Dictionary = saves.load_meta(id)
    check(_protocol(meta, "normal") and _world_static_metadata(meta) == old.created
            and DirAccess.get_files_at(path.path_join("chunks")).is_empty(),
            "criação do candidato continua layout2, CBT1/v3, com Lagos e sem flag ou arquivo de Lumélia")
    saves.delete_world(id)


func _compare(previous_reader: bool) -> void:
    var reference := _json(PROOF)
    if not check(reference.get("seed") == SEED and reference.get("registry") == _registry_hash()
            and reference.get("worlds") is Dictionary and reference.worlds.size() == CASES.size(),
            "mesmos IDs, definições de blocos e catálogo de itens da revisão anterior"):
        return
    if not previous_reader:
        _check_new_normal(reference.worlds.get("normal", {}))
    for kind: String in CASES:
        var old: Dictionary = reference.worlds.get(kind, {})
        var id: String = old.get("id", "")
        var format := Storage.FORMAT_CBT2 if kind == "trial" else Storage.FORMAT_CBT1
        var trial := kind == "trial"
        var path: String = saves.world_path(id)
        var meta: Dictionary = saves.load_meta(id) if not id.is_empty() else {}
        if not check(meta.get("name", "").begins_with("qa_lumelia_" + kind + "_") and _negotiate(id, kind)
                and _disk(path, format) == old.disk and _files(path) == old.files
                and _terrain_hashes(int(kind == "normal")) == old.raw,
                "%s: nove chunks com os mesmos SHAs livres de edição e mesmo formato no disco" % kind):
            return
        var listed := false
        for row: Dictionary in saves.list_worlds():
            listed = listed or row.id == id
        if not check(listed != trial and await _switch_to(id), "%s: lista normal e abertura usam o namespace original" % kind):
            return
        var expect_visual := not previous_reader and not trial
        var scene := await _steady(expect_visual)
        if not check(not scene.is_empty(), "%s: %s" % [kind, ("%d apoios do jardim em ar sem colisão" % scene.get("sites", {}).size()
                if expect_visual else "jardim não é carregado")]):
            return
        if not check(game.save_game() and _check_save(id, kind, old, path, format),
                "%s: salvar sem edição preserva todos os .chk byte por byte, esquema/backup e entidades, sem arquivo novo" % kind):
            return
        if not previous_reader:
            if not check(await _switch_to(id), "%s: reabre em outra instância da cena" % kind):
                return
            var again := await _steady(expect_visual)
            if not check(again == scene and game.save_game() and _check_save(id, kind, old, path, format),
                    "%s: reabertura repete todos os pontos visuais e preserva disco/gerador" % kind):
                return


func _run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/p5-lumelia-save.") or not data.ends_with("/data") \
            or config != data.trim_suffix("/data") + "/config" or not user.begins_with(data + "/"):
        printerr("Use o perfil descartável /tmp/p5-lumelia-save.XXXXXX descrito no script.")
        quit(1)
        return
    saves = root.get_node("SaveManager")
    flow = root.get_node("Game")
    var args := OS.get_cmdline_user_args()
    if "--prime-baseline" in args:
        await _prime()
    else:
        await _compare("--verify-previous-reader" in args)
    if is_instance_valid(game) and current_scene == game:
        flow.return_to_menu()
        await scene_changed
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("lumelia_save: %d passaram, %d falharam" % [passed, failed])
    quit(int(failed != 0))
