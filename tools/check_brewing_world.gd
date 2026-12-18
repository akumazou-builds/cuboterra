extends SceneTree
## Joga em um save isolado. Mira e botões do mouse são entradas Godot reais;
## os botões do menu executam seus callbacks nativos, sem teste de janela.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Stats = preload("res://scripts/player/player_stats.gd")

const STATION := Vector3i(-4, 100, -7)
const PLAIN_POT := Vector3i(-1, 100, -7)
const TANK := Vector3i(2, 100, -7)
const POTIONS := [Ids.POTION_HEAL, Ids.POTION_BREATH, Ids.POTION_WARD]
const INGREDIENTS := {
    Ids.GLASS_BOTTLE: 3, Ids.HONEYCOMB: 1, Ids.BERRIES: 1,
    Ids.MUSHROOM_BROWN: 1, Ids.BLUE_FLOWER: 1, Ids.IRON_INGOT: 1, Ids.MUSHROOM_RED: 1,
}

var checks := 0
var failures := 0
var manager: Node
var saves: Node
var scene: Node
var voxel: Node
var player: Node3D
var interaction: Node
var brewing: Node
var inventory
var stats
var world_id := ""


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> bool:
    print("PASS " if ok else "FAIL ", label)
    checks += 1
    failures += int(not ok)
    return ok


func _wait(predicate: Callable, timeout_ms := 3800) -> bool:
    var end := Time.get_ticks_msec() + timeout_ms
    while Time.get_ticks_msec() < end:
        if predicate.call():
            return true
        await process_frame
    return predicate.call()


func _world_ready() -> bool:
    return (is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn"
        and bool(current_scene.get("started")))


func _menu_ready() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/main_menu.tscn"


func _bind_scene() -> bool:
    if not await _wait(_world_ready, 18000):
        return _check(false, "mundo solo carregou")
    scene = current_scene
    voxel = scene.get("world")
    player = scene.get("player")
    interaction = scene.get("interaction")
    brewing = scene.get("brewing")
    inventory = scene.get("inventory")
    stats = scene.get("stats")
    return _check(is_instance_valid(brewing) and interaction.brewing_enabled and not scene.get("creative"),
        "mundo real solo em Sobrevivência inicializou a bancada")


func _block(cell: Vector3i) -> int:
    return voxel.get_block(cell.x, cell.y, cell.z)


func _put(cell: Vector3i, block_id: int) -> bool:
    return _block(cell) == block_id or voxel.set_block(cell.x, cell.y, cell.z, block_id)


func _fixture() -> bool:
    if not await _wait(func() -> bool: return voxel.is_simulation_active(-5, -10) and voxel.is_simulation_active(3, -5)):
        return false
    for x in range(-6, 5):
        for z in range(-11, -4):
            if not _put(Vector3i(x, 99, z), Ids.STONE):
                return false
    for dy in range(4):
        for dx in range(-1, 2):
            for dz in range(-1, 2):
                if dx == 0 and dz == 0:
                    continue
                if not _put(TANK + Vector3i(dx, dy, dz), Ids.STONE):
                    return false
    for dy in range(4):
        if not _put(TANK + Vector3i(0, dy, 0), Ids.WATER):
            return false
    return _put(PLAIN_POT, Ids.POT) and _block(STATION) == Ids.AIR


func _aim(feet: Vector3, point: Vector3) -> void:
    player.call("teleport", feet)
    var offset: Vector3 = point - Vector3(player.call("eye_position"))
    player.rotation.y = atan2(-offset.x, -offset.z)
    player.get("head").rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())


func _feet_of(cell: Vector3i) -> Vector3:
    return Vector3(cell) + Vector3(0.5, 0.002, -1.5)


func _aim_at_pot(cell: Vector3i) -> void:
    _aim(_feet_of(cell), Vector3(cell) + Vector3(0.5, 0.32, 0.5))


func _target(cell: Vector3i) -> bool:
    return interaction.get("target").get("pos") == cell


func _mouse(button: MouseButton, pressed: bool) -> void:
    var event := InputEventMouseButton.new()
    event.button_index = button
    event.pressed = pressed
    Input.parse_input_event(event)


func _right_click() -> void:
    _mouse(MOUSE_BUTTON_RIGHT, true)
    await create_timer(0.075, true, false, true).timeout
    _mouse(MOUSE_BUTTON_RIGHT, false)
    await process_frame


func _popup() -> Window:
    return brewing.get_node_or_null("BrewingMenu") as Window


func _visible_popup() -> bool:
    var popup := _popup()
    return is_instance_valid(popup) and popup.visible


