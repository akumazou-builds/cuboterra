extends SceneTree
## Geração real de chunks, sem renderer, filesystem de mundos ou simulação.
## -- --baseline imprime o digest pela árvore anterior ao opt-in; no candidato
## sem flags compara o legado e executa pares A/B nas mesmas coordenadas.
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Ids = preload("res://scripts/core/ids.gd")
const SEED := 1557406479
const REGION := Vector2i(6, -1)
const REPETITIONS := 8
const LEGACY_EXPECTED := "76e49cc966b4e838fdd64102e2c597d03a6665b1e64b7b62d31b384b71ac5089"
var _issues := 0


class CountedTerrain extends "res://scripts/voxel/terrain_generator.gd":
    var columns := 0

    func column(x: int, z: int) -> Vector2i:
        columns += 1
        return super.column(x, z)


func _initialize() -> void:
    call_deferred("_run")


func _run() -> void:
    root.get_node("Sfx").stop_playback()
    var fingerprint := _legacy()
    print("SILENT_LAKES_LEGACY n=158 sha256=", fingerprint)
    if "--baseline" in OS.get_cmdline_user_args():
        quit()
        return
    _check(fingerprint == LEGACY_EXPECTED, "blocos/biomas legados diferentes da base 970b395")
    var wet: Array[Vector2i] = []
    var neighbor: Array[Vector2i] = []
    var distant: Array[Vector2i] = []
    var origin := REGION * 8
    # Uma região inteira, classificada pela diferença real de bytes A/B.
    for z in range(origin.y, origin.y + 8):
        for x in range(origin.x, origin.x + 8):
            neighbor.append(Vector2i(x, z))
    var off := _create(SEED, 1.0, false)
    var on := _create(SEED, 1.0, true)
    var planner: Script = load("res://scripts/voxel/silent_lake_plan.gd")
    var plan: Dictionary = planner.plan(on, REGION)
    _check(not plan.is_empty(), "planejador seleciona o lago da referência")
    if plan.is_empty():
        quit(1)
        return
    var lo: Vector2i = plan.min_xz
    var hi: Vector2i = plan.max_xz
    var surface: int = plan.water_y
    var changed_voxels := 0
    var added_sources := 0
    var extra_extent := 0
    var matches := {}
    for key: Vector2i in neighbor.duplicate():
        var a := _generate(off, key)
        var b := _generate(on, key)
        if a.blocks == b.blocks and a.biomes == b.biomes:
            continue
        wet.append(key)
        matches[key] = b.blocks
        neighbor.erase(key)
        _check(a.biomes == b.biomes, "bioma de superfície modificado pelo lago")
        for i in Chunk.VOLUME:
            if a.blocks[i] != b.blocks[i]:
                changed_voxels += 1
                added_sources += int(b.blocks[i] == Ids.WATER and a.blocks[i] != Ids.WATER)
                var at: Vector3i = b.world_cell(i)
                if at.x < lo.x or at.x > hi.x or at.z < lo.y or at.z > hi.y or at.y < surface - 2 or at.y > surface:
                    extra_extent += 1
    _check(extra_extent == 0, "opt-in não muda voxel fora do retângulo e das três camadas")
    var reverse := wet.duplicate()
    reverse.reverse()
    var reversed_generator := _create(SEED, 1.0, true)
    for key: Vector2i in reverse:
        _check(_generate(reversed_generator, key).blocks == matches[key],
            "chunks do lago independem da ordem de geração")
    _check(not wet.is_empty() and added_sources > 0, "referência precisa conter água fonte real")
    print("SILENT_LAKES_WATER seed=", SEED, " region=", REGION, " changed_chunks=", wet,
        " changed_voxels=", changed_voxels, " new_sources=", added_sources, " outside_bounds=", extra_extent)
    # Várias regiões independentes, longe da amostra positiva. Só use os
    # chunks que de fato não mudaram para o custo de caminho negativo.
    for center: Vector2i in [Vector2i(0, 0), Vector2i(-39, 66), Vector2i(81, -17), Vector2i(31, 27)]:
        for z in 2:
            for x in 4:
                var key := center + Vector2i(x, z)
                if _generate(off, key).blocks == _generate(on, key).blocks:
                    distant.append(key)
    _check(distant.size() >= 20 and neighbor.size() >= 20, "faltam controles sem lago")
    _measure("lago", wet)
    # O custo negativo não usa todos os mesmos chunks dezenas de vezes por
    # cenário. Subamostra espaçada para manter o benchmark rápido.
    var neighbor_sample: Array[Vector2i] = []
    for i in range(0, neighbor.size(), 4):
        neighbor_sample.append(neighbor[i])
    _measure("mesma_regiao_sem_mudanca", neighbor_sample)
    _measure("distante_sem_mudanca", distant)
    print("SILENT_LAKES_GEN_SUMMARY failures=", _issues)
    quit(int(_issues != 0))


