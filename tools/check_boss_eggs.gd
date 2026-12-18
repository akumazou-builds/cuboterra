extends SceneTree
## Usa os cliques do jogador e a cena real, em um perfil descartável.
const Ids = preload("res://scripts/core/ids.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const PAD := Vector3i(1, 103, -7)
const SCRIPTS := ["brocaco", "dona_brota", "vitral_boss", "barao_boss", "ferrum_boss", "ardelume_boss", "odran_boss"]
var scene: Node
var world: Node
var player: Node
var input: Node
var checks := 0
var fails := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> bool:
    checks += 1
    fails += int(not ok)
    print("PASS " if ok else "FAIL ", label)
    return ok


func _wait(test: Callable, timeout_ms := 4000) -> bool:
    var end := Time.get_ticks_msec() + timeout_ms
    while not test.call() and Time.get_ticks_msec() < end:
        await process_frame
    return test.call()


func _click() -> void:
    var e := InputEventMouseButton.new()
    e.button_index = MOUSE_BUTTON_RIGHT
    e.pressed = true
    Input.parse_input_event(e)
    for i in range(3):
        await physics_frame
    e = InputEventMouseButton.new()
    e.button_index = MOUSE_BUTTON_RIGHT
    Input.parse_input_event(e)
    await physics_frame


func _point_at_pad() -> void:
    player.teleport(Vector3(PAD) + Vector3(.5, .012, -2.5))
    var offset: Vector3 = Vector3(PAD) + Vector3(.5, -.03, .5) - player.eye_position()
    player.rotation.y = atan2(-offset.x, -offset.z)
    player.head.rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())


func _is_aimed() -> bool:
    return input.target.get("pos") == PAD + Vector3i.DOWN and input.target.get("normal") == Vector3i.UP


func _select_item(id: int) -> void:
    scene.inventory.slots[7] = Stack.new(id, 1)
    scene.inventory.changed.emit()
    input.select(7)


func _finish() -> void:
    root.get_node("Sfx").stop_playback()
    await create_timer(.24, true, false, true).timeout
    print("OVOS DE CHEFE: %d/%d" % [checks - fails, checks])
    quit(int(fails != 0))


func _world_ready() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" \
        and bool(current_scene.get("started"))


func _run() -> void:
    var data_home := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not data_home.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(data_home + "/"):
        printerr("Use XDG_DATA_HOME descartável em /tmp.")
        quit(2)
        return
    var save := root.get_node("SaveManager")
    var id: String = save.create_world("QA Ovos", 1557406479, Ids.MODE_CREATIVE, 0, 3)
    if not _check(root.get_node("Game").start_world(id), "inicia mundo Criativo"):
        await _finish()
        return
    if not _check(await _wait(_world_ready, 30000), "cena de jogo iniciou"):
        await _finish()
        return
    scene = current_scene
    world = scene.world
    input = scene.interaction
    player = scene.player
    if not _check(await _wait(func() -> bool: return world.is_simulation_active(PAD.x, PAD.z)), "região da arena ativa"):
        await _finish()
        return
    for dx in range(-5, 6):
        for dz in range(-5, 6):
            world.set_block(PAD.x + dx, PAD.y - 1, PAD.z + dz, Ids.PLANKS)
            for dy in range(3):
                world.set_block(PAD.x + dx, PAD.y + dy, PAD.z + dz, Ids.AIR)
    _point_at_pad()
    if not _check(await _wait(_is_aimed), "mira encontra piso de arena construída"):
        await _finish()
        return

    var original_progress: Dictionary = scene.meta.duplicate(true)
    var original_encounter: Node3D = scene.mobs.encounter_actor
    var health: float = scene.stats.health
    for index in SCRIPTS.size():
        var egg := Ids.BOSS_EGG_FIRST + index
        var label := Items.raw_item_name(egg)
        _point_at_pad()
        await _wait(_is_aimed)
        _select_item(egg)
        await _click()
        await _wait(func() -> bool: return is_instance_valid(scene.mobs.practice_actor) and scene.mobs.practice_actor.hp > 0.0, 150)
        var actor: Node3D = scene.mobs.practice_actor
        if not _check(is_instance_valid(actor) and actor.get_script().resource_path.get_file().get_basename() == SCRIPTS[index],
                label + " invoca o ator real pelo clique"):
            print("Diagnóstico: ", input.target, " egg=", scene.inventory.slots[7].id, " player=", player.global_position, " actor=", actor)
            continue
        _check(scene.inventory.slots[7].count == 1 and scene.mobs.encounter_actor == original_encounter,
            label + " reutilizável sem substituir encontros naturais")
        if index == 0:
            _select_item(Ids.STONE)
            await _click()
            _check(scene.mobs.cell_blocked(PAD) and world.get_block(PAD.x, PAD.y, PAD.z) == Ids.AIR,
                "clique real não coloca pedra dentro de um chefe vivo")
            _select_item(egg)
            await _click()
            var replacement: Node3D = scene.mobs.practice_actor
            _check(is_instance_valid(replacement) and replacement != actor,
                "o ovo ainda pode trocar o chefe no mesmo piso")
            if is_instance_valid(replacement):
                actor = replacement
        var aim := actor.global_position + Vector3.UP
        var start: Vector3 = aim - Vector3.BACK * 3.0
        _check(scene.mobs.raycast_mob(start, Vector3.BACK, 4.5).get("mob") == actor,
            label + " entra na mira de combate")
        actor.set_physics_process(false)
        # Avanço determinístico no ator real. O Barão precisa do alvo junto à água.
        if index == 3:
            player.teleport(Vector3(PAD) + Vector3(.5, .1, -3.5))
        var phases := {}
        for tick in range(120):
            actor._physics_process(.05)
            phases[actor.phase] = true
        _check(phases.size() > 1 and is_equal_approx(scene.stats.health, health),
            label + " executa fases de combate sem ferir no Criativo: " + str(phases.keys()))
        actor.phase = &"stunned" if index == 0 or index == 1 else &"exposed"
        actor.hurt(10000, player.global_position)
        _check(actor.hp <= 0.0 and scene.meta == original_progress,
            label + " pode ser derrotado sem editar progresso")
    scene.set_command_mode(false)
    _check(scene.mobs.practice_actor == null, "sair do Criativo remove o duelo de teste")
    _point_at_pad()
    await _wait(_is_aimed)
    _select_item(Ids.BOSS_EGG_FIRST)
    await _click()
    _check(scene.mobs.practice_actor == null and scene.inventory.slots[7].count == 1,
        "em Sobrevivência, não invoca e não consome")
    await _finish()
