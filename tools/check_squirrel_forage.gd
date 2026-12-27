extends SceneTree
## Mundo em memória. Usa as regras do ovo, a agenda, o movimento e o estado de guarda reais.
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const HOME := Vector3i(3, 64, 8)
const OTHER := Vector3i(8, 64, 8)
var failures := 0
var checks := 0
var world
var manager
var action


class Pilot extends CharacterBody3D:
    var body := preload("res://scripts/voxel/voxel_body.gd").new()


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
    print("PASS " if ok else "FAIL ", label)


func _put(p: Vector3i, id: int) -> void:
    world.set_block(p.x, p.y, p.z, id)


func _tree(p: Vector3i, log: int) -> void:
    for h in 4:
        _put(p + Vector3i.UP * h, log)
    _put(p + Vector3i(2, 3, 0), Ids.LEAVES)


func _egg(p: Vector3i) -> bool:
    action.target = {"pos": p, "normal": Vector3i.UP, "id": world.get_block(p.x, p.y, p.z)}
    return action._use_wildlife(Ids.SQUIRREL_EGG)


func _reach(animal, target: Vector3i) -> bool:
    animal.set_physics_process(false)
    for i in 900:
        # Fazer avançar a cota de navegação com a física manual.
        manager._grazing_route_frame = -1
        animal._physics_process(1.0 / 60.0)
        if not animal._seeking or animal._land_goal != target:
            break
    return animal.body.pos.distance_squared_to(Vector3(target) + Vector3(.5, 0, .5)) < .15


func _run() -> void:
    var fixture := Node3D.new()
    root.add_child(fixture)
    world = load("res://scripts/voxel/voxel_world.gd").new()
    fixture.add_child(world)
    world.set_process(false)
    world._solid_tbl = Blocks.SOLID
    var ch := Chunk.new(0, 0)
    ch.allocate()
    for col in 256:
        ch.blocks[col + (63 << 8)] = Ids.GRASS
    ch.compute_heights()
    ch.state = 1
    ch.simulating = true
    world.chunks[Vector2i.ZERO] = ch
    manager = load("res://scripts/systems/mob_manager.gd").new()
    fixture.add_child(manager)
    manager.add_child(manager._spawn_timer)
    manager.add_child(manager.apiary)
    manager.set_process(false)
    manager.world = world
    manager.player = Pilot.new()
    fixture.add_child(manager.player)
    action = load("res://scripts/player/player_interaction.gd").new()
    fixture.add_child(action)
    action.add_child(action.paintings)
    action.set_physics_process(false)
    action.player = manager.player
    action.world = world
    action.mobs = manager
    _tree(HOME, Ids.LOG_OAK)
    _tree(OTHER, Ids.WALNUT)
    _check(_egg(HOME + Vector3i.UP), "ovo no carvalho usa a base")
    _check(not _egg(HOME), "uma toca não recebe dois esquilos")
    var animal = manager.dens[HOME]
    animal.set_physics_process(false)
    animal._visit()
    await create_timer(.8).timeout
    var first := HOME + Vector3i(2,0,0)
    _check(animal.nut == first and animal._block(first) == Ids.FALLEN_NUT, "primeira noz da copa de origem")
    animal._visit()
    _check(_reach(animal, first) and animal.carrying and animal._held_nut.visible, "coleta visível no chão")
    _check(_reach(animal, animal.door) and animal.inside and animal.stored_nuts == 1, "guarda na toca")
    animal._visit()
    animal.set_physics_process(false)
    animal._visit()
    await create_timer(.8).timeout
    var second := OTHER + Vector3i(2,0,0)
    _check(animal.nut == second and animal._block(second) == Ids.FALLEN_NUT, "alterna para outra árvore")
    animal._visit()
    _check(_reach(animal, second) and animal.carrying, "busca na árvore vizinha")
    _put(HOME, Ids.AIR)
    _check(animal.homeless and animal.carrying and manager.dens.is_empty(), "perder toca preserva noz carregada")
    animal._visit()
    _check(manager.dens.get(OTHER) == animal and animal.oak == OTHER, "adota nova árvore")
    var state: Dictionary = JSON.parse_string(JSON.stringify(manager._guard_state(animal)))
    var point: Vector3 = animal.position
    manager.animals.erase(animal)
    animal.free()
    animal = manager.spawn_animal(manager.Animal.Kind.SQUIRREL, point, state)
    animal._visit()
    _check(animal.carrying and animal._held_nut.visible and animal.stored_nuts == 1, "restaura a carga e a reserva")
    _check(_reach(animal, animal.door) and animal.inside and animal.stored_nuts == 2, "segunda entrega após restaurar")
    _put(OTHER, Ids.AIR)
    _check(not animal.inside and animal.homeless and animal._visual.visible, "sai ao perder a segunda toca")
    manager.animals.erase(animal)
    animal.free()
    _check(_egg(Vector3i(4,63,5)), "ovo no chão cria um esquilo sem toca")
    animal = manager.animals.back()
    var loose := Vector3i(6,64,6)
    _put(loose, Ids.FALLEN_NUT)
    animal._visit()
    _check(animal.homeless and animal.nut == loose and _reach(animal, loose) and animal.carrying,
        "sem árvore, encontra e transporta noz já caída")
    _tree(HOME, Ids.LOG_OAK)
    animal._visit()
    _check(_reach(animal, animal.door) and animal.stored_nuts == 1, "entrega quando aparece uma toca livre")
    fixture.free()
    print("SQUIRREL_FORAGE checks=", checks, " failures=", failures)
    quit(int(failures > 0))
