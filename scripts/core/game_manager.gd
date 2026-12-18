extends Node
## Estado global e troca de cenas (autoload "Game").

const BlockDB = preload("res://scripts/voxel/block_database.gd")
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


func host_lan(seed_value: int, port: int, bind_address: String = "") -> Error:
    if _lan_role != &"":
        return ERR_BUSY
    if seed_value < -9007199254740991 or seed_value > 9007199254740991:
        return ERR_INVALID_PARAMETER
    _lan_role = &"host"
    _lan_epoch += 1
    lan_menu_notice = ""
    var err: Error = Lan.host(seed_value, port, bind_address)
    if err != OK:
        _clear_lan()
        return err
    lan_session_hint = lan_status_message
    err = _open_lan_world(seed_value)
    if err != OK:
        _clear_lan()
    return err


func join_lan(address: String, port: int) -> Error:
    if _lan_role != &"":
        return ERR_BUSY
    _lan_role = &"guest"
    lan_session_hint = "Visitando %s:%d" % [address.strip_edges(), port]
    _lan_epoch += 1
    lan_menu_notice = ""
    var err: Error = Lan.join(address, port)
    if err != OK:
        _clear_lan()
    return err


func _open_lan_world(seed_value: int) -> Error:
    var id: String = SaveManager.create_lan_sandbox(seed_value)
    if id.is_empty():
        return ERR_CANT_CREATE
    var data: Dictionary = SaveManager.load_meta(id)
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
    if _lan_role != &"":
        _clear_lan()
    get_tree().paused = false
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    get_tree().change_scene_to_file(MENU_SCENE)


var _quitting := false


func quit_game() -> void:
    if _quitting:
        return
    _quitting = true
    if _lan_role != &"":
        _clear_lan()
    get_tree().paused = true
    Sfx.stop_playback()
    # Libera as vozes no próximo ciclo do misturador antes de destruir a árvore.
    await get_tree().create_timer(0.15, true, false, true).timeout
    get_tree().quit()
