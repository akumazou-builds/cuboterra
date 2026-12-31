extends SceneTree

const Boss = preload("res://scripts/entities/brocaco.gd")
const Visual = preload("res://scripts/entities/brocaco_visual.gd")
const Contacts = preload("res://scripts/voxel/actor_contacts.gd")
var failures := 0
var pass_count := 0

class Terrain extends Node3D:
    var wall_x := -30
    var contacts := Contacts.new()
    func collision_height(x: int, y: int, _z: int, _z0: float, _x0: float, _w: float) -> float:
        return 1.0 if y < 0 or x == wall_x else 0.0
    func get_block(_x: int, _y: int, _z: int) -> int:
        return 1
    func raycast(origin: Vector3, dir: Vector3, _distance: float, _combat: bool) -> Dictionary:
        return {"wall": true} if minf(origin.x, origin.x + dir.x) < wall_x and maxf(origin.x, origin.x+dir.x) > wall_x + 1 else {}

class Player extends Node3D:
    var damage := 0.0
    var count := 0
    var spectator := false
    var creative := false
    func take_damage(amount: float, _origin: Vector3, _knockback: float) -> void:
        damage += amount
        count += 1

class PoseProbe extends Node3D:
    var calls := 0
    var idle_time := 0.0
    var recent_phase: StringName

    func set_pose(delta: float, _motion: float, phase: StringName, _progress: float) -> void:
        calls += 1
        recent_phase = phase
        if phase == &"idle":
            idle_time += maxf(delta, 0.0)

var boss
var player: Player
var terrain: Terrain
var deaths := 0
var audio: Node

func _initialize() -> void:
    call_deferred("_run")

func check(label: String, ok: bool) -> void:
    print("PASS " if ok else "FAIL ", label)
    if ok:
        pass_count += 1
    else:
        failures += 1

func run_steps(count: int) -> void:
    for _i in range(count):
        boss._physics_process(0.05)

func _has_cue(clip: String, expected_serial: int) -> bool:
    if audio._voice_serial != expected_serial or not audio._streams.has(clip):
        return false
    for emitter: AudioStreamPlayer3D in audio._animal_emitters:
        if emitter.get_meta("order", 0) == expected_serial:
            return emitter.get_meta("source_id", 0) == boss.get_instance_id() \
                and emitter.stream == audio._streams[clip] and emitter.bus == &"SFX" \
                and emitter.max_distance == Boss.CUE_RADIUS \
                and emitter.global_position.is_equal_approx(boss.global_position + Vector3.UP * 0.95)
    return false


func _check_timing() -> void:
    var runner := Boss.new()
    var pose := PoseProbe.new()
    root.add_child(runner)
    runner.configure(terrain, AABB(Vector3(-30.0, -0.1, -30.0), Vector3(60, 5, 60)), player, pose)
    runner.set_physics_process(false)
    player.position = Vector3(0.0, 0.0, 20.0)
    runner._physics_process(0.07)
    var first_heading := -runner.global_basis.z
    check("giro da preparação não vira 180 graus num só quadro",
        first_heading.dot(Vector3.FORWARD) > 0.98 and runner._charge_dir == Vector3.BACK)
    runner._physics_process(0.07)
    var mid_heading := -runner.global_basis.z
    check("giro intermediário aponta entre pose inicial e alvo",
        absf(mid_heading.x) > 0.15 and mid_heading.dot(Vector3.BACK) < 0.9)
    player.position = Vector3(8.0, 0.0, 20.0)
    for _i in range(25):
        if runner.phase != &"windup":
            break
        runner._physics_process(0.07)
    check("investida começa alinhada à direção já anunciada",
        runner.phase == &"charge" and (-runner.global_basis.z).dot(Vector3.BACK) > 0.999
        and runner._charge_dir == Vector3.BACK and runner.position.is_zero_approx())
    for _i in range(25):
        if runner.phase != &"charge":
            break
        runner._physics_process(0.07)
    check("último quadro não excede distância anunciada da investida",
        runner.phase == &"recover" and is_equal_approx(runner.position.z, Boss.CHARGE_SPEED * Boss.CHARGE_TIME))

    var before: int = audio._voice_serial
    player.position = Vector3(80.0, 0.0, 80.0)
    runner._physics_process(0.05)
    check("saída cancela fase e inicia assentamento da pose",
        runner.phase == &"idle" and pose.recent_phase == &"idle" and pose.idle_time > 0.0)
    for _i in range(8):
        runner._physics_process(0.05)
    var calls_at_rest := pose.calls
    for _i in range(8):
        runner._physics_process(0.05)
    check("repouso fora do alcance é finito e não toca outra voz",
        pose.idle_time >= 0.15 and pose.idle_time <= 0.21 and pose.calls == calls_at_rest and audio._voice_serial == before)

    # Pausa real da SceneTree no meio da preparação, sem chamar a IA manualmente.
    player.position = Vector3(8.0, 0.0, 20.0)
    runner._physics_process(0.05)
    runner._physics_process(0.05)
    var pose_before_pause := pose.calls
    var phase_time_before_pause: float = runner._phase_time
    var basis_before_pause := runner.global_basis
    var cues_before_pause: int = audio._voice_serial
    runner.set_physics_process(true)
    paused = true
    for _i in range(4):
        await physics_frame
    check("pausa do jogo congela fase, orientação, pose e sinais de áudio",
        runner.phase == &"windup" and runner._phase_time == phase_time_before_pause
        and runner.global_basis == basis_before_pause and pose.calls == pose_before_pause
        and audio._voice_serial == cues_before_pause)
    paused = false
    for _i in range(4):
        await physics_frame
    check("retomada avança a mesma preparação, sem reiniciar áudio",
        runner.phase == &"windup" and runner._phase_time < phase_time_before_pause
        and pose.calls > pose_before_pause and audio._voice_serial == cues_before_pause)
    runner.queue_free()
    await process_frame


