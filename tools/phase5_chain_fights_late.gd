extends RefCounted
## As quatro lutas tardias do percurso. Recebe o ator invocado pelo jogador.
## Só lê a cena e emite entradas normais; não muda HP, progresso, terreno ou posição.

const Barao = preload("res://scripts/core/barao_progress.gd")
const Ferrum = preload("res://scripts/core/ferrum_progress.gd")
const Ardelume = preload("res://scripts/core/ardelume_progress.gd")
const Rest = preload("res://tools/phase5_full_journey_rest.gd")
const BARAO_WATER := Vector3(824.5, 6.02, -45.5)
const BARAO_LATERAL := Vector3(826.5, 6.02, -45.5)
const BARAO_BANK := Vector3(827.5, 8.02, -46.5)
const FERRUM_DODGE := Vector3(-191.5, 9.02, 574.20)
const ARD_DODGE := Vector3(-92.5, 14.02, 562.5)
const ARD_LANE := [Vector3i(-95, 14, 559), Vector3i(-94, 14, 560)]
var _driver


func _init(driver: SceneTree) -> void:
    _driver = driver


func fight(game: Node3D, key: StringName) -> bool:
    if not is_instance_valid(game) or _driver.game != game:
        return false
    var encounter: Node = game.get(String(key) + "_encounter")
    var actor: Node3D = encounter.get("boss") if is_instance_valid(encounter) else null
    if not is_instance_valid(actor) or game.mobs.encounter_actor != actor or game.player.flying:
        print("CADEIA combate ", key, ": sem ator ativo em sobrevivência")
        return false
    var won := false
    match key:
        &"barao": won = await _baron(game, actor)
        &"ferrum": won = await _ferrum(game, actor)
        &"ardelume": won = await _ardelume(game, actor)
        &"odran": won = await _driver.palace_duel(actor)
    Input.action_release("jump")
    _driver.stop_motion()
    return won


static func exit_hint(key: StringName) -> Vector3:
    match key:
        &"barao": return BARAO_BANK
        &"ferrum": return FERRUM_DODGE
        &"ardelume": return ARD_DODGE
        &"odran": return Vector3(51.5, 15.02, 201.5)
    return Vector3.INF


func _won(game: Node3D, key: StringName) -> bool:
    match key:
        &"barao": return Barao.is_defeated(game.meta, Vector2i(6, -1))
        &"ferrum": return Ferrum.is_defeated(game.meta, Vector2i(-2, 4))
        &"ardelume": return Ardelume.is_defeated(game.meta, Vector2i(-1, 4))
    return false


func _swing(game: Node3D, actor: Node3D, height: float) -> bool:
    _driver.stop_motion()
    var target := actor.global_position + Vector3.UP * height
    if is_instance_valid(game.ferrum_encounter) and actor == game.ferrum_encounter.boss:
        target = actor.duel.weak_center()
    _driver.look_at_point(target)
    if not _driver.can_strike(actor):
        return false
    await _driver.press("attack")
    return true


func _finish(game: Node3D, actor: Node3D, key: StringName, aim_height: float) -> bool:
    var watch := {"pulse_frame": -10, "at": Vector3.INF, "radius": 0.0, "plate": -1,
        "health": game.stats.health, "wound": 0.0, "velocity_before": Vector3.ZERO, "damage_frame": -10}
    var encounter: Node = game.get(String(key) + "_encounter")
    var arena: AABB = encounter.get("arena").get("bounds", AABB())
    var before_knock := func():
        var hp: float = game.stats.health
        if hp < float(watch.health):
            watch.damage_frame = Engine.get_physics_frames()
            watch.wound = float(watch.health) - hp
            watch.velocity_before = game.player.velocity
        watch.health = hp
    var pulse_callback := func(index: int, center: Vector3, radius: float):
        watch.pulse_frame = Engine.get_physics_frames()
        watch.at = center
        watch.radius = radius
        watch.plate = index + 1
    if key == &"ferrum":
        actor.impact_at.connect(pulse_callback)
    var hurt_callback := func():
        var pos: Vector3 = game.player.global_position
        var at: Vector3 = watch.at
        var radial := Vector2(pos.x - at.x, pos.z - at.z)
        var same_frame := Engine.get_physics_frames() == int(watch.pulse_frame)
        var plate := int(watch.plate) if same_frame and radial.length() <= float(watch.radius) + 0.02 else 0
        var nearby: Array[String] = []
        for mob in game.mobs.mobs:
            if is_instance_valid(mob) and mob.hp > 0.0 and pos.distance_to(mob.global_position) <= 15.0:
                nearby.append("%s@%s" % ["esqueleto" if mob.skeleton else "sombra", mob.global_position])
        var knock_xz := -1.0
        if int(watch.damage_frame) == Engine.get_physics_frames():
            var knock: Vector3 = game.player.velocity - watch.velocity_before
            knock_xz = Vector2(knock.x, knock.z).length()
        print("CADEIA dano ", key, " hp=", game.stats.health, " perdido=", watch.wound, " pés=", pos,
            " fase=", actor.phase if is_instance_valid(actor) else &"fim", " dentro=", arena.has_point(pos),
            " placa_no_quadro=", plate, " impulso_xz=", knock_xz, " candidatos_hostis=", nearby)
    game.stats.changed.connect(before_knock)
    game.player.hurt.connect(hurt_callback)
    var won := await _strike_until_won(game, actor, key, aim_height)
    if is_instance_valid(actor) and key == &"ferrum" and actor.impact_at.is_connected(pulse_callback):
        actor.impact_at.disconnect(pulse_callback)
    if is_instance_valid(game.player) and game.player.hurt.is_connected(hurt_callback):
        game.player.hurt.disconnect(hurt_callback)
    if game.stats.changed.is_connected(before_knock):
        game.stats.changed.disconnect(before_knock)
    return won


