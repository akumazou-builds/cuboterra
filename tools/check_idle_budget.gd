extends SceneTree
## Cota de navegação e estabilidade do raio, sem janelas/saves.
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
var passed := 0
var failed := 0

class GameFixture extends Node3D:
    var play_time := 0.0

class SkyFixture extends Node3D:
    var daylight := 1.0

func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, note: String) -> void:
    print("PASS " if ok else "FAIL ", note)
    passed += int(ok)
    failed += int(not ok)


func _run() -> void:
    var distant: Script = load("res://scripts/voxel/distant_surface.gd")
    _check(distant.radius_for(512.)==4 and distant.radius_for(4096.)==18,
        "limites de 32 e 256 chunks independem das oscilações verticais")
    var covered := true
    for chunks in range(32,257):
        var reach := chunks*16.
        var pages: int = distant.radius_for(reach)
        covered = covered and pages-1 < reach/256.+sqrt(2.) and pages >= reach/256.+sqrt(2.)
    _check(covered,"todas as distâncias cobrem a diagonal com o menor raio inteiro")

    var game := GameFixture.new()
    root.add_child(game)
    var world: Node3D = load("res://scripts/voxel/voxel_world.gd").new()
    game.add_child(world)
    world.setup(1557406479, "", 2, false)
    world.set_process(false)
    for cx in range(-1, 2):
        for cz in range(-1, 2):
            var chunk := Chunk.new(cx, cz)
            chunk.allocate()
            chunk.state = 1
            chunk.simulating = true
            for column in range(256):
                chunk.blocks[column + (63 << 8)] = Ids.GRASS
                if (column & 15) + cx * 16 == 8:
                    for y in range(64, 68):
                        chunk.blocks[column + (y << 8)] = Ids.STONE
            chunk.compute_heights()
            world.chunks[Vector2i(cx, cz)] = chunk
    var player := CharacterBody3D.new()
    game.add_child(player)
    player.position = Vector3(2.5, 64.02, 8.5)
    var sky := SkyFixture.new()
    game.add_child(sky)
    var manager: Node3D = load("res://scripts/systems/mob_manager.gd").new()
    game.add_child(manager)
    manager.setup(world, player, null, sky, 0)
    manager.set_process(false)
    manager._population_timer.stop()
    var starts: Array[Vector3] = []
    var generated := {}
    for i in range(13):
        var at := Vector3(2.5 + floorf(i / 5.0) * 2.0, 64.002, 3.5 + 2.0 * (i % 5))
        var animal: Node3D = manager.spawn_animal(0, at)
        animal.set_physics_process(false)
        animal._voice_time = 1000.0
        starts.append(at)
        generated[animal._wander_time] = true
    _check(generated.size() > 1, "primeira rota não vence no mesmo instante para a fauna toda")
    var rng_seed := 5771
    seed(rng_seed)
    var times: Array[int] = []
    for trial in range(36):
        await physics_frame
        for index in range(13):
            var animal: Node3D = manager.animals[index]
            animal.body.pos = starts[index]
            animal.global_position = starts[index]
            animal._wander_time = 99.0
            animal._reroute = true
            animal._land_goal = Vector3i(12, 64, floori(starts[index].z))
            animal._trail.clear()
        var yes := Time.get_ticks_usec()
        for animal: Node3D in manager.animals:
            animal._graze(1.0 / 60.0)
        times.append(Time.get_ticks_usec() - yes)
        if trial == 0:
            var waiting := 0
            for animal: Node3D in manager.animals:
                waiting += int(animal._reroute)
            _check(waiting == 12, "13 pedidos bloqueados gastam só uma decisão no primeiro passo")
    times.sort()
    print("ROTAS 13 simultâneas p95_us=", times[34], " max_us=", times[-1])
    for frame in range(16):
        await physics_frame
        for animal: Node3D in manager.animals:
            animal._graze(1.0 / 60.0)
    var all_resolved := true
    for animal: Node3D in manager.animals:
        all_resolved = all_resolved and not animal._reroute
    _check(all_resolved, "pedidos dos demais animais avançam sem novo timer")
    # Consumir a vaga de passeio não atrasa gesto de fuga.
    await physics_frame
    manager.claim_grazing_route()
    var runner: Node3D = manager.animals[0]
    runner._flee_time = 1.0
    runner._escape_heading = Vector3.BACK
    runner._reroute = true
    runner._graze(1.0 / 60.0)
    _check(not runner._reroute, "fuga urgente não usa a cota de passeio")
    print("COTAS %d/%d" % [passed, passed + failed])
    quit(int(failed != 0))
