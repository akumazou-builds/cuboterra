extends Node
## Mundos normais em user://worlds; CBT2 experimental e LAN têm namespaces isolados.
## Cada mundo: world.json (+ .bak), chunks/*.chk e entities.json. Gravações atômicas.

const LanModeration = preload("res://scripts/network/lan_moderation_records.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")

const WORLDS_DIR := "user://worlds"
const TRIALS_DIR := "user://cbt2_trials"
const TRIAL_ID_PREFIX := ":cbt2:"
const LAN_DIR := "user://lan_sandboxes"
const LAN_ID_PREFIX := ":lan:"
const LAN_GUEST_RUNTIME_ID := ":lan:0_0_0_0"
const LAN_EDITS_MAX_CELLS := 2048
const LAN_EDITS_WORLD_LIMIT := 1_048_576
const LAN_MAX_PROFILES := 128
const LAN_MAX_PLANKS := 2112
const LAN_STATE_MAX_BYTES := 65_536
const LAN_EDITS_FILE := "lan_edits.bin"
const LAN_PUBLISHED_TERRAIN_FILE := "published_terrain.bin"
const LAN_PUBLISHED_VERSION := 5
# "LNS1" + contagem u32 + seed s64 + tamanho JSON u32 + células + perfis JSON + SHA-256.
const LAN_EDITS_MAGIC := 0x31534e4c
const LAN_EDITS_HEADER := 20
const LAN_EDITS_CELL_BYTES := 16
const LAN_EDITS_HASH_BYTES := 32
const MAX_EXACT_JSON_SEED := 9007199254740991
const DEFAULT_SAVE_VERSION := 3 # Layout da entrada pela superfície, em CBT1.
const SAVE_VERSION := 4 # Maior versão solo; LAN publicada tem seu próprio handshake.
const CBT2_TRIAL_SAVE_VERSION := 4
const FORMAT_CBT1 := 1
const FORMAT_CBT2 := 2


func _ready() -> void:
    ensure_dirs()


func ensure_dirs() -> void:
    if not DirAccess.dir_exists_absolute(WORLDS_DIR):
        DirAccess.make_dir_recursive_absolute(WORLDS_DIR)


func world_path(id: String) -> String:
    if id == LAN_GUEST_RUNTIME_ID:
        return ""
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


func create_world(world_name: String, seed_value: int, mode: int, difficulty: int, render_distance: int, biome_scale: float = 1.0, classic_realms := false) -> String:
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
    if meta["cave_layout"] == 2 and mode in [Ids.MODE_SURVIVAL, Ids.MODE_CREATIVE, Ids.MODE_SPECTATOR]:
        if not classic_realms:
            meta["living_layout"] = 1
            meta["spawn"] = [8,11]
        meta["time_of_day"] = 0.386
        meta["silent_lakes_layout"] = 1
        meta["enchanter_layout"] = 1
        meta["farm_water_layout"] = 1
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
    return _create_isolated_world(LAN_DIR, LAN_ID_PREFIX, _new_lan_meta("Sessão LAN", seed_value))


## Um visitante de mundo persistente só usa a seed: não cria um diretório local.
func lan_guest_meta(seed: int) -> Dictionary:
    if seed < -MAX_EXACT_JSON_SEED or seed > MAX_EXACT_JSON_SEED:
        return {}
    return _new_lan_meta("Sessão LAN", seed)


func create_lan_persistent(seed: int) -> String:
    if seed < -MAX_EXACT_JSON_SEED or seed > MAX_EXACT_JSON_SEED:
        return ""
    var meta := _new_lan_meta("Mundo LAN", seed)
    meta["lan_persistent"] = true
    var journal := _encode_lan_state(seed, PackedInt32Array(), {})
    if journal.is_empty():
        return ""
    return _create_isolated_world(LAN_DIR, LAN_ID_PREFIX, meta, journal)


func _new_lan_meta(label: String, seed: int) -> Dictionary:
    var meta := _new_world_meta(label, seed, Ids.MODE_CREATIVE, 0, 4, 1.0)
    meta["silent_lakes_layout"] = 1
    meta["lan_sandbox"] = true
    return meta


func _create_isolated_world(directory: String, prefix: String, meta: Dictionary,
        journal: PackedByteArray = PackedByteArray(), baseline: PackedByteArray = PackedByteArray()) -> String:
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
                and (journal.is_empty() or Storage.atomic_write_bytes(staging.path_join(LAN_EDITS_FILE), journal))
                and (baseline.is_empty() or Storage.atomic_write_bytes(staging.path_join(LAN_PUBLISHED_TERRAIN_FILE), baseline))
                and DirAccess.rename_absolute(staging, dest) == OK):
            return id
        _remove_dir(staging)
        return ""
    return ""