func _strike_until_won(game: Node3D, actor: Node3D, key: StringName, aim_height: float) -> bool:
    var old := -9999
    var attempts := 0
    var verified_hits := 0
    var hostile_hits := 0
    var max_damage := 0.0
    var hp_before: float = actor.hp
    var anchor := exit_hint(key)
    for i in 5200:
        if _won(game, key):
            print("CADEIA ", key, " tentativas=", attempts, " golpes=", verified_hits,
                " maior dano=", max_damage, " HP inicial=", hp_before, " golpes em ameaça normal=", hostile_hits)
            return not game.stats.dead and verified_hits > 0
        if not is_instance_valid(actor) or actor.is_queued_for_deletion() or game.stats.dead:
            break
        var at: Vector3 = game.player.global_position
        var out_of_post := Vector2(at.x - anchor.x, at.z - anchor.z).length() > 0.43
        # A ressaca puxa para o lago. Continue atacando enquanto volta à margem.
        var tide := key == &"barao"
        if tide and game.player.body.on_floor:
            Input.action_press("jump")
        elif tide:
            Input.action_release("jump")
        var opportunity: bool = tide or actor.phase == &"exposed" or (key == &"ardelume" and actor.phase == &"windup")
        var ready := Time.get_ticks_msec() >= old + (500 if key == &"ardelume" else 660)
        var attacked := false
        if ready:
            # Ameaça visível não é apagada nem atacada por API. Só gasta a
            # janela quando está perto, o chefe está fechado, ou o posto se perdeu.
            var hostile := Rest.visible_hostile(game, true)
            var close := is_instance_valid(hostile) and at.distance_to(hostile.global_position) <= 2.6
            if is_instance_valid(hostile) and (close or out_of_post or not opportunity):
                _driver.stop_motion()
                old = Time.get_ticks_msec()
                var attacked_hostile := await Rest.repel(_driver, hostile)
                if attacked_hostile:
                    hostile_hits += 1
                    print("CADEIA ", key, " revidou hostil natural pelo Input; total=", hostile_hits)
                attacked = true
            elif opportunity and (tide or not out_of_post):
                var before: float = actor.hp
                if await _swing(game, actor, aim_height):
                    old = Time.get_ticks_msec()
                    attempts += 1
                    var damage: float = before - actor.hp if is_instance_valid(actor) else before
                    if damage > 0.0:
                        max_damage = maxf(max_damage, damage)
                        verified_hits += 1
                    attacked = true
        if not attacked and out_of_post and not game.stats.dead:
            _steer(game, anchor, 0.23)
        else:
            Input.action_release("move_forward")
        await _driver.physics_frame
    print("CADEIA ", key, " passou do prazo. HP chefe=", actor.hp if is_instance_valid(actor) else -1.0,
        " HP jogador=", game.stats.health, " local=", game.player.global_position, " ataques=", attempts,
        " golpes em ameaça normal=", hostile_hits)
    return false


