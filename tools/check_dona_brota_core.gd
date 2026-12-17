extends SceneTree
## Encontro local da guardiã, sem terreno salvo. A guarda usa o controlador nativo.
const Plant = preload("res://scripts/entities/dona_brota.gd")
const Visual = preload("res://scripts/entities/dona_brota_visual.gd")
const Contacts = preload("res://scripts/voxel/actor_contacts.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Stats = preload("res://scripts/player/player_stats.gd")
const Inventory = preload("res://scripts/player/inventory.gd")

const AREA := AABB(Vector3(-10, -0.10, -10), Vector3(20, 4, 20))
const STEP := 0.05

class Terrain extends Node3D:
    var contacts := Contacts.new()
    var shield_from_plant := false
    var shield_from_mark := false
    var remove_floor := false
    var flooded := false
    var block_reads := 0
    var rays := 0

    func get_block(_x: int, y: int, _z: int) -> int:
        block_reads += 1
        if flooded and y == 0:
            return Ids.WATER
        if remove_floor:
            return Ids.AIR
        return Ids.STONE if y < 0 else Ids.AIR

    func collision_height(_x: int, y: int, _z: int, _fz: float, _fx: float, _width: float) -> float:
        return 1.0 if y < 0 and not remove_floor else 0.0

    func raycast(origin: Vector3, _dir: Vector3, max_dist: float, _combat: bool) -> Dictionary:
        rays += 1
        if shield_from_plant and absf(origin.y - 1.15) < 0.001:
            return {"dist": max_dist * 0.5}
        if shield_from_mark and absf(origin.y - 0.42) < 0.001:
            return {"dist": max_dist * 0.5}
        return {}

class Player extends Node3D:
    var stats := Stats.new()
    var spectator := false
    var creative := false
    var hits := 0
    var amount := 0.0
    var from := Vector3.INF
    var knock := 0.0

    func take_damage(damage: float, source: Vector3, knockback: float) -> void:
        hits += 1
        amount = damage
        from = source
        knock = knockback

var terrain: Terrain
var target: Player
var boss: Node3D
var visual: Node3D
var audio: Node
var warnings: Array[Dictionary] = []
var bursts: Array[Vector3] = []
var clears := 0
var deaths := 0
var moves_on_burst := false
var checks := 0
var failures := 0


func check(ok: bool, title: String) -> void:
    checks += 1
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)


func _initialize() -> void:
    call_deferred("_run")