## Lista explícita do anfitrião; os saves LAN não entram na lista solo.
func list_lan_persistent() -> Array:
    if not DirAccess.dir_exists_absolute(LAN_DIR):
        return []
    var out: Array = []
    for folder: String in DirAccess.get_directories_at(LAN_DIR):
        var id := LAN_ID_PREFIX + folder
        var meta := _lan_persistent_meta(id)
        if meta.is_empty() or _read_lan_state(id, int(meta["seed"])) == null:
            continue
        var journal := world_path(id).path_join(LAN_EDITS_FILE)
        out.append({"id": id, "name": String(meta["name"]), "seed": int(meta["seed"]),
            "published": meta.has("lan_baseline_digest"), "last_played": maxi(int(meta.get("last_played", 0)), FileAccess.get_modified_time(journal))})
    out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
        return a.id < b.id if a.last_played == b.last_played else a.last_played > b.last_played)
    return out


## null é erro; um journal realmente vazio retorna um PackedInt32Array vazio.
func load_lan_edits(id: String) -> Variant:
    var state: Variant = load_lan_state(id)
    return null if state == null else state["edits"]


func load_lan_state(id: String) -> Variant:
    var meta := _lan_persistent_meta(id)
    return null if meta.is_empty() else _read_lan_state(id, int(meta["seed"]))


## Separate from the existing terrain/profile journal; only on the host.
func load_lan_moderation(id: String) -> Variant:
    if _lan_persistent_meta(id).is_empty():
        return null
    var folder := _lan_directory(id)
    if folder == null or folder.is_link(LanModeration.FILE) or folder.is_link(LanModeration.FILE + ".tmp") or folder.dir_exists(LanModeration.FILE):
        return null
    if not folder.file_exists(LanModeration.FILE):
        return LanModeration.empty()
    var file := FileAccess.open(world_path(id).path_join(LanModeration.FILE), FileAccess.READ)
    if file == null or file.get_length() < 2 or file.get_length() > LanModeration.MAX_BYTES:
        return null
    var bytes := file.get_buffer(file.get_length())
    file.close()
    return LanModeration.normalize(JSON.parse_string(bytes.get_string_from_utf8()))


func save_lan_moderation(id: String, state: Dictionary) -> bool:
    var validated: Variant = LanModeration.normalize(state)
    if validated == null or load_lan_moderation(id) == null:
        return false
    return Storage.atomic_write_bytes(world_path(id).path_join(LanModeration.FILE), JSON.stringify(validated).to_utf8_buffer())


func save_lan_edits(id: String, edits: PackedInt32Array) -> bool:
    var meta := _lan_persistent_meta(id)
    if meta.is_empty() or not _valid_lan_edits(edits):
        return false
    var seed := int(meta["seed"])
    var state: Variant = _read_lan_state(id, seed)
    return state != null and _store_lan_state(id, seed, edits, state["players"])


func save_lan_state(id: String, edits: PackedInt32Array, players: Dictionary) -> bool:
    if not _valid_lan_edits(edits):
        return false
    var checked_players: Variant = _normalize_lan_players(players)
    if checked_players == null:
        return false
    var meta := _lan_persistent_meta(id)
    if meta.is_empty():
        return false
    var seed := int(meta["seed"])
    # Nunca restaura um journal ausente ou corrompido apagando as edições antigas.
    return _read_lan_state(id, seed) != null and _store_lan_state(id, seed, edits, checked_players)


func _store_lan_state(id: String, seed: int, edits: PackedInt32Array, players: Dictionary) -> bool:
    var bytes := _encode_lan_state(seed, edits, players)
    return not bytes.is_empty() and Storage.atomic_write_bytes(world_path(id).path_join(LAN_EDITS_FILE), bytes)


func _lan_directory(id: String) -> DirAccess:
    if not is_lan_id(id) or id == LAN_GUEST_RUNTIME_ID:
        return null
    var user := DirAccess.open("user://")
    var parent := DirAccess.open(LAN_DIR)
    if user == null or parent == null or user.is_link(LAN_DIR.get_file()) or parent.is_link(world_path(id).get_file()):
        return null
    var folder := DirAccess.open(world_path(id))
    if folder == null or folder.is_link("world.json") or folder.is_link("world.json.bak"):
        return null
    return folder


