extends SceneTree
## Geração real em dois chunks, luz do jogo e colisão até a margem.
## Dinâmica de fluidos e nado por input têm suítes de cena separadas.
const Lake = preload("res://scripts/voxel/silent_lake_plan.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const Ids = preload("res://scripts/core/ids.gd")

const SEED := 1557406479
const REGION := Vector2i(6, -1)
const WATER_CHUNKS := [Vector2i(51, -3), Vector2i(51, -4)]
const ALL_CHUNKS := [Vector2i(50, -3), Vector2i(50, -4), Vector2i(52, -3), Vector2i(51, -2),
    Vector2i(51, -5), Vector2i(51, -3), Vector2i(51, -4)]
const LEVELS := [6, 7]
const DIR4 := [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]
var failures := 0


class FarProbe extends RefCounted:
    var cave_layout := 2
    var silent_lakes_layout := 1
    var seed_value := 1557406479
    var terrain_queries := 0

    func height_at(_x: int, _z: int) -> int:
        terrain_queries += 1
        return 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)


func _gen_chunk(gen, key: Vector2i):
    var chunk := Chunk.new(key.x, key.y)
    gen.generate_chunk(chunk)
    chunk.state = 1
    chunk.compute_heights()
    return chunk


func _run() -> void:
    var enabled := Terrain.new(SEED, 1.0, false, 2, 1)
    var disabled := Terrain.new(SEED, 1.0, false, 2)
    var p := Lake.plan(enabled, REGION)
    _check(p.get("water_y") == 7 and p.get("lake_center") == Vector3i(824, 8, -46)
        and p.get("dry_entry") == Vector3i(823, 8, -42),
        "seed de teste dá lago médio com margem y8")
    if p.is_empty():
        quit(1)
        return
    _check(Lake.plan(disabled, REGION).is_empty()
        and Lake.plan(Terrain.new(SEED, 1.0, false, 1, 1), REGION).is_empty()
        and Lake.plan(Terrain.new(SEED, 1.0, false, 0, 1), REGION).is_empty(),
        "padrão legado e outros layouts não carimbam")
    var probes := FarProbe.new()
    _check(Lake.plan_for_chunk(probes, 50 * 16, -3 * 16).is_empty() and probes.terrain_queries == 0,
        "chunk da própria região fora da bacia não consulta altura nem bioma")
    var exclusive := true
    for r: Vector2i in [Vector2i(-2, 2), Vector2i(-2, 3), Vector2i(-2, 4), Vector2i(-4, 3)]:
        exclusive = exclusive and Lake.plan(enabled, r).is_empty()
    _check(exclusive, "preserva Mina, Raízes, Ferruginosas e Catedral da referência")
    var world: Node = load("res://scripts/voxel/voxel_world.gd").new()
    world._solid_tbl = Blocks.SOLID
    var only_local := true
    var same_around := true
    var same_biomes := true
    for key: Vector2i in ALL_CHUNKS:
        var legacy = _gen_chunk(disabled, key)
        var chunk = _gen_chunk(enabled, key)
        world.chunks[key] = chunk
        same_biomes = same_biomes and chunk.biomes == legacy.biomes
        if key not in WATER_CHUNKS:
            same_around = same_around and chunk.blocks == legacy.blocks
            continue
        only_local = only_local and _local_delta(legacy.blocks, chunk.blocks, key, p)
    _check(only_local and same_around and same_biomes, "só o retângulo e 3 camadas mudam; vizinhos/biomas idênticos")
    var reversed := true
    for key: Vector2i in [WATER_CHUNKS[1], WATER_CHUNKS[0]]:
        var chunk = _gen_chunk(enabled, key)
        reversed = reversed and chunk.blocks == world.chunks[key].blocks
    _check(reversed and Lake.plan_for_chunk(enabled, 816, -64) == Lake.plan_for_chunk(enabled, 816, -48),
        "mesma bacia cruzando divisa, independentemente da ordem")
    _verify_geometry(world, p)
    _synthetic(p)
    _check(_walk_north(world), "VoxelBody alcança a margem seca pelo norte, sem salto nem decoração no caminho")
    world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    quit(int(failures > 0))


func _local_delta(before: PackedByteArray, after: PackedByteArray, key: Vector2i, p: Dictionary) -> bool:
    var low: Vector2i = p.min_xz
    var high: Vector2i = p.max_xz
    for i in Chunk.VOLUME:
        if before[i] == after[i]:
            continue
        var x := (key.x << 4) + (i & 15)
        var z := (key.y << 4) + ((i >> 4) & 15)
        var y := i >> 8
        if x < low.x or x > high.x or z < low.y or z > high.y or y < 5 or y > 7:
            return false
        if before[i] == Ids.BEDROCK:
            return false
    return true


