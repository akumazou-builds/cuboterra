extends RefCounted
## Recuperação pelo jogo em uma chegada segura entre duelos. Sem alterar
## vida, fome, dificuldade, inventário ou relógio diretamente.
const Ids = preload("res://scripts/core/ids.gd")
const FOOD_SLOT := 2  # Tecla 3.
const MIN_HEALTH := 19.0
const MAX_REST_MSEC := 75_000
const QUIET_RANGE := 5.5
const BOW_RANGE := 12.5
const ATTACK_GAP_MSEC := 520


static func run(driver) -> bool:
    var game = driver.game
    if game.stats.dead or game.difficulty != 2 or game.creative:
        push_error("Jornada: descanso exige Sobrevivência/Normal com jogador vivo.")
        return false
    driver.stop_motion()
    Input.action_release("attack")
    Input.action_release("use")
    if game.stats.health >= MIN_HEALTH and game.stats.hunger >= 18.0:
        return true
    var used := 0
    var resisted := 0
    var last_strike := -ATTACK_GAP_MSEC
    var landing: Vector3 = game.player.global_position
    var selected: int = game.interaction.selected
    var deadline := Time.get_ticks_msec() + MAX_REST_MSEC
    while Time.get_ticks_msec() < deadline and not game.stats.dead:
        var intruder := visible_hostile(game)
        if intruder != null:
            # O corredor continua em Normal; enfrenta aproximações como o jogador.
            # Não usa IA privada, dano direto ou reposicionamento de qualquer ator.
            if Time.get_ticks_msec() >= last_strike + ATTACK_GAP_MSEC:
                last_strike = Time.get_ticks_msec()
                if await repel(driver, intruder, true):
                    resisted += 1
            await driver.ticks(3)
            continue
        if game.stats.hunger < 18.0:
            var ate := await _eat_once(driver)
            if ate == -1:
                continue
            if ate == 0:
                Input.action_release("use")
                await driver.press("slot_%d" % (selected + 1))
                push_error("Jornada: não conseguiu consumir o bife com o botão de uso.")
                return false
            used += 1
        elif game.stats.health >= MIN_HEALTH:
            await driver.press("slot_%d" % (selected + 1))
            var pos: Vector3 = game.player.global_position
            if Vector2(pos.x - landing.x, pos.z - landing.z).length() > 0.45:
                if not await driver.visit(landing, 0.24, 150):
                    return false
            print("JOURNEY_REST food_used=", used, " hp=", game.stats.health,
                " food=", game.stats.hunger, " hostile_hits=", resisted)
            return game.interaction.selected == selected and not game.stats.dead
        await driver.ticks(8)
    Input.action_release("use")
    await driver.press("slot_%d" % (selected + 1))
    push_error("Jornada: descanso não recuperou a vida dentro do limite.")
    return false


## -1 = ameaçado e interrompeu, 0 = falhou, 1 = comeu.
static func _eat_once(driver) -> int:
    var game = driver.game
    await driver.press("slot_%d" % (FOOD_SLOT + 1))
    var steak = game.inventory.get_stack(FOOD_SLOT)
    if game.interaction.active_slot() != FOOD_SLOT or steak == null or steak.id != Ids.COOKED_MEAT:
        return 0
    var count: int = steak.count
    var hunger: float = game.stats.hunger
    # Olha para baixo: evita interagir com um altar próximo.
    var eye: Vector3 = game.player.eye_position()
    driver.look_at_point(eye + Vector3(0.0, -1.0, -0.01))
    await driver.ticks(2)
    Input.action_press("use")
    for i in 150:
        await driver.ticks(1)
        if i % 6 == 0 and visible_hostile(game) != null:
            Input.action_release("use")
            await driver.ticks(2)
            return -1
        var stack = game.inventory.get_stack(FOOD_SLOT)
        if stack == null or stack.count != count:
            Input.action_release("use")
            await driver.ticks(2)
            return int(game.stats.hunger > hunger and ((count == 1 and stack == null)
                or (stack != null and stack.id == Ids.COOKED_MEAT and stack.count == count - 1)))
        if game.stats.dead:
            break
    Input.action_release("use")
    return 0


static func _find_clear_shot(game, mob: Node3D, reach: float) -> Vector3:
    if not is_instance_valid(mob) or mob.hp <= 0.0:
        return Vector3.INF
    var eye: Vector3 = game.player.eye_position()
    var torso: Vector3 = mob.global_position + Vector3.UP * float(mob.body.height) * 0.58
    var delta := torso - eye
    if delta.length() > reach or delta.length_squared() < 0.0001:
        return Vector3.INF
    var ray := delta.normalized()
    var wall: Dictionary = game.world.raycast(eye, ray, reach)
    var hit: Dictionary = game.mobs.raycast_mob(eye, ray, float(wall.get("dist", reach)))
    return torso if hit.get("mob") == mob else Vector3.INF


