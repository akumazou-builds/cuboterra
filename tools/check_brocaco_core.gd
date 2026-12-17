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
    check("armor reduces ordinary damage", boss.hp == 33.0)
    boss.hurt(100, Vector3(5.1, 0, 0))
    check("cannot snipe from outside the arena", boss.hp == 33.0)
    run_steps(1)
    check("preparação: uma voz SFX 3D na posição do chefe", _has_cue("panel_open", serial + 1))
    check("visible initial windup and fixed heading", boss.phase == &"windup" and boss._charge_dir == Vector3.RIGHT)
    run_steps(10)
    check("preparação não repete entre quadros", audio._voice_serial == serial + 1)
    check("no damage before telegraph", player.count == 0 and boss.position == Vector3.ZERO)
    run_steps(17)
    check("impacto na vítima usa sinal de pedra distinto", _has_cue("dig_stone", serial + 2))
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
    check("atordoamento tem som único e distinto do contato", _has_cue("break_stone", serial + 4))
    check("dodge does not attract charge and wall stuns", boss.phase == &"stunned" and boss.position.x <= 2-Boss.BODY_RADIUS and player.count == 1)
    boss.hurt(5, player.position)
    check("stun opens full damage", boss.hp == 28.0)
    boss.hurt(100, player.position)
    boss.hurt(100, player.position)
    check("vitória toca uma vez mesmo com golpe excedente", _has_cue("craft", serial + 5))
    check("death terminal and emitted once", boss.hp == 0.0 and deaths == 1 and boss.phase == &"dead" and not boss.is_physics_processing())
    check("morte desregistra contato", not terrain.contacts.locations.has(boss.body))
    terrain.wall_x = -30
    var other := Boss.new()
    root.add_child(other)
    var visual := Visual.new()
    other.configure(terrain, AABB(Vector3(-5, -0.1, -5), Vector3(10, 5, 10)), player, visual)
    other.set_physics_process(false)
    check("chefe registra contato na arena", terrain.contacts.locations.has(other.body))
    check("broca clicável com modelo e corpo fora do alcance",
        is_equal_approx(other.raycast_distance(Vector3(0, 1, -3), Vector3.BACK, 2), 3-1.63))
    check("modelo fica dentro do nó do chefe", visual.get_parent() == other)
    other.set_active(false)
    check("suspensão retira contato e preserva vida", not terrain.contacts.locations.has(other.body) and other.hp == Boss.MAX_HP)
    var peripheral := Boss.new()
    root.add_child(peripheral)
    peripheral.configure(terrain, AABB(Vector3(-5, -0.1, -5), Vector3(10, 5, 10)), player,
        null, AABB(Vector3(-5.6, -0.1, -5.6), Vector3(11.2, 5, 11.2)))
    peripheral.set_physics_process(false)
    player.position = Vector3(5.25, 0, 0)
    peripheral.hurt(4, player.position)
    check("jogador junto à parede pode atingir o chefe", peripheral.hp == Boss.MAX_HP - 1.0)
    peripheral._physics_process(0.05)
    check("jogador junto à parede desperta preparação", peripheral.phase == &"windup")
    player.position.z = 3.0
    for _i in range(32):
        peripheral._physics_process(0.05)
    check("investida conserva limite interno e atordoa", peripheral.phase == &"stunned"
        and is_equal_approx(peripheral.position.x, 5.0 - Boss.BODY_RADIUS))
    print("Brocaço: %s passaram, %s falharam" % [pass_count, failures])
    quit(1 if failures else 0)