func _legacy() -> String:
    var hash := HashingContext.new()
    hash.start(HashingContext.HASH_SHA256)
    for scale: float in [1.0, 2.0]:
        for row: Array in [[SEED, Vector2i(-4, 3)], [SEED, Vector2i(-2, 2)],
                [121126, Vector2i(-8, 2)], [1, Vector2i(-7, 3)], [91, Vector2i(0, 0)], [42, Vector2i(3, -3)]]:
            var terrain := Terrain.new(row[0], scale, false, 2)
            var origin: Vector2i = row[1] * 8
            for i in 13:
                var key := origin + Vector2i((i * 3) & 7, (i * 5 + (i >> 3)) & 7)
                var chunk := _generate(terrain, key)
                hash.update(chunk.blocks)
                hash.update(chunk.biomes)
    var opt_in_target := Terrain.new(SEED, 1.0, false, 2)
    for key: Vector2i in [Vector2i(51, -3), Vector2i(51, -4)]:
        var chunk := _generate(opt_in_target, key)
        hash.update(chunk.blocks)
        hash.update(chunk.biomes)
    return hash.finish().hex_encode()


func _create(seed_value: int, scale: float, enabled: bool, counted: bool = false) -> RefCounted:
    # Instanciação dinâmica permite rodar --baseline antes de existir o quinto argumento.
    var factory: Variant = CountedTerrain if counted else Terrain
    return factory.new(seed_value, scale, false, 2, int(enabled))


func _generate(terrain: RefCounted, key: Vector2i) -> RefCounted:
    var chunk := Chunk.new(key.x, key.y)
    terrain.generate_chunk(chunk)
    return chunk


func _measure(label: String, coords: Array[Vector2i]) -> void:
    if coords.is_empty():
        return
    var a := _create(SEED, 1.0, false)
    var b := _create(SEED, 1.0, true)
    var ai := _create(SEED, 1.0, false, true)
    var bi := _create(SEED, 1.0, true, true)
    var a_us: Array[int] = []
    var b_us: Array[int] = []
    var delta: Array[int] = []
    var extra_columns: Array[int] = []
    for key: Vector2i in coords:
        # Aquecimento simétrico não medido.
        _generate(a, key)
        _generate(b, key)
        var previous_difference: int = bi.columns - ai.columns
        _generate(ai, key)
        _generate(bi, key)
        extra_columns.append((bi.columns - ai.columns) - previous_difference)
    for repeat in REPETITIONS:
        for i in coords.size():
            var key: Vector2i = coords[i]
            var old: int
            var next: int
            if (repeat + i) & 1:
                next = _timed(b, key)
                old = _timed(a, key)
            else:
                old = _timed(a, key)
                next = _timed(b, key)
            a_us.append(old)
            b_us.append(next)
            delta.append(next - old)
    print("SILENT_LAKES_GEN lane=", label, " chunks=", coords.size(), " pairs=", a_us.size(),
        " off_p50_p95_us=", _stats(a_us), " on_p50_p95_us=", _stats(b_us), " delta_p50_p95_us=", _stats(delta),
        " extra_column_p50_p95=", _stats(extra_columns), " extra_column_max=", extra_columns.max())


func _timed(terrain: RefCounted, key: Vector2i) -> int:
    var chunk := Chunk.new(key.x, key.y)
    var start := Time.get_ticks_usec()
    terrain.generate_chunk(chunk)
    return Time.get_ticks_usec() - start


func _stats(samples: Array[int]) -> Array[int]:
    samples.sort()
    return [samples[ceili(samples.size() * 0.5) - 1], samples[ceili(samples.size() * 0.95) - 1]]


func _check(ok: bool, label: String) -> void:
    if not ok:
        _issues += 1
        push_error(label)