func _lan_persistent_meta(id: String) -> Dictionary:
    var folder := _lan_directory(id)
    if folder == null or folder.is_link(LAN_EDITS_FILE) or folder.is_link(LAN_EDITS_FILE + ".tmp"):
        return {}
    var meta := load_meta(id)
    var seed: Variant = meta.get("seed")
    if typeof(meta.get("lan_persistent")) != TYPE_BOOL or not meta["lan_persistent"] \
            or typeof(seed) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(seed)) \
            or float(seed) != floorf(float(seed)) or absf(float(seed)) > MAX_EXACT_JSON_SEED \
            or not _format_is(meta.get("mode"), Ids.MODE_CREATIVE) or not _format_is(meta.get("difficulty"), 0) \
            or not _format_is(meta.get("render_distance"), 4) or not _format_is(meta.get("biome_scale"), 1) \
            or not _format_is(meta.get("biome_layout"), 2) or not _format_is(meta.get("cave_layout"), 2) \
            or not _format_is(meta.get("brocaco_layout"), 1) or not _format_is(meta.get("silent_lakes_layout"), 1) \
            or typeof(meta.get("name")) != TYPE_STRING:
        return {}
    return meta


func _read_lan_state(id: String, seed: int) -> Variant:
    var file := FileAccess.open(world_path(id).path_join(LAN_EDITS_FILE), FileAccess.READ)
    if file == null:
        return null
    var length := file.get_length()
    var minimum := LAN_EDITS_HEADER + LAN_EDITS_HASH_BYTES + 2 # "{}"
    if length < minimum or length > LAN_STATE_MAX_BYTES:
        file.close()
        return null
    var bytes := file.get_buffer(length)
    file.close()
    if bytes.size() != length or bytes.decode_u32(0) != LAN_EDITS_MAGIC or bytes.decode_s64(8) != seed:
        return null
    var count := bytes.decode_u32(4)
    var json_size := bytes.decode_u32(16)
    if (count > LAN_EDITS_MAX_CELLS or json_size < 2 or json_size > LAN_STATE_MAX_BYTES
            or LAN_EDITS_HEADER + count * LAN_EDITS_CELL_BYTES + json_size + LAN_EDITS_HASH_BYTES != length):
        return null
    var end := length - LAN_EDITS_HASH_BYTES
    if _lan_edits_digest(bytes.slice(0, end)) != bytes.slice(end):
        return null
    var edits := PackedInt32Array()
    edits.resize(count * 4)
    for i in edits.size():
        edits[i] = bytes.decode_s32(LAN_EDITS_HEADER + i * 4)
    if not _valid_lan_edits(edits):
        return null
    var raw_players := bytes.slice(end - json_size, end).get_string_from_utf8()
    var players: Variant = _normalize_lan_players(JSON.parse_string(raw_players))
    return {"edits": edits, "players": players} if players != null else null


static func _valid_lan_edits(edits: PackedInt32Array) -> bool:
    if edits.size() % 4 != 0 or edits.size() > LAN_EDITS_MAX_CELLS * 4:
        return false
    var visited := {}
    for i in range(0, edits.size(), 4):
        var cell := Vector3i(edits[i], edits[i + 1], edits[i + 2])
        var block := edits[i + 3]
        if absi(cell.x) > LAN_EDITS_WORLD_LIMIT or absi(cell.z) > LAN_EDITS_WORLD_LIMIT \
                or cell.y < 1 or cell.y >= Chunk.HEIGHT or block != Ids.PLANKS or visited.has(cell):
            return false
        visited[cell] = true
    return true


static func _encode_lan_state(seed: int, edits: PackedInt32Array, players: Dictionary) -> PackedByteArray:
    var json := JSON.stringify(players, "", true, true).to_utf8_buffer()
    if LAN_EDITS_HEADER + edits.size() * 4 + json.size() + LAN_EDITS_HASH_BYTES > LAN_STATE_MAX_BYTES:
        return PackedByteArray()
    var out := PackedByteArray()
    out.resize(LAN_EDITS_HEADER + edits.size() * 4)
    out.encode_u32(0, LAN_EDITS_MAGIC)
    out.encode_u32(4, edits.size() >> 2)
    out.encode_s64(8, seed)
    out.encode_u32(16, json.size())
    for i in edits.size():
        out.encode_s32(LAN_EDITS_HEADER + i * 4, edits[i])
    out.append_array(json)
    var digest := _lan_edits_digest(out)
    if digest.size() != LAN_EDITS_HASH_BYTES:
        return PackedByteArray()
    out.append_array(digest)
    return out


