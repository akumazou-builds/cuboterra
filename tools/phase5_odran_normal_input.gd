extends RefCounted
## Piloto de QA para o duelo nas duas dificuldades da jornada.
## Só emite entradas. O ensaio de cena separado testa contato com a coroa.
const Ids = preload("res://scripts/core/ids.gd")
const OdranProgress = preload("res://scripts/core/odran_progress.gd")
const Rest = preload("res://tools/phase5_full_journey_rest.gd")
const FIGHT_BUDGET_MSEC := 125_000
const ATTACK_INTERVAL_MSEC := 1060

var hostile_strikes := 0
var boss_strikes := 0
var threats_seen: Dictionary = {}


func _observe_threats(game: Node3D) -> void:
    var at: Vector3 = game.player.global_position
    for mob in game.mobs.mobs:
        if not is_instance_valid(mob) or mob.hp <= 0.0 or mob.global_position.distance_squared_to(at) > 64.0:
            continue
        var id: int = mob.get_instance_id()
        if not threats_seen.has(id):
            threats_seen[id] = true
            print("ODRAN HOSTIL ", "esqueleto" if mob.skeleton else "zumbi", " visto no raio de 8 blocos ",
                " posição=", mob.global_position, " jogador=", at)


static func _select_sword(driver) -> bool:
    var game: Node3D = driver.game
    for slot: int in [game.interaction.selected, 0, 3, 4]:
        var stack = game.inventory.get_stack(slot)
        if stack != null and stack.id == Ids.SWORD_IRON:
            if game.interaction.selected != slot:
                await driver.press("slot_%d" % (slot + 1))
            return game.interaction.selected == slot
    return false


func fight(driver, actor: Node3D, region: Vector2i, anchor: Vector3, no_unexpected_travel: Callable) -> bool:
    var game: Node3D = driver.game
    if not is_instance_valid(actor) or not is_instance_valid(game) or game.creative or game.difficulty not in [0,2]:
        return false
    # Posto seco, dentro da sala e do alcance da espada, fora da frente.
    # Um golpe externo pode deslocar o jogador, que retorna por Input.
    var attack_at := -ATTACK_INTERVAL_MSEC
    var deadline := Time.get_ticks_msec() + FIGHT_BUDGET_MSEC
    var next_threat_check := 0
    var intruder: Node3D
    var next_food_check := 0
    while Time.get_ticks_msec() < deadline and not game.stats.dead and no_unexpected_travel.call():
        if OdranProgress.is_defeated(game.meta, region):
            driver.stop_motion()
            print("ODRAN DUELO venceu com golpes_odran=", boss_strikes, " hostis_vistos=", threats_seen.size(),
                " golpes_hostil=", hostile_strikes, " hp=", game.stats.health, " pés=", game.player.global_position)
            return boss_strikes > 0 and not game.player.flying
        if not is_instance_valid(actor) or game.player.flying:
            break
        var now := Time.get_ticks_msec()
        if now >= next_threat_check:
            next_threat_check = now + 135
            _observe_threats(game)
            intruder = Rest.visible_hostile(game, true)
        if now >= attack_at + ATTACK_INTERVAL_MSEC and is_instance_valid(intruder):
            if Rest._find_clear_shot(game, intruder, game.interaction.REACH).is_finite():
                driver.stop_motion()
                attack_at = now
                if await Rest.repel(driver, intruder):
                    hostile_strikes += 1
                    print("ODRAN DEFESA golpe normal no hostil; total=", hostile_strikes)
                continue
        # O posto normal fica a oeste, fora do anel. Obedeça à ordem antes da coroa.
        var post := anchor
        var windup: bool = actor.phase == &"windup" and actor.duel != null
        if windup and actor.duel.order == 0:
            post = actor.global_position + Vector3.LEFT * 2.0
        if windup and actor.duel.order == 2 and actor._remaining < 0.24:
            Input.action_press("jump")
            await driver.physics_frame
            continue
        Input.action_release("jump")
        if not driver.steer_to(post, 0.12):
            await driver.physics_frame
            continue
        if now >= next_food_check and game.stats.health < 13.0 and game.stats.hunger < 18.0 and not is_instance_valid(intruder):
            next_food_check = now + 4700
            if await Rest._eat_once(driver) == 1:
                print("ODRAN RECUPERAÇÃO bife pelo uso; hp=", game.stats.health, " fome=", game.stats.hunger)
            if not await _select_sword(driver):
                break
            continue
        if now >= attack_at + ATTACK_INTERVAL_MSEC:
            if not await _select_sword(driver):
                break
            if not is_instance_valid(actor):
                continue
            var hp: float = actor.hp
            driver.look_at_point(actor.global_position + Vector3.UP * 1.14)
            if driver.can_strike(actor):
                driver.stop_motion()
                attack_at = now
                await driver.press("attack")
                if is_instance_valid(actor) and actor.hp < hp:
                    boss_strikes += 1
                    print("ODRAN golpe regular anterior=", hp, " atual=", actor.hp,
                        " fase=", actor.phase, " pés=", game.player.global_position)
        await driver.physics_frame
    print("ODRAN DUELO parou após espera máx=", FIGHT_BUDGET_MSEC, " morte=", game.stats.dead,
        " chefe_hp=", actor.hp if is_instance_valid(actor) else -1.0, " jogador_hp=", game.stats.health,
        " fase=", actor.phase if is_instance_valid(actor) else &"ausente", " pés=", game.player.global_position)
    driver.stop_motion()
    return false
