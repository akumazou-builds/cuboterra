extends SceneTree
## Cliques reais de interface, sem entregar inventário ou salvar no perfil do usuário.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Slot = preload("res://scripts/ui/slot_view.gd")
var checks := 0
var failed := 0
var inventory_changes := 0
var ui: Control
var game: Node


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, message: String) -> bool:
    checks += 1
    failed += int(not ok)
    print("PASS " if ok else "FAIL ", message)
    return ok


func _ready_world() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" \
        and bool(current_scene.get("started"))


func _move_mouse(p: Vector2) -> void:
    var e := InputEventMouseMotion.new()
    e.position = p
    e.global_position = p
    root.push_input(e, true)


func _number(code: Key, point: Vector2) -> void:
    _move_mouse(point)
    var event := InputEventKey.new()
    event.keycode = code
    event.physical_keycode = code
    event.pressed = true
    root.push_input(event, true)
    event.pressed = false
    root.push_input(event, true)


func _button(button: MouseButton, p: Vector2, factor := 1.0, mask := 0) -> void:
    _move_mouse(p)
    var press := InputEventMouseButton.new()
    press.button_index = button
    press.pressed = true
    press.position = p
    press.global_position = p
    press.factor = factor
    press.button_mask = mask
    root.push_input(press, true)
    var release: InputEventMouseButton = press.duplicate()
    release.pressed = false
    root.push_input(release, true)


func _finish() -> void:
    root.get_node("Sfx").stop_playback()
    await create_timer(.25, true, false, true).timeout
    print("INVENTÁRIO: %d/%d" % [checks - failed, checks])
    quit(int(failed != 0))


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        printerr("Use XDG_DATA_HOME descartável em /tmp.")
        quit(2)
        return
    root.size = Vector2i(1280, 720)
    var saves := root.get_node("SaveManager")
    var key: String = saves.create_world("QA inventário", 1557406479, Ids.MODE_CREATIVE, 0, 3)
    if not _check(root.get_node("Game").start_world(key), "cria mundo Criativo"):
        await _finish()
        return
    var until := Time.get_ticks_msec() + 30000
    while not _ready_world() and Time.get_ticks_msec() < until:
        await process_frame
    if not _check(_ready_world(), "cena de jogo pronta"):
        await _finish()
        return
    game = current_scene
    ui = game.inv_ui
    var inventory = game.inventory
    inventory.clear()
    game._on_open_ui(ui.MODE_INVENTORY, Vector3i.ZERO)
    await process_frame
    await process_frame
    var scroll: ScrollContainer = ui._catalog_scroll
    var grid: GridContainer = ui._catalog_grid
    var first: Slot = grid.get_child(0)
    var point := first.get_global_rect().get_center()
    _move_mouse(point)
    _check(ui.visible and root.gui_get_hovered_control() == first, "ponteiro em slot real da lista rolável")
    inventory.changed.connect(func() -> void: inventory_changes += 1)
    var empty: Array = inventory.serialize()
    _button(MOUSE_BUTTON_WHEEL_DOWN, point)
    await process_frame
    await process_frame
    _check(inventory.serialize() == empty and ui.cursor == null and inventory_changes == 0, "roda para baixo não coleta nem notifica inventário")
    _check(scroll.scroll_vertical > 0, "roda sobre o item rola a lista para baixo")
    var down: int = scroll.scroll_vertical
    _button(MOUSE_BUTTON_WHEEL_UP, point)
    await process_frame
    await process_frame
    _check(inventory.serialize() == empty and ui.cursor == null, "roda para cima não coleta")
    _check(scroll.scroll_vertical < down, "roda sobre o item rola a lista para cima")

    scroll.scroll_vertical = 0
    inventory.clear()
    await process_frame
    var item: int = first.get_meta("palette_id")
    _button(MOUSE_BUTTON_MIDDLE, point)
    _button(MOUSE_BUTTON_XBUTTON1, point)
    _check(inventory.count_of(item) == 0, "cliques do meio e lateral não coletam")
    _button(MOUSE_BUTTON_RIGHT, point)
    _check(inventory.count_of(item) == 1, "direito continua coletando uma unidade")
    inventory.clear()
    _button(MOUSE_BUTTON_LEFT, point)
    _check(inventory.count_of(item) == first.stack.count, "esquerdo continua coletando uma pilha")

    var occupied: Slot = ui._views[0]
    var stash := occupied.get_global_rect().get_center()
    var before: Array = inventory.serialize()
    inventory_changes = 0
    _button(MOUSE_BUTTON_WHEEL_DOWN, stash)
    _check(inventory.serialize() == before and ui.cursor == null and inventory_changes == 0,
        "scroll na mochila não move item nem muda seu próximo clique")
    # Slots vazios também participam da troca, respeitando as restrições.
    inventory.clear()
    var blade := Stack.new(Ids.SWORD_IRON, 1, 18, 2)
    inventory.slots[0] = blade
    inventory.changed.emit()
    _number(KEY_1, stash)
    _check(inventory.slots[0] == null and inventory.slots[9] == blade
        and blade.durability == 18 and blade.protection == 2, "1 sobre mochila vazia guarda a pilha com seus atributos")
    inventory.slots[0] = null
    inventory.slots[9] = blade
    inventory.changed.emit()
    _number(KEY_1, stash)
    _check(inventory.slots[0] == blade and inventory.slots[9] == null, "1 sobre mochila ocupada devolve a mesma pilha")

    var helmet := Stack.new(Ids.ARMOR_FIRST + Ids.ARMOR_PIECES)
    inventory.slots[1] = helmet
    inventory.changed.emit()
    var head: Control = ui._views[28]
    _number(KEY_1, head.get_global_rect().get_center())
    _check(inventory.slots[0] == blade and inventory.slots[inventory.ARMOR_START] == null,
        "atalho não equipa espada no slot de capacete")
    _number(KEY_2, head.get_global_rect().get_center())
    _check(inventory.slots[1] == null and inventory.slots[inventory.ARMOR_START] == helmet,
        "atalho equipa capacete no slot vazio correto")

    ui._query.text = str(item)
    ui._filter_catalog()
    var results := grid.get_children().filter(func(slot): return slot.visible)
    _check(results.size() == 1 and results[0] == first, "busca por ID não mistura números com dígitos em comum")
    ui._query.text = ""
    ui._filter_catalog()
    _check(grid.get_children().all(func(slot): return slot.visible), "limpar a busca restaura a lista completa")

    ui.close()
    var furnace_pos := Vector3i(0, 110, 0)
    game._on_open_ui(ui.MODE_FURNACE, furnace_pos)
    await process_frame
    await process_frame
    var out: Control = ui._extra_views[2]
    _number(KEY_1, out.get_global_rect().get_center())
    _check(inventory.slots[0] == blade and ui._furnace.slots[2] == null,
        "atalho nunca deposita na saída vazia da fornalha")
    var fuel: Control = ui._extra_views[1]
    _number(KEY_1, fuel.get_global_rect().get_center())
    _check(inventory.slots[0] == blade and ui._furnace.slots[1] == null,
        "atalho não coloca item incompatível no combustível")
    var coal := Stack.new(Ids.COAL, 5)
    inventory.slots[2] = coal
    inventory.changed.emit()
    _number(KEY_3, fuel.get_global_rect().get_center())
    _check(inventory.slots[2] == null and ui._furnace.slots[1] == coal,
        "atalho preenche o slot de combustível com carvão")
    ui.close()
    await _finish()
