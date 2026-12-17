extends SceneTree
## Sequência em coordenadas da arena real, com piso e visão controláveis;
## defesa, áudio e modelo são os de produção. Nenhum save é aberto.
const Boss = preload("res://scripts/entities/ferrum_boss.gd")
const Visual = preload("res://scripts/entities/ferrum_visual.gd")
const Contacts = preload("res://scripts/voxel/actor_contacts.gd")
const Stats = preload("res://scripts/player/player_stats.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Ids = preload("res://scripts/core/ids.gd")
const ORIGIN := Vector3(-192.5, 9.0, 576.5)
const AREA := AABB(Vector3(-196, 8.75, 571), Vector3(7, 4.0, 7))
const A := Vector3(-191.5, 9.0, 572.5)
const B := Vector3(-190.5, 9.0, 575.5)
const C := Vector3(-193.5, 9.0, 575.5)
const SAFE := Vector3(-195.4, 9.0, 574.5)
const STEP := 0.05
const RADIUS := 1.10


class FloorFixture extends Node3D:
    var contacts := Contacts.new()
    var edits := {}
    var cover := false
    var cover_to_player := false
    var reads := 0
    var rays := 0

    func get_block(x: int, y: int, z: int) -> int:
        reads += 1
        return edits.get(Vector3i(x, y, z), Ids.STONE if y < 9 else Ids.AIR)

    func collision_height(x: int, y: int, z: int, _fz: float, _fx: float, _width: float) -> float:
        return 1.0 if get_block(x, y, z) == Ids.STONE else 0.0

    func raycast(origin: Vector3, _direction: Vector3, limit: float, _combat: bool) -> Dictionary:
        rays += 1
        if cover or (cover_to_player and is_equal_approx(origin.y, 9.46)):
            return {"dist": limit * 0.5}
        return {}


class Target extends Node3D:
    var stats := Stats.new()
    var creative := false
    var spectator := false
    var hits := 0
    var amount := 0.0
    var from := Vector3.INF
    var knock := 0.0

    func take_damage(damage: float, source: Vector3, knockback: float) -> void:
        hits += 1
        amount = damage
        from = source
        knock = knockback


var terrain: FloorFixture
var victim: Target
var actor: Node3D
var model: Node3D
var audio: Node
var notices: Array[Dictionary] = []
var impacts: Array[Dictionary] = []
var clock := 0.0
var cleared_at := -1.0
var clears := 0
var deflections := 0
var wins := 0
var leave_inside := false
var checks := 0
var failures := 0


func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, title: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", title)


func arena() -> Dictionary:
    return {"strikes": [A, B, C], "radius": RADIUS}


func spawn(target: Node3D, visual: Node3D = null, definition: Dictionary = {}) -> Node3D:
    var node := Boss.new()
    node.position = ORIGIN
    root.add_child(node)
    node.configure(terrain, AREA, target, visual, arena() if definition.is_empty() else definition)
    node.set_physics_process(false)
    return node


func tick(node: Node3D, count: int, delta: float = STEP) -> void:
    for i in count:
        clock += minf(delta, 0.1)
        node._physics_process(delta)


func to_first(node: Node3D) -> void:
    for i in 26:
        if node.phase != &"windup":
            return
        tick(node, 1)


func through_pattern(node: Node3D) -> void:
    to_first(node)
    for i in 40:
        if node.phase != &"pulse":
            return
        tick(node, 1)


func reset(at: Vector3 = A) -> void:
    actor.set_active(false)
    victim.position = at
    victim.hits = 0
    victim.stats.dead = false
    notices.clear()
    impacts.clear()
    clears = 0
    cleared_at = -1.0
    clock = 0.0
    terrain.edits.clear()
    terrain.cover = false
    terrain.cover_to_player = false
    actor.set_active(true)
    actor.set_physics_process(false)
    tick(actor, 1)


func on_notice(points: PackedVector3Array, radius: float, duration: float, spacing: float) -> void:
    notices.append({"points": points, "radius": radius, "duration": duration, "spacing": spacing, "time": clock})


func on_impact(index: int, point: Vector3, radius: float) -> void:
    impacts.append({"index": index, "point": point, "radius": radius, "time": clock})
    if leave_inside:
        victim.position = ORIGIN + Vector3.LEFT * 14.0


func on_clear() -> void:
    clears += 1
    cleared_at = clock


func times_and_shape() -> void:
    check(terrain.contacts.locations.has(actor.body) and actor.global_position == ORIGIN
        and actor.raycast_distance(ORIGIN + Vector3(0, 1, -3), Vector3.BACK, 4) > 0.0
        and actor.raycast_distance(ORIGIN + Vector3(0, 1, -3), Vector3.BACK, 1) < 0.0,
        "corpo plantado com mira a alcance finito e contato nativo")
    check(actor.raycast_distance(ORIGIN + Vector3(-1.22, 1.11, -3), Vector3.BACK, 4) > 0.0
        and actor.raycast_distance(ORIGIN + Vector3(1.22, 1.11, -3), Vector3.BACK, 4) > 0.0
        and actor.raycast_distance(ORIGIN + Vector3(1.22, 1.50, -3), Vector3.BACK, 4) < 0.0
        and is_equal_approx(actor.body.half_w, Boss.BODY_RADIUS),
        "mira atinge os dois martelos e não o ar acima deles; contato continua estreito")
    var invalid := spawn(victim, null, {"strikes": [A, A + Vector3(0.2, 0, 0.2), C], "radius": RADIUS})
    check(not terrain.contacts.locations.has(invalid.body), "discos sobrepostos recusados antes de ativar o duelo")
    invalid.free()
    reset(C)
    var first: Dictionary = notices.front() if not notices.is_empty() else {}
    if first.is_empty():
        check(false, "não houve anúncio das três placas")
        return
    check(notices.size() == 1 and first.points == PackedVector3Array([C, A, B])
        and first.radius == RADIUS and first.duration == Boss.WINDUP_TIME and first.spacing == Boss.PULSE_SPACING,
        "aviso único publica as três posições e a ordem antes do primeiro impacto")
    var reads := terrain.reads
    var voice: int = audio._voice_serial
    tick(actor, 16)
    check(impacts.is_empty() and victim.hits == 0 and notices.size() == 1 and reads == terrain.reads
        and voice == audio._voice_serial, "preparação não sonda voxels, duplica som nem fere antes da hora")
    victim.position = SAFE
    var no_collapse := true
    for i in 30:
        if actor.phase == &"exposed":
            break
        var size_before := impacts.size()
        tick(actor, 1, 0.90) # Como um travamento: avança no máximo um décimo.
        no_collapse = no_collapse and impacts.size() - size_before <= 1
    check(no_collapse and impacts.size() == 3, "ticks longos de .90 não comprimem duas marteladas")
    var order_ok := impacts.size() == 3
    if order_ok:
        for i in 3:
            order_ok = order_ok and impacts[i].index == i and impacts[i].point == first.points[i] and impacts[i].radius == RADIUS
        order_ok = order_ok and impacts[0].time - first.time >= Boss.WINDUP_TIME - 0.001 \
            and impacts[1].time - impacts[0].time >= Boss.PULSE_SPACING - 0.001 \
            and impacts[2].time - impacts[1].time >= Boss.PULSE_SPACING - 0.001 \
            and cleared_at - impacts[2].time >= Boss.LAST_PULSE_TAIL - 0.001
    check(order_ok and clears == 1 and actor.phase == &"exposed" and victim.hits == 0,
        "três pulsos no ritmo e nos discos anunciados, só então limpa e abre a guarda")
    tick(actor, ceili(Boss.EXPOSED_TIME / STEP) + 2)
    check(actor.phase != &"exposed" and actor.global_position == ORIGIN, "vulnerabilidade tem fim, posição não muda")


func damage_and_cover() -> void:
    reset()
    to_first(actor)
    check(impacts.size() == 1 and victim.hits == 1 and victim.amount == Boss.PULSE_DAMAGE
        and victim.from == ORIGIN and victim.knock == Boss.PULSE_KNOCKBACK,
        "primeiro disco aciona dano nativo só no instante do impacto")
    var hp: float = actor.hp
    actor.hurt(6.0, victim.position)
    through_pattern(actor)
    check(impacts.size() == 3 and victim.hits == 1 and actor.hp == hp and deflections == 1,
        "mesmo pé só recebe o disco que o cobre; guarda segue fechada durante a sequência")
    actor.hurt(6.0, ORIGIN + Vector3.RIGHT * 9)
    actor.hurt(NAN, victim.position)
    actor.hurt(6.0, victim.position)
    check(actor.hp == hp - 6.0 and actor.phase == &"exposed",
        "guarda aberta aceita dano integral válido de dentro, não valor inválido ou golpe de fora")

    reset(A + Vector3(0.86, 0, 0.86))
    through_pattern(actor)
    check(impacts.size() == 3 and victim.hits == 0, "diagonal dentro da caixa mas fora do círculo não é atingida")
    reset(A + Vector3(1.08, 0, 0))
    through_pattern(actor)
    check(impacts.size() == 3 and victim.hits == 1, "raio métrico atinge logo dentro da borda do disco")
    reset(A + Vector3.UP * 0.96)
    through_pattern(actor)
    check(impacts.size() == 3 and victim.hits == 0, "salto acima do pulso escapa embora X/Z coincidam")
    reset(A + Vector3.RIGHT * 0.28)
    terrain.cover_to_player = true
    through_pattern(actor)
    check(impacts.size() == 3 and victim.hits == 0, "cobertura local intercepta o golpe mesmo quando a placa ainda pulsa")

    reset()
    terrain.edits[Vector3i(B.floor())] = Ids.WATER
    through_pattern(actor)
    check(impacts.size() == 2 and impacts[0].index == 0 and impacts[1].index == 2
        and impacts[1].time - impacts[0].time >= Boss.PULSE_SPACING * 2.0 - 0.001
        and actor.phase == &"exposed" and clears == 1,
        "placa alagada não pulsa, mas as outras não adiantam a ordem nem a exposição")
    reset(A)
    terrain.edits[Vector3i(A.floor()) + Vector3i.DOWN] = Ids.AIR
    through_pattern(actor)
    check(impacts.size() == 2 and impacts[0].index == 1 and victim.hits == 0, "apoio minerado invalida a placa sem dano fantasma")
    reset()
    actor.set_active(false)
    terrain.cover = true
    actor.set_active(true)
    actor.set_physics_process(false)
    notices.clear()
    var before_rays := terrain.rays
    tick(actor, 20)
    check(notices.is_empty() and terrain.rays - before_rays <= 5,
        "parede impede começar a sequência e retenta só em pequenos intervalos")


func pause_and_cancel() -> void:
    reset()
    to_first(actor)
    var progress: float = actor._remaining
    var reads := terrain.reads
    paused = true
    tick(actor, 30)
    check(actor._remaining == progress and impacts.size() == 1 and terrain.reads == reads,
        "pausa congela intervalo e evita pulsos ou leituras extras")
    paused = false
    through_pattern(actor)
    var hp: float = actor.hp
    paused = true
    actor.hurt(1000.0, victim.position)
    check(actor.hp == hp and actor.raycast_distance(ORIGIN + Vector3(0, 1, -3), Vector3.BACK, 5) < 0.0,
        "não aceita mira ou golpe enquanto pausado ainda que exposto")
    paused = false

    reset()
    actor.set_physics_process(true)
    leave_inside = true
    to_first(actor)
    leave_inside = false
    check(clears == 1 and impacts.size() == 1 and victim.hits == 0 and actor.phase == &"idle"
        and not actor.is_physics_processing() and not terrain.contacts.locations.has(actor.body),
        "saída síncrona pelo sinal do impacto limpa apoios e cancela dano no mesmo frame")
    var before := terrain.reads
    tick(actor, 80)
    check(before == terrain.reads and impacts.size() == 1, "sem ataque, consulta ou novo sinal fora do duelo")
    reset()
    actor.set_physics_process(true)
    victim.stats.dead = true
    tick(actor, 1)
    check(clears == 1 and impacts.is_empty() and not actor.is_physics_processing(),
        "morte do jogador suspende antes do primeiro impacto")


func model_and_death() -> void:
    reset()
    tick(actor, 14)
    actor.set_active(false)
    var frame := model.get_node("Furnace") as Node3D
    check(frame.position == Visual.BODY_HOME and frame.rotation.is_zero_approx() and not actor.is_physics_processing(),
        "suspender neutraliza o modelo sem manter atualização")
    reset()
    through_pattern(actor)
    var before := frame.transform
    var finished := [false]
    model.fall_finished.connect(func() -> void: finished[0] = true)
    actor.set_physics_process(true)
    actor.hurt(1000.0, victim.position)
    actor.hurt(1000.0, victim.position)
    check(wins == 1 and actor.phase == &"dead" and actor.hp == 0.0 and not actor.is_physics_processing()
        and not terrain.contacts.locations.has(actor.body), "vitória é única e retira física e contato imediatamente")
    await create_timer(0.86, true, true).timeout
    check(finished[0] and not frame.transform.is_equal_approx(before) and not actor.is_physics_processing(),
        "queda do modelo real termina sem atualizar o ator vencido")


func native_guard() -> void:
    var material_donor = load("res://scripts/voxel/voxel_world.gd").new()
    material_donor.setup(1, "", 2, false)
    var player = load("res://scripts/player/player_controller.gd").new()
    player.world = material_donor
    root.add_child(player)
    player.set_process(false)
    player.set_physics_process(false)
    player.stats = Stats.new()
    player.inventory = Inventory.new()
    player.inventory.add_item(Ids.SHIELD, 1)
    player.position = A
    player.body.pos = A
    player.look_at(ORIGIN)
    player.input_enabled = true
    player.frozen = false
    player.guard_slot = 0
    var before: int = player.inventory.get_stack(0).durability
    var armor := spawn(player)
    tick(armor, 1)
    through_pattern(armor)
    var after: int = player.inventory.get_stack(0).durability
    check(player.stats.health == Stats.MAX_HEALTH and after < before,
        "escudo nativo voltado ao Ferrúm consome durabilidade e bloqueia o disco")
    player.rotate_y(PI)
    armor.set_active(false)
    armor.set_active(true)
    armor.set_physics_process(false)
    tick(armor, 1)
    through_pattern(armor)
    check(is_equal_approx(player.stats.health, Stats.MAX_HEALTH - Boss.PULSE_DAMAGE)
        and player.inventory.get_stack(0).durability == after and player.velocity.z < 0.0,
        "escudo contrário não cobre: dano e recuo ao jogador real")
    await create_timer(0.48).timeout
    audio.stop_playback()
    await create_timer(0.24).timeout
    armor.queue_free()
    player.queue_free()
    await process_frame
    material_donor.free()


func run() -> void:
    audio = root.get_node("Sfx")
    terrain = FloorFixture.new()
    root.add_child(terrain)
    victim = Target.new()
    victim.position = A
    root.add_child(victim)
    model = Visual.new()
    actor = spawn(victim, model)
    actor.telegraph.connect(on_notice)
    actor.impact_at.connect(on_impact)
    actor.cleared.connect(on_clear)
    actor.deflected.connect(func() -> void: deflections += 1)
    actor.defeated.connect(func() -> void: wins += 1)
    times_and_shape()
    damage_and_cover()
    pause_and_cancel()
    await model_and_death()
    await native_guard()
    print("Ferrúm core: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures != 0))
