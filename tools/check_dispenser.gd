extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Stock = preload("res://scripts/systems/industrial_stock.gd")
const Grid = preload("res://scripts/systems/energy_grid.gd")

const DEVICE := Vector3i(3, 104, -4)
const OUTPUT := Vector3i(4, 104, -4)
const BATTERY := Vector3i(3, 104, -3)
const SWITCH := Vector3i(1, 104, -4)
const CABLE := Vector3i(2, 104, -4)
var game: Node
var _count := 0
var _failed := 0

func _initialize() -> void:
    _run.call_deferred()

func _check(ok: bool, title: String) -> bool:
    print("PASS " if ok else "FAIL ", title)
    _count += 1
    _failed += int(not ok)
    return ok

func _wait(predicate: Callable, ms := 2300) -> bool:
    var end := Time.get_ticks_msec() + ms
    while not predicate.call() and Time.get_ticks_msec() < end:
        await process_frame
    return predicate.call()

func _world_ready() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and bool(current_scene.get("started"))

func _block(cell: Vector3i, id: int) -> bool:
    return game.world.set_block(cell.x, cell.y, cell.z, id)

func _at(cell: Vector3i) -> int:
    return game.world.get_block(cell.x, cell.y, cell.z)

func _pulse(cell: Vector3i = DEVICE) -> bool:
    var row: Dictionary = game.industry.get_row(DEVICE)
    return game.industry.manual(cell) and await _wait(func(): return not row.pulse and not row.message.is_empty())

func _finish() -> void:
    root.get_node("Sfx").stop_playback()
    await create_timer(.25).timeout
    print("DISPENSADOR %d/%d" % [_count - _failed, _count])
    quit(int(_failed > 0))

func _click(button: MouseButton, at := Vector2.ZERO) -> void:
    var motion := InputEventMouseMotion.new()
    motion.position = at
    motion.global_position = at
    root.push_input(motion, true)
    var e := InputEventMouseButton.new()
    e.position = at
    e.global_position = at
    e.button_index = button
    e.pressed = true
    root.push_input(e, true)
    var release := e.duplicate() as InputEventMouseButton
    release.pressed = false
    root.push_input(release, true)
    await physics_frame
    await physics_frame

