extends Node
## Estado global e troca de cenas (autoload "Game").

const BlockDB = preload("res://scripts/voxel/block_database.gd")
const MENU_SCENE := "res://scenes/main_menu.tscn"
const WORLD_SCENE := "res://scenes/game_world.tscn"

var current_id: String = ""
var current_meta: Dictionary = {}


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    # Garante que as tabelas estáticas de blocos sejam montadas na thread principal.
    if BlockDB.SOLID.size() != 256:
        push_error("Tabelas de blocos inválidas.")


func start_world(id: String) -> bool:
    var meta: Dictionary = SaveManager.load_meta(id)
    if meta.is_empty():
        push_error("Não foi possível abrir o mundo %s." % id)
        return false
    current_id = id
    current_meta = meta
    get_tree().paused = false
    get_tree().change_scene_to_file(WORLD_SCENE)
    return true


func return_to_menu() -> void:
    get_tree().paused = false
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    get_tree().change_scene_to_file(MENU_SCENE)


func quit_game() -> void:
    get_tree().quit()
