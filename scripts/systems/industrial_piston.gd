extends RefCounted
## Um pulso desloca um bloco de distância. O controlador mantém a pose e
## a alimentação; nenhum estado de cabeça do pistão é escrito em chunks.

const Ids = preload("res://scripts/core/ids.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")

const PUSH_LIMIT := 4
const MAX_HARDNESS := 2.0
const _DIRECTIONS := [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]
# Permitir explicitamente cubos que não carregam estado além do byte. Não
# incluir cimento em pó: set_block pode convertê-lo em concreto junto à água.
const _COMMON := [
    Ids.GRASS, Ids.DIRT, Ids.STONE, Ids.SAND, Ids.GRAVEL, Ids.SNOW, Ids.SANDSTONE,
    Ids.LOG_OAK, Ids.LOG_PINE, Ids.CHERRY_LOG, Ids.BIRCH, Ids.WALNUT, Ids.PLANKS,
    Ids.POLISHED_STONE, Ids.BRICKS, Ids.GLASS, Ids.WOOD_BLOCK, Ids.SAND_BLOCK,
    Ids.MYCELIUM, Ids.CONCRETE, Ids.PLASTER, Ids.BEIGE_PLASTER, Ids.TIMBER,
    Ids.COBBLE, Ids.ROOF_TILE, Ids.THATCH, Ids.HAY,
]


## actor_blocked(Vector3i) -> bool consulta ocupação local e não altera o mundo.
## Retorna se o pistão pode assumir a pose pedida, não se moveu um bloco.
## Extensão obstruída falha. Retração pode recolher sem trazer nada.
static func apply(world: Node3D, cell: Vector3i, dir: Vector3i, extend: bool,
        sticky: bool, actor_blocked: Callable, dry_run := false) -> bool:
    if not is_instance_valid(world) or not actor_blocked.is_valid() or dir not in _DIRECTIONS:
        return false
    if not _active(world, cell) or not Ids.is_energy_module(_read(world, cell)):
        return false
    if not extend and not sticky:
        return true
    var front := cell + dir
    if not extend:
        return true if dry_run else _pull(world, front, front + dir, actor_blocked)

    var cells: Array[Vector3i] = []
    var previous := PackedInt32Array()
    var next := PackedInt32Array()
    var trailing := Ids.AIR
    for distance in range(1, PUSH_LIMIT + 2):
        var pos := cell + dir * distance
        if not _active(world, pos) or actor_blocked.call(pos):
            return false
        if _restricted(world,pos):
            return false
        var id := _read(world, pos)
        if id == Ids.AIR and cells.is_empty():
            return true
        if id != Ids.AIR and (distance > PUSH_LIMIT or not _movable(id)):
            return false
        if _support_sensitive(world, pos):
            return false
        cells.append(pos)
        previous.append(id)
        next.append(trailing)
        trailing = id
        if id == Ids.AIR:
            return true if dry_run else _apply_plan(world, cells, previous, next)
    return false


static func _pull(world: Node3D, front: Vector3i, tip: Vector3i, actor_blocked: Callable) -> bool:
    if not _active(world, front) or not _active(world, tip) or _restricted(world, front) or _restricted(world, tip) \
            or _read(world, front) != Ids.AIR or actor_blocked.call(front) or actor_blocked.call(tip):
        return true
    var id := _read(world, tip)
    if not _movable(id) or _support_sensitive(world, front) or _support_sensitive(world, tip):
        return true
    var cells: Array[Vector3i] = [tip, front]
    return _apply_plan(world, cells, PackedInt32Array([id, Ids.AIR]), PackedInt32Array([Ids.AIR, id]))


static func _restricted(world: Node3D, cell: Vector3i) -> bool:
    # A malha de arena tem reserva local, não se deve cobrar uma extensão impossível.
    var barriers: Variant = world.get("mine_barriers")
    return barriers is Dictionary and barriers.has(cell)


static func _movable(id: int) -> bool:
    var colored := id >= Ids.COLOR_WOOL and id < Ids.COLOR_STONE + 10
    var boards := id >= Ids.BOARDS and id < Ids.BOARDS + 4
    if id not in _COMMON and not colored and not boards:
        return false
    if not Blocks.is_breakable(id) or Blocks.interaction_of(id) != Blocks.ACT_NONE:
        return false
    var shape := Blocks.shape_of(id)
    var hardness: float = Blocks.DEFS[id]["hard"]
    return (shape == Blocks.SHAPE_CUBE or shape == Blocks.SHAPE_GLASS) \
        and hardness >= 0.0 and hardness <= MAX_HARDNESS


static func _support_sensitive(world: Node3D, pos: Vector3i) -> bool:
    var above := _read(world, pos + Vector3i.UP)
    if above == Ids.AIR:
        return false
    if above < 0 or Ids.is_energy_module(above) or Blocks.interaction_of(above) != Blocks.ACT_NONE:
        return true
    var shape := Blocks.shape_of(above)
    # Em particular set_block remove capim alto sem suporte automaticamente.
    return shape == Blocks.SHAPE_CROSS or shape == Blocks.SHAPE_DETAIL or shape == Blocks.SHAPE_LAYER


static func _apply_plan(world: Node3D, cells: Array[Vector3i], before: PackedInt32Array, after: PackedInt32Array) -> bool:
    # Faça toda a validação antes da primeira escrita. Escreva de fora para
    # dentro e não repita set_block de um ID igual (o mundo o recusaria).
    for i in range(cells.size()):
        if not _active(world, cells[i]) or _read(world, cells[i]) != before[i]:
            return false
    var applied := PackedInt32Array()
    for i in range(cells.size() - 1, -1, -1):
        if before[i] == after[i]:
            continue
        if not _active(world, cells[i]) or _read(world, cells[i]) != before[i] \
                or not _write(world, cells[i], after[i]):
            # set_block retorna false sem alterar o bloco. A proteção é
            # defensiva para uma possível rejeição após sinais síncronos.
            for j in range(applied.size() - 1, -1, -1):
                var k := applied[j]
                if _read(world, cells[k]) == after[k] and not _write(world, cells[k], before[k]):
                    push_error("Pistão: não foi possível desfazer a edição em %s." % str(cells[k]))
            return false
        applied.append(i)
    return true


static func _active(world: Node3D, p: Vector3i) -> bool:
    return p.y > 0 and p.y < 128 and world.is_simulation_active(p.x, p.z)


static func _read(world: Node3D, p: Vector3i) -> int:
    return world.get_block(p.x, p.y, p.z)


static func _write(world: Node3D, p: Vector3i, id: int) -> bool:
    return world.set_block(p.x, p.y, p.z, id)
