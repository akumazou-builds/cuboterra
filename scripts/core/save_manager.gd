extends Node
## Mundos normais em user://worlds; CBT2 experimental e LAN têm namespaces isolados.
## Cada mundo: world.json (+ .bak), chunks/*.chk e entities.json. Gravações atômicas.

const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Ids = preload("res://scripts/core/ids.gd")

const WORLDS_DIR := "user://worlds"
const TRIALS_DIR := "user://cbt2_trials"
const TRIAL_ID_PREFIX := ":cbt2:"
const LAN_DIR := "user://lan_sandboxes"
const LAN_ID_PREFIX := ":lan:"
const MAX_EXACT_JSON_SEED := 9007199254740991
const DEFAULT_SAVE_VERSION := 3 # Layout da entrada pela superfície, em CBT1.
const SAVE_VERSION := 4
const CBT2_TRIAL_SAVE_VERSION := 4
const FORMAT_CBT1 := 1
const FORMAT_CBT2 := 2


func _ready() -> void:
    ensure_dirs()


func ensure_dirs() -> void:
    if not DirAccess.dir_exists_absolute(WORLDS_DIR):
        DirAccess.make_dir_recursive_absolute(WORLDS_DIR)


func world_path(id: String) -> String:
    if id.begins_with(TRIAL_ID_PREFIX):
        var suffix := id.substr(TRIAL_ID_PREFIX.length())
        if not _valid_isolated_suffix(suffix):
            return ""
        return TRIALS_DIR.path_join(suffix)
    if id.begins_with(LAN_ID_PREFIX):
        return LAN_DIR.path_join(id.substr(LAN_ID_PREFIX.length())) if is_lan_id(id) else ""
    # Um ID comum é uma única pasta, nunca um caminho a outro namespace.
    if id.is_empty() or id in [".", ".."] or "/" in id or "\\" in id:
        return ""
    return "%s/%s" % [WORLDS_DIR, id]


static func is_lan_id(id: String) -> bool:
    return id.begins_with(LAN_ID_PREFIX) and _valid_isolated_suffix(id.substr(LAN_ID_PREFIX.length()))


static func _valid_isolated_suffix(suffix: String) -> bool:
    if suffix.length() < 7 or suffix.length() > 80:
        return false
    var parts := suffix.split("_")
    if parts.size() != 4:
        return false
    for part: String in parts:
        if part.is_empty():
            return false
        for i in part.length():
            var code := part.unicode_at(i)
            if code < 48 or code > 57:
                return false
    return true


## Lista os mundos (mais recente primeiro). Mundos ilegíveis voltam com a chave "error".
func list_worlds() -> Array:
    ensure_dirs()
    var out: Array = []
    for d in DirAccess.get_directories_at(WORLDS_DIR):
        if d.begins_with(LAN_ID_PREFIX):
            continue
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
    var meta := _new_world_meta(world_name, seed_value, mode, difficulty, render_distance, biome_scale)
    # Só a criação normal ativa a nova topologia. Trials e saves anteriores mantêm seu gerador.
    if meta["cave_layout"] == 2 and mode in [Ids.MODE_SURVIVAL, Ids.MODE_CREATIVE]:
        meta["silent_lakes_layout"] = 1
    if not save_meta(id, meta):
        return ""
    return id


## Única entrada para criar um trial. Não usa nem converte uma pasta de mundo normal.
## Publica a pasta nova só após gravar os dois metadados v4 em staging.
func create_cbt2_trial_world(world_name: String, seed_value: int, mode: int, difficulty: int,
        render_distance: int, biome_scale: float = 1.0) -> String:
    var meta := _new_world_meta(world_name, seed_value, mode, difficulty, render_distance, biome_scale)
    meta["version"] = CBT2_TRIAL_SAVE_VERSION
    meta["chunk_format"] = FORMAT_CBT2
    meta["cbt2_trial"] = true
    return _create_isolated_world(TRIALS_DIR, TRIAL_ID_PREFIX, meta)


