extends "res://tools/check_silent_lake_water.gd"
## Usa bacia real e deixa água/gravidade assentar antes de testar a margem.
const Site = preload("res://scripts/voxel/barao_reward_site.gd")
const Arena = preload("res://scripts/voxel/barao_arena_plan.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")

const EAST := Vector3i(825, 8, -42)
const WEST := Vector3i(823, 8, -42)
const EAST_FOOT := Vector3i(826, 8, -42)
const WEST_FOOT := Vector3i(822, 8, -42)
var world: Node
var reads := 0
var activity := 0


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use um perfil XDG descartável sob /tmp.")
        quit(1)
        return
    var enabled := Terrain.new(SEED, 1.0, false, 2, 1)
    var legacy := Terrain.new(SEED, 1.0, false, 2, 0)
    center = Network.center(REGION.x, REGION.y, SEED)
    lake = Plan.plan(enabled, REGION)
    make_chunks(enabled, legacy)
    world = world_for_stream()
    for key: Vector2i in all_keys:
        install(world, key, true)
    var settled := drain(world)
    check(settled.x >= 0 and world.get_block(824, 8, -42) == Ids.GRAVEL,
        "gravidade deixa o cascalho real assentado entre os dois pontos")
    var original_arena := Arena.resolve(world, lake)
    var before := _hash()
    var original := Site.resolve(lake, _read, _active)
    check(original.get("cell") == EAST and original.get("approach") == EAST_FOOT
        and Vector3i((original_arena.get("pedestal", Vector3.ZERO) as Vector3).floor()) == EAST,
        "o selo prioriza o altar leste original após os ticks")
    check(_hash() == before, "resolver não altera um bloco sequer ou modifica a água assentada")
    print("MARÉ consultas ", reads, " voxels, ", activity, " colunas")
    check(reads <= 6 and activity == 2, "oportunidade de coleta verifica somente duas colunas da margem")
    if original.has("cell"):
        _verify_site(original)
    world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("Pedestal Selo da Maré: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures > 0))


func _verify_site(original: Dictionary) -> void:
    var watch: AABB = original.watch
    check(watch.has_point(Vector3(EAST + Vector3i.DOWN)) and watch.has_point(Vector3(WEST_FOOT))
        and not watch.has_point(Vector3(lake.lake_center)), "watch cobre apoios e aproximações, não o interior da bacia")
    check(_walk(Vector3i(827, 8, -47), [Vector3i(827, 8, -42), EAST_FOOT]),
        "VoxelBody chega a pé ao selo leste vindo da volta do duelo")
    var old_source := _put(Vector3i(824, 7, -46), Ids.AIR)
    check(Arena.resolve(world, lake).is_empty() and Site.resolve(lake, _read, _active) == original,
        "fonte drenada impede novo duelo, não a coleta após vitória")
    _put(Vector3i(824, 7, -46), old_source)

    var support := _put(EAST + Vector3i.DOWN, Ids.AIR)
    var moved := Site.resolve(lake, _read, _active)
    check(moved.get("cell") == WEST and moved.get("approach") == WEST_FOOT and moved.get("watch") == watch,
        "apoio leste minerado muda o selo para oeste sem cair no buraco nem pisar no cascalho")
    check(_walk(Vector3i(821, 8, -44), [Vector3i(821, 8, -42), WEST_FOOT]),
        "VoxelBody alcança o apoio alternativo sem saltar nem tocar a água")
    _put(EAST + Vector3i.DOWN, support)
    check(Site.resolve(lake, _read, _active) == original, "refazer o apoio recupera o altar prioritário")

    var old_air := _put(EAST, Ids.WATER)
    check(Site.resolve(lake, _read, _active).get("cell") == WEST, "margem inundada não reaproveita o ponto molhado")
    _put(EAST, old_air)
    var unavailable: RefCounted = world.chunks[Vector2i(51, -3)]
    unavailable.simulating = false
    reads = 0
    check(Site.resolve(lake, _read, _active) == {"watch": watch} and reads == 0, "sem chunk ativo guarda somente watch")
    unavailable.simulating = true
    check(Site.resolve(lake, _read, _active) == original, "reativação recupera o ponto sem alterar o lago")
    var active := func(_x: int, _z: int) -> bool: return true
    var nowhere := func(_x: int, _y: int, _z: int) -> int: return Ids.AIR
    var flooded := func(_x: int, _y: int, _z: int) -> int: return Ids.WATER
    var unstable := func(_x: int, y: int, _z: int) -> int: return Ids.GRAVEL if y == 7 else Ids.AIR
    check(Site.resolve(lake, nowhere, active) == {"watch": watch}
        and Site.resolve(lake, flooded, active) == {"watch": watch}
        and Site.resolve(lake, unstable, active) == {"watch": watch},
        "sem chão, com água ou com cascalho solto nunca inventa pedestal")


func _read(x: int, y: int, z: int) -> int:
    reads += 1
    return world.get_block(x, y, z)


func _active(x: int, z: int) -> bool:
    activity += 1
    return world.is_simulation_active(x, z)


func _put(cell: Vector3i, new_id: int) -> int:
    var chunk = world.chunks[key_of(cell.x, cell.z)]
    var idx := (cell.x & 15) + ((cell.z & 15) << 4) + (cell.y << 8)
    var old_id: int = chunk.blocks[idx]
    chunk.blocks[idx] = new_id
    return old_id


func _hash() -> PackedByteArray:
    var h := HashingContext.new()
    h.start(HashingContext.HASH_SHA256)
    for generated: RefCounted in world.chunks.values():
        h.update(generated.blocks)
    return h.finish()


func _walk(start: Vector3i, waypoints: Array) -> bool:
    var body := Body.new()
    body.pos = Vector3(start) + Vector3(0.5, 0.001, 0.5)
    for cell: Vector3i in waypoints:
        var target := Vector3(cell) + Vector3(0.5, 0.001, 0.5)
        var reached := false
        for i in 130:
            var delta := target - body.pos
            delta.y = 0.0
            var step := delta.limit_length(0.05)
            step.y = -0.13
            body.move(world, step)
            if delta.length() < 0.024 and absf(body.pos.y - target.y) < 0.05 and body.on_floor:
                reached = true
                break
        if not reached or body.overlaps(world, body.pos):
            print("MARÉ percurso parou em ", body.pos, " para ", target)
            return false
    return true