func _make_station() -> bool:
    interaction.set_active_hand(0)
    interaction.select(0)
    inventory.slots[0] = Stack.new(Ids.BREWING_STAND, 1)
    inventory.changed.emit()
    _aim(_feet_of(STATION), Vector3(STATION) + Vector3(0.5, -0.04, 0.5))
    if not _check(await _wait(func() -> bool:
            return _target(STATION + Vector3i.DOWN) and interaction.get("target").get("normal") == Vector3i.UP),
            "mira real encontrou o topo do apoio sólido"):
        return false
    await _right_click()
    if not _check(_block(STATION) == Ids.POT and scene.is_brewing_station(STATION)
            and inventory.count_of(Ids.BREWING_STAND) == 0,
            "clique direito consome kit e registra a bancada no caldeirão"):
        return false
    _aim_at_pot(PLAIN_POT)
    if not _check(await _wait(func() -> bool: return _target(PLAIN_POT)), "mira encontrou o vaso sem registro"):
        return false
    await _right_click()
    if not _check(not scene.is_brewing_station(PLAIN_POT) and not _visible_popup()
            and not brewing.brew_at(PLAIN_POT, inventory, Ids.POTION_HEAL, true),
            "vaso comum não abre menu nem prepara poção, mesmo no Criativo"):
        return false
    for id: int in INGREDIENTS:
        if inventory.add_item(id, INGREDIENTS[id]) != 0:
            return false
    return true


func _open_with_click() -> bool:
    # Quatro slots livres na ponta do hotbar nesta fixture; select() não injeta alvo.
    interaction.select(8)
    _aim_at_pot(STATION)
    if not await _wait(func() -> bool: return _target(STATION)):
        return false
    await _right_click()
    return await _wait(_visible_popup)


func _brew_three() -> bool:
    if not _check(await _open_with_click() and paused and not player.get("input_enabled"),
            "clique abre o diálogo real e pausa movimentação"):
        return false
    var popup := _popup()
    for id: int in POTIONS:
        var button := popup.find_child("Brew_%d" % id, true, false) as Button
        if not _check(is_instance_valid(button) and not button.disabled, "fórmula %d disponível com ingredientes" % id):
            return false
        button.pressed.emit()
        if not _check(inventory.count_of(id) == 1 and button.disabled, "botão %d prepara uma poção, sem duplicar" % id):
            return false
    var ingredients_gone := true
    for id: int in INGREDIENTS:
        ingredients_gone = ingredients_gone and inventory.count_of(id) == 0
    var before: Array = inventory.serialize()
    if not _check(ingredients_gone and not brewing.brew_at(STATION, inventory, Ids.POTION_HEAL)
            and before == inventory.serialize(), "sem insumos, bancada recusa atomicamente e mantém o inventário"):
        return false
    popup.confirmed.emit()
    return _check(await _wait(func() -> bool: return not _visible_popup() and not paused and player.get("input_enabled")),
        "fechar diálogo devolve controles")


func _select(id: int) -> bool:
    for slot in range(9):
        var stack = inventory.get_stack(slot)
        if stack != null and stack.id == id:
            interaction.select(slot)
            return true
    return false


func _tank_feet() -> Vector3:
    return Vector3(TANK) + Vector3(0.5, 0.06, 0.5)


func _submerge() -> bool:
    player.call("teleport", _tank_feet())
    return await _wait(func() -> bool: return bool(player.get("head_in_water")), 1900)


func _drink_three() -> bool:
    if not _check(_select(Ids.POTION_HEAL), "cura preparada está no hotbar"):
        return false
    await _right_click()
    if not _check(inventory.count_of(Ids.POTION_HEAL) == 1 and is_equal_approx(stats.health, Stats.MAX_HEALTH),
            "clique com vida cheia não gasta a poção"):
        return false
    stats.damage(8.0, true)
    var missing: float = stats.health
    await _right_click()
    if not _check(is_equal_approx(stats.health, missing + 6.0) and inventory.count_of(Ids.POTION_HEAL) == 0
            and inventory.count_of(Ids.GLASS_BOTTLE) == 1,
            "cura recupera seis pontos e devolve frasco vazio"):
        return false
    if not _check(await _submerge(), "cabeça dentro d'água no tanque de teste"):
        return false
    var before: float = stats.air
    await create_timer(0.50).timeout
    if not _check(stats.air < before - 0.20, "sem efeito, o jogador realmente perde ar submerso"):
        return false
    if not _check(_select(Ids.POTION_BREATH), "fôlego preparado está no hotbar"):
        return false
    await _right_click()
    if not _check(stats.breath_seconds > 28.0 and is_equal_approx(stats.air, Stats.MAX_AIR)
            and inventory.count_of(Ids.GLASS_BOTTLE) == 2,
            "fôlego inicia 30 s, enche o ar e devolve o frasco"):
        return false
    await create_timer(0.65).timeout
    if not _check(bool(player.get("head_in_water")) and is_equal_approx(stats.air, Stats.MAX_AIR),
            "fôlego impede perda de ar enquanto a cabeça continua submersa"):
        return false
    _aim_at_pot(STATION)
    if not _check(_select(Ids.POTION_WARD), "resistência preparada está no hotbar"):
        return false
    await _right_click()
    var warded: float = stats.health
    var damage_applied: bool = stats.damage(5.0, true)
    return _check(damage_applied and is_equal_approx(warded - stats.health, 4.0)
        and stats.ward_seconds > 18.0 and inventory.count_of(Ids.GLASS_BOTTLE) == 3,
        "resistência inicia 20 s, reduz dano de 5 para 4 e devolve o terceiro frasco")


