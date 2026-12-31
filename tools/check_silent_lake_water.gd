extends SceneTree
## Gera o lago e a mesma região sem o recurso. A ordem de chegada dos trechos
## é controlada, mas VoxelChunk e VoxelWorld usam os índices, ativação local,
## gravidade e ticks de água de produção. Não abre um save de jogador.
const Ids = preload("res://scripts/core/ids.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Plan = preload("res://scripts/voxel/silent_lake_plan.gd")
const Network = preload("res://scripts/voxel/cave_network.gd")

const SEED := 1557406479
const REGION := Vector2i(6, -1)
const DIRS := [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]
const CHUNK_PAD := 2

var center := Vector3i.ZERO
var lake := {}
var all_keys: Array[Vector2i] = []
var enabled_chunks := {}
var legacy_chunks := {}
var water: Array[Vector3i] = []
var water_set := {}
var wet_min := 128
var wet_max := -1
var checks := 0
var failures := 0


func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, title: String) -> bool:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", title)
    return ok


func key_of(x: int, z: int) -> Vector2i:
    return Vector2i(x >> 4, z >> 4)


func at(chunks: Dictionary, cell: Vector3i) -> int:
    if cell.y < 0 or cell.y >= Chunk.HEIGHT:
        return -1
    var key := key_of(cell.x, cell.z)
    if not chunks.has(key):
        return -1
    return chunks[key].blocks[(cell.x & 15) + ((cell.z & 15) << 4) + (cell.y << 8)]


func firm(id: int) -> bool:
    return id >= 0 and Blocks.is_solid_block(id) and not Chunk.falls(id)


func make_chunks(enabled: RefCounted, legacy: RefCounted) -> void:
    var middle := key_of(center.x, center.z)
    for z in range(middle.y - CHUNK_PAD, middle.y + CHUNK_PAD + 1):
        for x in range(middle.x - CHUNK_PAD, middle.x + CHUNK_PAD + 1):
            var key := Vector2i(x, z)
            all_keys.append(key)
            var fresh := Chunk.new(x, z)
            var old := Chunk.new(x, z)
            enabled.generate_chunk(fresh)
            legacy.generate_chunk(old)
            enabled_chunks[key] = fresh
            legacy_chunks[key] = old
            for y in range(3, mini(center.y + 3, Chunk.HEIGHT)):
                for i in range(y << 8, (y + 1) << 8):
                    if fresh.blocks[i] == Ids.WATER and old.blocks[i] != Ids.WATER:
                        var cell := fresh.world_cell(i)
                        water.append(cell)
                        water_set[cell] = true
                        wet_min = mini(wet_min, cell.y)
                        wet_max = maxi(wet_max, cell.y)


func same_outer_and_base() -> bool:
    var low: Vector2i = lake.min_xz
    var high: Vector2i = lake.max_xz
    var surface: int = lake.water_y
    var cover: int = lake.get("_cover_y", -1)
    for key: Vector2i in all_keys:
        var added: PackedByteArray = enabled_chunks[key].blocks
        var old: PackedByteArray = legacy_chunks[key].blocks
        if added.slice(0, 3 << 8) != old.slice(0, 3 << 8) or enabled_chunks[key].biomes != legacy_chunks[key].biomes:
            return false
        for lx in Chunk.SIZE:
            var x := lx + (key.x << 4)
            for lz in Chunk.SIZE:
                var z := lz + (key.y << 4)
                var column := lx + (lz << 4)
                var inside := x >= low.x and x <= high.x and z >= low.y and z <= high.y
                for y in Chunk.HEIGHT:
                    var i := column + (y << 8)
                    if added[i] == old[i]:
                        continue
                    if inside and y >= surface - 2 and y <= surface:
                        continue
                    if y == cover and added[i] == Ids.STONE and water_set.has(Vector3i(x, surface, z)):
                        continue
                    return false
    return true


func find_division() -> Dictionary:
    for source: Vector3i in water:
        for offset: Vector3i in [Vector3i.RIGHT, Vector3i.BACK]:
            var adjacent := source + offset
            var first := key_of(source.x, source.z)
            var second := key_of(adjacent.x, adjacent.z)
            if water_set.has(adjacent) and first != second:
                return {"source": source, "adjacent": adjacent, "first": first,
                    "axis": 0 if offset.x != 0 else 1}
    return {}


