extends SceneTree
## Exercita a crista e o alvo com a geometria da sala de referência. Nenhum
## save, bloco real ou estado de jogo; defesa final usa o jogador de produção.
const Boss = preload("res://scripts/entities/barao_boss.gd")
const Visual = preload("res://scripts/entities/barao_visual.gd")
const Contacts = preload("res://scripts/voxel/actor_contacts.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Stats = preload("res://scripts/player/player_stats.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const ORIGIN := Vector3(824.5, 8.0, -49.5)
const FROM := Vector3(824.5, 8.0, -48.5)
const TO := Vector3(824.5, 8.0, -42.5)
const SWIM := Vector3(824.5, 6.05, -45.5)
const AREA := AABB(Vector3(821, 5.75, -50), Vector3(7, 5, 9))
const TOP := 7.9375
const STEP := 0.05

class WaterFixture extends Node3D:
    var contacts := Contacts.new()
    var edits := {}
    var reads := 0

    func get_block(x: int, y: int, z: int) -> int:
        reads += 1
        var cell := Vector3i(x, y, z)
        if edits.has(cell):
            return edits[cell]
        if x >= 823 and x <= 825 and z >= -49 and z <= -43 and y in [6, 7]:
            return Ids.WATER
        return Ids.STONE if y < 8 else Ids.AIR


class TargetFixture extends Node3D:
    var stats := Stats.new()
    var body := Body.new()
    var creative := false
    var spectator := false
    var hits := 0
    var amount := 0.0
    var source := Vector3.INF
    var knock := 0.0

    func take_damage(damage: float, from: Vector3, knockback: float) -> void:
        hits += 1
        amount = damage
        source = from
        knock = knockback


var world: WaterFixture
var victim: TargetFixture
var actor: Node3D
var visual: Node3D
var audio: Node
var warnings: Array[Dictionary] = []
var crests: Array[Dictionary] = []
var clears := 0
var deaths := 0
var deflections := 0
var move_on_crest := false
var checks := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func check(ok: bool, title: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", title)


func test_arena() -> Dictionary:
    return {"wave_from": FROM, "wave_to": TO, "lane_axis": Vector3.BACK,
        "half_width": 0.55, "lane_offsets": [-1.0, 0.0, 1.0]}


func spawn(target: Node3D, model: Node3D = null, arena: Dictionary = {}) -> Node3D:
    var boss := Boss.new()
    boss.position = ORIGIN
    root.add_child(boss)
    boss.look_at(ORIGIN + Vector3.BACK)
    boss.configure(world, AREA, target, model, test_arena() if arena.is_empty() else arena)
    boss.set_physics_process(false)
    return boss


func on_warning(start: Vector3, axis: Vector3, length: float, half_width: float, seconds: float) -> void:
    warnings.append({"start": start, "axis": axis, "length": length, "width": half_width, "seconds": seconds})


func on_crest(center: Vector3, axis: Vector3, half_width: float, half_depth: float, progress: float) -> void:
    crests.append({"center": center, "axis": axis, "width": half_width, "depth": half_depth, "progress": progress})
    if move_on_crest and center.z + half_depth >= victim.position.z - 0.001:
        victim.position = SWIM + Vector3.RIGHT * 12.0


func tick(boss: Node3D, count: int) -> void:
    for i in count:
        boss._physics_process(STEP)


func until_phase_changes(boss: Node3D, phase: StringName) -> void:
    for i in 40:
        if boss.phase != phase:
            return
        tick(boss, 1)


func reset(at: Vector3 = SWIM) -> void:
    actor.set_active(false)
    victim.position = at
    victim.stats.dead = false
    victim.creative = false
    victim.spectator = false
    victim.hits = 0
    warnings.clear()
    crests.clear()
    clears = 0
    world.edits.clear()
    actor.set_active(true)
    actor.set_physics_process(false)
    tick(actor, 1)


func whole_wave(boss: Node3D) -> void:
    until_phase_changes(boss, &"windup")
    until_phase_changes(boss, &"wave")


func check_sweep() -> void:
    reset()
    var count_before := world.reads
    var voice: int = audio._voice_serial
    tick(actor, 20)
    var nominal := Vector3(FROM.x, TOP, FROM.z)
    check(actor.phase == &"windup" and warnings.size() == 1 and warnings[0].start.is_equal_approx(nominal - Vector3.BACK * 0.30)
        and is_equal_approx(warnings[0].length, 6.60) and warnings[0].width == 0.48
        and warnings[0].axis == Vector3.BACK and warnings[0].seconds == Boss.WINDUP_TIME
        and crests.is_empty() and clears == 0 and audio._voice_serial == voice and world.reads == count_before,
        "faixa travada no nível real; aviso é único e não consulta o terreno durante espera")
    until_phase_changes(actor, &"windup")
    check(crests.size() == 1 and crests[0].center.is_equal_approx(nominal) and crests[0].progress == 0.0
        and crests[0].depth == 0.30 and victim.hits == 0 and clears == 0,
        "crista começa na primeira célula sem acertar instantaneamente o outro extremo")
    tick(actor, 7)
    check(actor.phase == &"wave" and victim.hits == 0 and actor.crest_center.z < SWIM.z - 0.30,
        "jogador na faixa ainda não sofre antes da chegada da onda")
    while actor.phase == &"wave" and victim.hits == 0:
        tick(actor, 1)
    check(victim.hits == 1 and victim.amount == Boss.WAVE_DAMAGE and victim.source == ORIGIN
        and victim.knock == Boss.WAVE_KNOCKBACK, "cruzamento aciona dano e knockback pelo jogador, já submerso")
    # Reencontro propositalmente a mesma frente até ela alcançar o outro lado.
    for i in 30:
        if actor.phase != &"wave":
            break
        victim.position = Vector3(actor.crest_center.x, 6.05, actor.crest_center.z + 0.15)
        tick(actor, 1)
    var shape_consistent := true
    var previous := -0.1
    var far_edge: Vector3 = warnings[0].start + Vector3.BACK * float(warnings[0].length)
    for c: Dictionary in crests:
        var lo: Vector3 = c.center - c.axis * c.depth
        var hi: Vector3 = c.center + c.axis * c.depth
        shape_consistent = shape_consistent and c.progress > previous and c.axis == warnings[0].axis \
            and c.width == warnings[0].width and lo.z >= warnings[0].start.z - 0.0001 and hi.z <= far_edge.z + 0.0001
        previous = c.progress
    check(victim.hits == 1 and actor.phase == &"exposed" and clears == 1 and shape_consistent
        and crests[-1].progress == 1.0 and world.get_block(824, 7, -42) == Ids.STONE,
        "frente avança monotônica só dentro da faixa; segundo encontro não repete dano, margem oposta não recebe onda")
    check(world.reads - count_before < 20, "consultas durante o avanço ocorrem por célula cruzada, não a cada quadro")


func check_dodge_and_edits() -> void:
    reset(SWIM + Vector3.RIGHT)
    check(warnings.size() == 1 and is_equal_approx(warnings[0].start.x, SWIM.x + 1.0),
        "escolha congela a pista transversal mais perto da posição inicial")
    victim.position.x -= 0.51
    whole_wave(actor)
    check(victim.hits == 0 and crests.size() > 2 and is_equal_approx(crests[-1].center.x, SWIM.x + 1.0),
        "esquivar lateralmente para água adjacente não redireciona o aviso nem aplica dano")
    reset(SWIM + Vector3.UP * 2.57)
    whole_wave(actor)
    check(victim.hits == 0 and crests.size() > 2, "corpo acima da altura da crista escapa embora o X/Z esteja no caminho")
    reset(Vector3(824.5, 8.0, -41.75))
    whole_wave(actor)
    check(victim.hits == 0 and crests.size() > 2, "a onda não atravessa para a margem seca oposta")

    reset()
    world.edits[Vector3i(824, 7, -43)] = Ids.AIR
    whole_wave(actor)
    check(crests.is_empty() and victim.hits == 0 and clears == 1 and actor.phase == &"exposed",
        "fim da pista removido durante o aviso cancela o disparo antes de tocar a água")
    reset()
    world.edits[Vector3i(824, 7, -47)] = Ids.STONE
    whole_wave(actor)
    check(not crests.is_empty() and victim.hits == 0 and crests[-1].center.z + 0.30 < -47.0
        and clears == 1 and actor.phase == &"exposed", "obstrução intermediária seca encerra a frente antes da nova célula")
    reset()
    move_on_crest = true
    actor.set_physics_process(true)
    whole_wave(actor)
    move_on_crest = false
    check(victim.hits == 0 and clears == 1 and not actor.crest_center.is_finite()
        and actor.phase == &"idle" and not actor.is_physics_processing() and not world.contacts.locations.has(actor.body),
        "saída no mesmo sinal da crista cancela golpe, processo e contato sem esperar outro tick")
    var reads := world.reads
    tick(actor, 40)
    check(reads == world.reads and actor.raycast_distance(ORIGIN + Vector3.UP, Vector3.BACK, 4) < 0.0,
        "fora do duelo não há sonda, ataque ou mira ativa")


func check_life() -> void:
    reset()
    var before_hp: float = actor.hp
    actor.hurt(4.0, victim.position)
    actor.hurt(INF, victim.position)
    check(actor.hp == before_hp and deflections == 1, "guarda fechada rebate um golpe válido; valor inválido não aciona feedback")
    until_phase_changes(actor, &"windup")
    tick(actor, 4)
    var progress: float = actor.wave_progress
    var reads := world.reads
    paused = true
    tick(actor, 40)
    check(actor.phase == &"wave" and actor.wave_progress == progress and world.reads == reads,
        "pausa congela a crista sem consultas de água")
    paused = false
    until_phase_changes(actor, &"wave")
    paused = true
    actor.hurt(4.0, victim.position)
    check(actor.hp == before_hp and actor.raycast_distance(ORIGIN + Vector3.UP, Vector3.BACK, 4) < 0.0,
        "não se fere nem seleciona o guardião aberto enquanto o jogo pausa")
    paused = false
    actor.hurt(8.0, ORIGIN + Vector3.BACK * 13.0)
    actor.hurt(8.0, victim.position)
    check(actor.hp == before_hp - 8.0 and actor.phase == &"exposed",
        "recuperação recebe dano integral só de dentro do volume do duelo")
    tick(actor, ceili(Boss.EXPOSED_TIME / STEP) + 1)
    check(actor.phase != &"exposed" and actor.position == ORIGIN, "guarda volta a fechar sem que o chefe saia da margem")
    reset()
    victim.stats.dead = true
    actor.set_physics_process(true)
    tick(actor, 1)
    check(clears == 1 and crests.is_empty() and not actor.is_physics_processing(),
        "morte do jogador cancela preparação e desliga o processo")
    reset()
    var invalid := test_arena()
    invalid.wave_to = TO + Vector3.BACK * 2.0
    var no_margin := spawn(victim, null, invalid)
    tick(no_margin, 15)
    check(not no_margin.wave_origin.is_finite() and not world.contacts.locations.has(no_margin.body),
        "configuração sem espaço certificado no final da pista não ativa nem lança")
    no_margin.free()
    var dry_end := test_arena()
    dry_end.wave_to = TO + Vector3.BACK
    var on_dry := spawn(victim, null, dry_end)
    tick(on_dry, 20)
    check(on_dry.phase == &"idle" and not on_dry.wave_origin.is_finite(),
        "sem fonte na ponta, não anuncia faixa mesmo quando a margem cabe no volume do duelo")
    on_dry.free()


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
    player.position = SWIM
    player.body.pos = player.position
    player.input_enabled = true
    player.frozen = false
    player.guard_slot = 0
    var shield: int = player.inventory.get_stack(0).durability
    var gate := spawn(player)
    tick(gate, 1)
    whole_wave(gate)
    var after: int = player.inventory.get_stack(0).durability
    check(player.stats.health == Stats.MAX_HEALTH and after < shield,
        "escudo nativo voltado à comporta bloqueia uma vez e gasta durabilidade")
    player.rotation.y = PI
    gate.set_active(false)
    gate.set_active(true)
    gate.set_physics_process(false)
    tick(gate, 1)
    whole_wave(gate)
    check(is_equal_approx(player.stats.health, Stats.MAX_HEALTH - Boss.WAVE_DAMAGE)
        and player.inventory.get_stack(0).durability == after and player.velocity.z > 0.0,
        "escudo ao contrário não segura a crista: vida e recuo reais")
    await create_timer(0.48).timeout
    audio.stop_playback()
    await create_timer(0.24).timeout
    gate.queue_free()
    player.queue_free()
    await process_frame
    material_donor.free()


func model_and_death() -> void:
    reset()
    tick(actor, 12)
    actor.set_active(false)
    var crown: Node3D = visual.get_node("Frame")
    var rest := crown.transform
    check(not actor.is_physics_processing() and not world.contacts.locations.has(actor.body),
        "modelo suspenso sem atualização nem contato vivo")
    reset()
    whole_wave(actor)
    var before := crown.transform
    actor.set_physics_process(true)
    actor.hurt(1000.0, victim.position)
    actor.hurt(1000.0, victim.position)
    check(deaths == 1 and actor.hp == 0.0 and actor.phase == &"dead"
        and not actor.is_physics_processing() and not world.contacts.locations.has(actor.body),
        "vitória única desliga corpo/ataques antes da animação de queda")
    var finished := [false]
    visual.fall_finished.connect(func() -> void: finished[0] = true)
    await create_timer(0.86, true, true).timeout
    check(finished[0] and not crown.transform.is_equal_approx(before)
        and not crown.transform.is_equal_approx(rest) and not actor.is_physics_processing(),
        "queda real finita termina sem reativar ator")


func _run() -> void:
    audio = root.get_node("Sfx")
    world = WaterFixture.new()
    root.add_child(world)
    victim = TargetFixture.new()
    victim.position = SWIM
    root.add_child(victim)
    visual = Visual.new()
    actor = spawn(victim, visual)
    actor.telegraph.connect(on_warning)
    actor.crest_advanced.connect(on_crest)
    actor.cleared.connect(func() -> void: clears += 1)
    actor.defeated.connect(func() -> void: deaths += 1)
    actor.deflected.connect(func() -> void: deflections += 1)
    check(world.contacts.locations.has(actor.body) and actor.raycast_distance(
        actor.to_global(Vector3(0.56, 1.0, -2.0)), actor.global_basis * Vector3.BACK, 1.35) > 0.0
        and actor.raycast_distance(actor.to_global(Vector3(0.56, 1.9, -2.0)),
        actor.global_basis * Vector3.BACK, 1.35) < 0.0
        and actor.body.half_w == Boss.BODY_RADIUS,
        "mira local toca a folha da comporta sem inflar a colisão ou atingir ar na mesma profundidade da copa")
    check_sweep()
    check_dodge_and_edits()
    check_life()
    await model_and_death()
    await native_guard()
    print("Barão core: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures != 0))
