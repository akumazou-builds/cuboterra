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


const Locate := preload("res://scripts/systems/command_locate_biome.gd")


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA native execute conditions", 1557406479, Ids.MODE_SURVIVAL, 0, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _loaded()
    if game == null:
        quit(2)
        return
    var p := Vector3i(game.player.position.floor())
    var w: Node = game.world
    _check("loaded yes" in _submit(game, "/execute if loaded ~ ~ ~ run say loaded yes"), "consulta a posição carregada real")
    _check("remote no" in _submit(game, "/execute unless loaded 900000 20 900000 run say remote no"), "unless loaded não força Geração")
    var terrain_y: int = w.column_top(p.x, p.z)
    var block: int = w.get_block(p.x, terrain_y, p.z)
    var point := "%d %d %d" % [p.x, terrain_y, p.z]
    _check("native block" in _submit(game, "/execute if block %s %d run say native block" % [point, block]), "bloco real pela consulta nativa")
    _check("Usage" in _submit(game, "/execute if block %s made_up_item run say wrong" % point), "bloco desconhecido não vira air")
    var bio: int = w.get_biome(p.x, p.z)
    var name := ""
    for label: String in Locate.CUBOTERRA:
        if int(Locate.CUBOTERRA[label]) == bio:
            name = label
    _check(not name.is_empty() and "native biome" in _submit(game, "/execute if biome ~ ~ ~ cuboterra:%s run say native biome" % name),
        "condição lê o bioma da posição real")
    _check("requires a loaded column" in _submit(game, "/execute unless biome 900000 0 900000 cuboterra:plains run say wrong"),
        "consulta negativa de bioma ausente não dispara ações")
    _submit(game, "/stopwatch create expedition")
    _check("native timer" in _submit(game, "/execute if stopwatch expedition 0.. run say native timer"), "usa o cronômetro real")
    _check(String(TranslationServer.translate("Condição não satisfeita.")) == _submit(game, "/execute if stopwatch expedition 99999.. run say wrong"), "faixa de segundos exclui relógio fora dela")
    _check("Usage" in _submit(game, "/execute unless stopwatch expedition 10..1 run say wrong"), "faixa invertida não aciona unless")
    var ground: int = w.generator.height_at(p.x,p.z)
    var base := Vector3(float(p.x) + 0.5, ground + 1.05, float(p.z) + 0.5)
    game.player.teleport(base - Vector3.UP * 5.0)
    _check("nonzero function" in _submit(game, "/execute if function cuboterra:surface_delta run say nonzero function"), "retorno negativo diferente de zero satisfaz if")
    game.player.teleport(base)
    _check("zero function" in _submit(game, "/execute unless function cuboterra:surface_delta run say zero function"), "zero válido satisfaz unless")
    _check("no-return function" in _submit(game, "/execute unless function cuboterra:survey run say no-return function"), "função sem return não satisfaz if")
    _submit(game, "/weather rain")
    _submit(game, "/execute if function cuboterra:camp_dawn invalid continuation")
    _check(game.weather.kind != game.weather.Kind.CLEAR, "erro de sintaxe não dispara uma rotina mutável")
    _submit(game, "/datapack disable cuboterra:routines")
    _check("disabled" in _submit(game, "/execute unless function cuboterra:survey run say wrong"), "pacote desativado não executa, nem em unless")
    quit(int(failures != 0))
