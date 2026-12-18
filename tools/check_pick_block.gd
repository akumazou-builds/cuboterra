extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
var game: Node3D
var passed := 0
var failed := 0

func _initialize() -> void:
    _run.call_deferred()

func _check(ok: bool, label: String) -> bool:
    print("PASS " if ok else "FAIL ", label)
    passed += int(ok)
    failed += int(not ok)
    return ok

func _ready_world() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and bool(current_scene.get("started"))

func _mouse(index: MouseButton) -> void:
    var click := InputEventMouseButton.new()
    click.button_index = index
    click.pressed = true
    root.push_input(click, true)
    var release := click.duplicate() as InputEventMouseButton
    release.pressed = false
    root.push_input(release, true)
    await physics_frame
    await physics_frame

func _aim(point: Vector3) -> void:
    var p: Node3D = game.player
    var offset: Vector3 = point - p.eye_position()
    p.rotation.y = atan2(-offset.x, -offset.z)
    p.head.rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())
    await physics_frame
    await physics_frame

func _finish() -> void:
    root.get_node("Sfx").stop_playback()
    await create_timer(.25).timeout
    print("PICK BLOCK %d/%d" % [passed, passed + failed])
    quit(int(failed > 0))

func _check_inventory() -> void:
    var inv := Inventory.new()
    inv.slots[0] = Stack.new(Ids.STONE, 3)
    inv.slots[5] = Stack.new(Ids.STONE, 2)
    _check(inv.pick_to_hotbar(Ids.STONE, 5, false) == 5 and inv.count_of(Ids.STONE) == 5, "pilha já selecionada tem prioridade, sem mutação")
    _check(inv.pick_to_hotbar(Ids.STONE, 2, false) == 0, "outra pilha na hotbar é selecionada")
    inv.slots[11] = Stack.new(Ids.SHIELD, 1, 16, 2, "qa")
    _check(inv.pick_to_hotbar(Ids.SHIELD, 1, false) == 1 and inv.slots[11] == null and inv.slots[1].art == "qa" and inv.slots[1].durability == 16, "traz pilha existente preservando metadados")
    for i in Inventory.SIZE:
        inv.slots[i] = Stack.new(Ids.COBBLE, 5)
    inv.slots[10] = Stack.new(Ids.STONE, 7)
    _check(inv.pick_to_hotbar(Ids.STONE, 4, false) == 4 and inv.slots[10].count == 5 and inv.slots[10].id == Ids.COBBLE, "mochila lotada permite troca sem perda")
    _check(inv.pick_to_hotbar(Ids.BRICKS, 4, true) < 0 and inv.slots[4].id == Ids.STONE, "no Criativo lotado não apaga a pilha ativa")
    inv.slots[30] = null
    _check(inv.pick_to_hotbar(Ids.BRICKS, 4, true) == 4 and inv.slots[30].id == Ids.STONE and inv.slots[4].count == 1, "guarda a pilha deslocada no Criativo")

func _run() -> void:
    var dir := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not dir.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(dir + "/"):
        quit(2)
        return
    root.size = Vector2i(1280, 720)
    _check_inventory()
    var saves := root.get_node("SaveManager")
    var session := root.get_node("Game")
    var key: String = saves.create_world("QA clique do meio", 1557406479, Ids.MODE_CREATIVE, 0, 3)
    if not _check(session.start_world(key), "cria mundo descartável"):
        await _finish()
        return
    var end := Time.get_ticks_msec() + 30000
    while not _ready_world() and Time.get_ticks_msec() < end:
        await process_frame
    if not _check(_ready_world(), "jogo carregado"):
        await _finish()
        return
    game = current_scene
    var p: Node3D = game.player
    var inv = game.inventory
    var interaction: Node = game.interaction
    inv.clear()
    p.set_physics_process(false)
    p.teleport(Vector3(3.5, 104.0, -3.5))
    game.world.set_block(3, 105, -6, Ids.BRICKS)
    await _aim(Vector3(3.5, 105.5, -5.5))
    _check(interaction.target.get("id") == Ids.BRICKS, "raio aponta para tijolos")
    await _mouse(MOUSE_BUTTON_MIDDLE)
    _check(inv.count_of(Ids.BRICKS) == 1 and p._held_item_id == Ids.BRICKS, "clique real pega bloco no Criativo")
    await _mouse(MOUSE_BUTTON_MIDDLE)
    _check(inv.count_of(Ids.BRICKS) == 1, "clique repetido não duplica pilha")
    await _mouse(MOUSE_BUTTON_WHEEL_DOWN)
    _check(interaction.selected == 1 and inv.count_of(Ids.BRICKS) == 1, "só girar a roda muda o slot sem pegar o bloco")
    game.set_command_mode(false)
    inv.clear()
    var before: Array = inv.serialize()
    await _mouse(MOUSE_BUTTON_MIDDLE)
    _check(inv.serialize() == before, "Sobrevivência não cria item ausente")
    inv.slots[12] = Stack.new(Ids.BRICKS, 9)
    inv.changed.emit()
    await _mouse(MOUSE_BUTTON_MIDDLE)
    _check(inv.slots[12] == null and inv.get_stack(interaction.selected).count == 9 and p._held_item_id == Ids.BRICKS, "Sobrevivência pega pilha existente sem duplicar")
    game.set_command_mode(true)
    inv.clear()
    game.world.set_block(3, 105, -6, Ids.DOOR_X_TOP_OPEN)
    await _mouse(MOUSE_BUTTON_MIDDLE)
    _check(inv.count_of(Ids.DOOR) == 1, "estado da porta retorna item registrável")
    inv.clear()
    await _aim(Vector3(3.5, 126.0, -3.5))
    await _mouse(MOUSE_BUTTON_MIDDLE)
    _check(interaction.target.is_empty() and inv.serialize() == before, "mirar no vazio não cria item")
    p.spectator = true
    await _aim(Vector3(3.5, 105.5, -5.5))
    await _mouse(MOUSE_BUTTON_MIDDLE)
    _check(inv.serialize() == before, "Espectador não pega itens")
    await _finish()