func _run() -> void:
    audio = root.get_node("Sfx")
    terrain = Terrain.new()
    root.add_child(terrain)
    target = Player.new()
    target.position = Vector3(3, 0, 0)
    root.add_child(target)
    boss = Plant.new()
    visual = Visual.new()
    root.add_child(boss)
    boss.configure(terrain, AREA, target, visual)
    boss.set_physics_process(false)
    boss.telegraph.connect(func(point: Vector3, radius: float, duration: float) -> void:
        warnings.append({"point": point, "radius": radius, "duration": duration}))
    boss.telegraph_cleared.connect(func() -> void: clears += 1)
    boss.eruption_at.connect(func(point: Vector3, _radius: float) -> void:
        bursts.append(point)
        if moves_on_burst:
            target.position.x = 11.0)
    boss.defeated.connect(func() -> void: deaths += 1)

    check(terrain.contacts.locations.has(boss.body) and boss.global_position.is_zero_approx(),
        "Chefe fica plantada e registra contato local")
    check(boss.raycast_distance(Vector3(3, 1, 0), Vector3.LEFT, 5) > 0.0
        and boss.raycast_distance(Vector3(3, 1, 0), Vector3.LEFT, 1) < 0.0
        and boss.raycast_distance(Vector3(3, 2.1, 0), Vector3.LEFT, 5) < 0.0,
        "Mira pega o tronco, sem alcançar além do limite nem acima da copa")
    boss.hurt(8.0, Vector3(11, 0, 0))
    boss.hurt(INF, target.position)
    check(boss.hp == Plant.MAX_HP, "Mira não autoriza dano de fora da arena ou valor inválido")
    boss.hurt(8.0, target.position)
    check(is_equal_approx(boss.hp, Plant.MAX_HP - 2.0), "Casca atenua dano enquanto fechada")

    target.position.x = 9.0
    steps(boss, 6)
    check(warnings.is_empty(), "Jogador dentro da arena mas além do alcance não ativa ataque")
    target.position.x = 3.0
    terrain.shield_from_plant = true
    var reads := terrain.rays
    steps(boss, 20)
    check(warnings.is_empty() and terrain.rays - reads <= 6, "Cobertura impede aviso e mantém retry local limitado")
    terrain.shield_from_plant = false
    terrain.flooded = true
    steps(boss, 8)
    check(warnings.is_empty(), "Não marca superfície alagada da arena")
    terrain.flooded = false

    reset_marks()
    var voice: int = audio._voice_serial
    steps(boss, 1)
    check(boss.phase == &"windup" and warnings.size() == 1 and warnings[0].point == Vector3(3, 0, 0)
        and warnings[0].radius == Plant.ERUPTION_RADIUS and warnings[0].duration == Plant.WINDUP_TIME,
        "Uma preparação visível no ponto seco dos pés, raio e tempo públicos")
    target.position.z = 2.0
    steps(boss, 10)
    check(warnings.size() == 1 and boss.attack_point == Vector3(3, 0, 0) and target.hits == 0
        and audio._voice_serial == voice + 1, "Aviso fixo, sem dano prematuro nem repetição de som")
    finish_warning(boss)
    check(boss.phase == &"eruption" and bursts == [Vector3(3, 0, 0)] and clears == 1 and target.hits == 0,
        "Desviar de lado escapa do golpe anunciado uma vez")
    check(boss.global_position.is_zero_approx(), "Nenhuma investida ou busca de caminho")

    reset_marks()
    steps(boss, 1)
    target.position.y = 1.15
    finish_warning(boss)
    check(bursts.size() == 1 and target.hits == 0, "Salto suficientemente alto passa sobre a erupção")

    reset_marks()
    steps(boss, 1)
    terrain.shield_from_plant = true
    finish_warning(boss)
    check(clears == 1 and bursts.is_empty() and target.hits == 0, "Parede depois do aviso impede a erupção")
    terrain.shield_from_plant = false
    reset_marks()
    steps(boss, 1)
    target.position.z = 0.5
    terrain.shield_from_mark = true
    finish_warning(boss)
    check(bursts.size() == 1 and target.hits == 0, "Anteparo entre o ponto e o corpo intercepta o golpe")
    terrain.shield_from_mark = false

    reset_marks()
    steps(boss, 1)
    terrain.remove_floor = true
    finish_warning(boss)
    check(clears == 1 and bursts.is_empty() and target.hits == 0, "Retirar o chão invalida o ponto sem dano fantasma")
    terrain.remove_floor = false

    reset_marks()
    steps(boss, 1)
    moves_on_burst = true
    finish_warning(boss)
    moves_on_burst = false
    check(bursts.size() == 1 and target.hits == 0, "Saída da arena até em callback da erupção nunca causa dano")

    reset_marks()
    steps(boss, 1)
    finish_warning(boss)
    check(target.hits == 1 and target.amount == Plant.ERUPTION_DAMAGE and target.from == boss.global_position
        and target.knock == Plant.ERUPTION_KNOCKBACK, "Impacto único chama dano/armadura/escudo pelo caminho nativo")
    steps(boss, 15)
    check(target.hits == 1 and boss.phase == &"exposed", "Impacto não repete e deixa a janela de contra-ataque")
    var before: float = boss.hp
    boss.hurt(8.0, target.position)
    check(is_equal_approx(boss.hp, before - 8.0), "Janela exposta aceita dano integral")
    steps(boss, int(ceil(Plant.EXPOSED_TIME / STEP)) + 2)
    check(boss.phase != &"exposed", "Janela de vulnerabilidade tem fim")

    reset_marks()
    steps(boss, 1)
    target.position.x = 11.0
    steps(boss, 30)
    check(boss.phase == &"idle" and clears == 1 and not boss.attack_point.is_finite() and bursts.is_empty()
        and target.hits == 1, "Sair cancela o aviso e nenhum novo impacto roda fora da arena")
    reset_marks()
    steps(boss, 1)
    target.stats.dead = true
    steps(boss, 25)
    check(boss.phase == &"idle" and clears == 1 and bursts.is_empty() and warnings.size() == 1,
        "Morte do jogador cancela preparação sem reiniciar ataques")
    target.stats.dead = false
    boss.set_physics_process(true)
    var ticking_before_suspend: bool = boss.is_physics_processing()
    boss.set_active(false)
    check(ticking_before_suspend and not boss.is_physics_processing() and not terrain.contacts.locations.has(boss.body)
        and boss.raycast_distance(Vector3(3, 1, 0), Vector3.LEFT, 5) < 0.0, "Suspensão limpa contato e desliga o tick")

    await check_pause()
    await check_death()
    await check_native_guard()
    audio.stop_playback()
    await create_timer(0.12).timeout
    print("Dona Brota: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures != 0))


func steps(actor: Node3D, count: int) -> void:
    for _i in range(count):
        actor._physics_process(STEP)


func finish_warning(actor: Node3D) -> void:
    for _i in range(32):
        if actor.phase != &"windup":
            return
        steps(actor, 1)


func reset_marks() -> void:
    boss.set_active(false)
    target.position = Vector3(3, 0, 0)
    boss.set_active(true)
    boss.set_physics_process(false)
    warnings.clear()
    bursts.clear()
    clears = 0


func check_pause() -> void:
    reset_marks()
    steps(boss, 4)
    var clock: float = boss._phase_time
    var position_on_ground: Vector3 = boss.attack_point
    var serial: int = audio._voice_serial
    boss.set_physics_process(true)
    paused = true
    for _i in range(4):
        await physics_frame
    check(boss._phase_time == clock and boss.attack_point == position_on_ground and warnings.size() == 1
        and audio._voice_serial == serial, "Pausa do jogo conserva aviso sem duplicar som")
    paused = false
    for _i in range(4):
        await physics_frame
    boss.set_physics_process(false)
    check(boss._phase_time < clock and boss.attack_point == position_on_ground and warnings.size() == 1
        and audio._voice_serial == serial, "Retoma a mesma preparação no mesmo ponto")


func check_death() -> void:
    reset_marks()
    steps(boss, 8)
    var stalk := visual.get_node("Caule") as Node3D
    var alive_scale := stalk.scale
    var voice: int = audio._voice_serial
    boss.set_physics_process(true)
    var ticking_before_death: bool = boss.is_physics_processing()
    boss.hurt(1000.0, target.position)
    boss.hurt(1000.0, target.position)
    check(ticking_before_death and boss.phase == &"dead" and boss.hp == 0.0 and deaths == 1 and clears == 1 and bursts.is_empty()
        and audio._voice_serial == voice + 1 and not boss.is_physics_processing()
        and not terrain.contacts.locations.has(boss.body), "Vitória, cancelamento e som são únicos; IA desliga")
    check(stalk.scale.is_equal_approx(alive_scale), "A pose de morte começa sem salto instantâneo")
    await create_timer(0.88, true, true).timeout
    check(stalk.scale.y < alive_scale.y - 0.10 and visual._wilt_finished, "Visual real murcha e termina sem IA viva")


func check_native_guard() -> void:
    var model_world = load("res://scripts/voxel/voxel_world.gd").new()
    model_world.setup(1, "", 2, false)
    var hero = load("res://scripts/player/player_controller.gd").new()
    hero.world = model_world
    root.add_child(hero)
    hero.set_process(false)
    hero.set_physics_process(false)
    hero.stats = Stats.new()
    hero.inventory = Inventory.new()
    hero.inventory.add_item(Ids.SHIELD, 1)
    hero.position = Vector3(0, 0, 3)
    hero.body.pos = hero.position
    hero.input_enabled = true
    hero.frozen = false
    hero.guard_slot = 0
    var durability: int = hero.inventory.get_stack(0).durability
    var actor := Plant.new()
    root.add_child(actor)
    actor.configure(terrain, AREA, hero)
    actor.set_physics_process(false)
    steps(actor, 1)
    finish_warning(actor)
    check(hero.stats.health == Stats.MAX_HEALTH and hero.inventory.get_stack(0).durability < durability,
        "Escudo do jogador real voltado à planta bloqueia a erupção")
    var remaining: int = hero.inventory.get_stack(0).durability
    actor.set_active(false)
    actor.set_active(true)
    actor.set_physics_process(false)
    hero.rotation.y = PI
    steps(actor, 1)
    finish_warning(actor)
    check(is_equal_approx(hero.stats.health, Stats.MAX_HEALTH - Plant.ERUPTION_DAMAGE)
        and hero.inventory.get_stack(0).durability == remaining and hero.velocity.z > 0.0,
        "Escudo voltado para longe não bloqueia; rota real aplica vida e recuo")
    # O AudioListener que o jogador nativo cria deve sobreviver ao descarte
    # das vozes SFX e Music. A falha artificial de mixagem no encerramento
    # não deve se confundir com instabilidades do encontro.
    await create_timer(0.48).timeout
    audio.stop_playback()
    await create_timer(0.24).timeout
    actor.queue_free()
    hero.queue_free()
    await process_frame
    model_world.free()
