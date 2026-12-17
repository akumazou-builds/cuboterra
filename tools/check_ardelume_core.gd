extends SceneTree
## Geometria certificada, estados e escudo nativo. Não abre nem grava saves.
const Boss = preload("res://scripts/entities/ardelume_boss.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Contacts = preload("res://scripts/voxel/actor_contacts.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const Stats = preload("res://scripts/player/player_stats.gd")
const Inventory = preload("res://scripts/player/inventory.gd")

const ORIGIN := Vector3(-89.5, 14.0, 560.5)
const AXIS := Vector3.LEFT
const REACH := 5.65
const ANGLE := 0.44
const AREA := AABB(Vector3(-96, 13.75, 557), Vector3(7, 4.25, 7))
const ON_AXIS := ORIGIN + AXIS * 3.21
const STEP := 0.05

class DryFixture extends Node3D:
    var contacts := Contacts.new()
    var edits := {}
    var reads: Array[Vector3i] = []
    var rays := 0
    var blocked := false

    func get_block(x: int, y: int, z: int) -> int:
        var cell := Vector3i(x, y, z)
        reads.append(cell)
        return edits.get(cell, Ids.STONE if y < 14 else Ids.AIR)

    func raycast(_from: Vector3, _direction: Vector3, _distance: float, _combat: bool) -> Dictionary:
        rays += 1
        return {"id": Ids.STONE} if blocked else {}


class TargetFixture extends Node3D:
    var creative := false
    var spectator := false
    var stats := Stats.new()
    var hits := 0
    var source := Vector3.INF
    var hit_power := 0.0

    func take_damage(amount: float, from: Vector3, _knock: float) -> void:
        hits += 1
        source = from
        hit_power = amount


class PoseFixture extends Node3D:
    var last: StringName = &""
    var progress := -1.0
    var poses := 0

    func set_pose(_delta: float, phase: StringName, p: float) -> void:
        last = phase
        progress = p
        poses += 1


var floor_world: DryFixture
var victim: TargetFixture
var actor: Node3D
var model: PoseFixture
var warnings: Array[Array] = []
var fronts: Array[Array] = []
var phases: Array[StringName] = []
var clears := 0
var deflections := 0
var deaths := 0
var exit_on_front := false
var pause_after_clear := false
var checks := 0
var failures := 0


func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, title: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", title)


func arena() -> Dictionary:
    return {"fan_origin": ORIGIN, "fan_axis": AXIS * 2.0, "fan_range": REACH, "fan_half_angle": ANGLE}


func spawn(target: Node3D, visual: Node3D = null, geometry: Dictionary = {}, bounds: AABB = AREA) -> Node3D:
    var boss := Boss.new()
    boss.position = ORIGIN
    root.add_child(boss)
    boss.look_at(ORIGIN + AXIS)
    boss.configure(floor_world, bounds, target, visual, arena() if geometry.is_empty() else geometry)
    boss.set_physics_process(false)
    return boss


func tick(boss: Node3D, frames: int = 1, delta: float = STEP) -> void:
    for _frame in frames:
        boss._physics_process(delta)


func until(boss: Node3D, phase: StringName, delta: float = STEP) -> void:
    for _frame in 90:
        if boss.phase == phase:
            return
        tick(boss, 1, delta)


func reset(at: Vector3 = ON_AXIS) -> void:
    actor.set_active(false)
    victim.position = at
    victim.hits = 0
    victim.stats.dead = false
    victim.creative = false
    victim.spectator = false
    world_clear()
    warnings.clear()
    fronts.clear()
    phases.clear()
    clears = 0
    deflections = 0
    actor.set_active(true)
    actor.set_physics_process(false)


func world_clear() -> void:
    floor_world.reads.clear()
    floor_world.rays = 0
    floor_world.edits.clear()
    floor_world.blocked = false


func polar(radius: float, angle: float) -> Vector3:
    return ORIGIN + AXIS.rotated(Vector3.UP, angle) * radius


func on_warning(origin: Vector3, axis: Vector3, reach: float, half_angle: float, duration: float) -> void:
    warnings.append([origin, axis, reach, half_angle, duration])


func on_sweep(origin: Vector3, axis: Vector3, inner: float, outer: float, half_angle: float, progress: float) -> void:
    fronts.append([origin, axis, inner, outer, half_angle, progress])
    if exit_on_front:
        victim.position = ORIGIN - AXIS * 20.0


func on_clear() -> void:
    clears += 1
    if pause_after_clear:
        paused = true


func verify_sweep() -> void:
    reset(polar(3.21, ANGLE + 0.16))
    tick(actor)
    tick(actor, 10, 0.90)
    check(actor.phase == &"windup" and warnings == [[ORIGIN, AXIS, REACH, ANGLE, Boss.WINDUP_TIME]]
        and fronts.is_empty() and floor_world.reads.is_empty(),
        "só um aviso com eixo horizontal normalizado; quadro longo não encurta preparação nem lê terreno")
    victim.position = ON_AXIS
    until(actor, &"sweep")
    check(victim.hits == 0 and model.last == &"sweep" and not fronts.is_empty()
        and fronts.back()[3] < 0.5 and floor_world.reads.is_empty(),
        "a frente nasce na origem e ainda não atinge o centro intermediário")
    until(actor, &"exposed")
    check(victim.hits == 1 and victim.hit_power == Boss.SWEEP_DAMAGE and victim.source == ORIGIN
        and floor_world.reads.size() == 3 and floor_world.rays == 1,
        "cruzamento no eixo é testado localmente e só atinge uma vez")
    var geometry_ok := fronts.size() > 10
    var previous := 0.0
    for front: Array in fronts:
        geometry_ok = geometry_ok and front[0] == ORIGIN and front[1] == AXIS \
            and front[4] == ANGLE and front[3] > previous and front[3] <= REACH \
            and is_equal_approx(front[2], maxf(0.0, front[3] - Boss.FRONT_WIDTH)) \
            and is_equal_approx(front[5], front[3] / REACH)
        previous = front[3]
    check(geometry_ok and previous == REACH and clears == 1 and phases == [&"windup", &"sweep", &"exposed"],
        "arco radial cresce sem reorientar, termina no raio anunciado e só então abre a guarda")
    var before: float = actor.hp
    tick(actor, 10)
    check(actor.position == ORIGIN and actor.body.pos == ORIGIN and actor.hp == before and victim.hits == 1,
        "exposição permanece imóvel sem um segundo dano ou novas consultas")


func verify_bounds_and_edits() -> void:
    for side in [-1.0, 1.0]:
        reset(polar(4.1, side * (ANGLE + 0.025)))
        until(actor, &"exposed")
        check(victim.hits == 0 and floor_world.reads.is_empty() and floor_world.rays == 0,
            "flanco seguro com distância radial dentro e ângulo fora: %.0f" % side)
    reset(polar(4.1, ANGLE - 0.025))
    until(actor, &"exposed", 0.90)
    check(victim.hits == 1, "borda interna curva acerta mesmo com passos longos limitados")
    for outside in [polar(REACH + 0.04, 0.0), ON_AXIS + Vector3.UP * 0.76,
            ON_AXIS + Vector3.DOWN * 0.14]:
        reset(outside)
        until(actor, &"exposed")
        check(victim.hits == 0 and floor_world.reads.is_empty(), "fora do raio ou da altura da frente não há dano")
    for edited in [Vector3i(-93, 13, 560), Vector3i(-93, 14, 560), Vector3i(-93, 15, 560)]:
        reset()
        floor_world.edits[edited] = Ids.AIR if edited.y == 13 else Ids.FLOW_FALLING
        until(actor, &"exposed")
        check(victim.hits == 0 and not floor_world.reads.is_empty() and floor_world.rays == 0,
            "piso removido ou coluna molhada detém tentativa: %s" % edited)
    reset()
    floor_world.blocked = true
    until(actor, &"exposed")
    check(victim.hits == 0 and floor_world.rays > 0, "obstáculo impede a frente de atingir o jogador")
    var malformed := arena()
    malformed.fan_axis = Vector3(0.0, 1.0, -1.0)
    var rejected := spawn(victim, null, malformed)
    tick(rejected, 70)
    check(rejected.phase == &"idle" and not floor_world.contacts.locations.has(rejected.body),
        "eixo que não é horizontal não cria contato nem ataque")
    rejected.free()
    var clipped := spawn(victim, null, arena(), AABB(Vector3(-94.75, 13.75, 557), Vector3(5.75, 4.25, 7)))
    tick(clipped, 70)
    check(clipped.phase == &"idle" and not floor_world.contacts.locations.has(clipped.body),
        "rejeita arco com extremidade cardinal fora do duelo, ainda que as cordas caibam")
    clipped.free()


func verify_lifecycle() -> void:
    reset()
    tick(actor)
    var before: float = actor.hp
    actor.hurt(4.0, victim.position)
    actor.hurt(INF, victim.position)
    check(actor.hp == before and deflections == 1, "escudo do chefe rebate somente dano válido durante o aviso")
    until(actor, &"sweep")
    var progress: float = actor.sweep_progress
    var n := fronts.size()
    paused = true
    tick(actor, 60)
    check(actor.sweep_progress == progress and fronts.size() == n and victim.hits == 0
        and actor.raycast_distance(ORIGIN + Vector3.UP, AXIS, 3.0) < 0.0, "pausa congela frente, dano e alvo de mira")
    paused = false
    pause_after_clear = true
    tick(actor, 60)
    check(paused and clears == 1 and actor.phase == &"sweep" and victim.hits == 1,
        "callback de limpeza pode pausar após a última frente sem perder o golpe anterior")
    n = fronts.size()
    pause_after_clear = false
    paused = false
    until(actor, &"exposed")
    check(fronts.size() == n and clears == 1, "ao retomar, abre a guarda sem repetir frente ou aviso")
    paused = true
    actor.hurt(6.0, victim.position)
    paused = false
    actor.hurt(6.0, ORIGIN - AXIS * 20.0)
    check(actor.hp == before, "não aceita dano em pausa ou originado fora do duelo")
    actor.hurt(6.0, victim.position)
    check(actor.hp == before - 6.0, "abertura recebe o dano legítimo integral")
    tick(actor, 60)
    check(actor.phase != &"exposed", "guarda volta a fechar após janela finita")

    reset(ORIGIN + AXIS * 0.15)
    tick(actor)
    exit_on_front = true
    actor.set_physics_process(true)
    until(actor, &"idle")
    exit_on_front = false
    n = fronts.size()
    tick(actor, 70)
    check(n == 1 and fronts.size() == 1 and victim.hits == 0 and clears == 1
        and not floor_world.contacts.locations.has(actor.body) and not actor.is_physics_processing()
        and model.last == &"idle" and model.progress == 0.0,
        "saída síncrona em sweep_advanced desliga frente, contato e pose sem nenhum golpe tardio")
    reset(ORIGIN + AXIS * 0.15)
    var reactivated := [false]
    var reactivate := func(_o: Vector3, _a: Vector3, _i: float, _r: float, _h: float, _p: float) -> void:
        actor.set_active(false)
        actor.set_active(true)
        actor.set_physics_process(false)
        reactivated[0] = true
    actor.sweep_advanced.connect(reactivate, CONNECT_ONE_SHOT)
    for _frame in 36:
        if reactivated[0]:
            break
        tick(actor)
    check(reactivated[0] and warnings.size() == 1 and fronts.size() == 1 and victim.hits == 0
        and clears == 1 and actor.phase == &"idle",
        "cancelar e reativar no próprio cruzamento invalida a frente que acertaria")
    tick(actor)
    check(actor.phase == &"windup" and warnings.size() == 2 and fronts.size() == 1,
        "reativação volta ao aviso completo, sem reaproveitar frente ou fase antigas")
    reset()
    tick(actor)
    victim.stats.dead = true
    tick(actor)
    check(clears == 1 and fronts.is_empty() and not floor_world.contacts.locations.has(actor.body),
        "morte prematura do alvo limpa aviso e interrompe o duelo")

    reset()
    until(actor, &"exposed")
    var observed := [false]
    actor.phase_changed.connect(func(next: StringName) -> void:
        if next == &"dead":
            observed[0] = not floor_world.contacts.locations.has(actor.body) and not actor.is_physics_processing()
    )
    actor.set_physics_process(true)
    actor.hurt(200.0, victim.position)
    actor.hurt(200.0, victim.position)
    actor.set_active(true)
    check(deaths == 1 and observed[0] and actor.hp == 0.0 and model.last == &"dead"
        and not actor.is_physics_processing(),
        "derrota única publica dead com corpo e física já retirados e inicia a pose final")


func verify_guard() -> void:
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
    player.position = ON_AXIS
    player.body.pos = ON_AXIS
    player.look_at(ON_AXIS - AXIS)
    player.input_enabled = true
    player.frozen = false
    player.guard_slot = 0
    var shield: int = player.inventory.get_stack(0).durability
    var duel := spawn(player)
    until(duel, &"exposed")
    var after: int = player.inventory.get_stack(0).durability
    check(player.stats.health == Stats.MAX_HEALTH and shield - after == ceili(Boss.SWEEP_DAMAGE * 0.5),
        "escudo real de frente protege o jogador e gasta durabilidade exatamente uma vez")
    player.rotate_y(PI)
    duel.set_active(false)
    duel.set_active(true)
    duel.set_physics_process(false)
    until(duel, &"exposed")
    check(is_equal_approx(player.stats.health, Stats.MAX_HEALTH - Boss.SWEEP_DAMAGE)
        and player.inventory.get_stack(0).durability == after and player.velocity.x < 0.0,
        "escudo real virado ao contrário não bloqueia vida nem empurrão")
    duel.free()
    player.free()
    material_donor.free()


func run() -> void:
    floor_world = DryFixture.new()
    root.add_child(floor_world)
    victim = TargetFixture.new()
    victim.position = ON_AXIS
    root.add_child(victim)
    model = PoseFixture.new()
    actor = spawn(victim, model)
    actor.telegraph.connect(on_warning)
    actor.sweep_advanced.connect(on_sweep)
    actor.cleared.connect(on_clear)
    actor.phase_changed.connect(func(next: StringName) -> void: phases.append(next))
    actor.deflected.connect(func() -> void: deflections += 1)
    actor.defeated.connect(func() -> void: deaths += 1)
    check(actor.raycast_distance(actor.to_global(Vector3(0.4, 0.72, -2.0)), actor.global_basis * Vector3.BACK, 3.0) > 0.0
        and actor.raycast_distance(actor.to_global(Vector3(0.4, 2.10, -2.0)), actor.global_basis * Vector3.BACK, 3.0) < 0.0
        and world_has_actor(), "mira no corpo baixo e contato presente só durante o duelo")
    check(actor.raycast_distance(actor.to_global(Vector3(0.33, 0.66, -2.0)), actor.global_basis * Vector3.BACK, 1.05) > 0.0
        and actor.raycast_distance(actor.to_global(Vector3(0.43, 0.66, -2.0)), actor.global_basis * Vector3.BACK, 1.05) < 0.0
        and actor.raycast_distance(actor.to_global(Vector3(0.57, 0.14, -1.0)), actor.global_basis * Vector3.BACK, 0.5) > 0.0
        and actor.raycast_distance(actor.to_global(Vector3(0.30, 0.7, 1.9)), actor.global_basis * Vector3.FORWARD, 0.45) < 0.0
        and actor.body.half_w == Boss.BODY_RADIUS,
        "mira toca focinho e patas mas não ar ao lado nem a ponta decorativa da cauda")
    verify_sweep()
    verify_bounds_and_edits()
    verify_lifecycle()
    verify_guard()
    await create_timer(0.38).timeout
    root.get_node("Sfx").stop_playback()
    await create_timer(0.18).timeout
    print("Ardelume core: %d/%d checks" % [checks - failures, checks])
    quit(int(failures > 0))


func world_has_actor() -> bool:
    return floor_world.contacts.locations.has(actor.body)