func _run() -> void:
    var dir := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not dir.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(dir + "/"):
        quit(2)
        return
    root.size = Vector2i(1280, 720)
    var saves := root.get_node("SaveManager")
    var session := root.get_node("Game")
    var id: String = saves.create_world("QA Dispensador", 1557406479, Ids.MODE_CREATIVE, 0, 3)
    if not _check(session.start_world(id) and await _wait(_world_ready, 30000), "mundo descartável ativo"):
        await _finish()
        return
    game = current_scene
    game.player.set_physics_process(false)
    game.world.set_process(false)
    for x in range(1, 14):
        for z in range(-5, -2):
            _block(Vector3i(x, 103, z), Ids.STONE)
    var industry: Node = game.industry
    _check(_block(DEVICE, Ids.ENERGY_MODULE) and industry.register(DEVICE, "dispenser", 1)
        and _block(BATTERY, Ids.ENERGY_MODULE) and _block(SWITCH, Ids.ENERGY_MODULE)
        and industry.register(SWITCH, "switch", 1) and _block(CABLE, Ids.SLAB)
        and industry.register(CABLE, "cable", 1), "dispositivo, alavanca, cabo e bateria reais")
    game.energy.cycle(BATTERY)
    game.energy.cycle(BATTERY)
    game.energy.add_alchemical_charge(BATTERY, 10)
    _check(await _wait(func(): return int(industry.available_charge(DEVICE)) == 10), "bateria alimenta a máquina")
    var row: Dictionary = industry.get_row(DEVICE)
    Stock.put(row.input, Ids.DIRT, 2)
    var p: Node3D = game.player
    p.teleport(Vector3(3.5, 104, -6.2))
    var offset: Vector3 = Vector3(DEVICE) + Vector3(.5, .5, .5) - p.eye_position()
    p.rotation.y = atan2(-offset.x, -offset.z)
    p.head.rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())
    await _click(MOUSE_BUTTON_RIGHT)
    var ui: Control = game.inv_ui
    var grid: GridContainer = ui.find_child("DispenserGrid", true, false)
    var slots: Array = row.slots
    if not _check(ui.visible and ui.mode == ui.MODE_DISPENSER and is_instance_valid(grid)
            and grid.columns == 3 and grid.get_child_count() == 9, "clique abre grade real 3×3 acima da mochila"):
        await _finish()
        return
    _check(slots[0].id == Ids.DIRT and slots[0].count == 2 and row.input.is_empty(), "estoque legado migra uma única vez")
    game.inventory.slots[9] = Stack.new(Ids.WATER_BUCKET)
    game.inventory.changed.emit()
    await process_frame
    var pocket: Control = ui._views[0]
    await _click(MOUSE_BUTTON_LEFT, pocket.get_global_rect().get_center())
    await _click(MOUSE_BUTTON_LEFT, grid.get_child(6).get_global_rect().get_center())
    _check(slots[6] != null and slots[6].id == Ids.WATER_BUCKET and game.inventory.slots[9] == null, "cliques transferem balde da mochila para espaço escolhido")
    ui.close()
    _check(not ui.visible and p.input_enabled, "fecha e restaura os controles mesmo no primeiro inventário aberto")
    var drops_before: int = game.drops.get_child_count()
    _check(industry.manual(SWITCH) and await _wait(func(): return slots[0] != null and slots[0].count == 1), "flanco da alavanca ejeta primeira pilha")
    await create_timer(.32).timeout
    _check(slots[0].count == 1 and not ui.visible and game.drops.get_child_count() == drops_before + 1, "sinal alto não repete nem abre inventário")
    slots[0] = null
    _check(await _pulse() and _at(OUTPUT) == Ids.WATER and slots[6].id == Ids.BUCKET, "balde cheio cria uma fonte e fica vazio")
    _check(await _pulse() and _at(OUTPUT) == Ids.AIR and slots[6].id == Ids.WATER_BUCKET, "balde vazio recolhe fonte e fica cheio")
    _block(OUTPUT, Ids.STONE)
    var charged: int = game.energy.charge_at(BATTERY)
    _check(await _pulse() and slots[6].id == Ids.WATER_BUCKET and game.energy.charge_at(BATTERY) == charged, "balde bloqueado não gasta item nem carga")
    _block(OUTPUT, Ids.AIR)
    slots[6] = null
    slots[8] = Stack.new(Ids.ARROW, 3)
    var enemy: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.COW, Vector3(8.5, 104, -3.5))
    enemy.set_physics_process(false)
    charged = game.energy.charge_at(BATTERY)
    var before: float = enemy.hp
    var wall := Vector3i(6, 104, -4)
    _block(wall, Ids.STONE)
    _check(await _pulse() and enemy.hp == before and slots[8].count == 2, "flecha não atravessa parede")
    _block(wall, Ids.AIR)
    _check(industry.manual(SWITCH) and await _wait(func(): return not row.last_input), "linha de sinal cai sem disparar")
    _check(industry.manual(SWITCH) and await _wait(func(): return enemy.hp < before) and slots[8].count == 1
        and game.energy.charge_at(BATTERY) == charged - 2, "um pulso de alavanca pelo cabo dispara uma flecha e acerta")
    _block(OUTPUT, Ids.STONE)
    _check(await _pulse() and slots[8].count == 1, "bocal bloqueado segura a flecha")
    _block(OUTPUT, Ids.AIR)
    _check(game.save_game(), "salva grade de dispensador")
    session.return_to_menu()
    await scene_changed
    _check(session.start_world(id) and await _wait(_world_ready, 30000), "reabre o mundo")
    game = current_scene
    var restored: Array = game.industry.get_row(DEVICE).slots
    _check(restored.size() == 9 and restored[8] != null and restored[8].id == Ids.ARROW and restored[8].count == 1
        and restored[0] == null, "posição e quantidade da pilha persistem sem duplicar")
    await _finish()
