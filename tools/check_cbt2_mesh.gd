extends SceneTree
## Equivalência estrutural dos arrays que o MeshJob entrega ao renderizador.
## Somente fixtures descartáveis; não modifica saves existentes nem compara pixels.
const Ids = preload("res://scripts/core/ids.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Codec = preload("res://scripts/voxel/chunk_codec.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const MeshJob = preload("res://scripts/voxel/mesh_job.gd")
const ResultQueue = preload("res://scripts/voxel/chunk_results.gd")
const SEED := 1557406479
const WEST := Vector2i(-13, 21)
const EAST := Vector2i(-12, 21)
const NEIGHBORS := [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const CHANNELS := ["vértices", "UV", "cor/luz", "índices"]
var checked := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    checked += 1
    failures += int(not ok)


func _edit_voxel(chunk, x: int, y: int, z: int, id: int) -> void:
    chunk.blocks[x + (z << 4) + (y << 8)] = id


func _refresh(chunk) -> void:
    chunk.compute_heights()
    chunk.scan_torches()


## Dois lados da costura real a X=-192, com opacos, vidro, água e luz ao redor.
func _add_border_edits(west, east) -> int:
    var height := 0
    for z in range(7, 11):
        height = maxi(height, maxi(west.top_occupied[15 + (z << 4)], east.top_occupied[z << 4]))
    if height >= Chunk.HEIGHT - 5:
        return -1
    var y := height + 2
    _edit_voxel(west, 15, y, 8, Ids.COBBLE)
    _edit_voxel(east, 0, y, 8, Ids.STONE)
    _edit_voxel(west, 15, y, 9, Ids.GLASS)
    _edit_voxel(east, 0, y, 9, Ids.GLASS)
    _edit_voxel(west, 15, y - 1, 10, Ids.COBBLE)
    _edit_voxel(east, 0, y - 1, 10, Ids.STONE)
    _edit_voxel(west, 15, y, 10, Ids.WATER)
    _edit_voxel(east, 0, y, 10, Ids.WATER)
    _edit_voxel(west, 15, y, 7, Ids.LANTERN)
    _refresh(west)
    _refresh(east)
    return y


func _snapshot(generator, key: Vector2i, saved: PackedByteArray) -> RefCounted:
    var chunk := Chunk.new(key.x, key.y)
    chunk.allocate()
    chunk.blocks = saved
    generator.fill_biomes(chunk)
    _refresh(chunk)
    return chunk


func _mesh(chunks: Dictionary, key: Vector2i, surface: bool) -> Array:
    var job := MeshJob.new()
    job.key = key
    job.mask = (1 << Chunk.SECTIONS) - 1
    job.section_order = [4, 3, 5, 2, 6, 1, 7, 0]
    job.surface_only = surface
    job.use_ao = not surface
    job.results = ResultQueue.new()
    var center = chunks[key]
    job.ymax = center.ymax
    job.biomes = center.biomes
    for offset: Vector2i in NEIGHBORS:
        var neighbor = chunks[key + offset]
        job.blocks_n.append(neighbor.blocks)
        job.hard_n.append(neighbor.top_hard)
        job.soft_n.append(neighbor.top_soft)
    if not surface:
        # Mesma ordem e limites usados por VoxelWorld._collect_torches.
        var ox := key.x * 16
        var oz := key.y * 16
        for dz in range(-1, 2):
            for dx in range(-1, 2):
                for p: Vector3i in chunks[key + Vector2i(dx, dz)].torches:
                    if p.x >= ox - 10 and p.x <= ox + 25 and p.z >= oz - 10 and p.z <= oz + 25:
                        job.torches.append(p.x)
                        job.torches.append(p.y)
                        job.torches.append(p.z)
    job.run()
    var results: Array = job.results.take_all()
    return results[0].sections if job.finished and results.size() == 1 else []


func _mesh_difference(before: Array, after: Array) -> String:
    if before.size() != Chunk.SECTIONS or after.size() != before.size():
        return "contagem de seções"
    for i in before.size():
        var a: Dictionary = before[i]
        var b: Dictionary = after[i]
        if a.sy != b.sy:
            return "ordem de seções"
        for layer in ["o", "t"]:
            if (a[layer] == null) != (b[layer] == null):
                return "seção %d, camada %s" % [a.sy, layer]
            if a[layer] == null:
                continue
            if a[layer].size() != CHANNELS.size() or b[layer].size() != CHANNELS.size():
                return "dados da camada %s" % layer
            for c in CHANNELS.size():
                if a[layer][c] != b[layer][c]:
                    return "seção %d, camada %s: %s" % [a.sy, layer, CHANNELS[c]]
    return ""


func _index_count(mesh: Array, layer: String) -> int:
    var count := 0
    for section: Dictionary in mesh:
        if section[layer] != null:
            count += section[layer][3].size()
    return count


func _compare_mesh(expected: Array, actual: Array, label: String) -> void:
    var difference := _mesh_difference(expected, actual)
    _check(difference.is_empty(), label if difference.is_empty() else "%s: %s" % [label, difference])


func _cleanup(dir: String, chunks: Dictionary) -> void:
    for key: Vector2i in chunks:
        var path := Storage.chunk_path(dir, key.x, key.y)
        for name in [path, path + ".tmp"]:
            if FileAccess.file_exists(name):
                DirAccess.remove_absolute(name)
    if DirAccess.dir_exists_absolute(dir + "/chunks"):
        DirAccess.remove_absolute(dir + "/chunks")
    if DirAccess.dir_exists_absolute(dir):
        DirAccess.remove_absolute(dir)


func _run() -> void:
    if OS.get_environment("XDG_DATA_HOME").is_empty():
        _check(false, "execute com XDG_DATA_HOME descartável")
        quit(1)
        return
    var prefix := "user://cbt2_mesh_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
    var dir1 := prefix + "_v1"
    var dir2 := prefix + "_v2"
    var generator := Terrain.new(SEED, 1.0, false, 2)
    var original := {}
    var legacy := {}
    var newer := {}
    var mixed := {}
    for x in range(WEST.x - 1, EAST.x + 2):
        for z in range(WEST.y - 1, WEST.y + 2):
            var key := Vector2i(x, z)
            var chunk := Chunk.new(x, z)
            generator.generate_chunk(chunk)
            _refresh(chunk)
            original[key] = chunk
    var edit_y := _add_border_edits(original[WEST], original[EAST])
    _check(edit_y > 0 and not original[WEST].torches.is_empty(), "costura negativa usa voxels, alturas e luz da fixture")
    for key: Vector2i in original:
        var source = original[key]
        var wrote1 := Storage.write_chunk(dir1, key.x, key.y, source.blocks)
        var wrote2 := Storage.write_chunk(dir2, key.x, key.y, source.blocks, 2)
        var raw1 := FileAccess.get_file_as_bytes(Storage.chunk_path(dir1, key.x, key.y))
        var raw2 := FileAccess.get_file_as_bytes(Storage.chunk_path(dir2, key.x, key.y))
        var v1 := Storage.read_checked(dir1, key.x, key.y)
        var v2 := Storage.read_checked(dir2, key.x, key.y, true)
        var prefer2 := (key.x & 1) == 0
        var both := Storage.read_checked(dir2 if prefer2 else dir1, key.x, key.y, true)
        var equal: bool = wrote1 and wrote2 and raw1.size() >= 4 and raw2.size() >= 4             and raw1.decode_u32(0) == Storage.MAGIC and raw2.decode_u32(0) == Codec.MAGIC             and v1.error == OK and v2.error == OK and both.error == OK             and v1.blocks == source.blocks and v2.blocks == source.blocks and both.blocks == source.blocks
        _check(equal, "%s: cabeçalhos reais CBT1/CBT2 e bytes exatos, inclusive no leitor misto" % str(key))
        if not equal:
            continue
        legacy[key] = _snapshot(generator, key, v1.blocks)
        newer[key] = _snapshot(generator, key, v2.blocks)
        mixed[key] = _snapshot(generator, key, both.blocks)

    if legacy.size() == original.size() and edit_y > 0:
        for center: Vector2i in [WEST, EAST]:
            for surface: bool in [false, true]:
                var mode := "superfície" if surface else "perto com AO"
                var label := "%s / %s" % [str(center), mode]
                var baseline := _mesh(original, center, surface)
                _check(_index_count(baseline, "o") > 0 and _index_count(baseline, "t") > 0,
                    "%s: malha opaca e transparente não vazias" % label)
                _compare_mesh(baseline, _mesh(legacy, center, surface), "%s: original x CBT1" % label)
                _compare_mesh(baseline, _mesh(newer, center, surface), "%s: original x CBT2" % label)
                _compare_mesh(baseline, _mesh(mixed, center, surface), "%s: original x vizinhos CBT1/CBT2 misturados" % label)

            # Controle: retirar apenas o bloco do outro lado deve revelar
            # a face da costura no chunk central. Nenhum disco é alterado.
            var altered := original.duplicate()
            var other := EAST if center == WEST else WEST
            var neighbor = original[other]
            var cut := _snapshot(generator, other, neighbor.blocks.duplicate())
            _edit_voxel(cut, 0 if other == EAST else 15, edit_y, 8, Ids.AIR)
            _refresh(cut)
            altered[other] = cut
            var old_o := _index_count(_mesh(original, center, false), "o")
            var new_o := _index_count(_mesh(altered, center, false), "o")
            _check(new_o > old_o, "%s: controle comprova efeito do vizinho na face de borda" % str(center))
    _cleanup(dir1, original)
    _cleanup(dir2, original)
    print("CBT2 malha: %d verificações, %d falhas" % [checked, failures])
    # Libera a voz inicial do autoload antes de encerrar o teste headless.
    var sfx := root.get_node_or_null("Sfx")
    if sfx != null:
        sfx.stop_playback()
    await create_timer(0.20, true).timeout
    quit(int(failures != 0))
