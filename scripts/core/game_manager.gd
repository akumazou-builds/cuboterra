extends Node
## Estado global e troca de cenas (autoload "Game").

const BlockDB = preload("res://scripts/voxel/block_database.gd")
const LanTransport = preload("res://scripts/network/lan_session.gd")
const TransferAdmission = preload("res://scripts/network/lan_transfer_admission.gd")
const PublishedStore = preload("res://scripts/core/lan_published_terrain_store.gd")
const PublishedEnvelope = preload("res://scripts/core/terrain_snapshot_envelope.gd")
const SnapshotCapture = preload("res://scripts/core/solo_world_snapshot.gd")
const MENU_SCENE := "res://scenes/main_menu.tscn"
const WORLD_SCENE := "res://scenes/game_world.tscn"

signal lan_status(message: String)
signal lan_failed(message: String)

var lan_status_message := ""
var lan_menu_notice := ""
var lan_session_hint := ""
# O lobby e o mundo usam um ciclo separado do carregamento single-player.
var _lan_role: StringName = &""
var _lan_world_entered := false
var _lan_epoch := 0

var current_id: String = ""
var current_meta: Dictionary = {}


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    Lan.world_offered.connect(_on_lan_world_offered)
    Lan.session_status.connect(_on_lan_status)
    Lan.session_failed.connect(_on_lan_failed)
    # Garante que as tabelas estáticas de blocos sejam montadas na thread principal.
    if BlockDB.SOLID.size() != 256:
        push_error("Tabelas de blocos inválidas.")


func start_world(id: String) -> bool:
    if _lan_role != &"" or id.begins_with(":lan:"):
        return false
    var meta: Dictionary = SaveManager.load_meta(id)
    if meta.is_empty():
        push_error("Não foi possível abrir o mundo %s." % id)
        return false
    current_id = id
    current_meta = meta
    get_tree().paused = false
    get_tree().change_scene_to_file(WORLD_SCENE)
    return true


func lan_active() -> bool:
    return _lan_world_entered


func host_lan(seed_value: int, port: int, bind_address: String = "", player_limit: int = Lan.DEFAULT_PLAYERS) -> Error:
    return _host_lan_world(seed_value, port, bind_address, player_limit, false, "")


func host_lan_persistent(seed_value: int, port: int, bind_address: String = "",
        player_limit: int = Lan.DEFAULT_PLAYERS, world_id: String = "") -> Error:
    return _host_lan_world(seed_value, port, bind_address, player_limit, true, world_id)


## Only the active solo scene's explicit publish confirmation can call this.
func host_current_lan_world(source: Node, port: int, bind_address: String, player_limit: int) -> Error:
    if not is_instance_valid(source) or source != get_tree().current_scene or _lan_role != &"" \
            or current_id != source.world_id or not get_tree().paused:
        return ERR_UNAUTHORIZED
    var captured := SnapshotCapture.capture_closed_solo(SaveManager, current_id)
    if captured.error != OK:
        return captured.error
    var baseline := PublishedEnvelope.pack_native_files(captured.files)
    if baseline.is_empty():
        return ERR_INVALID_DATA
    return _host_lan_world(int(current_meta.seed), port, bind_address, player_limit, true, "", baseline)