## Cada processo gera seu próprio ID, usando só a semente negociada.
## O manifesto descreve o terreno inicial, nunca o jogador ou o progresso.
func create_lan_sandbox(seed_value: int) -> String:
    # A leitura de JSON usa números de ponto flutuante. Não arredonde sementes.
    if seed_value < -MAX_EXACT_JSON_SEED or seed_value > MAX_EXACT_JSON_SEED:
        return ""
    var meta := _new_world_meta("Sessão LAN", seed_value, Ids.MODE_CREATIVE, 0, 4, 1.0)
    meta["silent_lakes_layout"] = 1
    meta["lan_sandbox"] = true
    return _create_isolated_world(LAN_DIR, LAN_ID_PREFIX, meta)


func _create_isolated_world(directory: String, prefix: String, meta: Dictionary) -> String:
    if not DirAccess.dir_exists_absolute(directory) and DirAccess.make_dir_recursive_absolute(directory) != OK:
        return ""
    var bytes := JSON.stringify(meta, "  ").to_utf8_buffer()
    var now := now_unix()
    var ticks := Time.get_ticks_usec()
    for attempt in range(32):
        var suffix := "%d_%d_%d_%d" % [now, OS.get_process_id(), ticks, attempt]
        var id := prefix + suffix
        var dest := world_path(id)
        if dest.is_empty() or DirAccess.dir_exists_absolute(dest) or FileAccess.file_exists(dest):
            continue
        var staging := directory.path_join(".pending_" + suffix)
        if DirAccess.make_dir_absolute(staging) != OK:
            continue
        if (DirAccess.make_dir_absolute(staging.path_join("chunks")) == OK
                and Storage.atomic_write_bytes(staging.path_join("world.json.bak"), bytes)
                and Storage.atomic_write_bytes(staging.path_join("world.json"), bytes)
                and DirAccess.rename_absolute(staging, dest) == OK):
            return id
        _remove_dir(staging)
        return ""
    return ""


func _new_world_meta(world_name: String, seed_value: int, mode: int, difficulty: int,
        render_distance: int, biome_scale: float) -> Dictionary:
    var now := now_unix()
    return {
        "version": DEFAULT_SAVE_VERSION, "name": world_name.strip_edges(), "seed": seed_value, "mode": mode,
        "difficulty": difficulty, "difficulty_v2": true, "render_distance": render_distance,
        "biome_scale": clampf(biome_scale, 1.0, 2.0), "cave_layout": 2, "brocaco_layout": 1,
        "biome_layout": 2, "created": now, "last_played": now, "play_time": 0.0, "time_of_day": 0.3, "day": 1,
    }


## Lê world.json, recorrendo ao backup apenas em caso de ausência ou dano.
## Versões futuras, pedidos de formato incompatíveis e outro namespace encerram a leitura.
func load_meta(id: String) -> Dictionary:
    var base := world_path(id)
    if base.is_empty():
        return {}
    var expected := _format_for_id(id)
    for fname in ["world.json", "world.json.bak"]:
        var path := base.path_join(fname)
        if not FileAccess.file_exists(path):
            continue
        var data = _parse_meta(FileAccess.get_file_as_bytes(path))
        var format := _read_chunk_format(data)
        if format == expected and _matches_namespace(data, id):
            return data
        if format != 0 or _blocks_fallback(data):
            push_warning("Mundo %s: versão ou formato de arquivo incompatível." % id)
            return {}
        push_warning("Mundo %s: %s inválido." % [id, fname])
    return {}


func _parse_meta(bytes: PackedByteArray) -> Variant:
    return JSON.parse_string(bytes.get_string_from_utf8())


static func _declared_version(data: Dictionary) -> int:
    var version: Variant = data.get("version")
    if typeof(version) not in [TYPE_INT, TYPE_FLOAT]:
        return 0
    var numeric := float(version)
    if not is_finite(numeric) or numeric != floorf(numeric) or numeric < 1.0:
        return 0
    # Não converter um número futuro fora do intervalo antes de rejeitá-lo.
    return SAVE_VERSION + 1 if numeric > SAVE_VERSION else int(numeric)


static func _format_is(value: Variant, expected: int) -> bool:
    return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value == expected


static func _legacy_format(meta: Dictionary) -> bool:
    var trial: Variant = meta.get("cbt2_trial", false)
    return _format_is(meta.get("chunk_format", FORMAT_CBT1), FORMAT_CBT1) and typeof(trial) == TYPE_BOOL and not trial


