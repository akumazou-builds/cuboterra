extends SceneTree
## Deterministic CPU microbenchmark for mine events; no rendering, saves or Windows measurements.
const Encounter = preload("res://scripts/systems/mine_encounter.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const SEED := 1557406479
const REGION := Vector2i(-2, 2)
const ITERATIONS := 41
var mesh_nodes := 0
var label_nodes := 0

func _count_visuals(node: Node) -> void:
    mesh_nodes += int(node is MultiMeshInstance3D)
    label_nodes += int(node is Label3D)

class World extends Node3D:
    signal simulation_activated(cell: Vector2i)
    signal simulation_deactivated(cell: Vector2i)
    var seed_value := SEED
    var active := {}
    var voxels := {}
    var barriers := {}
    var writes := 0
    var reads := 0

    func emit_chunk(cell: Vector2i, state: bool) -> void:
        if state:
            active[cell] = true
            simulation_activated.emit(cell)
        else:
            active.erase(cell)
            simulation_deactivated.emit(cell)

    func is_simulation_active(x: int, z: int) -> bool:
        return active.has(Vector2i(x >> 4, z >> 4))

    func get_block(x: int, y: int, z: int) -> int:
        reads += 1
        var p := Vector2i(x >> 4, z >> 4)
        return voxels[p][(x & 15) + ((z & 15) << 4) + (y << 8)]

    func set_mine_barrier(cell: Vector3i, enabled: bool) -> void:
        writes += 1
        if enabled:
            barriers[cell] = true
        else:
            barriers.erase(cell)

class Player extends Node3D:
    signal moved_cell(position: Vector3)
    signal teleported(position: Vector3)

class Stats extends Node:
    signal died

class FakeGame extends Node3D:
    var started := false
    var world := World.new()
    var player := Player.new()
    var stats := Stats.new()
    var meta := {}
    var hud := self
    var saves := 0

    func add_message(_message: String) -> void:
        pass

    func save_game() -> bool:
        saves += 1
        return true

func _initialize() -> void:
    run.call_deferred()

func _chunk_of(cell: Vector3i) -> Vector2i:
    return Vector2i(cell.x >> 4, cell.z >> 4)

func run() -> void:
    root.get_node("Sfx").stop_playback()
    node_added.connect(_count_visuals)
    var game := FakeGame.new()
    root.add_child(game)
    game.add_child(game.world)
    game.add_child(game.player)
    game.add_child(game.stats)
    var encounter := Encounter.new()
    game.add_child(encounter)
    encounter.setup(game)
    var layout := Mine.encounter_layout(SEED, REGION)
    var known := {}
    for kind in ["key", "treasure", "arena"]:
        known[_chunk_of(layout[kind])] = true
    for kind in ["gate", "seal", "shortcut"]:
        for cell: Vector3i in layout[kind]:
            known[_chunk_of(cell)] = true
    var chunks: Array[Vector2i] = []
    for i in 64:
        var p := REGION * 8 + Vector2i(i % 8, i >> 3)
        chunks.append(p)
    var generator := Terrain.new(SEED, 1.0, false, 1)
    for p: Vector2i in known:
        var c := Chunk.new(p.x, p.y)
        generator.generate_chunk(c)
        game.world.voxels[p] = c.blocks
    var elapsed: Array[int] = []
    var stream_reads := 0
    var stream_writes := 0
    var key_reads := 0
    var key_writes := 0
    var key_us: Array[int] = []
    var stream_visuals := Vector2i.ZERO
    var key_visuals := Vector2i.ZERO
    for i in ITERATIONS:
        game.meta.clear()
        var before_reads := game.world.reads
        var before_writes := game.world.writes
        var before_visuals := Vector2i(mesh_nodes, label_nodes)
        var t := Time.get_ticks_usec()
        for p in chunks:
            game.world.emit_chunk(p, true)
        elapsed.append(Time.get_ticks_usec() - t)
        stream_visuals = Vector2i(mesh_nodes, label_nodes) - before_visuals
        stream_reads = game.world.reads - before_reads
        stream_writes = game.world.writes - before_writes
        var locked := game.world.barriers.size()
        var gate_cells: Array = layout.gate
        var actual_gate := 0
        for cell in gate_cells:
            actual_gate += int(game.world.barriers.has(cell))
        before_reads = game.world.reads
        before_writes = game.world.writes
        before_visuals = Vector2i(mesh_nodes, label_nodes)
        t = Time.get_ticks_usec()
        var key_used := encounter.use_marker(layout.key - Vector3i.UP)
        key_us.append(Time.get_ticks_usec() - t)
        key_visuals = Vector2i(mesh_nodes, label_nodes) - before_visuals
        key_reads = game.world.reads - before_reads
        key_writes = game.world.writes - before_writes
        if not key_used or actual_gate <= 0 or game.world.barriers.size() != locked - actual_gate or encounter.use_marker(layout.key - Vector3i.UP):
            push_error("chave ou colisão resultante divergiu")
            quit(1)
            return
        # A chunk can leave/rejoin while its region remains active. Its own
        # barriers must be restored without reviving the open gate or key.
        var open_barriers := game.world.barriers.duplicate()
        var streamed := _chunk_of(layout.seal[0])
        game.world.emit_chunk(streamed, false)
        var remaining := open_barriers.duplicate()
        for cell in open_barriers:
            if _chunk_of(cell) == streamed:
                remaining.erase(cell)
        if game.world.barriers != remaining:
            push_error("descarga parcial afetou colisão fora do chunk")
            quit(1)
            return
        game.world.emit_chunk(streamed, true)
        if game.world.barriers != open_barriers or encounter.use_marker(layout.key - Vector3i.UP):
            push_error("recarregar chunk alterou estado da chave ou da colisão")
            quit(1)
            return
        for p in chunks:
            game.world.emit_chunk(p, false)
        if not game.world.barriers.is_empty() or not encounter.marks.is_empty():
            push_error("descarga total deixou barreiras ou marcadores")
            quit(1)
            return
        await process_frame
    elapsed.sort()
    key_us.sort()
    print("MINE_STREAM seed=%d region=%s runs=%d chunks=64 relevant=%d median_us=%d p95_us=%d block_reads=%d barrier_writes=%d multimesh_creations=%d label_creations=%d" % [
        SEED, REGION, ITERATIONS, known.size(), elapsed[ITERATIONS >> 1], elapsed[ceili(ITERATIONS * 0.95) - 1], stream_reads, stream_writes, stream_visuals.x, stream_visuals.y])
    print("MINE_KEY runs=%d median_us=%d p95_us=%d block_reads=%d barrier_writes=%d multimesh_creations=%d label_creations=%d saves=%d" % [
        ITERATIONS, key_us[ITERATIONS >> 1], key_us[ceili(ITERATIONS * 0.95) - 1], key_reads, key_writes, key_visuals.x, key_visuals.y, game.saves])
    game.queue_free()
    await process_frame
    quit()
