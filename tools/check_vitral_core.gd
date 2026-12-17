extends SceneTree
## Regra local, integração com o modelo e defesa nativa. Sem chunks ou saves.
const Boss = preload("res://scripts/entities/vitral_boss.gd")
const Visual = preload("res://scripts/entities/vitral_visual.gd")
const Contacts = preload("res://scripts/voxel/actor_contacts.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Stats = preload("res://scripts/player/player_stats.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const CENTER := Vector3(-424.5, 10.0, 425.5)
const AREA := AABB(Vector3(-429, 9.75, 421), Vector3(9, 3.75, 9))
const STEP := 0.05

class FloorFixture extends Node3D:
    var contacts := Contacts.new()
    var edits := {}
    var cover := false
    var reads := 0
    var rays := 0

    func get_block(x: int, y: int, z: int) -> int:
        reads += 1
        return edits.get(Vector3i(x, y, z), Ids.STONE if y < 10 else Ids.AIR)

    func collision_height(x: int, y: int, z: int, _fz: float, _fx: float, _width: float) -> float:
        return 1.0 if get_block(x, y, z) == Ids.STONE else 0.0

    func raycast(_origin: Vector3, _dir: Vector3, max_dist: float, _combat: bool) -> Dictionary:
        rays += 1
        return {"dist": max_dist * 0.5} if cover else {}


class TargetFixture extends Node3D:
    var stats := Stats.new()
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


var floor_fixture: FloorFixture
var victim: TargetFixture
var actor: Node3D
var visual: Node3D
var audio: Node
var warnings: Array[Dictionary] = []
var impacts: Array[Dictionary] = []
var clears := 0
var deaths := 0
var deflections := 0
var release_outside := false
var checks := 0
var failures := 0


func check(ok: bool, title: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", title)


func _initialize() -> void:
    _run.call_deferred()


func spawn(target: Node3D, model: Node3D = null, reach: float = Boss.CROSS_HALF_LENGTH) -> Node3D:
    var boss := Boss.new()
    boss.position = CENTER
    root.add_child(boss)
    boss.configure(floor_fixture, AREA, target, model, reach)
    boss.set_physics_process(false)
    return boss


func on_warning(center: Vector3, half_length: float, half_width: float, seconds: float) -> void:
    warnings.append({"center": center, "length": half_length, "width": half_width, "duration": seconds})


func on_refraction(center: Vector3, half_length: float, half_width: float) -> void:
    impacts.append({"center": center, "length": half_length, "width": half_width})
    if release_outside:
        victim.position = CENTER + Vector3.RIGHT * 8.0


func tick(boss: Node3D, count: int) -> void:
    for i in count:
        boss._physics_process(STEP)


func until_after_warning(boss: Node3D) -> void:
    for i in 30:
        if boss.phase != &"windup":
            return
        tick(boss, 1)


func reset(offset := Vector3(0.0, 0.0, 3.0)) -> void:
    actor.set_active(false)
    victim.position = CENTER + offset
    victim.stats.dead = false
    victim.creative = false
    victim.spectator = false
    victim.hits = 0
    warnings.clear()
    impacts.clear()
    clears = 0
    floor_fixture.cover = false
    floor_fixture.edits.clear()
    actor.set_active(true)
    actor.set_physics_process(false)
    tick(actor, 1)


func assert_hit(offset: Vector3, expected: bool, label: String) -> void:
    reset(offset)
    until_after_warning(actor)
    check(impacts.size() == 1 and clears == 1 and victim.hits == int(expected), label)


func rule_checks() -> void:
    var start: Vector3 = victim.position + Vector3.UP
    check(actor.global_position == CENTER and floor_fixture.contacts.locations.has(actor.body)
        and actor.raycast_distance(start, Vector3.FORWARD, 4.0) > 0.0,
        "pedestal mantém Vitral plantado, selecionável e com o contato voxel nativo")
    check(actor.raycast_distance(start, Vector3.FORWARD, 1.0) < 0.0
        and actor.raycast_distance(start + Vector3.UP * 1.28, Vector3.FORWARD, 4.0) < 0.0,
        "mira respeita alcance e não inclui ar acima da coroa")
    check(actor.raycast_distance(CENTER + Vector3(1.03, 1.45, 3), Vector3.FORWARD, 4.0) > 0.0
        and actor.raycast_distance(CENTER + Vector3(-1.03, 1.45, 3), Vector3.FORWARD, 4.0) > 0.0,
        "mira acompanha as placas esquerda e direita além do núcleo")
    check(actor.raycast_distance(CENTER + Vector3(1.03, 2.04, 3), Vector3.FORWARD, 4.0) < 0.0
        and actor.raycast_distance(CENTER + Vector3(3, 1.45, 0.64), Vector3.LEFT, 4.0) < 0.0,
        "acima das placas e atrás da silhueta o raio não atinge ar")
    actor.rotation.y = PI * 0.5
    var rotated_start: Vector3 = actor.to_global(Vector3(1.03, 1.45, 3.0))
    var rotated_dir: Vector3 = actor.global_basis * Vector3.FORWARD
    check(actor.raycast_distance(rotated_start, rotated_dir, 4.0) > 0.0
        and is_equal_approx(actor.body.half_w, Boss.BODY_RADIUS),
        "volumes da mira acompanham orientação local sem alargar contato voxel")
    actor.rotation.y = 0.0
    check(actor.raycast_distance(Vector3.INF, Vector3.FORWARD, 4.0) < 0.0
        and actor.raycast_distance(start, Vector3.ZERO, 4.0) < 0.0,
        "mira rejeita entradas não finitas ou sem direção")
    var short_actor := spawn(victim, null, 2.0)
    var long_actor := spawn(victim, null, 10.0)
    check(short_actor.cross_half_length == 2.0 and long_actor.cross_half_length == 4.0,
        "meia extensão certificada da arena pode encolher, nunca exceder o alcance do chefe")
    short_actor.free()
    long_actor.free()

    reset()
    check(warnings.size() == 1 and warnings[0] == {"center": CENTER, "length": 4.0,
        "width": Boss.CROSS_HALF_WIDTH, "duration": Boss.WINDUP_TIME} and actor.attack_center == CENTER,
        "aviso fixo no piso publica centro, meia extensão, meia largura e duração")
    var voice: int = audio._voice_serial
    tick(actor, 21)
    check(actor.phase == &"windup" and warnings.size() == 1 and impacts.is_empty() and victim.hits == 0
        and audio._voice_serial == voice, "preparação não repete som/aviso nem causa dano prematuro")
    victim.position += Vector3.RIGHT * 1.10
    until_after_warning(actor)
    check(impacts == [{"center": CENTER, "length": 4.0, "width": Boss.CROSS_HALF_WIDTH}]
        and clears == 1 and victim.hits == 0, "quatro quadrantes livres; esquiva não muda a cruz travada")

    assert_hit(Vector3(3, 0, 0.69), true, "braço X atinge por dentro da borda lateral")
    assert_hit(Vector3(0.69, 0, -3), true, "braço Z negativo atinge por dentro da borda lateral")
    assert_hit(Vector3(-3, 0, -0.74), false, "não atinge logo fora da borda lateral")
    assert_hit(Vector3(0.68, 0, 4.18), false, "não atinge além da ponta mesmo dentro da arena")
    assert_hit(Vector3(2.0, 0, 2.0), false, "quadrante diagonal é seguro mesmo perto do chefe")
    assert_hit(Vector3(0.26, 0, 0.25), true, "interseção das duas faixas produz um golpe, não dois")
    assert_hit(Vector3(3, 1.02, 0), false, "pulo acima da altura da refração escapa")
    check(Boss.cross_contains(CENTER + Vector3(0, 0, -4), CENTER, 4.0, Boss.CROSS_HALF_WIDTH)
        and not Boss.cross_contains(CENTER + Vector3(0, 0, -4.01), CENTER, 4.0, Boss.CROSS_HALF_WIDTH),
        "predicado geométrico coincide com a extremidade axial fechada")

    reset()
    floor_fixture.cover = true
    until_after_warning(actor)
    check(impacts.size() == 1 and victim.hits == 0, "parede inserida durante o aviso bloqueia dano sem duplicar efeito")
    reset()
    floor_fixture.edits[Vector3i(CENTER.floor()) + Vector3i.DOWN] = Ids.AIR
    until_after_warning(actor)
    check(clears == 1 and impacts.is_empty() and victim.hits == 0, "apoio central removido cancela a refração")
    reset()
    floor_fixture.edits[Vector3i(victim.position.floor())] = Ids.FLOW_FALLING
    until_after_warning(actor)
    check(impacts.size() == 1 and victim.hits == 0, "água corrente na célula alvo impede golpe pelo chão")
    reset()
    floor_fixture.edits[Vector3i(victim.position.floor()) + Vector3i.DOWN] = Ids.AIR
    until_after_warning(actor)
    check(impacts.size() == 1 and victim.hits == 0, "buraco aberto sob os pés impede o dano da faixa")
    reset()
    floor_fixture.edits[Vector3i(CENTER.floor())] = Ids.WATER
    actor.set_active(false)
    actor.set_active(true)
    actor.set_physics_process(false)
    warnings.clear()
    var before_reads := floor_fixture.reads
    tick(actor, 20)
    check(warnings.is_empty() and floor_fixture.reads - before_reads <= 20,
        "água no apoio impede aviso com retentativa limitada a intervalos locais")

    reset()
    release_outside = true
    until_after_warning(actor)
    release_outside = false
    tick(actor, 1)
    check(impacts.size() == 1 and victim.hits == 0 and actor.phase == &"idle"
        and actor.raycast_distance(start, Vector3.FORWARD, 4.0) < 0.0
        and not floor_fixture.contacts.locations.has(actor.body),
        "saída dentro do sinal cancela dano tardio, contato e mira")
    reset()
    actor.set_physics_process(true)
    victim.stats.dead = true
    tick(actor, 2)
    check(clears == 1 and impacts.is_empty() and not actor.is_physics_processing(),
        "morte do jogador cancela o aviso e desliga a atualização")
    reset()
    var original_hp: float = actor.hp
    actor.hurt(8.0, victim.position)
    actor.hurt(INF, victim.position)
    check(actor.hp == original_hp and deflections == 1, "casca fechada rebate golpe válido sem perder HP")
    until_after_warning(actor)
    tick(actor, 8)
    check(actor.phase == &"exposed" and victim.hits == 1 and victim.amount == Boss.REFRACTION_DAMAGE
        and victim.source == CENTER and victim.knock == Boss.REFRACTION_KNOCKBACK,
        "golpe único terminado deixa recuperação vulnerável e usa o caminho padrão de dano")
    actor.hurt(6.0, CENTER + Vector3.RIGHT * 10.0)
    actor.hurt(NAN, victim.position)
    actor.hurt(6.0, victim.position)
    check(actor.hp == original_hp - 6.0, "somente golpe válido de dentro da arena causa dano integral na janela")
    tick(actor, ceili(Boss.EXPOSED_TIME / STEP) + 1)
    check(actor.phase != &"exposed" and actor.global_position == CENTER,
        "janela expira sem movimentação, deslocamento ou novo impacto antecipado")


func pause_checks() -> void:
    reset()
    tick(actor, 3)
    var clock: float = actor._remaining
    var voice: int = audio._voice_serial
    paused = true
    tick(actor, 50)
    check(actor._remaining == clock and warnings.size() == 1 and actor.attack_center == CENTER
        and audio._voice_serial == voice and impacts.is_empty(),
        "pausa mantém a cruz travada sem avançar física, som ou impacto")
    paused = false
    until_after_warning(actor)
    tick(actor, 8)
    var hp: float = actor.hp
    paused = true
    actor.hurt(1000.0, victim.position)
    check(actor.phase == &"exposed" and actor.hp == hp
        and actor.raycast_distance(CENTER + Vector3(0.0, 1.0, 3.0), Vector3.FORWARD, 4.0) < 0.0,
        "não dá para selecionar ou ferir o chefe exposto enquanto pausado")
    paused = false


func model_and_death() -> void:
    reset()
    tick(actor, 16)
    actor.set_active(false)
    var mantle := visual.get_node("Mantle") as Node3D
    check(mantle.position.is_equal_approx(Visual.BODY_REST) and mantle.rotation.is_zero_approx()
        and not actor.is_physics_processing(), "suspender a luta devolve o modelo real à pose neutra sem tick")
    reset()
    until_after_warning(actor)
    tick(actor, 8)
    var before := mantle.transform
    actor.set_physics_process(true)
    actor.hurt(1000.0, victim.position)
    actor.hurt(1000.0, victim.position)
    check(deaths == 1 and actor.hp == 0.0 and actor.phase == &"dead" and not actor.is_physics_processing()
        and not floor_fixture.contacts.locations.has(actor.body),
        "morte é única e desliga contato e física imediatamente")
    check(mantle.transform.is_equal_approx(before), "morte não salta instantaneamente para a pose final")
    await create_timer(0.22, true, true).timeout
    var midway := mantle.transform
    paused = true
    await create_timer(0.20, true, true).timeout
    check(not before.is_equal_approx(midway) and mantle.transform.is_equal_approx(midway),
        "queda do modelo real começa, mas congela com a pausa")
    paused = false
    await create_timer(0.66, true, true).timeout
    check(visual._settled and not mantle.transform.is_equal_approx(midway) and not actor.is_physics_processing(),
        "queda finita termina sem ressuscitar a atualização do chefe")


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
    player.position = CENTER + Vector3.BACK * 3.0
    player.body.pos = player.position
    player.input_enabled = true
    player.frozen = false
    player.guard_slot = 0
    var before: int = player.inventory.get_stack(0).durability
    var crystal := spawn(player)
    tick(crystal, 1)
    until_after_warning(crystal)
    var after: int = player.inventory.get_stack(0).durability
    check(player.stats.health == Stats.MAX_HEALTH and after < before,
        "escudo real virado para Vitral absorve a faixa, consumindo durabilidade")
    player.rotation.y = PI
    crystal.set_active(false)
    crystal.set_active(true)
    crystal.set_physics_process(false)
    tick(crystal, 1)
    until_after_warning(crystal)
    check(is_equal_approx(player.stats.health, Stats.MAX_HEALTH - Boss.REFRACTION_DAMAGE)
        and player.inventory.get_stack(0).durability == after and player.velocity.z > 0.0,
        "escudo ao contrário não cobre: jogador recebe dano e recuo nativos")
    await create_timer(0.48).timeout
    audio.stop_playback()
    await create_timer(0.24).timeout
    crystal.queue_free()
    player.queue_free()
    await process_frame
    material_donor.free()


func _run() -> void:
    audio = root.get_node("Sfx")
    floor_fixture = FloorFixture.new()
    root.add_child(floor_fixture)
    victim = TargetFixture.new()
    victim.position = CENTER + Vector3.BACK * 3.0
    root.add_child(victim)
    visual = Visual.new()
    actor = spawn(victim, visual)
    actor.telegraph.connect(on_warning)
    actor.telegraph_cleared.connect(func() -> void: clears += 1)
    actor.refraction_at.connect(on_refraction)
    actor.defeated.connect(func() -> void: deaths += 1)
    actor.deflected.connect(func() -> void: deflections += 1)
    rule_checks()
    pause_checks()
    await model_and_death()
    await native_guard()
    print("Vitral core: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures != 0))