func _check_visual_death() -> void:
    var actor := Boss.new()
    var skin := Visual.new()
    root.add_child(actor)
    actor.configure(terrain, AABB(Vector3(-5, -0.1, -5), Vector3(10, 5, 10)), player, skin)
    actor.set_physics_process(false)
    player.position = Vector3(3, 0, 0)
    for _i in range(9):
        actor._physics_process(0.05)
    var chassis := skin.get_node("Carapace") as Node3D
    var standing := chassis.position
    actor.hurt(400.0, player.position)
    check("golpe letal inicia derrota sem salto imediato de pose ou lógica viva",
        actor.phase == &"dead" and not actor.is_physics_processing() and chassis.position.is_equal_approx(standing))
    await create_timer(0.24, true, true).timeout
    var halfway := chassis.position
    check("modelo real continua caindo depois de desligar IA da luta", halfway.y < standing.y - 0.025)
    paused = true
    await create_timer(0.14, true, true).timeout
    check("pausa conserva a pose intermediária da queda", chassis.position.is_equal_approx(halfway))
    paused = false
    await create_timer(0.60, true, true).timeout
    var finished := chassis.transform
    await create_timer(0.12, true, true).timeout
    check("queda termina imóvel, sem reativar a lógica da luta",
        chassis.transform.is_equal_approx(finished) and chassis.position.y < halfway.y - 0.02
        and not actor.is_physics_processing())
    actor.queue_free()
    await process_frame