func _host_lan_world(seed_value: int, port: int, bind_address: String, player_limit: int,
        persistent: bool, world_id: String, baseline: PackedByteArray = PackedByteArray()) -> Error:
    if _lan_role != &"":
        return ERR_BUSY
    var edits := PackedInt32Array()
    var profiles: Dictionary = {}
    var moderation: Dictionary = {}
    if persistent and not world_id.is_empty():
        if not SaveManager.is_lan_id(world_id):
            return ERR_INVALID_PARAMETER
        var meta: Dictionary = SaveManager.load_meta(world_id)
        if meta.is_empty() or not bool(meta.get("lan_persistent", false)):
            return ERR_FILE_CORRUPT
        if meta.has("lan_baseline_digest"):
            var published: Variant = PublishedStore.read(SaveManager, world_id)
            if not published is Dictionary:
                return ERR_FILE_CORRUPT
            baseline = published.wire
        var loaded: Variant = SaveManager.load_lan_state(world_id)
        if not loaded is Dictionary:
            return ERR_FILE_CORRUPT
        edits = loaded["edits"]
        profiles = loaded["players"]
        var saved_moderation: Variant = SaveManager.load_lan_moderation(world_id)
        if not saved_moderation is Dictionary:
            return ERR_FILE_CORRUPT
        moderation = saved_moderation
        seed_value = int(meta.get("seed", 0))
    if seed_value < -9007199254740991 or seed_value > 9007199254740991:
        return ERR_INVALID_PARAMETER
    _lan_role = &"host"
    _lan_epoch += 1
    lan_menu_notice = ""
    # Secure invitation hosts can receive a transfer only for a previously bound profile.
    if persistent and baseline.is_empty():
        Lan.enable_transfer_admission_for_next_host()
    var err: Error = Lan.host(seed_value, port, bind_address, player_limit, persistent, edits, profiles, moderation, baseline)
    if err != OK:
        _clear_lan()
        return err
    lan_session_hint = lan_status_message
    if persistent and world_id.is_empty():
        world_id = SaveManager.create_lan_persistent(seed_value) if baseline.is_empty() \
            else PublishedStore.create(SaveManager, seed_value, baseline)
        if world_id.is_empty():
            _clear_lan()
            return ERR_CANT_CREATE
    err = _open_lan_world(seed_value, world_id)
    if err != OK:
        _clear_lan()
    return err


func create_lan_invite() -> String:
    return Lan.lan_invite() if _lan_role == &"host" and _lan_world_entered else ""


func join_lan(address: String, port: int, invite: String = "") -> Error:
    if _lan_role != &"":
        return ERR_BUSY
    _lan_role = &"guest"
    lan_session_hint = tr("Sessão LAN segura") if not invite.is_empty() else tr("Visitando %s:%d") % [address.strip_edges(), port]
    _lan_epoch += 1
    lan_menu_notice = ""
    var err: Error = Lan.join(address, port, invite)
    if err != OK:
        _clear_lan()
    return err


## Never leave a shared host world through this guest-side command.
func guest_transfer_epoch(source: Node) -> int:
    if not is_instance_valid(source) or get_tree().current_scene != source or _lan_role != &"guest" \
            or not _lan_world_entered or current_id != SaveManager.LAN_GUEST_RUNTIME_ID \
            or not Lan.lan_build_enabled() or Lan.published_terrain_image() != null or not _connected_secure_guest_peer():
        return -1
    return _lan_epoch


func _connected_secure_guest_peer() -> bool:
    var peer := multiplayer.multiplayer_peer
    return peer is WebSocketMultiplayerPeer and not multiplayer.is_server() \
        and multiplayer.get_remote_sender_id() == 0 and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func begin_guest_transfer(source: Node, attempt: TransferAdmission, epoch: int,
        address: String, port: int, invite: String) -> Error:
    if guest_transfer_epoch(source) != epoch or epoch < 0 or not is_instance_valid(attempt) \
            or attempt.get_parent() != source:
        return ERR_UNAUTHORIZED
    # Use exactly the normal LAN identity already on disk; do not create a
    # second profile or send it through the active source room.
    var identity := LanTransport._read_identity()
    if identity.is_empty():
        return ERR_FILE_NOT_FOUND
    return attempt.begin_after_consent(address, port, invite, identity)


func prepare_guest_transfer(source: Node, epoch: int, seed_value: int) -> Dictionary:
    if epoch < 0 or guest_transfer_epoch(source) != epoch:
        return {}
    var data := SaveManager.lan_guest_meta(seed_value)
    if data.is_empty() or not bool(data.get("lan_sandbox", false)) \
            or int(data.get("seed", 0)) != seed_value:
        return {}
    var resource := load(WORLD_SCENE) as PackedScene
    if resource == null or not resource.can_instantiate():
        return {}
    return {"meta": data, "resource": resource}


