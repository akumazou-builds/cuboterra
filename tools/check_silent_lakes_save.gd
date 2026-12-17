extends SceneTree
## Opção de geração por nascimento do mundo, sem migração nem mudança de formato.
const Saves = preload("res://scripts/core/save_manager.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Ids = preload("res://scripts/core/ids.gd")
const FLAG := "silent_lakes_layout"
const SEED := 1557406479
# Salão, Ferrugem, spawn e região (6,-1) sem opt-in (970b395/Godot 4.7.2).
const LEGACY_VOXELS := {
    Vector2i(0, 0): "91d06d76dcd2aaa56d820bae0bae1a7655b1e899b76a8f93653a8551c9b6a56f",
    Vector2i(-27, 26): "8267cbc2e6e50ba150963c7a2816fe4f7d17601e8476dfdca9d315d5052f20d0",
    Vector2i(-12, 36): "269c0f8e2b6a5ef37b5df6e8f5b4b6dd821c7227cc1f60eb9a5e5158d9f39522",
    Vector2i(51, -3): "134a78373c06ccfcd08468f6ac9a5abca588899578a7febdff53caaa5dd7ab57",
    Vector2i(51, -4): "59a3a2703fff74136b1384362cda715f0a126b94e987e69932422623f6f7a40d",
}

var passed := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> bool:
    print("PASS " if ok else "FAIL ", label)
    passed += int(ok)
    failures += int(not ok)
    return ok


func _flag(meta: Dictionary) -> bool:
    var value: Variant = meta.get(FLAG)
    return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value == 1


func _is_world(meta: Dictionary, version: int, layout: int, mode: int, fmt: int) -> bool:
    return (int(meta.get("version", 0)) == version and int(meta.get("cave_layout", 0)) == layout
        and int(meta.get("mode", -1)) == mode and Saves.chunk_format(meta) == fmt)


func _fixture_name(tag: String) -> String:
    return "qa_lagos_%s_%d" % [tag, OS.get_process_id()]


func _backup_roundtrip(saves, id: String, pristine: Dictionary) -> bool:
    var path: String = saves.world_path(id).path_join("world.json")
    var next := pristine.duplicate(true)
    next["play_time"] = 37.0
    if not saves.save_meta(id, next) or saves.load_meta(id) != next:
        return false
    var backup := FileAccess.get_file_as_bytes(path + ".bak")
    if backup.is_empty() or JSON.parse_string(backup.get_string_from_utf8()) != pristine:
        return false
    if DirAccess.remove_absolute(path) != OK or saves.load_meta(id) != pristine:
        return false
    return (saves.save_meta(id, pristine) and saves.load_meta(id) == pristine
        and FileAccess.get_file_as_bytes(path + ".bak") == backup)


func _check_new(saves, mode: int, biome_scale: float) -> void:
    var label: String = Ids.MODE_NAMES[mode]
    var id: String = saves.create_world(_fixture_name("novo"), SEED, mode, 0, 2, biome_scale)
    if not _check(not id.is_empty(), "cria no fluxo normal: " + label):
        return
    var meta: Dictionary = saves.load_meta(id)
    var raw := FileAccess.get_file_as_string(saves.world_path(id).path_join("world.json"))
    var serialized_integer := RegEx.create_from_string('"' + FLAG + '"\\s*:\\s*1(?=\\s*[,}])')
    _check(_flag(meta) and serialized_integer.search(raw) != null and float(meta.get("biome_scale", 0)) == biome_scale
        and _is_world(meta, 3, 2, mode, Storage.FORMAT_CBT1),
        "mundo %s nasce v3/CBT1/layout2 com opt-in numérico e escala preservada" % label)
    _check(_backup_roundtrip(saves, id, meta) and _flag(saves.load_meta(id)),
        "mundo %s preserva opt-in ao regravar, recarregar e recuperar backup" % label)
    saves.delete_world(id)


func _check_excluded(saves, trial: bool) -> void:
    var id: String = (saves.create_cbt2_trial_world(_fixture_name("trial"), SEED, Ids.MODE_SURVIVAL, 0, 2)
        if trial else saves.create_world(_fixture_name("HG"), SEED, Ids.MODE_HG, 0, 2))
    var label := "trial" if trial else "Hunger Games"
    if not _check(not id.is_empty(), "cria " + label):
        return
    var meta: Dictionary = saves.load_meta(id)
    var fmt := Storage.FORMAT_CBT2 if trial else Storage.FORMAT_CBT1
    var mode := Ids.MODE_SURVIVAL if trial else Ids.MODE_HG
    _check(not meta.has(FLAG) and _is_world(meta, 4 if trial else 3, 2, mode, fmt),
        label + " permanece sem opt-in e no seu formato original")
    if trial:
        var backup := FileAccess.get_file_as_string(saves.world_path(id).path_join("world.json.bak"))
        _check(JSON.parse_string(backup) == meta and bool(meta.get("cbt2_trial", false)),
            "backup inicial do CBT2 tem o mesmo handshake e nenhum campo de Lagos")
    _check(_backup_roundtrip(saves, id, meta) and not saves.load_meta(id).has(FLAG),
        label + " continua sem opt-in após regravar/recuperar")
    saves.delete_world(id)


func _sha(data: PackedByteArray) -> String:
    var hash := HashingContext.new()
    hash.start(HashingContext.HASH_SHA256)
    hash.update(data)
    return hash.finish().hex_encode()


func _check_legacy(saves, version: int, layout: int) -> void:
    # Manifesto anterior de verdade: não passa pela função que cria mundo novo.
    var name := _fixture_name("v%d" % version)
    var folder: String = saves.world_path(name)
    var old := {
        "version": version, "cave_layout": layout, "mode": Ids.MODE_SURVIVAL, "seed": SEED,
        "name": name, "play_time": 3.0, "biome_scale": 1.0, "biome_layout": 2, "render_distance": 2,
    }
    if not _check(DirAccess.make_dir_recursive_absolute(folder.path_join("chunks")) == OK
            and Storage.atomic_write_bytes(folder.path_join("world.json"), JSON.stringify(old).to_utf8_buffer()),
            "instala fixture v%d sem opt-in" % version):
        return
    var meta: Dictionary = saves.load_meta(name)
    _check(_is_world(meta, version, layout, Ids.MODE_SURVIVAL, Storage.FORMAT_CBT1) and not meta.has(FLAG),
        "abertura do mundo anterior v%d não migra nem opta pelo lago" % version)
    var generator := Terrain.new(int(meta.seed), float(meta.biome_scale), int(meta.biome_layout) < 2,
        int(meta.cave_layout))
    var unchanged := true
    var files := {}
    for key: Vector2i in LEGACY_VOXELS:
        var chunk := Chunk.new(key.x, key.y)
        generator.generate_chunk(chunk)
        unchanged = unchanged and _sha(chunk.blocks) == LEGACY_VOXELS[key]
        unchanged = Storage.write_chunk(folder, key.x, key.y, chunk.blocks) and unchanged
        files[key] = FileAccess.get_file_as_bytes(Storage.chunk_path(folder, key.x, key.y))
    _check(unchanged, "%d hashes pré-Lagos intactos no v%d, inclusive na região candidata" % [LEGACY_VOXELS.size(), version])
    _check(_backup_roundtrip(saves, name, meta) and not saves.load_meta(name).has(FLAG),
        "regravar/reabrir/recuperar v%d preserva ausência do campo" % version)
    var bytes_same := true
    for key: Vector2i in files:
        var bytes := FileAccess.get_file_as_bytes(Storage.chunk_path(folder, key.x, key.y))
        var read := Storage.read_checked(folder, key.x, key.y)
        bytes_same = (bytes_same and bytes == files[key] and bytes.size() >= 4
            and bytes.decode_u32(0) == Storage.MAGIC and read.error == OK and read.format == Storage.FORMAT_CBT1
            and _sha(read.blocks) == LEGACY_VOXELS[key])
    _check(bytes_same, "chunks CBT1 do v%d mantêm bytes e conteúdo após backup/regravação" % version)
    saves.delete_world(name)


func _generator_from_save(game, saves, id: String) -> RefCounted:
    if is_instance_valid(game.world):
        game.world.free()
    game.world_id = id
    game.meta = saves.load_meta(id)
    game.hunger_games = int(game.meta.get("mode", 0)) == Ids.MODE_HG
    game._build_world(Saves.chunk_format(game.meta))
    return game.world.generator


func _check_world_init(saves) -> void:
    var normal: String = saves.create_world(_fixture_name("gating"), SEED, Ids.MODE_SURVIVAL, 0, 2)
    var trial: String = saves.create_cbt2_trial_world(_fixture_name("gating_trial"), SEED, Ids.MODE_SURVIVAL, 0, 2)
    var hg: String = saves.create_world(_fixture_name("gating_HG"), SEED, Ids.MODE_HG, 0, 2)
    var ids := [normal, trial, hg]
    if not _check(not "" in ids, "cria os três mundos descartáveis para testar GameWorld"):
        for id: String in ids:
            if not id.is_empty():
                saves.delete_world(id)
        return
    # Monta o gerador pelo mesmo _build_world da cena, sem simular o resto.
    # Nós que normalmente seriam anexados no setup também são liberados aqui.
    var game = load("res://scripts/core/game_world.gd").new()
    game.petals.add_child(game.petals._wake)
    game.residents.add_child(game.residents._voice)
    game.add_child(game.petals)
    game.add_child(game.residents)

    var fresh := _generator_from_save(game, saves, normal)
    _check(fresh.get(FLAG) == 1, "GameWorld ativa layout de Lagos a partir do save recém-criado")
    var meta: Dictionary = saves.load_meta(normal)
    meta.erase(FLAG)
    if _check(saves.save_meta(normal, meta), "suprime a flag no descartável para simular manifesto anterior"):
        var legacy := _generator_from_save(game, saves, normal)
        var before := Chunk.new(51, -3)
        var after := Chunk.new(51, -3)
        legacy.generate_chunk(before)
        fresh.generate_chunk(after)
        _check(legacy.get(FLAG) == 0 and _sha(before.blocks) == LEGACY_VOXELS[Vector2i(51, -3)]
            and after.blocks != before.blocks, "mesma bacia e seed diferem só no gerador com opt-in")
    for invalid: Variant in [0, 1.5, 2, "1", true, false, [1], null]:
        meta[FLAG] = invalid
        _check(saves.save_meta(normal, meta) and _generator_from_save(game, saves, normal).get(FLAG) == 0,
            "GameWorld recusa valor não suportado %s" % var_to_str(invalid))
    meta[FLAG] = 1
    meta["cave_layout"] = 1
    _check(saves.save_meta(normal, meta) and _generator_from_save(game, saves, normal).get(FLAG) == 0,
        "flag numérica 1 injetada não ativa Lagos no layout1")
    for id: String in [trial, hg]:
        var injected: Dictionary = saves.load_meta(id)
        injected[FLAG] = 1
        _check(saves.save_meta(id, injected) and _generator_from_save(game, saves, id).get(FLAG) == 0,
            "flag 1 injetada não ativa Lagos em " + ("CBT2" if id == trial else "Hunger Games"))
    game.free()
    for id: String in ids:
        saves.delete_world(id)


func _run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        printerr("Use perfis XDG descartáveis em /tmp.")
        quit(1)
        return
    var saves := root.get_node("SaveManager")
    _check_new(saves, Ids.MODE_SURVIVAL, 1.0)
    _check_new(saves, Ids.MODE_CREATIVE, 2.0)
    _check_excluded(saves, false)
    _check_excluded(saves, true)
    _check_legacy(saves, 2, 1)
    _check_legacy(saves, 3, 2)
    _check_world_init(saves)
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("silent_lakes_save: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))