func _reopen() -> bool:
    scene.call("_leave_to_menu")
    if not _check(await _wait(_menu_ready), "sair pelo jogo retorna ao menu e grava a bancada"):
        return false
    var registry: Dictionary = saves.load_entities(world_id).get("brewing_stands", {})
    var entries: Array = registry.get("cells", [])
    var saved_player: Dictionary = saves.load_meta(world_id).get("player", {})
    var effects: Dictionary = saved_player.get("brewing_effects", {})
    var row: Array = entries.front() if entries.size() == 1 and entries.front() is Array else []
    var registered := row.size() == 3 and Vector3i(int(row[0]), int(row[1]), int(row[2])) == STATION
    if not _check(registered and float(effects.get("breath", 0.0)) > 0.0 and float(effects.get("ward", 0.0)) > 0.0,
            "save guarda só a bancada marcada e os tempos restantes"):
        return false
    if not _check(manager.start_world(world_id), "abre o mesmo ID do disco") or not await _bind_scene():
        return false
    if not _check(scene.is_brewing_station(STATION) and _block(PLAIN_POT) == Ids.POT
            and not scene.is_brewing_station(PLAIN_POT) and inventory.count_of(Ids.GLASS_BOTTLE) == 3,
            "bancada volta sem converter vaso comum; os três frascos sobrevivem ao reload"):
        return false
    if not _check(stats.breath_seconds > 0.0 and stats.breath_seconds <= float(effects.breath)
            and stats.ward_seconds > 0.0 and stats.ward_seconds <= float(effects.ward),
            "reabrir restaura efeitos ativos, não reinicia seus temporizadores"):
        return false
    if not _check(await _open_with_click(), "bancada reaberta também abre pelo clique"):
        return false
    _popup().confirmed.emit()
    return await _wait(func() -> bool: return not paused and player.get("input_enabled"))


func _expiry_and_break() -> bool:
    var scale := Engine.time_scale
    Engine.time_scale = 8.0
    var expired := await _wait(func() -> bool: return stats.ward_seconds == 0.0 and stats.breath_seconds == 0.0, 8000)
    Engine.time_scale = scale
    if not _check(expired, "os dois timers expiram sem permanecer no jogador"):
        return false
    var hp: float = stats.health
    if not _check(stats.damage(5.0, true) and is_equal_approx(hp - stats.health, 5.0),
            "sem resistência, o mesmo dano volta a 5"):
        return false
    interaction.set_active_hand(0)
    interaction.select(7)
    inventory.slots[7] = Stack.new(Ids.PICK_IRON)
    inventory.changed.emit()
    _aim_at_pot(STATION)
    if not await _wait(func() -> bool: return _target(STATION)):
        return _check(false, "mira encontra bancada antes da quebra")
    _mouse(MOUSE_BUTTON_LEFT, true)
    var removed := await _wait(func() -> bool: return _block(STATION) == Ids.AIR, 4500)
    _mouse(MOUSE_BUTTON_LEFT, false)
    if not _check(removed and not scene.is_brewing_station(STATION) and _block(PLAIN_POT) == Ids.POT,
            "quebra real remove o registro da bancada e preserva o vaso vizinho"):
        return false
    var drops: Node = scene.get("drops")
    # Os itens caem no local da quebra; aproximação técnica em plataforma segura.
    player.call("teleport", Vector3(STATION) + Vector3(0.5, 0.06, 0.5))
    return _check(is_instance_valid(drops) and await _wait(func() -> bool: return inventory.count_of(Ids.BREWING_STAND) == 1)
        and inventory.count_of(Ids.POT) == 0, "ao coletar, a quebra devolve um kit, não um vaso")


func _run() -> void:
    var disposable := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var userdata := ProjectSettings.globalize_path("user://").simplify_path()
    if not disposable.begins_with("/tmp/") or not userdata.begins_with(disposable + "/"):
        printerr("Use XDG_DATA_HOME descartável dentro de /tmp.")
        quit(2)
        return
    manager = root.get_node("Game")
    saves = root.get_node("SaveManager")
    world_id = saves.create_world("QA Bancada de Poções", 1557406479, Ids.MODE_SURVIVAL, 1, 3)
    var ok := _check(not world_id.is_empty() and manager.start_world(world_id), "mundo novo Fácil inicia pela entrada real")
    if ok:
        ok = await _bind_scene() and _check(await _fixture(), "plataforma, vaso comum e tanque de teste preparados")
    if ok:
        ok = await _make_station() and await _brew_three() and await _drink_three() and await _reopen() and await _expiry_and_break()
    if ok:
        scene.call("_leave_to_menu")
        ok = _check(await _wait(_menu_ready) and not saves.load_entities(world_id).has("brewing_stands"),
            "saída final não grava referência órfã à bancada quebrada")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.30, true, false, true).timeout
    print("Poções em jogo: %d verificações, %d falhas" % [checks, failures])
    quit(int(not ok))