func _run() -> void:
    audio = root.get_node("Sfx")
    var serial: int = audio._voice_serial
    terrain = Terrain.new()
    root.add_child(terrain)
    player = Player.new()
    root.add_child(player)
    player.position = Vector3(3, 0, 0)
    boss = Boss.new()
    root.add_child(boss)
    boss.configure(terrain, AABB(Vector3(-5, -0.1, -5), Vector3(10, 5, 10)), player)
    boss.set_physics_process(false)
    boss.defeated.connect(func() -> void: deaths += 1)
    check("ray selects front", is_equal_approx(boss.raycast_distance(Vector3(3, 0.5, 0), Vector3.LEFT, 5), 3-Boss.BODY_RADIUS))
    check("ray misses when terrain is closer", boss.raycast_distance(Vector3(3, 0.5, 0), Vector3.LEFT, 1) < 0.0)
    check("ray does not select above", boss.raycast_distance(Vector3(3, 2, 0), Vector3.LEFT, 5) < 0.0)
    boss.hurt(12, player.position)
    # A armadura do Brocaço da 0.1.5 absorve um quarto do golpe.
    var after_hit := Boss.MAX_HP - 9.0
    check("armadura deixa passar 9 dos 12 pontos", boss.hp == after_hit)
    boss.hurt(100, Vector3(5.1, 0, 0))
    check("ataque de fora da arena não causa dano", boss.hp == after_hit)
    run_steps(1)
    check("preparação: uma voz SFX 3D na posição do chefe", _has_cue("brocaco_windup", serial + 1))
    check("visible initial windup and fixed heading", boss.phase == &"windup" and boss._charge_dir == Vector3.RIGHT)
    run_steps(10)
    check("preparação não repete entre quadros", audio._voice_serial == serial + 1)
    check("no damage before telegraph", player.count == 0 and boss.position == Vector3.ZERO)
    run_steps(17)
    check("impacto na vítima usa sinal de pedra distinto", _has_cue("brocaco_impact", serial + 2))
    check("charge applies damage once", player.count == 1 and player.damage == Boss.CHARGE_DAMAGE and boss.phase == &"recover")
    run_steps(3)
    check("no repeat strike during recovery", player.count == 1)
    boss.set_active(false)
    check("inactive boss not targetable", boss.raycast_distance(Vector3(3, 0.5, 0), Vector3.LEFT, 5) < 0.0)
    boss.set_active(true)
    boss.set_physics_process(false)
    boss.position = Vector3.ZERO
    boss.body.pos = Vector3.ZERO
    player.position = Vector3(2, 0, 0)
    run_steps(1)
    player.position = Vector3(3, 0, -3)
    terrain.wall_x = 2
    run_steps(23)
    check("atordoamento tem som único e distinto do contato", _has_cue("brocaco_stun", serial + 4))
    check("dodge does not attract charge and wall stuns", boss.phase == &"stunned" and boss.position.x <= 2-Boss.BODY_RADIUS and player.count == 1)
    boss.hurt(5, player.position)
    check("atordoado recebe os cinco pontos do golpe", boss.hp == after_hit - 5.0)
    boss.hurt(100, player.position)
    boss.hurt(100, player.position)
    check("vitória toca uma vez mesmo com golpe excedente", _has_cue("brocaco_down", serial + 5))
    check("death terminal and emitted once", boss.hp == 0.0 and deaths == 1 and boss.phase == &"dead" and not boss.is_physics_processing())
    check("morte desregistra contato", not terrain.contacts.locations.has(boss.body))
    terrain.wall_x = -30
    var other := Boss.new()
    root.add_child(other)
    var visual := Visual.new()
    other.configure(terrain, AABB(Vector3(-5, -0.1, -5), Vector3(10, 5, 10)), player, visual)
    other.set_physics_process(false)
    check("chefe registra contato na arena", terrain.contacts.locations.has(other.body))
    var front_hit := other.raycast_distance(Vector3(0, 1, -3), Vector3.BACK, 2)
    check("broca clicável com modelo e corpo fora do alcance", front_hit > 1.2 and front_hit < 1.6)
    check("obstáculo mais próximo continua ocultando a broca",
        other.raycast_distance(Vector3(0, 1, -3), Vector3.BACK, 1.20) < 0.0)
    check("modelo fica dentro do nó do chefe", visual.get_parent() == other)
    # Mire no eixo da ponta inclinada por uma pose real. O raio é curto
    # para não alcançar o corpo e fica abaixo da caixa fixa antiga.
    for i in range(72):
        visual.set_pose(1.0 / 60.0, 0.0, &"stunned", float(i) / 144.0)
    var tip_pivot := visual.get_node("Carapace/Visor/Borer") as Node3D
    var tip := tip_pivot.to_global(Vector3(0.0, 0.0, -0.77))
    var low_origin := tip + Vector3.FORWARD * 0.40
    var drill_hit := other.raycast_distance(low_origin, Vector3.BACK, 0.58)
    check("broca baixa selecionável durante a pose de atordoamento",
        tip.y < Boss.DRILL_HITBOX.position.y and drill_hit >= 0.0 and drill_hit <= 0.40)
    check("raio curto deslocado da broca baixa não inventa acerto",
        other.raycast_distance(low_origin + Vector3.RIGHT * 0.65, Vector3.BACK, 0.58) < 0.0)
    other.set_active(false)
    check("suspensão retira contato e preserva vida", not terrain.contacts.locations.has(other.body) and other.hp == Boss.MAX_HP)
    var peripheral := Boss.new()
    root.add_child(peripheral)
    peripheral.configure(terrain, AABB(Vector3(-5, -0.1, -5), Vector3(10, 5, 10)), player,
        null, AABB(Vector3(-5.6, -0.1, -5.6), Vector3(11.2, 5, 11.2)))
    peripheral.set_physics_process(false)
    player.position = Vector3(5.25, 0, 0)
    peripheral.hurt(4, player.position)
    check("jogador junto à parede pode atingir o chefe", peripheral.hp == Boss.MAX_HP - 3.0)
    peripheral._physics_process(0.05)
    check("jogador junto à parede desperta preparação", peripheral.phase == &"windup")
    player.position.z = 3.0
    for _i in range(32):
        peripheral._physics_process(0.05)
    check("investida conserva limite interno e atordoa", peripheral.phase == &"stunned"
        and is_equal_approx(peripheral.position.x, 5.0 - Boss.BODY_RADIUS))
    await _check_timing()
    await _check_visual_death()
    audio.stop_playback()
    await create_timer(0.12).timeout
    print("Brocaço: %s passaram, %s falharam" % [pass_count, failures])
    quit(1 if failures else 0)