func _baron(game: Node3D, actor: Node3D) -> bool:
    var wave := {"origin": Vector3.INF, "axis": Vector3.ZERO, "length": 0.0, "width": 0.0, "epoch": 0,
        "crest": 0, "track": false, "hurt": 0, "geometry": true, "dodged": false, "laterally_wet": false}
    game.player.hurt.connect(func(): wave.hurt += 1, CONNECT_REFERENCE_COUNTED)
    actor.telegraph.connect(func(start: Vector3, axis: Vector3, length: float, width: float, seconds: float):
        wave.origin = start
        wave.axis = axis
        wave.length = length
        wave.width = width
        wave.epoch += 1
        wave.geometry = wave.geometry and axis.is_finite() and length > width and width > 0.0 and seconds > 0.0)
    actor.crest_advanced.connect(func(center: Vector3, axis: Vector3, width: float, depth: float, p: float):
        # O primeiro aviso pode disparar no quadro do clique, antes do helper.
        if not wave.origin.is_finite():
            return
        wave.crest += 1
        wave.geometry = wave.geometry and axis.is_equal_approx(wave.axis) and is_equal_approx(width, wave.width) \
            and depth > 0.0 and p >= -0.001 and p <= 1.001
        if wave.track:
            var pos: Vector3 = game.player.global_position
            var depth_diff := (pos - center).dot(axis)
            wave.laterally_wet = wave.laterally_wet or (game.player.in_water and absf(depth_diff) <= depth + 0.06 \
                and _lateral(pos, wave) > width))
    if not _driver.result(await _wade(game, BARAO_WATER), "Barão: entra na água pelos controles a partir do altar"):
        return false
    var old_epoch: int = wave.epoch
    var hurt_before: int = wave.hurt
    for _i in 440:
        if game.stats.dead or not is_instance_valid(actor):
            return false
        if wave.epoch > old_epoch and actor.phase == &"windup":
            var current: Vector3 = game.player.global_position
            if _lateral(current, wave) > wave.width:
                # Um impacto anterior pode ter empurrado o jogador. Recoloca-se a pé.
                await _wade(game, BARAO_WATER)
                old_epoch = wave.epoch
            else:
                hurt_before = wave.hurt
                wave.track = true
                if not await _wade(game, BARAO_LATERAL):
                    return false
                break
        await _driver.physics_frame
    if not await _await_exposed(game, actor, 460):
        return false
    wave.dodged = wave.track and wave.laterally_wet and wave.hurt == hurt_before
    var observed: bool = wave.epoch > 0 and wave.crest > 12 and wave.geometry and wave.dodged
    if not _driver.result(observed, "Barão: esquiva lateral na água, crista anunciada cruza a distância sem novo dano"):
        print("CADEIA Barão telemetria ", wave, " pés=", game.player.global_position)
        return false
    if not _driver.result(await _climb_bank(game), "Barão: sai da água com pulo e alcança a margem seca"):
        return false
    return _driver.result(await _finish(game, actor, &"barao", 1.18), "Barão vencido por ataques normais pela mira")


func _lateral(p: Vector3, wave: Dictionary) -> float:
    var start: Vector3 = wave.origin
    var axis: Vector3 = wave.axis
    var delta := p - start
    return absf(delta.x * axis.z - delta.z * axis.x)


func _steer(game: Node3D, towards: Vector3, tolerance: float) -> bool:
    var at: Vector3 = game.player.global_position
    var delta := Vector2(towards.x - at.x, towards.z - at.z)
    if delta.length() < tolerance:
        Input.action_release("move_forward")
        return true
    _driver.look_at_point(game.player.eye_position() + Vector3(delta.x, 0.0, delta.y))
    Input.action_press("move_forward")
    return false


func _wade(game: Node3D, point: Vector3) -> bool:
    for _i in 205:
        if game.player.flying or game.stats.dead:
            break
        if _steer(game, point, 0.24):
            break
        await _driver.physics_frame
    _driver.stop_motion()
    for _i in 65:
        if game.player.in_water and game.player.head_in_water:
            break
        await _driver.physics_frame
    var at: Vector3 = game.player.global_position
    return game.player.in_water and not game.player.flying and not game.stats.dead \
        and Vector2(at.x - point.x, at.z - point.z).length() < 0.57


func _climb_bank(game: Node3D) -> bool:
    for _i in 230:
        if game.player.flying or game.stats.dead:
            break
        var at_bank := _steer(game, BARAO_BANK, 0.17)
        var ashore: bool = not game.player.in_water and game.player.body.on_floor
        if ashore:
            Input.action_release("jump")
        else:
            Input.action_press("jump")
        if at_bank and ashore:
            _driver.stop_motion()
            return true
        await _driver.physics_frame
    _driver.stop_motion()
    return false


