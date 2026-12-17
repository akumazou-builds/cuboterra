extends "res://tools/check_silent_lake_water.gd"
## Leitura e caminhada de uma gruta natural, sem instanciar decoração,
## tecido de malha ou controlador. As mutações de teste são só em memória.
const Lumelia = preload("res://scripts/voxel/lumelia_plan.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Roots = preload("res://scripts/voxel/root_grotto_plan.gd")
const Rust = preload("res://scripts/voxel/rust_gallery_plan.gd")
const Crystal = preload("res://scripts/voxel/crystal_cathedral_plan.gd")
const Furnaces = preload("res://scripts/voxel/earth_furnace_plan.gd")
const Garden = preload("res://scripts/voxel/petrified_garden_plan.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")

const ROOM := Vector2i(-4, 2)
const CENTER := Vector3i(-467, 14, 319)
const OUTSIDE := Vector3i(-483, 11, 321)
const INSIDE := Vector3i(-470, 9, 321)
const SUPPORT := Vector3i(-470, 8, 323)


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use perfil XDG descartável sob /tmp.")
        quit(1)
        return
    var gen := Terrain.new(SEED, 1.0, false, 2, 1)
    var old := Terrain.new(SEED, 1.0, false, 1, 0)
    var p := Lumelia.plan(gen, ROOM)
    if not check(p.get("center") == CENTER and p.get("radius") == 12,
        "Lumélia usa uma câmara natural existente na seed de referência"):
        quit(1)
        return
    check(Lumelia.plan(gen, ROOM, true) == p and Lumelia.plan(old, ROOM) == p
        and Lumelia.plan(Terrain.new(SEED, 1.0, false, 0), ROOM).is_empty(),
        "mesma escolha em layout1/2, sem novas flags; rede inativa descarta tema")
    _exclusions(gen)
    _budget()
    center = CENTER
    make_chunks(gen, gen)
    var world := world_for_stream()
    for key: Vector2i in all_keys:
        install(world, key, true)
    check(drain(world).x >= 0, "água e gravidade assentaram na câmara")
    var before := _hash(world)
    _sites(world, p)
    check(_walk_route(world, false) and _walk_route(world, true),
        "VoxelBody entra pelo corredor oeste e sai a pé por dois degraus naturais")
    var eye := _feet(INSIDE) + Vector3.UP * 1.62
    var aim := Vector3(SUPPORT) + Vector3(0.5, 0.95, 0.5)
    var ray: Dictionary = world.raycast(eye, eye.direction_to(aim), 5.0)
    check(ray.get("pos") == SUPPORT and ray.get("normal") == Vector3i.UP,
        "mira real a partir do corredor atinge o apoio original sem rocha na frente")
    check(before == _hash(world), "gatilhos e consultas conservam blocos, biomas e mapas de luz")
    _negative(world, p)
    world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("Plano Lumélia: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures > 0))


func _exclusions(gen: RefCounted) -> void:
    var regions := [Vector2i(-2, 2), Vector2i(-2, 3), Vector2i(-2, 4), Vector2i(-4, 3),
        Vector2i(6, -1), Vector2i(-1, 4), Vector2i(0, 1)]
    var controls := [Mine.has_mine(-2, 2, SEED), not Roots.plan(gen, regions[1]).is_empty(),
        not Rust.plan(gen, regions[2]).is_empty(), not Crystal.plan(gen, regions[3]).is_empty(),
        not Plan.plan(gen, regions[4]).is_empty(), not Furnaces.plan(gen, regions[5]).is_empty(),
        not Garden.plan(gen, regions[6]).is_empty()]
    var exclusive := Lumelia.plan(gen, regions[0], true).is_empty()
    for i in regions.size():
        exclusive = exclusive and controls[i] and Lumelia.plan(gen, regions[i]).is_empty()
    check(exclusive, "preserva Minas e os seis temas anteriores; Mina fica exclusiva mesmo no atalho")
    for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
        var r: Vector2i = ROOM + offset
        var choices := [Mine.has_mine(r.x, r.y, SEED), not Roots.plan(gen, r).is_empty(),
            not Rust.plan(gen, r).is_empty(), not Crystal.plan(gen, r).is_empty(),
            not Plan.plan(gen, r).is_empty(), not Furnaces.plan(gen, r).is_empty(),
            not Garden.plan(gen, r).is_empty(), not Lumelia.plan(gen, r).is_empty()]
        print("LUMÉLIA vizinho ", r, " [mina,raízes,ferrugem,cristal,lago,fornalha,jardim,lumélia] = ", choices)


func _budget() -> void:
    var total := 0
    var stable := true
    for seed_: int in [SEED, 1, 121126]:
        var gen := Terrain.new(seed_, 1.0, false, 2, 1)
        for rz in range(-6, 7):
            for rx in range(-6, 7):
                var p := Lumelia.plan(gen, Vector2i(rx, rz))
                if p.is_empty():
                    continue
                total += 1
                var chunks_ := {}
                var tris := 0
                var previous_kind := -1
                for site: Dictionary in p.candidates:
                    var c: Vector3i = site.cell
                    var k: int = site.kind
                    chunks_[key_of(c.x, c.z)] = true
                    tris += int([224, 160, 104][k])
                    stable = stable and (previous_kind < 0 or (previous_kind + 1) % 3 == k)
                    previous_kind = k
                stable = stable and chunks_.size() <= 3 and p.candidates.size() >= 6 and p.candidates.size() <= 7
                stable = stable and tris <= 1200
    print("LUMÉLIA planos positivos na grade de três seeds: ", total)
    check(stable and total > 0, "orçamento 6–7 marcas, três batches e até 1.200 triângulos na grade")


func _sites(world: Node, p: Dictionary) -> void:
    var chunks_ := {}
    var valid := true
    var off_axis := true
    for site: Dictionary in p.candidates:
        var cell: Vector3i = site.cell
        var key := key_of(cell.x, cell.z)
        chunks_[key] = int(chunks_.get(key, 0)) + 1
        valid = valid and Lumelia.validate_site(world, site) and not world.sky_exposed(cell.x, cell.y, cell.z)
        off_axis = off_axis and absi(cell.x - CENTER.x) >= 3 and absi(cell.z - CENTER.z) >= 3
    check(valid and chunks_ == {Vector2i(-29, 19): 2, Vector2i(-29, 20): 2, Vector2i(-30, 20): 3},
        "sete marcas secas pós-ticks, distribuídas nos três donos estáveis")
    check(off_axis, "plantas não tocam eixos centrais ou corredor de chegada")


func _negative(world: Node, p: Dictionary) -> void:
    var mark: Dictionary = {}
    for site: Dictionary in p.candidates:
        if site.support == SUPPORT:
            mark = site
            break
    if not check(not mark.is_empty(), "o apoio minerável continua no conjunto limitado"):
        return
    var chunk = world.chunks[key_of(SUPPORT.x, SUPPORT.z)]
    var idx := (SUPPORT.x & 15) + ((SUPPORT.z & 15) << 4) + (SUPPORT.y << 8)
    var old: int = chunk.blocks[idx]
    chunk.blocks[idx] = Ids.AIR
    var invalid := not Lumelia.validate_site(world, mark)
    chunk.blocks[idx] = old
    check(invalid and Lumelia.validate_site(world, mark), "minerar só remove a marca daquele apoio; repor recupera a mesma")
    var top: Vector3i = mark.cell + Vector3i.UP * 2
    var j := (top.x & 15) + ((top.z & 15) << 4) + (top.y << 8)
    chunk.blocks[j] = Ids.WATER
    invalid = not Lumelia.validate_site(world, mark)
    chunk.blocks[j] = Ids.AIR
    chunk.simulating = false
    invalid = invalid and not Lumelia.validate_site(world, mark)
    chunk.simulating = true
    check(invalid, "água no teto da marca e chunk suspenso não reaproveitam outro ponto")


func _walk_route(world: Node, backwards: bool) -> bool:
    var route: Array[Vector3i] = []
    for x in range(OUTSIDE.x, INSIDE.x + 1):
        var y := 11 if x <= -481 else 10 if x <= -478 else 9
        route.append(Vector3i(x, y, 321))
    if backwards:
        route.reverse()
    var body := Body.new()
    body.pos = _feet(route.front())
    body.move(world, Vector3.DOWN * 0.13)
    for i in range(1, route.size()):
        var target := _feet(route[i])
        var reached := false
        var vy := 0.0
        var jumped := false
        for tick in 120:
            var delta := target - body.pos
            delta.y = 0.0
            if backwards and not jumped and tick > 7 and body.on_floor and body.pos.y < target.y - 0.6:
                vy = 8.35
                jumped = true
            var step := delta.limit_length(0.05)
            if vy != 0.0:
                step.y = vy / 60.0
                vy -= (27.8 if vy > 0.0 else 34.0) / 60.0
            else:
                step.y = -0.13
            body.move(world, step)
            if body.on_floor and vy < 0.0:
                vy = 0.0
            if delta.length() < 0.024 and absf(body.pos.y - target.y) < 0.05 and body.on_floor:
                reached = true
                break
        if not reached or body.overlaps(world, body.pos):
            return false
    return true


func _hash(world: Node) -> PackedByteArray:
    var h := HashingContext.new()
    h.start(HashingContext.HASH_SHA256)
    for chunk: RefCounted in world.chunks.values():
        h.update(chunk.blocks)
        h.update(chunk.biomes)
        h.update(chunk.top_hard)
        h.update(chunk.top_soft)
        h.update(chunk.top_occupied)
    return h.finish()


func _feet(cell: Vector3i) -> Vector3:
    return Vector3(cell) + Vector3(0.5, 0.001, 0.5)