func find_breach() -> Vector3i:
    for source: Vector3i in water:
        if not firm(at(enabled_chunks, source + Vector3i.DOWN)):
            continue
        for offset: Vector3i in DIRS:
            var wall := source + offset
            if firm(at(enabled_chunks, wall)):
                return wall
    return Vector3i(0, -1, 0)


func seal_geometry() -> Array[Vector3i]:
    var shore: Array[Vector3i] = []
    var down := true
    var walls := true
    var ground_blocks := 0
    for source: Vector3i in water:
        var under := at(enabled_chunks, source + Vector3i.DOWN)
        down = down and (under == Ids.WATER or firm(under))
        ground_blocks += int(firm(under))
        for offset: Vector3i in DIRS:
            var edge := source + offset
            var value := at(enabled_chunks, edge)
            walls = walls and (value == Ids.WATER or firm(value))
            if source.y == wet_max and firm(value) and stands(edge + Vector3i.UP):
                shore.append(edge + Vector3i.UP)
    check(down and ground_blocks > 0, "colunas de fonte têm fundo firme; nenhuma abertura vertical sob a água")
    check(walls, "quatro lados de toda fonte terminam em água ou barreira sólida não-gravitacional")
    return shore


func stands(cell: Vector3i, chunks: Dictionary = {}) -> bool:
    var source := enabled_chunks if chunks.is_empty() else chunks
    return firm(at(source, cell + Vector3i.DOWN)) and at(source, cell) == Ids.AIR \
        and at(source, cell + Vector3i.UP) == Ids.AIR


func walk_out(entries: Array[Vector3i], chunks: Dictionary = {}) -> int:
    var source := enabled_chunks if chunks.is_empty() else chunks
    var queue: Array[Vector3i] = []
    var distance := {}
    for cell: Vector3i in entries:
        if stands(cell, source) and not distance.has(cell):
            distance[cell] = 0
            queue.append(cell)
    var cursor := 0
    while cursor < queue.size():
        var cell := queue[cursor]
        cursor += 1
        var xz_gap := Vector2i(cell.x - center.x, cell.z - center.z)
        if xz_gap.length_squared() <= 4 and at(legacy_chunks, cell) == Ids.AIR \
                and at(legacy_chunks, cell + Vector3i.UP) == Ids.AIR \
                and firm(at(legacy_chunks, cell + Vector3i.DOWN)):
            return int(distance[cell])
        for side: Vector3i in DIRS:
            for dy: int in [0, 1, -1]:
                var next := cell + side + Vector3i.UP * dy
                if distance.has(next) or absi(next.x - center.x) > 24 or absi(next.z - center.z) > 24 \
                        or next.y < wet_max - 2 or next.y > center.y + 4 or not stands(next, source):
                    continue
                if (dy > 0 and at(source, cell + Vector3i.UP * 2) != Ids.AIR) \
                        or (dy < 0 and at(source, next + Vector3i.UP * 2) != Ids.AIR):
                    continue
                distance[next] = int(distance[cell]) + 1
                queue.append(next)
    return -1


func world_for_stream(lake_layout: int = 1) -> Node3D:
    # Nome descartável, sem gravação de chunks neste teste. world_dir precisa
    # ser não vazio para a simulação de produção ser habilitada.
    var node = load("res://scripts/voxel/voxel_world.gd").new()
    node.setup(SEED, "user://silent_lake_fluid_fixture", 5, false, 1.0, false, 2, 1, lake_layout)
    root.add_child(node)
    node.set_process(false)
    node._last_focus_chunk = key_of(center.x, center.z)
    return node


func install(world, key: Vector2i, from_disk: bool, source: Dictionary = {}) -> void:
    var generated: RefCounted = (enabled_chunks if source.is_empty() else source)[key]
    var chunk := Chunk.new(key.x, key.y)
    chunk.allocate()
    chunk.blocks = generated.blocks.duplicate()
    chunk.biomes = generated.biomes.duplicate()
    chunk.compute_heights()
    chunk.build_simulation_index(from_disk)
    chunk.state = 1
    world.chunks[key] = chunk
    world._update_simulation(chunk, key)