func _verify_geometry(world: Node, p: Dictionary) -> void:
    var low: Vector2i = p.min_xz
    var high: Vector2i = p.max_xz
    var sources := [0, 0]
    var sealed := true
    var shaded := true
    var open_above := true
    for z in range(low.y, high.y + 1):
        for x in range(low.x, high.x + 1):
            for y: int in LEVELS:
                var water := Vector3i(x, y, z)
                if world.get_block(x, y, z) != Ids.WATER:
                    continue
                sources[y - 6] += 1
                shaded = shaded and not world.sky_exposed(x, y + 1, z)
                for direction: Vector3i in DIR4 + [Vector3i.DOWN]:
                    var next := water + direction
                    var id: int = world.get_block(next.x, next.y, next.z)
                    sealed = sealed and (id == Ids.WATER or (Blocks.is_solid_block(id) and id not in [Ids.SAND, Ids.GRAVEL]))
                if y == 7:
                    open_above = open_above and world.get_block(x, 8, z) == Ids.AIR
    _check(sources == [31, 31] and open_above, "31 fontes por camada e superfície de água aberta para nadar")
    _check(sealed and shaded, "fundo e paredes sólidos em toda a bacia sem iluminação do céu")
    var banks_ok: bool = p.candidates.size() == 5
    for site: Dictionary in p.candidates:
        var dry: Vector3i = site.cell
        var wet: Vector3i = site.water
        banks_ok = banks_ok and world.get_block(dry.x, dry.y, dry.z) == Ids.AIR
        banks_ok = banks_ok and world.get_block(dry.x, dry.y + 1, dry.z) == Ids.AIR
        banks_ok = banks_ok and world.is_solid(dry.x, dry.y - 1, dry.z)
        banks_ok = banks_ok and world.get_block(wet.x, wet.y, wet.z) == Ids.WATER
        banks_ok = banks_ok and dry.z not in [-42, -50] and dry != Vector3i(821, 8, -44)
        banks_ok = banks_ok and (dry.x >> 4) == (wet.x >> 4) and (dry.z >> 4) == (wet.z >> 4)
    _check(banks_ok, "5 pares decoração/ar/água locais; saídas pelas duas beiras e lateral oeste livres")


func _synthetic(p: Dictionary) -> void:
    var blocks := PackedByteArray()
    blocks.resize(Chunk.VOLUME)
    var hmap := PackedInt32Array()
    hmap.resize(256)
    hmap.fill(48)
    # Intencionalmente rocha-base fora da altura convencional, tanto no
    # volume líquido como na base e na parede; não confiar só na altura.
    var bedrock := [Vector3i(8, 7, 2), Vector3i(8, 5, 2), Vector3i(8, 7, 6)]
    for cell: Vector3i in bedrock:
        blocks[cell.x + (cell.z << 4) + (cell.y << 8)] = Ids.BEDROCK
    Lake.stamp(blocks, hmap, 816, -48, p)
    var unchanged := true
    for cell: Vector3i in bedrock:
        unchanged = unchanged and blocks[cell.x + (cell.z << 4) + (cell.y << 8)] == Ids.BEDROCK
    _check(unchanged, "rocha-base é preservada no interior, fundo e aro, inclusive teste sintético")
    var y := int(p._cover_y)
    var under_sky := 9 + (2 << 4)
    var margin := 8 + (6 << 4)
    _check(blocks[under_sky + (y << 8)] == Ids.STONE and blocks[under_sky + (48 << 8)] == Ids.AIR
        and blocks[margin + (y << 8)] == Ids.AIR,
        "poço sintético ganha cobertura só acima da elipse de uma coluna de água, sem tocar a superfície ou margem")


func _walk_north(world: Node) -> bool:
    var body := Body.new()
    body.pos = Vector3(824.5, 8.001, -51.5)
    var target := Vector3(824.5, 8.001, -49.5)
    for i in 120:
        var delta := target - body.pos
        delta.y = 0.0
        var step := delta.limit_length(0.05)
        step.y = -0.12
        body.move(world, step)
        if delta.length() < 0.02 and absf(body.pos.y - target.y) < 0.05 and body.on_floor:
            return not body.overlaps(world, body.pos)
    return false
