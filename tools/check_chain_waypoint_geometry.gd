extends "res://tools/check_silent_lake_water.gd"
## Auditoria independente do terreno e do percurso local. Cada etapa tem
## corpo de verificação próprio: este teste não é a jornada de um save.
const Journey = preload("res://tools/phase5_journey_route.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Roots = preload("res://scripts/voxel/root_grotto_plan.gd")
const Rust = preload("res://scripts/voxel/rust_gallery_plan.gd")
const Crystal = preload("res://scripts/voxel/crystal_cathedral_plan.gd")
const Furnaces = preload("res://scripts/voxel/earth_furnace_plan.gd")
const Garden = preload("res://scripts/voxel/petrified_garden_plan.gd")
const BrotaArena = preload("res://scripts/voxel/dona_brota_arena.gd")
const VitralArena = preload("res://scripts/voxel/vitral_arena_plan.gd")
const BaraoArena = preload("res://scripts/voxel/barao_arena_plan.gd")
const FerrumArena = preload("res://scripts/voxel/ferrum_arena_plan.gd")
const ArdelumeArena = preload("res://scripts/voxel/ardelume_arena_plan.gd")
const OdranArena = preload("res://scripts/voxel/odran_arena_plan.gd")
const BrotaReward = preload("res://scripts/voxel/dona_brota_reward_site.gd")
const VitralReward = preload("res://scripts/voxel/vitral_reward_site.gd")
const BaraoReward = preload("res://scripts/voxel/barao_reward_site.gd")
const FerrumReward = preload("res://scripts/voxel/ferrum_reward_site.gd")
const ArdelumeReward = preload("res://scripts/voxel/ardelume_reward_site.gd")
const Rite = preload("res://scripts/voxel/odran_ritual_site.gd")
const RootsRoute = preload("res://tools/check_root_grotto_scene.gd")
const VitralRoute = preload("res://tools/check_vitral_scene.gd")
const LakeRoute = preload("res://tools/check_silent_lakes_scene.gd")
const RustRoute = preload("res://tools/check_rust_gallery_scene.gd")
const FerrumRoute = preload("res://tools/check_ferrum_scene.gd")
const FurnaceRoute = preload("res://tools/check_earth_furnace_scene.gd")
const ArdelumeRoute = preload("res://tools/check_ardelume_scene.gd")
const GardenRoute = preload("res://tools/check_odran_ritual_scene.gd")
const PalaceRoute = preload("res://tools/check_odran_scene.gd")

var entry_passes := 0
var claim_route_passes := 0
var gen := Terrain.new(SEED, 1.0, false, 2, 1)


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use perfil XDG descartável sob /tmp.")
        quit(1)
        return
    var matrix := _themes(Vector2i(-2, 2))
    check(matrix.keys() == ["mine"], "mina tem apenas a atração prevista")
    var mine := Mine.encounter_layout(SEED, Vector2i(-2, 2))
    var surface := Journey.surface_to_mine(gen)
    print("MINE route ", surface.size(), " ", surface.front(), " → ", surface.back(),
        " key ", mine.key, " arena ", mine.arena, " seal ", mine.treasure)
    var mw := _world_for(surface, surface.front())
    entry_passes += int(check(_walk(mw, surface, true, 0.56),
        "Mina: patamar a pé → entrada usando colisão das escadas"))
    mw.free()

    var stages := _stages()
    for name: String in stages:
        var row: Dictionary = stages[name]
        var region: Vector2i = row.region
        matrix = _themes(region)
        check(matrix.keys() == [name], "%s em %s não concorre com outro tema" % [name, region])
        if not matrix.has(name):
            continue
        var plan: Dictionary = matrix[name]
        var route: Array[Vector3i] = row.arrival
        var world := _world_for(route, route.front())
        var a := _arena(name, world, plan)
        var pad: Variant = a.get("pedestal")
        check(not a.is_empty() and pad != null, "%s tem duelo invocável no piso assentado" % name)
        if not a.is_empty():
            var box: AABB = a.bounds
            check(not box.has_point(_feet(route.front())), "%s ponto inter-região fica fora do desafio" % name)
        entry_passes += int(check(_walk(world, route, name == "lake"),
            "%s entrada aceita VoxelBody sem posicionamento durante a rota" % name))
        if name != "garden":
            var site := _site(name, world, plan)
            var stand: Vector3i = row.dry_claim_near
            var claim: Vector3i = row.claim
            var returns: Array[Vector3i] = []
            if row.has("claim_route"):
                returns.assign(row.claim_route)
            check(site.get("cell") == claim and _spot(world, stand) and _ray(world, stand, claim),
                "%s ponto de coleta tem apoio seco e mira física, sem flag de progresso" % name)
            if not returns.is_empty():
                claim_route_passes += int(check(_walk(world, returns),
                    "%s volta prevista da posição final do duelo é caminhável até a coleta" % name))
            print(name, " start=", route.front(), " finish=", route.back(), " claim=", claim, " stand=", stand)
        else:
            var altar := Rite.resolve(plan, world.get_block, world.is_simulation_active)
            check(altar.get("cell") == Vector3i(42, 15, 202) and _ray(world, Vector3i(41, 15, 202), altar.cell),
                "ritual e ala do chefe são separados e têm mira pela rota natural")
        world.free()
    check(entry_passes == 7 and claim_route_passes == 3,
        "cobertura geométrica completa dos acessos e retornos com rota pré-definida")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("GEOMETRIA cadeia: ", checks, " verificações, ", failures, " falhas, entradas ",
        entry_passes, "/7, caminhos até coleta ", claim_route_passes, "/3; combate, progresso e inventário não exercitados.")
    quit(int(failures > 0))


func _stages() -> Dictionary:
    var rust: Array[Vector3i] = []
    rust.append_array(RustRoute.RUST_ROUTE)
    rust.append_array(FerrumRoute.TO_ALTAR_APPROACH)
    rust.append(Vector3i(-195, 9, 571))
    var furnace: Array[Vector3i] = []
    furnace.append_array(FurnaceRoute.FURNACE_ROUTE.slice(0, 7))
    furnace.append_array(ArdelumeRoute.ARD_TO_APPROACH.slice(1))
    furnace.append_array(ArdelumeRoute.ARD_TO_INSIDE)
    var garden: Array[Vector3i] = []
    garden.append_array(GardenRoute.GARDEN_ROUTE)
    garden.append_array(PalaceRoute.TO_PALACE_ALTAR)
    var lake_claim: Array[Vector3i] = []
    for z in range(-47, -41):
        lake_claim.append(Vector3i(827, 8, z))
    lake_claim.append(Vector3i(826, 8, -42))
    var ferrum_claim: Array[Vector3i] = [Vector3i(-192, 9, 574), Vector3i(-192, 9, 572),
        Vector3i(-195, 9, 572), Vector3i(-195, 9, 571), Vector3i(-195, 9, 570)]
    var ardelume_claim: Array[Vector3i] = [Vector3i(-93, 14, 562), Vector3i(-95, 14, 562),
        Vector3i(-96, 14, 562), Vector3i(-97, 14, 562), Vector3i(-97, 14, 561),
        Vector3i(-97, 14, 560), Vector3i(-97, 14, 559), Vector3i(-97, 14, 558)]
    return {
        "roots": {"region": Vector2i(-2, 3), "arrival": RootsRoute.APPROACH,
            "claim": Vector3i(-212, 15, 446), "dry_claim_near": Vector3i(-210, 15, 444)},
        "crystal": {"region": Vector2i(-4, 3), "arrival": VitralRoute.ENTRY_ROUTE,
            "claim": Vector3i(-421, 10, 423), "dry_claim_near": Vector3i(-423, 10, 423)},
        "lake": {"region": Vector2i(6, -1), "arrival": LakeRoute.APPROACH_LAKE,
            "claim": Vector3i(825, 8, -42), "dry_claim_near": Vector3i(826, 8, -42), "claim_route": lake_claim},
        "rust": {"region": Vector2i(-2, 4), "arrival": rust,
            "claim": Vector3i(-195, 9, 571), "dry_claim_near": Vector3i(-195, 9, 570), "claim_route": ferrum_claim},
        "furnace": {"region": Vector2i(-1, 4), "arrival": furnace,
            "claim": Vector3i(-96, 14, 558), "dry_claim_near": Vector3i(-97, 14, 558), "claim_route": ardelume_claim},
        "garden": {"region": Vector2i(0, 1), "arrival": garden},
    }


func _themes(region: Vector2i) -> Dictionary:
    var selected := {}
    if Mine.has_mine(region.x, region.y, SEED):
        selected["mine"] = {}
    var possible := {
        "roots": Roots.plan(gen, region), "rust": Rust.plan(gen, region),
        "crystal": Crystal.plan(gen, region), "lake": Plan.plan(gen, region),
        "furnace": Furnaces.plan(gen, region), "garden": Garden.plan(gen, region),
    }
    for key: String in possible:
        if not possible[key].is_empty():
            selected[key] = possible[key]
    return selected


func _arena(name: String, world: Node, plan: Dictionary) -> Dictionary:
    match name:
        "roots": return BrotaArena.plan(plan, world.get_block, world.is_simulation_active)
        "crystal": return VitralArena.resolve(world, plan)
        "lake": return BaraoArena.resolve(world, plan)
        "rust": return FerrumArena.resolve(world, plan)
        "furnace": return ArdelumeArena.resolve(world, plan)
    return OdranArena.resolve(world, plan)


func _site(name: String, world: Node, plan: Dictionary) -> Dictionary:
    match name:
        "roots": return BrotaReward.resolve(plan, world.get_block, world.is_simulation_active)
        "crystal": return VitralReward.resolve(plan, world.get_block, world.is_simulation_active)
        "lake": return BaraoReward.resolve(plan, world.get_block, world.is_simulation_active)
        "rust": return FerrumReward.resolve(plan, world.get_block, world.is_simulation_active)
    return ArdelumeReward.resolve(plan, world.get_block, world.is_simulation_active)


func _world_for(route: Array[Vector3i], start: Vector3i) -> Node:
    var low := start
    var high := start
    for p in route:
        low = low.min(p)
        high = high.max(p)
    center = start
    var world := world_for_stream()
    var a := key_of(low.x, low.z) - Vector2i.ONE * 2
    var b := key_of(high.x, high.z) + Vector2i.ONE * 2
    for x in range(a.x, b.x + 1):
        for z in range(a.y, b.y + 1):
            var chunk := Chunk.new(x, z)
            gen.generate_chunk(chunk)
            chunk.compute_heights()
            chunk.build_simulation_index(true)
            chunk.state = 1
            var key := Vector2i(x, z)
            world.chunks[key] = chunk
            world._update_simulation(chunk, key)
    drain(world)
    return world


func _spot(world: Node, c: Vector3i) -> bool:
    return world.is_solid(c.x, c.y - 1, c.z) and world.get_block(c.x, c.y, c.z) == Ids.AIR and         world.get_block(c.x, c.y + 1, c.z) == Ids.AIR


func _ray(world: Node, stand: Vector3i, site: Vector3i) -> bool:
    var eye := _feet(stand) + Vector3.UP * 1.62
    var aim := _feet(site) + Vector3.UP * 0.23
    return eye.distance_to(aim) < 5.0 and world.raycast(eye, eye.direction_to(aim), eye.distance_to(aim)).is_empty()


func _walk(world: Node, cells: Array[Vector3i], allow_jump := false, y_delta := 0.09) -> bool:
    var body := Body.new()
    body.pos = _feet(cells.front())
    body.move(world, Vector3.DOWN * 0.14)
    for i in range(1, cells.size()):
        var target := _feet(cells[i])
        var vy := 0.0
        var jumped := false
        var reached := false
        for tick in 155:
            var delta := target - body.pos
            delta.y = 0.0
            if allow_jump and not jumped and tick >= 12 and body.on_floor and body.pos.y < target.y - 0.56:
                vy = 8.35
                jumped = true
            var step := delta.limit_length(0.055)
            if vy != 0.0:
                step.y = vy / 60.0
                vy -= (27.8 if vy > 0 else 34.0) / 60.0
            else:
                step.y = -0.13
            body.move(world, step)
            if body.on_floor and vy < 0.0:
                vy = 0.0
            if delta.length() < 0.035 and absf(body.pos.y - target.y) < y_delta and body.on_floor:
                reached = true
                break
        if not reached or body.overlaps(world, body.pos):
            print("AUDIT parou ", i, " em ", body.pos, " para ", target)
            return false
    return true


func _feet(c: Vector3i) -> Vector3:
    return Vector3(c) + Vector3(0.5, 0.001, 0.5)