static func visible_hostile(game, include_encounter := false) -> Node3D:
    if not include_encounter and is_instance_valid(game.mobs.encounter_actor):
        return null
    var eye: Vector3 = game.player.eye_position()
    var closest := BOW_RANGE * BOW_RANGE
    var found: Node3D
    # Única lista da cena, limitada pelo Normal. Só é usada durante o teste.
    for mob in game.mobs.mobs:
        if not is_instance_valid(mob) or mob.hp <= 0.0:
            continue
        var distance: float = BOW_RANGE if mob.skeleton and not include_encounter else QUIET_RANGE
        var range_sq: float = eye.distance_squared_to(mob.global_position)
        if range_sq >= closest or range_sq > distance * distance or not _find_clear_shot(game, mob, distance).is_finite():
            continue
        found = mob
        closest = range_sq
    return found


static func repel(driver, mob: Node3D, allow_approach := false) -> bool:
    var game = driver.game
    var weapon_slot := -1
    for index in [game.interaction.selected, 0, 3, 4]:
        var weapon = game.inventory.get_stack(index)
        if weapon != null and weapon.id == Ids.SWORD_IRON:
            weapon_slot = index
            break
    if weapon_slot < 0:
        return false
    if game.interaction.selected != weapon_slot:
        await driver.press("slot_%d" % (weapon_slot + 1))
    var aim := _find_clear_shot(game, mob, game.interaction.REACH)
    if allow_approach and not aim.is_finite():
        var bow = game.inventory.get_stack(1)
        if is_instance_valid(mob) and mob.skeleton and bow != null and bow.id==Ids.BOW and game.inventory.count_of(Ids.ARROW)>0:
            return await _return_fire(driver,mob,weapon_slot)
        await _bow_step(driver, mob)
        aim = _find_clear_shot(game, mob, game.interaction.REACH)
    if not aim.is_finite():
        return false
    driver.look_at_point(aim)
    await driver.ticks(1)
    aim = _find_clear_shot(game, mob, game.interaction.REACH)
    if not aim.is_finite():
        return false
    driver.look_at_point(aim)
    var hp: float = mob.hp
    await driver.press("attack")
    return not is_instance_valid(mob) or mob.hp < hp


# Defenda o descanso sem perseguir um arqueiro para dentro de outra sala.
static func _return_fire(driver, mob: Node3D, sword: int) -> bool:
    var game = driver.game
    await driver.press("slot_2")
    var hit := false
    var aim := _find_clear_shot(game,mob,BOW_RANGE)
    if aim.is_finite() and not game.stats.dead:
        var before: float = mob.hp
        var event := InputEventAction.new()
        event.action = "use"
        event.pressed = true
        driver.look_at_point(aim)
        Input.parse_input_event(event)
        for i in 26:
            await driver.ticks(1)
            if game.stats.dead or not is_instance_valid(mob):
                break
            driver.look_at_point(mob.global_position + Vector3.UP * float(mob.body.height)*.58)
        event.pressed = false
        Input.parse_input_event(event)
        await driver.ticks(3)
        hit = not is_instance_valid(mob) or mob.hp < before
        print("JOURNEY BOW hit=",hit," arrows=",game.inventory.count_of(Ids.ARROW))
    await driver.press("slot_%d" % (sword+1))
    return hit


static func _bow_step(driver, mob: Node3D) -> void:
    var game = driver.game
    if not game.player.body.on_floor or game.player.in_water or not is_instance_valid(mob) or not mob.skeleton:
        return
    var target: Vector3 = mob.global_position
    var at: Vector3 = game.player.global_position
    var heading := Vector3(target.x - at.x, 0.0, target.z - at.z).normalized()
    var next := Vector3i((at + heading * 0.55).floor())
    if game.world.get_block(next.x, next.y, next.z) != Ids.AIR \
            or game.world.get_block(next.x, next.y + 1, next.z) != Ids.AIR \
            or not game.world.is_solid(next.x, next.y - 1, next.z):
        return
    driver.look_at_point(at + heading)
    _guard_key(true)
    Input.action_press("move_forward")
    await driver.ticks(6)
    Input.action_release("move_forward")
    _guard_key(false)
    await driver.ticks(1)


static func _guard_key(pressed: bool) -> void:
    var event := InputEventKey.new()
    event.physical_keycode = KEY_R
    event.pressed = pressed
    Input.parse_input_event(event)
