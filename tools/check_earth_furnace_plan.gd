extends "res://tools/check_silent_lake_water.gd"
## Verifica o plano e a entrada natural com gravidade real já estabilizada.
## Não instancia visual nem faz chamadas a saves.
const Furnaces = preload("res://scripts/voxel/earth_furnace_plan.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Roots = preload("res://scripts/voxel/root_grotto_plan.gd")
const Rust = preload("res://scripts/voxel/rust_gallery_plan.gd")
const Crystal = preload("res://scripts/voxel/crystal_cathedral_plan.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")

const FURNACE_REGION := Vector2i(-1, 4)
const CENTER := Vector3i(-86, 19, 560)
const ARRIVAL := Vector3i(-103, 16, 560)
const INNER := Vector3i(-89, 14, 560)


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use um perfil XDG descartável sob /tmp.")
        quit(1)
        return
    var gen := Terrain.new(SEED, 1.0, false, 2, 1)
    var furnace := Furnaces.plan(gen, FURNACE_REGION)
    var older := Terrain.new(SEED, 1.0, false, 1, 0)
    if not check(furnace.get("center") == CENTER and furnace.get("radius") == 11,
            "mesma seed: salão profundo em região vizinha das Ferruginosas"):
        quit(1)
        return
    check(Furnaces.plan(gen, FURNACE_REGION, true) == furnace and Furnaces.plan(older, FURNACE_REGION) == furnace,
        "seleção determinística com e sem exclusões já verificadas; layouts 1 e 2")
    check(Furnaces.plan(Terrain.new(SEED, 1.0, false, 0), FURNACE_REGION).is_empty()
        and Furnaces.plan(gen, Vector2i(-2, 2), true).is_empty(),
        "layout antigo sem rede não decora; Mina excluída mesmo no caminho rápido")
    _check_exclusions(gen)
    center = furnace.center
    make_chunks(gen, gen)
    var world := world_for_stream()
    for key: Vector2i in all_keys:
        install(world, key, true)
    check(drain(world).x >= 0, "água e gravidade assentaram perto da chegada")
    var previous := _hash(world)
    _check_candidates(world, furnace)
    check(_hash(world) == previous and Furnaces.plan(gen, FURNACE_REGION) == furnace,
        "consultas não mudam blocos, biomas ou mapas de altura/luz")
    check(_walk_in(world, furnace), "VoxelBody sai de fora do raio e entra pelo corredor original, sem salto")
    _check_support_mining(world, gen, furnace)
    world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("Plano das Fornalhas: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures > 0))


func _check_exclusions(gen) -> void:
    var root_region := Vector2i(-2, 3)
    var rust_region := Vector2i(-2, 4)
    var crystal_region := Vector2i(-4, 3)
    var lake_region := Vector2i(6, -1)
    check(not Roots.plan(gen, root_region).is_empty() and Furnaces.plan(gen, root_region).is_empty(),
        "Raízes conservam sua região")
    check(not Rust.plan(gen, rust_region).is_empty() and Furnaces.plan(gen, rust_region).is_empty(),
        "Ferruginosas conservam sua região")
    check(not Crystal.plan(gen, crystal_region).is_empty() and Furnaces.plan(gen, crystal_region).is_empty(),
        "Catedral conserva sua região")
    check(not Plan.plan(gen, lake_region).is_empty() and Furnaces.plan(gen, lake_region).is_empty(),
        "Lagos conservam sua região")


func _check_candidates(world: Node, furnace: Dictionary) -> void:
    var expected_chunks := {Vector2i(-6, 34): 3, Vector2i(-5, 34): 1, Vector2i(-6, 35): 4}
    var cells := {}
    var on_flanks := true
    var dry := true
    var covered := true
    for mark: Dictionary in furnace.candidates:
        var cell: Vector3i = mark.cell
        var support: Vector3i = mark.support
        var key := key_of(cell.x, cell.z)
        cells[key] = int(cells.get(key, 0)) + 1
        on_flanks = on_flanks and absi(cell.x - CENTER.x) >= 3 and absi(cell.z - CENTER.z) >= 3 and cell.y == 14
        dry = dry and cell + Vector3i.DOWN == support and key == key_of(support.x, support.z)
        dry = dry and world.is_simulation_active(cell.x, cell.z) and world.get_block(support.x, support.y, support.z) == Ids.STONE
        for rise in 3:
            dry = dry and world.get_block(cell.x, cell.y + rise, cell.z) == Ids.AIR
        covered = covered and not world.sky_exposed(cell.x, cell.y, cell.z)
    check(cells == expected_chunks and on_flanks,
        "oito células fora dos eixos, com divisão estável em três chunks inclusive a borda negativa")
    check(dry and covered, "oito apoios STONE previstos permanecem secos e cobertos após ticks")


func _walk_in(world: Node, furnace: Dictionary) -> bool:
    var body := Body.new()
    body.pos = _feet(ARRIVAL)
    var radius := float(furnace.radius)
    if Vector2(body.pos.x - CENTER.x - 0.5, body.pos.z - CENTER.z - 0.5).length() <= radius + 2.0:
        return false
    for x in range(ARRIVAL.x + 1, INNER.x + 1):
        var y := 15 if x <= -99 else 14
        var target := _feet(Vector3i(x, y, 560))
        var reached := false
        for i in 90:
            var delta := target - body.pos
            delta.y = 0.0
            var step := delta.limit_length(0.05)
            step.y = -0.14
            body.move(world, step)
            if delta.length() < 0.024 and absf(body.pos.y - target.y) < 0.05 and body.on_floor:
                reached = true
                break
        if not reached or body.overlaps(world, body.pos):
            print("FORNALHA caminho parou em ", body.pos, " ao buscar ", target)
            return false
    return Vector2(body.pos.x - CENTER.x - 0.5, body.pos.z - CENTER.z - 0.5).length() < radius


func _check_support_mining(world: Node, gen, furnace: Dictionary) -> void:
    var support: Vector3i = furnace.candidates[0].support
    var chunk = world.chunks[key_of(support.x, support.z)]
    var idx := (support.x & 15) + ((support.z & 15) << 4) + (support.y << 8)
    var previous: int = chunk.blocks[idx]
    chunk.blocks[idx] = Ids.AIR
    check(Furnaces.plan(gen, FURNACE_REGION) == furnace
        and world.get_block(support.x, support.y, support.z) == Ids.AIR,
        "apoio minerado não faz o plano procurar outro bloco acima ou abaixo")
    chunk.blocks[idx] = previous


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