## 0 para metadados inválidos/incompatíveis, 1 para CBT1, 2 apenas para o handshake v4.
static func chunk_format(meta: Dictionary) -> int:
    if not meta.has("seed"):
        return 0
    var version := _declared_version(meta)
    if version >= 1 and version <= DEFAULT_SAVE_VERSION and _legacy_format(meta):
        return FORMAT_CBT1
    if version == CBT2_TRIAL_SAVE_VERSION:
        var trial: Variant = meta.get("cbt2_trial")
        if typeof(trial) == TYPE_BOOL and trial and _format_is(meta.get("chunk_format"), FORMAT_CBT2):
            return FORMAT_CBT2
    return 0


func _read_chunk_format(data: Variant) -> int:
    return chunk_format(data) if data is Dictionary else 0


func _format_for_id(id: String) -> int:
    return FORMAT_CBT2 if id.begins_with(TRIAL_ID_PREFIX) else FORMAT_CBT1


func _matches_namespace(data: Variant, id: String) -> bool:
    if not data is Dictionary:
        return false
    if not is_lan_id(id):
        return not data.has("lan_sandbox")
    return _declared_version(data) == DEFAULT_SAVE_VERSION and typeof(data.get("lan_sandbox")) == TYPE_BOOL \
        and data["lan_sandbox"]


func _blocks_fallback(data: Variant) -> bool:
    # Um manifesto reconhecível de formato novo/inválido não equivale a JSON truncado.
    return data is Dictionary and (_declared_version(data) >= CBT2_TRIAL_SAVE_VERSION or not _legacy_format(data))


func save_meta(id: String, meta: Dictionary) -> bool:
    var base := world_path(id)
    var expected := _format_for_id(id)
    if base.is_empty() or is_lan_id(id) or chunk_format(meta) != expected or not _matches_namespace(meta, id):
        return false
    var path := base.path_join("world.json")
    var supported_primary := false
    var supported_backup := false
    if FileAccess.file_exists(path):
        var previous := FileAccess.get_file_as_bytes(path)
        if previous.is_empty() and FileAccess.get_open_error() != OK:
            return false
        var data = _parse_meta(previous)
        var format := _read_chunk_format(data)
        supported_primary = format == expected and _matches_namespace(data, id)
        if not supported_primary and (format != 0 or _blocks_fallback(data)):
            return false
        # Não sacrifique o último backup válido se o primário estiver corrompido.
        if supported_primary and not Storage.atomic_write_bytes(path + ".bak", previous):
            return false
    if not supported_primary and FileAccess.file_exists(path + ".bak"):
        var backup := FileAccess.get_file_as_bytes(path + ".bak")
        if backup.is_empty() and FileAccess.get_open_error() != OK:
            return false
        var data = _parse_meta(backup)
        var format := _read_chunk_format(data)
        supported_backup = format == expected and _matches_namespace(data, id)
        if not supported_backup and (format != 0 or _blocks_fallback(data)):
            return false
    # Trials só podem nascer pela criação explícita, com primário e backup.
    if expected == FORMAT_CBT2 and not supported_primary and not supported_backup:
        return false
    return Storage.atomic_write_bytes(path, JSON.stringify(meta, "  ").to_utf8_buffer())


func rename_world(id: String, new_name: String) -> bool:
    if is_lan_id(id):
        return false
    var meta: Dictionary = load_meta(id)
    if meta.is_empty() or new_name.strip_edges() == "":
        return false
    meta["name"] = new_name.strip_edges()
    return save_meta(id, meta)


func delete_world(id: String) -> void:
    if is_lan_id(id):
        return
    var base := world_path(id)
    if not base.is_empty():
        _remove_dir(base)


## Limpeza opcional de uma sessão já desconectada; nunca aceita um save comum.
func discard_lan_sandbox(id: String) -> void:
    if is_lan_id(id):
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
    var base := world_path(id)
    if base.is_empty() or is_lan_id(id):
        return {}
    var path := base.path_join("entities.json")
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
    var base := world_path(id)
    return not base.is_empty() and not is_lan_id(id) \
        and Storage.atomic_write_bytes(base.path_join("entities.json"), JSON.stringify(ents).to_utf8_buffer())


func world_size_bytes(id: String) -> int:
    var total: int = 0
    var base := world_path(id)
    if base.is_empty():
        return 0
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
