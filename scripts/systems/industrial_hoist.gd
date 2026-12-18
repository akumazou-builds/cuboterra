extends RefCounted
## Guincho industrial de curso fixo de três blocos. Move uma carga
## existente, nunca gera peças ou grava um braço nos chunks.

const Ids = preload("res://scripts/core/ids.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const SIZE := 3
const _DIRECTIONS := [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]
const _CARGO := [
    Ids.GRASS, Ids.DIRT, Ids.STONE, Ids.SNOW, Ids.SANDSTONE, Ids.LOG_OAK,
    Ids.LOG_PINE, Ids.CHERRY_LOG, Ids.BIRCH, Ids.WALNUT, Ids.PLANKS,
    Ids.POLISHED_STONE, Ids.BRICKS, Ids.GLASS, Ids.WOOD_BLOCK, Ids.MYCELIUM,
    Ids.CONCRETE, Ids.PLASTER, Ids.BEIGE_PLASTER, Ids.TIMBER, Ids.COBBLE,
    Ids.ROOF_TILE, Ids.THATCH, Ids.HAY,
]


## Âncora central a seis blocos acima da base da abertura. 'dir' é o
## sentido da passagem; a largura do painel é perpendicular.
## blocked(Vector3i) -> bool deve ser uma consulta sem efeitos colaterais.
static func apply(world: Node3D, anchor: Vector3i, dir: Vector3i, open: bool,
        blocked: Callable, dry_run := false) -> bool:
    if not is_instance_valid(world) or not blocked.is_valid() or dir not in _DIRECTIONS \
            or anchor.y <= SIZE * 2 or anchor.y >= Chunk.HEIGHT:
        return false
    if world.get("_lan_overlay_enabled") == true or not _active(world, anchor) \
            or not Ids.is_energy_module(_read(world, anchor)):
        return false
    var width := Vector3i(-dir.z, 0, dir.x)
    var base := anchor - Vector3i.UP * (SIZE * 2)
    var source_offset := 0 if open else SIZE
    var target_offset := SIZE if open else 0
    var sources: Array[Vector3i] = []
    var targets: Array[Vector3i] = []
    var cargo := PackedInt32Array()
    for y in range(SIZE - 1, -1, -1):
        for x in range(-1, 2):
            var low := base + width * x + Vector3i.UP * y
            var source := low + Vector3i.UP * source_offset
            var target := low + Vector3i.UP * target_offset
            if not _available(world, source, anchor, blocked) \
                    or not _available(world, target, anchor, blocked) or _read(world, target) != Ids.AIR:
                return false
            if not open and (blocked.call(low + dir) or blocked.call(low - dir)):
                return false
            var id := _read(world, source)
            if not _can_carry(id):
                return false
            sources.append(source)
            targets.append(target)
            cargo.append(id)

    # Verifique os bytes novamente após as consultas de ocupação, antes de
    # validar um dry-run ou efetuar a primeira edição.
    for i in range(sources.size()):
        if _read(world, sources[i]) != cargo[i] or _read(world, targets[i]) != Ids.AIR:
            return false
    return true if dry_run else _move(world, sources, targets, cargo)


static func _can_carry(id: int) -> bool:
    var colored := id >= Ids.COLOR_WOOL and id < Ids.COLOR_STONE + 10
    var boards := id >= Ids.BOARDS and id < Ids.BOARDS + 4
    if id not in _CARGO and not colored and not boards:
        return false
    var shape := Blocks.shape_of(id)
    return not Chunk.falls(id) and (shape == Blocks.SHAPE_CUBE or shape == Blocks.SHAPE_GLASS) \
        and Blocks.is_breakable(id) and Blocks.interaction_of(id) == Blocks.ACT_NONE \
        and float(Blocks.DEFS[id]["hard"]) <= 2.0


static func _available(world: Node3D, cell: Vector3i, anchor: Vector3i, blocked: Callable) -> bool:
    if not _active(world, cell) or blocked.call(cell):
        return false
    var reserved: Variant = world.get("mine_barriers")
    if reserved is Dictionary and reserved.has(cell):
        return false
    var top := cell + Vector3i.UP
    if top == anchor:
        return true
    var above := _read(world, top)
    if above == Ids.AIR:
        return true
    if above < 0 or Ids.is_energy_module(above) or Blocks.interaction_of(above) != Blocks.ACT_NONE:
        return false
    var shape := Blocks.shape_of(above)
    return shape != Blocks.SHAPE_CROSS and shape != Blocks.SHAPE_DETAIL and shape != Blocks.SHAPE_LAYER


static func _move(world: Node3D, sources: Array[Vector3i], targets: Array[Vector3i], cargo: PackedInt32Array) -> bool:
    var done: Array[Vector3i] = []
    var before := PackedInt32Array()
    var after := PackedInt32Array()
    # Tire primeiro a carga de cima para baixo, coloque de baixo para cima.
    # Sinais síncronos nunca observam duas cópias da mesma peça movimentada.
    for i in range(sources.size()):
        if not _write_expected(world, sources[i], cargo[i], Ids.AIR):
            _undo(world, done, before, after)
            return false
        done.append(sources[i])
        before.append(cargo[i])
        after.append(Ids.AIR)
    for i in range(targets.size() - 1, -1, -1):
        if not _write_expected(world, targets[i], Ids.AIR, cargo[i]):
            _undo(world, done, before, after)
            return false
        done.append(targets[i])
        before.append(Ids.AIR)
        after.append(cargo[i])
    return true


static func _undo(world: Node3D, done: Array[Vector3i], before: PackedInt32Array, after: PackedInt32Array) -> void:
    for i in range(done.size() - 1, -1, -1):
        var p := done[i]
        if _read(world, p) == after[i] and not world.set_block(p.x, p.y, p.z, before[i]):
            push_error("Guincho: não foi possível desfazer a edição em %s." % str(p))


static func _active(world: Node3D, p: Vector3i) -> bool:
    return p.y > 0 and p.y < Chunk.HEIGHT and world.is_simulation_active(p.x, p.z)


static func _read(world: Node3D, p: Vector3i) -> int:
    return world.get_block(p.x, p.y, p.z)


static func _write_expected(world: Node3D, p: Vector3i, previous: int, next: int) -> bool:
    return _active(world, p) and _read(world, p) == previous and world.set_block(p.x, p.y, p.z, next)
