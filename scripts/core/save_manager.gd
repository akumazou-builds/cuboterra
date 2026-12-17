extends Node
## Gerenciamento de mundos salvos em user://worlds/<id>/ (autoload "SaveManager").
## Cada mundo: world.json (+ .bak), chunks/*.chk e entities.json. Gravações atômicas.

const Storage = preload("res://scripts/voxel/chunk_storage.gd")

const WORLDS_DIR := "user://worlds"
const SAVE_VERSION := 2 # Metadados novos com encontro; chunks continuam CBT1.


func _ready() -> void:
    ensure_dirs()


func ensure_dirs() -> void:
    if not DirAccess.dir_exists_absolute(WORLDS_DIR):
        DirAccess.make_dir_recursive_absolute(WORLDS_DIR)


func world_path(id: String) -> String:
    return "%s/%s" % [WORLDS_DIR, id]


## Lista os mundos (mais recente primeiro). Mundos ilegíveis voltam com a chave "error".
func list_worlds() -> Array:
    ensure_dirs()
    var out: Array = []
    for d in DirAccess.get_directories_at(WORLDS_DIR):
        var meta: Dictionary = load_meta(d)
        if meta.is_empty():
            out.append({"id": d, "name": d, "error": "Arquivo de mundo inválido ou de versão incompatível.", "last_played": 0})
        else:
            meta["id"] = d
            out.append(meta)
    out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("last_played", 0)) > float(b.get("last_played", 0)))
    return out


func now_unix() -> int:
    return int(Time.get_unix_time_from_system())


func create_world(world_name: String, seed_value: int, mode: int, difficulty: int, render_distance: int, biome_scale: float = 1.0) -> String:
    ensure_dirs()
    var safe: String = world_name.strip_edges().validate_filename()
    if safe == "":
        safe = "mundo"
    var id: String = "%s_%d" % [safe.substr(0, 24), now_unix()]
    while DirAccess.dir_exists_absolute(world_path(id)):
        id += "x"
    DirAccess.make_dir_recursive_absolute(world_path(id) + "/chunks")
    var now: int = now_unix()
    var meta: Dictionary = {
        "version": SAVE_VERSION, "name": world_name.strip_edges(), "seed": seed_value, "mode": mode,
        "difficulty": difficulty, "difficulty_v2": true, "render_distance": render_distance, "biome_scale": clampf(biome_scale,1.0,2.0), "cave_layout": 1, "brocaco_layout": 1, "biome_layout": 2, "created": now, "last_played": now,
        "play_time": 0.0, "time_of_day": 0.3, "day": 1,
    }
    if not save_meta(id, meta):
        return ""
    return id


## Lê world.json (ou o backup). Retorna {} se inválido / versão incompatível.
func load_meta(id: String) -> Dictionary:
    for fname in ["world.json", "world.json.bak"]:
        var path: String = world_path(id) + "/" + fname
        if not FileAccess.file_exists(path):
            continue
        var f := FileAccess.open(path, FileAccess.READ)
        if f == null:
            continue
        var txt: String = f.get_as_text()
        f.close()
        var data = JSON.parse_string(txt)
        if typeof(data) != TYPE_DICTIONARY:
            push_warning("Mundo %s: %s inválido." % [id, fname])
            continue
        if not data.has("seed") or int(data.get("version", 0)) > SAVE_VERSION or int(data.get("version", 0)) < 1:
            push_warning("Mundo %s: versão de arquivo incompatível." % id)
            continue
        return data
    return {}


func save_meta(id: String, meta: Dictionary) -> bool:
    var path: String = world_path(id) + "/world.json"
    if FileAccess.file_exists(path):
        DirAccess.copy_absolute(path, path + ".bak")
    return Storage.atomic_write_bytes(path, JSON.stringify(meta, "  ").to_utf8_buffer())


func rename_world(id: String, new_name: String) -> bool:
    var meta: Dictionary = load_meta(id)
    if meta.is_empty() or new_name.strip_edges() == "":
        return false
    meta["name"] = new_name.strip_edges()
    return save_meta(id, meta)


func delete_world(id: String) -> void:
    _remove_dir(world_path(id))


func _remove_dir(path: String) -> void:
    if not DirAccess.dir_exists_absolute(path):
        return
    for f in DirAccess.get_files_at(path):
        DirAccess.remove_absolute(path + "/" + f)
    for d in DirAccess.get_directories_at(path):
        _remove_dir(path + "/" + d)
    DirAccess.remove_absolute(path)


func load_entities(id: String) -> Dictionary:
    var path: String = world_path(id) + "/entities.json"
    if not FileAccess.file_exists(path):
        return {}
    var f := FileAccess.open(path, FileAccess.READ)
    if f == null:
        return {}
    var data = JSON.parse_string(f.get_as_text())
    f.close()
    if typeof(data) == TYPE_DICTIONARY:
        return data
    push_warning("entities.json inválido em %s (ignorado)." % id)
    return {}


func save_entities(id: String, ents: Dictionary) -> bool:
    return Storage.atomic_write_bytes(world_path(id) + "/entities.json", JSON.stringify(ents).to_utf8_buffer())


func world_size_bytes(id: String) -> int:
    var total: int = 0
    var base: String = world_path(id)
    for f in DirAccess.get_files_at(base):
        var fa := FileAccess.open(base + "/" + f, FileAccess.READ)
        if fa != null:
            total += fa.get_length()
            fa.close()
    for f2 in DirAccess.get_files_at(base + "/chunks"):
        var fb := FileAccess.open(base + "/chunks/" + f2, FileAccess.READ)
        if fb != null:
            total += fb.get_length()
            fb.close()
    return total
