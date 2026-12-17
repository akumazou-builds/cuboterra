extends "res://tools/check_silent_lake_water.gd"
## Prova física do pedestal do Ardelume com o piso assentado; não grava mundo.
const Site = preload("res://scripts/voxel/ardelume_reward_site.gd")
const Arena = preload("res://scripts/voxel/ardelume_arena_plan.gd")
const Furnaces = preload("res://scripts/voxel/earth_furnace_plan.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")

const ROOM := Vector2i(-1, 4)
const ALTAR := Vector3i(-96, 14, 558)
const ALTAR_FOOT := Vector3i(-97, 14, 558)
const WEST := Vector3i(-96, 14, 559)
const WEST_FOOT := Vector3i(-97, 14, 559)
const ENTRY := Vector3i(-91, 14, 562)
var world: Node
var reads := 0
var active_reads := 0


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use um perfil XDG descartável sob /tmp.")
        quit(1)
        return
    var gen := Terrain.new(SEED, 1.0, false, 2, 1)
    var plan := Furnaces.plan(gen, ROOM)
    if not check(not plan.is_empty(), "terreno original das Fornalhas"):
        quit(1)
        return
    center = plan.center
    make_chunks(gen, gen)
    world = world_for_stream()
    for key: Vector2i in all_keys:
        install(world, key, true)
    check(drain(world).x >= 0, "gravidade e água da região assentaram")
    var duel := Arena.resolve(world, plan)
    var before := _hash()
    var original := Site.resolve(plan, _read, _active)
    check(original.get("cell") == ALTAR and original.get("approach") == ALTAR_FOOT
        and Vector3i((duel.get("pedestal", Vector3.ZERO) as Vector3).floor()) == ALTAR,
        "selo usa o altar do duelo e a chegada oeste")
    print("BRASA consultas ", reads, " voxels, ", active_reads, " colunas")
    check(reads == 14 and active_reads == 2, "só duas colunas locais, sem consultar a arena inteira")
    check(_hash() == before, "nenhuma mudança de voxel, altura dura ou altura opaca")
    if original.has("cell"):
        _verify(plan, original)
    world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("Pedestal da Brasa: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures > 0))


func _verify(plan: Dictionary, original: Dictionary) -> void:
    var watch: AABB = original.watch
    check(watch.has_point(Vector3(ALTAR + Vector3i.DOWN)) and watch.has_point(Vector3(WEST_FOOT))
        and not watch.has_point(Vector3(-90, 14, 560)), "watch cobre apoios e aproximações, não a origem da frente de calor")
    check(_walk_to(ALTAR_FOOT), "VoxelBody alcança a recompensa a pé voltando pelo flanco depois do duelo")

    var hall: Vector3i = plan.center
    var blocked := {}
    for axis: Vector2i in Arena.DIRECTIONS:
        var cell := hall + Arena.PAD_OFFSET * Vector3i(axis.x, 0, axis.y)
        blocked[cell] = _put(cell, Ids.WATER)
    check(Arena.resolve(world, plan).is_empty() and Site.resolve(plan, _read, _active) == original,
        "nenhuma opção de arena intacta é exigida para preservar a coleta")
    for cell: Vector3i in blocked:
        _put(cell, blocked[cell])

    var floor_cell := ALTAR + Vector3i.DOWN
    var before := _put(floor_cell, Ids.AIR)
    var moved := Site.resolve(plan, _read, _active)
    check(moved.get("cell") == WEST and moved.get("approach") == WEST_FOOT and moved.get("watch") == watch,
        "apoio minerado desloca a recompensa para o patamar ao sul, sem cair no buraco")
    check(_walk_to(WEST_FOOT), "VoxelBody alcança o ponto alternativo sem salto ou água")
    _put(floor_cell, before)
    check(Site.resolve(plan, _read, _active) == original, "apoio restaurado recupera o altar anterior")

    var air := _put(ALTAR, Ids.WATER)
    check(Site.resolve(plan, _read, _active).get("cell") == WEST, "água no altar não serve como ponto de coleta")
    _put(ALTAR, air)
    var inactive: RefCounted = world.chunks[Vector2i(-6, 34)]
    inactive.simulating = false
    reads = 0
    check(Site.resolve(plan, _read, _active) == {"watch": watch} and reads == 0,
        "chunk não ativo entrega só watch para reativar")
    inactive.simulating = true
    check(Site.resolve(plan, _read, _active) == original, "reativação recupera o selo sem alterar a caverna")
    var active := func(_x: int, _z: int) -> bool: return true
    var empty := func(_x: int, _y: int, _z: int) -> int: return Ids.AIR
    var flooded := func(_x: int, _y: int, _z: int) -> int: return Ids.WATER
    var unknown := func(_x: int, _y: int, _z: int) -> int: return -1
    check(Site.resolve(plan, empty, active) == {"watch": watch}
        and Site.resolve(plan, flooded, active) == {"watch": watch}
        and Site.resolve(plan, unknown, active) == {"watch": watch},
        "sem apoio, em água ou com voxel desconhecido nunca inventa pedestal")


func _read(x: int, y: int, z: int) -> int:
    reads += 1
    return world.get_block(x, y, z)


func _active(x: int, z: int) -> bool:
    active_reads += 1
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
        h.update(generated.top_hard)
        h.update(generated.top_soft)
        h.update(generated.top_occupied)
    return h.finish()


func _walk_to(approach: Vector3i) -> bool:
    var body := Body.new()
    body.pos = Vector3(ENTRY) + Vector3(0.5, 0.001, 0.5)
    for cell: Vector3i in [Vector3i(-93, 14, 562), Vector3i(-93, 14, 563), Vector3i(-96, 14, 563),
            Vector3i(-96, 14, 562), Vector3i(-97, 14, 562), approach]:
        var target := Vector3(cell) + Vector3(0.5, 0.001, 0.5)
        var reached := false
        for i in 110:
            var delta := target - body.pos
            delta.y = 0.0
            var step := delta.limit_length(0.05)
            step.y = -0.13
            body.move(world, step)
            if delta.length() < 0.024 and absf(body.pos.y - target.y) < 0.05 and body.on_floor:
                reached = true
                break
        if not reached or body.overlaps(world, body.pos):
            print("BRASA caminho parou em ", body.pos, " para ", target)
            return false
    return true