func drain(world) -> Vector3i:
    var scheduled := 0
    var active_batches := 0
    var resumed := 0
    for i in 384:
        if world._resume_jobs.is_empty() and world._water_pending.is_empty() and world._falling_blocks.is_empty():
            return Vector3i(scheduled, active_batches, resumed)
        resumed += int(not world._resume_jobs.is_empty())
        world._resume_simulation()
        scheduled = maxi(scheduled, world._water_pending.size())
        active_batches += int(not world._water_pending.is_empty())
        world._update_water(world.WATER_TICK + 0.01)
        world._update_falling_blocks(world.GRAVITY_BLOCK_TICK + 0.01)
    return Vector3i(-1, active_batches, resumed)


func wet_band_unchanged(world) -> bool:
    # Compara as fontes e toda água do entorno; exige também a rocha de
    # fundo e de vedação. Cascalho legado fora do recorte pode cair normalmente.
    var low: Vector2i = lake.min_xz
    var high: Vector2i = lake.max_xz
    for z in range(center.z - 18, center.z + 19):
        for x in range(center.x - 18, center.x + 19):
            if not world.is_simulation_active(x, z):
                continue
            var inside := x >= low.x and x <= high.x and z >= low.y and z <= high.y
            for y in range(wet_min - 2, wet_max + 2):
                var cell := Vector3i(x, y, z)
                var before := at(enabled_chunks, cell)
                var current: int = world.get_block(x, y, z)
                if current != before and (Ids.is_water(current) or Ids.is_water(before)
                        or (inside and y >= wet_min - 1 and y <= wet_max)):
                    print("LAGO mudança inesperada at=", cell, " antes=", before, " depois=", current)
                    return false
    return true


func same_settled_outside(variant, legacy) -> bool:
    var low: Vector2i = lake.min_xz
    var high: Vector2i = lake.max_xz
    for x in range(center.x - 18, center.x + 19):
        for z in range(center.z - 18, center.z + 19):
            if x >= low.x and x <= high.x and z >= low.y and z <= high.y:
                continue
            for y in range(wet_min - 2, center.y + 17):
                if variant.get_block(x, y, z) != legacy.get_block(x, y, z):
                    return false
    return true


func covered_water(chunks: Dictionary) -> bool:
    for source: Vector3i in water:
        if source.y != wet_max:
            continue
        var hard := false
        for y in range(source.y + 2, Chunk.HEIGHT):
            var id := at(chunks, Vector3i(source.x, y, source.z))
            if id >= 0 and Blocks.HARD_BLOCK[id] != 0:
                hard = true
                break
        if not hard:
            return false
    return true