## Deferred after the destination's native offer. This path writes no save.
func finish_guest_transfer(source: Node, attempt: TransferAdmission, epoch: int,
        seed_value: int, expected_peer: MultiplayerPeer, prepared: Dictionary) -> Error:
    if epoch < 0 or guest_transfer_epoch(source) != epoch or not is_instance_valid(attempt) \
            or attempt.get_parent() != source or multiplayer.multiplayer_peer != expected_peer:
        return ERR_UNAUTHORIZED
    if not prepared.get("meta") is Dictionary or int(prepared.meta.get("seed", 0)) != seed_value \
            or not prepared.get("resource") is PackedScene or not prepared.resource.can_instantiate():
        return ERR_INVALID_DATA
    var world: Node = prepared.resource.instantiate()
    if not is_instance_valid(world):
        return ERR_CANT_CREATE
    var adopted := attempt.adopt_accepted_destination(Lan, expected_peer)
    if adopted != OK:
        world.free()
        return adopted
    _lan_epoch += 1
    current_meta = prepared.meta
    lan_menu_notice = ""
    lan_status_message = ""
    lan_session_hint = tr("Sessão LAN segura")
    source.set("_leaving", true) # no origin gameplay or save work after the swap
    get_tree().paused = false
    var status := get_tree().change_scene_to_node(world)
    if status != OK:
        world.free()
        _on_lan_failed(tr("Não foi possível abrir o mundo isolado da sessão local."))
    return status


func _open_lan_world(seed_value: int, persistent_id: String = "") -> Error:
    var in_memory: bool = _lan_role == &"guest" and Lan.lan_build_enabled()
    var id := persistent_id
    if in_memory:
        id = SaveManager.LAN_GUEST_RUNTIME_ID
    elif id.is_empty():
        id = SaveManager.create_lan_sandbox(seed_value)
    if id.is_empty():
        return ERR_CANT_CREATE
    var data: Dictionary = SaveManager.lan_guest_meta(seed_value) if in_memory else SaveManager.load_meta(id)
    if data.is_empty() or not bool(data.get("lan_sandbox", false)) or int(data.get("seed", 0)) != seed_value:
        return ERR_FILE_CORRUPT
    current_id = id
    current_meta = data
    get_tree().paused = false
    var err := get_tree().change_scene_to_file(WORLD_SCENE)
    _lan_world_entered = err == OK
    if err != OK:
        current_id = ""
        current_meta = {}
    return err


func _on_lan_world_offered(seed_value: int) -> void:
    if _lan_role != &"guest" or _lan_world_entered:
        return
    if _open_lan_world(seed_value) != OK:
        _on_lan_failed("Não foi possível abrir o mundo isolado da sessão local.")


func _on_lan_status(message: String) -> void:
    if _lan_role == &"":
        return
    lan_status_message = message
    lan_status.emit(message)


func _on_lan_failed(message: String) -> void:
    if _lan_role == &"":
        return
    var in_world := _lan_world_entered
    _clear_lan()
    lan_menu_notice = message
    lan_failed.emit(message)
    if in_world:
        _return_from_lost_lan.call_deferred(_lan_epoch)


func _return_from_lost_lan(epoch: int) -> void:
    if epoch == _lan_epoch:
        return_to_menu()


func _clear_lan() -> void:
    _lan_epoch += 1
    _lan_role = &""
    _lan_world_entered = false
    lan_status_message = ""
    lan_session_hint = ""
    if current_id.begins_with(":lan:"):
        current_id = ""
        current_meta = {}
    Lan.close()


func cancel_lan() -> void:
    if _lan_role == &"":
        return
    if _lan_world_entered:
        return_to_menu()
    else:
        _clear_lan()


func return_to_menu() -> void:
    if not _try_lan_checkpoint():
        return
    if _lan_role != &"":
        _clear_lan()
    get_tree().paused = false
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    get_tree().change_scene_to_file(MENU_SCENE)


var _quitting := false


func quit_game() -> void:
    if _quitting:
        return
    if not _try_lan_checkpoint():
        return
    _quitting = true
    if _lan_role != &"":
        _clear_lan()
    get_tree().paused = true
    Sfx.stop_playback()
    # Libera as vozes no próximo ciclo do misturador antes de destruir a árvore.
    await get_tree().create_timer(0.15, true, false, true).timeout
    get_tree().quit()


func _try_lan_checkpoint() -> bool:
    if _lan_role != &"host" or not _lan_world_entered:
        return true
    var scene := get_tree().current_scene
    if not is_instance_valid(scene) or not scene.has_method("save_lan_session_state") or bool(scene.get("_leaving")):
        return true
    if scene.save_lan_session_state():
        return true
    lan_status.emit("Não foi possível salvar a sessão. O mundo continua aberto.")
    return false
