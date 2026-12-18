extends SceneTree
## Comparação determinística dos índices atualizados por edição com o cálculo completo.
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Ids = preload("res://scripts/core/ids.gd")
const CASES := 12000
const MATERIALS := [Ids.AIR, Ids.BEDROCK, Ids.STONE, Ids.DIRT, Ids.GRASS, Ids.LEAVES,
    Ids.WATER, Ids.FLOW_FALLING, Ids.FLOW_FIRST, Ids.SAND, Ids.GRAVEL, Ids.SLAB, Ids.TORCH]


func _initialize() -> void:
    _run.call_deferred()


func _run() -> void:
    var rng := RandomNumberGenerator.new()
    rng.seed = 1557406479
    var old := Chunk.new(0, 0)
    var new := Chunk.new(0, 0)
    old.allocate()
    new.allocate()
    for column in range(256):
        var top := rng.randi_range(30, 84)
        for y in range(top + 1):
            old.blocks[column + (y << 8)] = Ids.STONE
        old.blocks[column + ((top + 2) << 8)] = Ids.WATER
        old.blocks[column + ((top + 4) << 8)] = Ids.LEAVES
    new.blocks = old.blocks.duplicate()
    old.compute_heights()
    new.compute_heights()
    var old_us := 0
    var new_us := 0
    var worst_old := 0
    var worst_new := 0
    var batch_old := 0
    var batch_new := 0
    for n in range(CASES):
        var x := rng.randi_range(0, 15)
        var z := rng.randi_range(0, 15)
        var column := x + (z << 4)
        var y := 0
        match n % 4:
            0: y = maxi(0, old.top_hard[column] - 2)
            1: y = old.top_hard[column]
            2: y = old.top_occupied[column]
            3: y = rng.randi_range(0, 127)
        var idx := column + (y << 8)
        var prev: int = old.blocks[idx]
        var id: int = MATERIALS[rng.randi_range(0, MATERIALS.size() - 1)]
        old.blocks[idx] = id
        new.blocks[idx] = id
        var t := Time.get_ticks_usec()
        old.recompute_column(x, z)
        batch_old += Time.get_ticks_usec() - t
        t = Time.get_ticks_usec()
        new.update_edited_column(x, z, y, prev, id)
        batch_new += Time.get_ticks_usec() - t
        if (old.top_hard != new.top_hard or old.top_soft != new.top_soft
                or old.top_occupied != new.top_occupied or old.ymax != new.ymax):
            printerr("FAIL edição ", n, " pos ", Vector3i(x, y, z), " ", prev, "→", id)
            quit(1)
            return
        if n % 120 == 119:
            worst_old = maxi(worst_old, batch_old)
            worst_new = maxi(worst_new, batch_new)
            old_us += batch_old
            new_us += batch_new
            batch_old = 0
            batch_new = 0
    print("ALTURAS ", CASES, "/", CASES, " · referência ", old_us, "µs · após ", new_us,
        "µs · maior lote de 120: ", worst_old, "→", worst_new, "µs")
    quit(0)
