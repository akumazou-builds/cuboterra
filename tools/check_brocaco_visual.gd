extends SceneTree
## Verifica as poses e aciona o combate real em um chão voxel controlado.
## Headless: não atesta leitura em tela, renderização ou áudio audível.
const Boss = preload("res://scripts/entities/brocaco.gd")
const Visual = preload("res://scripts/entities/brocaco_visual.gd")
const Contacts = preload("res://scripts/voxel/actor_contacts.gd")
const DT := 1.0 / 60.0
var passed := 0
var failures := 0


class Floor extends Node3D:
    var contacts := Contacts.new()

    func collision_height(_x: int, y: int, _z: int, _front_z: float, _front_x: float, _width: float) -> float:
        return 1.0 if y < 0 else 0.0

    func get_block(_x: int, y: int, _z: int) -> int:
        return 1 if y < 0 else 0

    func raycast(_origin: Vector3, _aim: Vector3, _distance: float, _combat: bool) -> Dictionary:
        return {}


class Target extends Node3D:
    var spectator := false
    var creative := false
    var hits := 0

    func take_damage(_damage: float, _source: Vector3, _knockback: float) -> void:
        hits += 1


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, name: String) -> void:
    print("PASS " if ok else "FAIL ", name)
    passed += int(ok)
    failures += int(not ok)


func _minimum_y(leg: Node3D) -> float:
    var instance: MeshInstance3D = leg.get_child(0)
    var vertices: PackedVector3Array = instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    var low := INF
    for v in vertices:
        low = minf(low, (leg.transform * v).y)
    return low


func _wait_frames(count: int) -> void:
    for i in count:
        await physics_frame