static func _normalize_lan_players(value: Variant) -> Variant:
    if not value is Dictionary or value.size() > LAN_MAX_PROFILES:
        return null
    var profiles := {}
    for key: Variant in value:
        if not key is String or not _lan_player_key_valid(key):
            return null
        var profile: Variant = value[key]
        if not profile is Dictionary or profile.size() != 3:
            return null
        var pos: Variant = profile.get("pos")
        var yaw: Variant = profile.get("yaw")
        var planks: Variant = profile.get("planks")
        if (not pos is Array or pos.size() not in [0, 3] or not _finite_lan_number(yaw)
                or absf(float(yaw)) > PI + 0.001 or not _finite_lan_number(planks)
                or float(planks) != floorf(float(planks)) or float(planks) < 0.0 or float(planks) > LAN_MAX_PLANKS):
            return null
        var location := []
        if pos.size() == 3:
            if (not _finite_lan_number(pos[0]) or not _finite_lan_number(pos[1]) or not _finite_lan_number(pos[2])
                    or absf(float(pos[0])) > LAN_EDITS_WORLD_LIMIT or absf(float(pos[2])) > LAN_EDITS_WORLD_LIMIT
                    or float(pos[1]) < -8.0 or float(pos[1]) > 256.0):
                return null
            location = [float(pos[0]), float(pos[1]), float(pos[2])]
        profiles[key] = {"pos": location, "yaw": float(yaw), "planks": int(planks)}
    return profiles


static func _finite_lan_number(value: Variant) -> bool:
    return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))


static func _lan_player_key_valid(key: String) -> bool:
    if key == "host":
        return true
    if key.length() != 64:
        return false
    for i in key.length():
        var code := key.unicode_at(i)
        if not ((code >= 48 and code <= 57) or (code >= 97 and code <= 102)):
            return false
    return true


static func _lan_edits_digest(bytes: PackedByteArray) -> PackedByteArray:
    var hash := HashingContext.new()
    if hash.start(HashingContext.HASH_SHA256) != OK or hash.update(bytes) != OK:
        return PackedByteArray()
    return hash.finish()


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
    var maximum := maxi(SAVE_VERSION, LAN_PUBLISHED_VERSION)
    return maximum + 1 if numeric > maximum else int(numeric)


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
    if version == LAN_PUBLISHED_VERSION:
        return FORMAT_CBT1 if _legacy_format(meta) and _is_published_manifest(meta) else 0
    if version == CBT2_TRIAL_SAVE_VERSION:
        var trial: Variant = meta.get("cbt2_trial")
        if typeof(trial) == TYPE_BOOL and trial and _format_is(meta.get("chunk_format"), FORMAT_CBT2):
            return FORMAT_CBT2
    return 0


static func _is_published_manifest(meta: Dictionary) -> bool:
    var digest: Variant = meta.get("lan_baseline_digest")
    if not digest is String or digest.length() != 64:
        return false
    for character: String in digest:
        if not "0123456789abcdef".contains(character):
            return false
    return typeof(meta.get("lan_sandbox")) == TYPE_BOOL and meta["lan_sandbox"] \
        and typeof(meta.get("lan_persistent")) == TYPE_BOOL and meta["lan_persistent"]


func _read_chunk_format(data: Variant) -> int:
    return chunk_format(data) if data is Dictionary else 0


func _format_for_id(id: String) -> int:
    return FORMAT_CBT2 if id.begins_with(TRIAL_ID_PREFIX) else FORMAT_CBT1


func _matches_namespace(data: Variant, id: String) -> bool:
    if not data is Dictionary:
        return false
    if not is_lan_id(id):
        return not data.has("lan_sandbox") and not data.has("lan_persistent") and not data.has("lan_baseline_digest")
    if _declared_version(data) == LAN_PUBLISHED_VERSION:
        return _is_published_manifest(data)
    return _declared_version(data) == DEFAULT_SAVE_VERSION and not data.has("lan_baseline_digest") \
        and typeof(data.get("lan_sandbox")) == TYPE_BOOL \
        and data["lan_sandbox"] and (not data.has("lan_persistent") \
            or (typeof(data["lan_persistent"]) == TYPE_BOOL and data["lan_persistent"]))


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
    var folder := _lan_directory(id)
    if folder == null or folder.file_exists(LAN_EDITS_FILE) or folder.is_link(LAN_EDITS_FILE) or folder.dir_exists(LAN_EDITS_FILE):
        return
    var meta := load_meta(id)
    if not meta.is_empty() and not meta.has("lan_persistent"):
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