func check_water_activation(divider: Dictionary) -> void:
    if divider.is_empty():
        return
    var fresh := world_for_stream()
    var axis: int = divider.axis
    var line: int = divider.first[axis]
    var first: Vector3i = divider.source
    var next: Vector3i = divider.adjacent
    for key: Vector2i in all_keys:
        if key[axis] <= line:
            install(fresh, key, false)
    var early := drain(fresh)
    check(fresh.is_simulation_active(first.x, first.z) and not fresh.is_simulation_active(next.x, next.z)
        and fresh.get_block(first.x, first.y, first.z) == Ids.WATER and early.x >= 0 and early.z > 0
        and wet_band_unchanged(fresh),
        "primeiro lado ativo sozinho mantém fontes e rocha enquanto a outra metade do lago está ausente")
    var order := all_keys.duplicate()
    order.reverse()
    for key: Vector2i in order:
        if key[axis] > line:
            install(fresh, key, false)
    var late := drain(fresh)
    check(fresh.is_simulation_active(next.x, next.z) and fresh.get_block(next.x, next.y, next.z) == Ids.WATER
        and late.x >= 0 and late.z > 0 and wet_band_unchanged(fresh),
        "ativar o vizinho real não cria vertente, cascata ou coluna alterada na divisa")
    var entry: Vector3i = lake.dry_entry
    var fresh_path := walk_out([entry], fresh.chunks)
    check(fresh_path >= 0, "margem anunciada e acesso continuam livres após gravidade de chunks ativos (%d passos)" % fresh_path)
    var control_legacy := world_for_stream(0)
    for key: Vector2i in all_keys:
        if key[axis] <= line:
            install(control_legacy, key, false, legacy_chunks)
    var drained_legacy := drain(control_legacy)
    for key: Vector2i in order:
        if key[axis] > line:
            install(control_legacy, key, false, legacy_chunks)
    var settled_legacy := drain(control_legacy)
    check(drained_legacy.x >= 0 and settled_legacy.x >= 0 and same_settled_outside(fresh, control_legacy),
        "lado externo após os ticks coincide com o gerador legado também assentado")
    control_legacy.free()
    fresh.free()

    var replay := world_for_stream()
    for key: Vector2i in order:
        install(replay, key, true)
    var after_load := drain(replay)
    check(after_load.x >= 0 and after_load.z > 0 and wet_band_unchanged(replay),
        "índice de reabertura (inclui fontes abertas) conserva toda a água e o revestimento")
    check(walk_out([entry], replay.chunks) >= 0, "ao reativar dados antigos a saída permanece seca e caminhável")
    var breach := find_breach()
    if check(breach.y >= 0 and replay.set_block(breach.x, breach.y, breach.z, Ids.AIR),
            "controle em memória remove uma parede realmente adjacente à fonte firme"):
        # O canto quebrado pode tocar duas fontes de água parada. No volume
        # profundo a fonte renasce se houver suporte; uma vertente única
        # mantém o fluxo parcial. A verificação de contenção continua separada.
        var source_count := 0
        for side: Vector3i in DIRS:
            var p := breach + side
            if replay.get_block(p.x, p.y, p.z) == Ids.WATER:
                source_count += 1
        var support: int = replay.get_block(breach.x, breach.y - 1, breach.z)
        var regenerates := source_count >= 2 and (support == Ids.WATER or Blocks.is_solid_block(support))
        var control := drain(replay)
        var filled: int = replay.get_block(breach.x, breach.y, breach.z)
        check(control.x >= 1 and control.y > 0 and (filled == Ids.WATER if regenerates else Ids.is_flowing_water(filled)),
            "mesma rotina reage à abertura (fonte regenerada quando aplicável, fluxo parcial caso contrário)")
    replay.free()
    print("FLUIDO retomadas-primeiro=", early.z, " retomadas-vizinho=", late.z, " retomadas-replay=", after_load.z)


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use perfis descartáveis XDG_DATA_HOME e XDG_CONFIG_HOME sob /tmp.")
        quit(1)
        return
    var enabled := Terrain.new(SEED, 1.0, false, 2, 1)
    var legacy := Terrain.new(SEED, 1.0, false, 2, 0)
    center = Network.center(REGION.x, REGION.y, SEED)
    lake = Plan.plan(enabled, REGION)
    if check(not lake.is_empty() and Plan.plan(legacy, REGION).is_empty(),
            "semente real seleciona Lago do Silêncio só com geração opt-in"):
        make_chunks(enabled, legacy)
        var divider := find_division()
        if check(water.size() == 62 and wet_max - wet_min == 1 and wet_max == int(lake.water_y)
                and not divider.is_empty(),
                "reservatório com volume significativo (%d fontes, %d níveis) cruza uma divisa real" %
                 [water.size(), wet_max - wet_min + 1]):
            check(same_outer_and_base(), "rocha-base irregular, biomas e colunas naturais externas intocados")
            check(covered_water(enabled_chunks), "nenhuma coluna d'água abre para o céu da superfície")
            var shore := seal_geometry()
            var steps := walk_out(shore)
            check(shore.has(lake.dry_entry) and stands(lake.dry_entry) and steps >= 0,
                "água termina em margem de um degrau, com folga; %d passos secos de volta ao salão original" % steps)
            check_water_activation(divider)
            print("LAGO seed=", SEED, " região=", REGION, " centro=", center, " água=", wet_min, "..", wet_max,
                " fontes=", water.size(), " saída=", steps, " divisa=", divider)
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("Água dos Lagos do Silêncio: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures > 0))
