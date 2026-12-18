extends RefCounted
## Defende a travessia Normal por Input. O alvo de movimento continua o
## mesmo marco seco; quando há tiro livre, rosto/escudo miram o hostil e
## W/A/S/D passam a conduzir de lado ou de costas até o próximo marco.
const Ids = preload("res://scripts/core/ids.gd")
const Rest = preload("res://tools/phase5_full_journey_rest.gd")
const MOVE := ["move_left", "move_right", "move_forward", "move_back"]

var driver: SceneTree
var game: Node3D
var threat: Node3D
var guarded := false
var next_sample := 0
var next_hit := 0
var next_meal := 0
var hits := 0
var meals := 0
var start_durability := -1


func _init(scene: SceneTree) -> void:
    driver = scene
    game = scene.game
    start_durability = _durability()


func _durability() -> int:
    var bag = game.inventory
    var shield = bag.get_stack(bag.OFF_HAND)
    return shield.durability if shield != null and shield.id == Ids.SHIELD else 0


func _guard(active: bool) -> void:
    if active == guarded:
        return
    guarded = active
    var ev := InputEventKey.new()
    ev.physical_keycode = KEY_R
    ev.pressed = active
    Input.parse_input_event(ev)


func _clear_axes() -> void:
    for action: String in MOVE:
        Input.action_release(action)


func close() -> void:
    _guard(false)
    _clear_axes()
    print("JOURNEY CORREDOR AÇÕES escudo_usado=", start_durability - _durability(), " revide=", hits,
        " refeições=", meals, " hp=", game.stats.health, " fome=", game.stats.hunger)


func _visible_pressure() -> Node3D:
    var feet: Vector3 = game.player.global_position
    var found: Node3D
    var best := 15.0
    for mob in game.mobs.mobs:
        if not is_instance_valid(mob) or mob.hp <= 0.0:
            continue
        var p: Vector3 = mob.global_position
        var flat := Vector2(p.x - feet.x, p.z - feet.z).length()
        if flat < 0.05 or flat >= best or flat > (14.0 if mob.skeleton else 2.6)             or absf(p.y - feet.y) >= (7.0 if mob.skeleton else 1.25):
            continue
        # Observa linha de alcance real (do olho do hostil ao corpo);
        # não consulta sua intenção ou mexe na frequência de ataque.
        var start := p + Vector3.UP * 1.10
        var direction := feet + Vector3.UP - start
        if not game.world.raycast(start, direction, direction.length(), true).is_empty():
            continue
        best = flat
        found = mob
    return found


func _walk_axis(toward: Vector2, player: Node3D) -> void:
    var right := Vector2(player.global_basis.x.x, player.global_basis.x.z).normalized()
    var forward := Vector2(-player.global_basis.z.x, -player.global_basis.z.z).normalized()
    var local_x := right.dot(toward)
    var local_z := forward.dot(toward)
    for i in MOVE.size():
        var amount: float = [-local_x, local_x, local_z, -local_z][i]
        if amount > 0.02:
            Input.action_press(MOVE[i], amount)
        else:
            Input.action_release(MOVE[i])


func move_cell(cell: Vector3i) -> bool:
    var goal: Vector3 = driver.feet(cell)
    var player = game.player
    for i in 370:
        if game.stats.dead or player.flying:
            break
        var now := Time.get_ticks_msec()
        if now >= next_sample:
            next_sample = now + 96
            threat = _visible_pressure()
        var at: Vector3 = player.global_position
        var aim := Vector2(goal.x - at.x, goal.z - at.z)
        var pressed := is_instance_valid(threat) and _durability() > 0
        _guard(pressed)
        if pressed:
            driver.look_at_point(threat.global_position + Vector3.UP * 0.9)
        if is_instance_valid(threat) and now >= next_hit and aim.length() > 0.25                 and Rest._find_clear_shot(game, threat, game.interaction.REACH).is_finite():
            _clear_axes()
            _guard(false)
            next_hit = now + 1070
            if await Rest.repel(driver, threat):
                hits += 1
                print("JOURNEY CORREDOR revide real no hostil em ", cell, " golpes=", hits)
            await driver.physics_frame
            continue
        if not is_instance_valid(threat) and game.stats.hunger < 18.0 and game.stats.health < 16.0                 and player.body.on_floor and now >= next_meal:
            _clear_axes()
            next_meal = now + 3500
            if await Rest._eat_once(driver) == 1:
                meals += 1
                print("JOURNEY CORREDOR bife real em ", cell, " refeições=", meals)
            await driver.press("slot_1")
            continue
        if aim.length() <= 0.25:
            _clear_axes()
            if absf(at.y - goal.y) <= 0.75:
                await driver.ticks(2)
                return not game.stats.dead and not player.flying
            await driver.physics_frame
            continue
        if pressed:
            _walk_axis(aim.normalized(), player)
        else:
            _clear_axes()
            player.rotation.y = atan2(-aim.x, -aim.y)
            player.head.rotation.x = 0.0
            Input.action_press("move_forward")
        await driver.physics_frame
    _clear_axes()
    return false