func _run() -> void:
    var first := Visual.new()
    var copy := Visual.new()
    root.add_child(first)
    root.add_child(copy)
    var a := first.find_children("*", "MeshInstance3D", true, false)
    var b := copy.find_children("*", "MeshInstance3D", true, false)
    var shared := a.size() == 8 and b.size() == 8
    for i in mini(a.size(), b.size()):
        shared = shared and a[i].mesh == b[i].mesh and a[i].mesh.get_surface_count() == 1
    _check(shared, "oito malhas de uma superfície, reaproveitadas pelas instâncias")
    _check(not first.is_processing() and not first.is_physics_processing(), "modelo não faz polling")

    for i in 34:
        first.set_pose(DT, 0.0, &"windup", i / 54.0)
    _check(first._body.position.z > 0.06 and first._body.rotation.x > 0.06, "preparação recua e ergue a carapaça")
    for i in range(34, 55):
        first.set_pose(DT, 0.0, &"windup", i / 54.0)
    _check(first._body.position.y < 0.82 and first._body.rotation.x < -0.09 and first._spin_rate > 24.0,
        "fim da preparação agacha, aponta e acelera a broca")

    var before: Vector3 = first._body.position
    var before_turn: Vector3 = first._body.rotation
    first.set_pose(DT, 1.0, &"charge")
    _check(first._body.position.distance_to(before) < 0.04 and first._body.rotation.distance_to(before_turn) < 0.09,
        "a primeira amostra da carga não teleporta o chassi")
    var floor_y := 1.0
    var raised_a := false
    var raised_b := false
    var diagonal := true
    for i in 54:
        first.set_pose(DT, 1.0, &"charge")
        for leg in first._legs:
            floor_y = minf(floor_y, _minimum_y(leg))
        var p: float = _minimum_y(first._legs[0])
        var q: float = _minimum_y(first._legs[1])
        diagonal = diagonal and absf(p - _minimum_y(first._legs[3])) < 0.004 and absf(q - _minimum_y(first._legs[2])) < 0.004
        raised_a = raised_a or (p > 0.085 and q < 0.04)
        raised_b = raised_b or (q > 0.085 and p < 0.04)
    _check(diagonal and raised_a and raised_b, "pares diagonais alternam apoio e retorno")
    _check(floor_y >= -0.001, "a geometria das solas não atravessa o piso durante a carga")

    before = first._body.position
    before_turn = first._body.rotation
    first.set_pose(DT, 0.0, &"stunned", 0.0)
    _check(first._body.position.distance_to(before) < 0.10 and first._body.rotation.distance_to(before_turn) < 0.10,
        "impacto troca de fase sem corte de pose")
    var peak_roll := 0.0
    for i in range(1, 113):
        first.set_pose(DT, 0.0, &"stunned", i / 144.0)
        peak_roll = maxf(peak_roll, absf(first._head.rotation.z))
    _check(peak_roll > 0.12 and absf(first._head.rotation.z) < 0.015 and first._head.rotation.x < -0.24,
        "atordoamento oscila e estabiliza com a cabeça baixa")
    _check(first._spin_rate < 0.05 and first._lamp.visible, "broca freia, sem pisca-pisca repetido no atordoamento")

    # A face dianteira da malha é calculada na broca, não na caixa vertical do corpo.
    first.position = Vector3(2.0, 1.0, 3.0)
    first.rotation.y = 0.91
    var drill: Node3D = first._drill
    var shape := Visual._drill_hit_bounds
    var tip := shape.get_center()
    tip.z = shape.position.z
    var start := drill.to_global(tip - Vector3.BACK * 0.71)
    var end := drill.to_global(tip + Vector3.BACK * 0.11)
    _check(absf(first.drill_hit_distance(start, end) - 0.71) < 0.001,
        "raio encontra a broca baixa e girada na sua pose atual")
    _check(first.drill_hit_distance(start, drill.to_global(tip - Vector3.BACK * 0.01)) < 0.0,
        "raio que acaba antes da broca não acerta através da parede")
    var side_ray := Vector3.RIGHT * shape.size.x
    _check(first.drill_hit_distance(start + drill.global_basis * side_ray, end + drill.global_basis * side_ray) < 0.0,
        "raio lateral não seleciona fora da malha")
    _check(first.drill_hit_distance(drill.to_global(shape.get_center()), end) == 0.0,
        "origem já dentro da broca retorna distância zero")

    var floor := Floor.new()
    root.add_child(floor)
    var target := Target.new()
    root.add_child(target)
    target.position = Vector3(0.0, 0.0, -4.0)
    var boss := Boss.new()
    root.add_child(boss)
    var live := Visual.new()
    boss.configure(floor, AABB(Vector3(-5.0, -0.1, -5.0), Vector3(10.0, 4.0, 10.0)), target, live)
    var started_charge := false
    for i in 136:
        await physics_frame
        if boss.phase == &"charge" and not started_charge:
            started_charge = true
            target.position = Vector3(3.0, 0.0, -4.0)
        if boss.phase == &"stunned":
            break
    _check(started_charge and boss.phase == &"stunned" and target.hits == 0, "combate avança com ticks reais, esquiva e atordoa")
    var hp := boss.hp
    boss.hurt(4.0, target.global_position)
    var recoil := live._hit_recoil
    await _wait_frames(14)
    _check(boss.hp == hp - 4.0 and recoil > 0.6 and live._hit_recoil < 0.02,
        "golpe recebido produz recuo finito mexendo só na apresentação")
    var before_death: Transform3D = live._body.transform
    boss.hurt(100.0, target.global_position)
    _check(boss.phase == &"dead" and not boss.is_physics_processing() and live._falling and live._body.transform == before_death,
        "morte inicia no transform atual e encerra os ticks do chefe")
    paused = true
    await create_timer(0.20, true).timeout
    _check(live._body.transform == before_death and not live._death_finished, "queda respeita a pausa do jogo")
    paused = false
    await _wait_frames(12)
    _check(live._body.transform != before_death and not live._death_finished, "queda continua assim que o jogo sai da pausa")
    var collapse_floor := 1.0
    for i in 36:
        await physics_frame
        for leg in live._legs:
            collapse_floor = minf(collapse_floor, _minimum_y(leg))
    _check(collapse_floor >= -0.001, "as solas ficam acima do piso durante a queda")
    _check(live._death_finished and not live._lamp.visible and live._body.position.y < 0.69,
        "queda finita encerra na pose agachada e apaga a luz")
    before_death = live._body.transform
    var stopped: float = live._drill.rotation.z
    live.set_pose(DT, 1.0, &"dead")
    await _wait_frames(12)
    _check(live._body.transform == before_death and live._drill.rotation.z == stopped and get_processed_tweens().is_empty(),
        "queda não reinicia e não deixa Tween ativo")

    boss.free()
    target.free()
    floor.free()
    first.free()
    copy.free()
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    print("Brocaço visual: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))
