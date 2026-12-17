extends "res://tools/check_silent_lake_water.gd"
## Jardim e ponto de rito numa caverna já existente. O ensaio não abre
## inventário, não concede selos e não instancia a cerimônia.
const Garden = preload("res://scripts/voxel/petrified_garden_plan.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Roots = preload("res://scripts/voxel/root_grotto_plan.gd")
const Rust = preload("res://scripts/voxel/rust_gallery_plan.gd")
const Crystal = preload("res://scripts/voxel/crystal_cathedral_plan.gd")
const Furnaces = preload("res://scripts/voxel/earth_furnace_plan.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")

const ROOM := Vector2i(0, 1)
const CENTER := Vector3i(49, 21, 201)
const ARRIVAL := Vector3i(30, 19, 202)
const ALTAR := Vector3i(42, 15, 202)
const APPROACH := Vector3i(41, 15, 202)


class HeightProbe extends RefCounted:
    const SEA_LEVEL := 40
    var cave_layout := 2
    var seed_value := 1557406479
    var heights := 0
    var real: RefCounted

    func height_at(x: int, z: int) -> int:
        heights += 1
        return real.height_at(x, z)


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use um perfil XDG descartável sob /tmp.")
        quit(1)
        return
    var gen := Terrain.new(SEED, 1.0, false, 2, 1)
    var legacy := Terrain.new(SEED, 1.0, false, 2, 0)
    var old_layout := Terrain.new(SEED, 1.0, false, 1, 0)
    var garden := Garden.plan(gen, ROOM)
    if not check(garden.get("center") == CENTER and garden.get("radius") == 14,
            "Jardim real em salão natural na seed de referência"):
        quit(1)
        return
    check(Garden.plan(legacy, ROOM) == garden and Garden.plan(old_layout, ROOM) == garden
        and Garden.plan(Terrain.new(SEED, 1.0, false, 0), ROOM).is_empty(),
        "layouts 1 e 2 legados recebem a mesma ambientação sem flag; layout sem rede não")
    var counter := HeightProbe.new()
    counter.real = gen
    check(Garden.plan(counter, ROOM, true) == garden and counter.heights <= 17,
        "caminho rápido só consulta altura da câmara e de até 16 colunas")
    print("JARDIM consultas altura ", counter.heights)
    _verify_exclusion(gen)

    center = CENTER
    make_chunks(gen, legacy)
    var world := world_for_stream()
    for key: Vector2i in all_keys:
        install(world, key, true)
    check(drain(world).x >= 0, "gravidade e água assentaram em torno da câmara")
    var before := _hash(world)
    _verify_sites(world, garden)
    _verify_future_room(world, garden)
    _verify_entry(world, garden)
    check(before == _hash(world) and Garden.plan(gen, ROOM) == garden,
        "voxel, bioma e mapas de luz ficam idênticos depois das consultas")
    world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("Plano do Jardim: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures > 0))


func _verify_exclusion(gen: RefCounted) -> void:
    check(Mine.has_mine(-2, 2, SEED) and Garden.plan(gen, Vector2i(-2, 2), true).is_empty(),
        "Mina sempre excluída, mesmo após rejeição prévia dos temas")
    var cases := [
        [Roots.plan(gen, Vector2i(-2, 3)), Vector2i(-2, 3)],
        [Rust.plan(gen, Vector2i(-2, 4)), Vector2i(-2, 4)],
        [Crystal.plan(gen, Vector2i(-4, 3)), Vector2i(-4, 3)],
        [Plan.plan(gen, Vector2i(6, -1)), Vector2i(6, -1)],
        [Furnaces.plan(gen, Vector2i(-1, 4)), Vector2i(-1, 4)],
    ]
    var exclusive := true
    for item: Array in cases:
        exclusive = exclusive and not item[0].is_empty() and Garden.plan(gen, item[1]).is_empty()
    check(exclusive, "Raízes, Ferruginosas, Catedral, Lagos e Fornalhas preservam seus salões")


func _verify_sites(world: Node, garden: Dictionary) -> void:
    var chunks_ := {}
    var valid := true
    for mark: Dictionary in garden.candidates:
        var cell: Vector3i = mark.cell
        var support: Vector3i = mark.support
        var key := key_of(cell.x, cell.z)
        chunks_[key] = int(chunks_.get(key, 0)) + 1
        valid = valid and _dry(world, cell, 3) and not world.sky_exposed(cell.x, cell.y, cell.z)
        valid = valid and support == cell + Vector3i.DOWN and world.is_simulation_active(cell.x, cell.z)
        valid = valid and absi(cell.x - CENTER.x) >= 4 and absi(cell.z - CENTER.z) >= 4
    check(valid and chunks_ == {Vector2i(2, 12): 2, Vector2i(2, 13): 1, Vector2i(3, 12): 1, Vector2i(3, 13): 1},
        "cinco ancoragens naturais nos flancos de quatro chunks, cobertas e secas")
    check(garden.ritual_sites[0] == ALTAR and _dry(world, ALTAR, 2) and _dry(world, APPROACH, 2),
        "rito mantém o primeiro ponto e aproximação oeste sem buscar outro apoio")


func _verify_future_room(world: Node, garden: Dictionary) -> void:
    var area := AABB(Vector3(51, 14, 198), Vector3(7, 4, 7))
    var can_host := true
    for z in range(198, 205):
        for x in range(51, 58):
            can_host = can_host and _dry(world, Vector3i(x, 15, z), 3)
    for mark: Dictionary in garden.candidates:
        can_host = can_host and not area.has_point(Vector3(mark.cell))
    check(can_host and not area.has_point(Vector3(ALTAR)),
        "patamar leste 7×7 contínuo e livre tanto do rito como dos elementos decorativos")


func _verify_entry(world: Node, garden: Dictionary) -> void:
    var body := Body.new()
    body.pos = _feet(ARRIVAL)
    var offset := Vector2(body.pos.x - CENTER.x - 0.5, body.pos.z - CENTER.z - 0.5)
    var result := offset.length() > float(garden.radius) + 2.0
    var levels := [18, 18, 17, 17, 17, 16, 16, 16, 15, 15, 15]
    for i in levels.size():
        if not result:
            break
        var target := _feet(Vector3i(ARRIVAL.x + i + 1, levels[i], ARRIVAL.z))
        var reached := false
        for tick in 100:
            var delta := target - body.pos
            delta.y = 0.0
            var step := delta.limit_length(0.05)
            step.y = -0.13
            body.move(world, step)
            if delta.length() < 0.023 and absf(body.pos.y - target.y) < 0.05 and body.on_floor:
                reached = true
                break
        result = reached and not body.overlaps(world, body.pos)
    check(result and body.pos.distance_to(_feet(APPROACH)) < 0.07,
        "VoxelBody chega pelo túnel oeste ao alcance do ritual sem saltar")
    var eye := _feet(APPROACH) + Vector3.UP * 1.62
    var delta := _feet(ALTAR) + Vector3.UP * 0.35 - eye
    check(result and delta.length() < 5.0 and world.raycast(eye, delta.normalized(), delta.length(), true).is_empty(),
        "mira física a partir da chegada não cruza rocha ou água")


func _dry(world: Node, cell: Vector3i, headroom: int) -> bool:
    var support: int = world.get_block(cell.x, cell.y - 1, cell.z)
    if support < 0 or support in [Ids.SAND, Ids.GRAVEL] or not Blocks.is_solid_block(support):
        return false
    for dy in headroom:
        if world.get_block(cell.x, cell.y + dy, cell.z) != Ids.AIR:
            return false
    return true


func _hash(world: Node) -> PackedByteArray:
    var h := HashingContext.new()
    h.start(HashingContext.HASH_SHA256)
    for generated: RefCounted in world.chunks.values():
        h.update(generated.blocks)
        h.update(generated.biomes)
        h.update(generated.top_hard)
        h.update(generated.top_soft)
        h.update(generated.top_occupied)
    return h.finish()


func _feet(cell: Vector3i) -> Vector3:
    return Vector3(cell) + Vector3(0.5, 0.001, 0.5)