func _await_exposed(game: Node3D, actor: Node3D, frames: int) -> bool:
    for _i in frames:
        if not is_instance_valid(actor) or game.stats.dead:
            return false
        if actor.phase == &"exposed":
            return true
        await _driver.physics_frame
    return false


func _ferrum(game: Node3D, actor: Node3D) -> bool:
    var tracks := {"warnings": 0, "current": PackedVector3Array(), "last_index": -1, "complete": 0, "width": 0.0, "match": true}
    actor.telegraph.connect(func(points: PackedVector3Array, radius: float, _preamble: float, _spacing: float):
        tracks.warnings += 1
        tracks.current = points.duplicate()
        tracks.last_index = -1
        tracks.width = radius
        tracks.match = tracks.match and points.size() == 3)
    actor.impact_at.connect(func(index: int, center: Vector3, radius: float):
        if tracks.current.size() == 3 and index >= 0 and index < 3:
            tracks.match = tracks.match and is_equal_approx(radius, tracks.width) and tracks.current[index].is_equal_approx(center) \
                and index == tracks.last_index + 1
            tracks.last_index = index
            if index == 2:
                tracks.complete += 1)
    if not _driver.result(await _driver.visit(FERRUM_DODGE, 0.16, 180) and _dry(game),
            "Ferrúm: alcança piso seco fora das três placas a pé"):
        return false
    await _driver.ticks(5)
    if not _driver.result(await _finish(game, actor, &"ferrum", 1.05),
            "Ferrúm vencido por ataques normais pela mira"):
        return false
    return _driver.result(tracks.warnings > 0 and tracks.complete > 0 and tracks.match,
        "Ferrúm: observou três impactos numerados nas mesmas posições anunciadas")


func _ardelume(game: Node3D, actor: Node3D) -> bool:
    var tracks := {"warnings": 0, "advances": 0, "start": Vector3.INF, "axis": Vector3.ZERO,
        "reach": 0.0, "angle": 0.0, "last": 0.0, "geometry": true, "outside": false}
    actor.telegraph.connect(func(start: Vector3, axis: Vector3, range_m: float, angle: float, _preamble: float):
        tracks.warnings += 1
        tracks.start = start
        tracks.axis = axis
        tracks.reach = range_m
        tracks.angle = angle
        tracks.last = 0.0)
    actor.sweep_advanced.connect(func(start: Vector3, axis: Vector3, inner: float, outer: float, angle: float, p: float):
        if not tracks.start.is_finite():
            return
        tracks.advances += 1
        tracks.geometry = tracks.geometry and start.is_equal_approx(tracks.start) and axis.is_equal_approx(tracks.axis) \
            and is_equal_approx(angle, tracks.angle) and inner >= 0.0 and inner <= outer and outer >= tracks.last - 0.002 \
            and outer <= tracks.reach + 0.002 and p >= 0.0 and p <= 1.0
        tracks.last = outer
        var delta: Vector3 = game.player.global_position - start
        delta.y = 0.0
        var r := delta.length()
        tracks.outside = tracks.outside or (r >= inner - 0.025 and r <= outer + 0.025 and r > 0.01 \
            and delta.normalized().dot(axis) < cos(angle) and _dry(game)))
    for cell: Vector3i in ARD_LANE:
        if not await _driver.visit(_driver.feet(cell), 0.23, 190):
            return false
    if not _driver.result(await _driver.visit(ARD_DODGE, 0.16, 205) and _dry(game),
            "Ardelume: alcança o flanco seco, fora do leque, a pé"):
        return false
    # Deixe passar um leque completo antes de testar a interrupção com dois golpes.
    for tick in 480:
        if not is_instance_valid(actor) or game.stats.dead:
            return false
        if tracks.outside and tracks.advances > 12 and actor.phase == &"exposed":
            break
        await _driver.physics_frame
    print("CADEIA Ardelume avisos=", tracks.warnings, " passos=", tracks.advances,
        " geometria=", tracks.geometry, " fora=", tracks.outside)
    if not _driver.result(await _finish(game, actor, &"ardelume", 0.78),
            "Ardelume vencido por ataques normais pela mira"):
        return false
    return _driver.result(tracks.warnings > 0 and tracks.advances > 12 and tracks.geometry and tracks.outside,
        "Ardelume: a crista alcança a distância, mas o jogador permanece fora do ângulo")


func _dry(game: Node3D) -> bool:
    return game.player.body.on_floor and not game.player.in_water and not game.player.flying and not game.stats.dead
