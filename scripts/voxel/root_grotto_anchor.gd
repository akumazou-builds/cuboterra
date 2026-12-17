extends RefCounted
## Sonda conservadora de uma coluna pronta. Não escreve voxels nem mantém estado.
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")

const MAX_UP := 14
const MAX_DOWN := 16
const STANDING_HEIGHT := 1.8
const NATURAL_FLOORS := [
    Ids.STONE, Ids.DIRT, Ids.GRASS, Ids.SAND, Ids.GRAVEL, Ids.SANDSTONE,
    Ids.MYCELIUM, Ids.BEDROCK, Ids.COAL_ORE, Ids.IRON_ORE, Ids.GOLD_ORE,
    Ids.DIAMOND_ORE, Ids.COPPER_ORE, Ids.DEBORITE_ORE, Ids.PLATINUM_ORE,
]


## `block_at(x, y, z)` lê um voxel. `allowed_cell(cell)` exclui edições,
## construções e rotas conhecidas pelo chamador. Sem uma política explícita
## de células permitidas, não há âncora. O visual deve respeitar root_drop.
static func find(candidate: Vector3i, block_at: Callable, allowed_cell: Callable,
        min_headroom: float = 2.0, root_drop: float = 0.7) -> Dictionary:
    if not block_at.is_valid() or not allowed_cell.is_valid():
        return {}
    if candidate.y <= 0 or candidate.y >= Chunk.HEIGHT - 1:
        return {}
    if not is_finite(min_headroom) or not is_finite(root_drop) or min_headroom < STANDING_HEIGHT or root_drop <= 0.0:
        return {}
    if not allowed_cell.call(candidate) or block_at.call(candidate.x, candidate.y, candidate.z) != Ids.AIR:
        return {}

    var ceiling_y := -1
    for y in range(candidate.y + 1, mini(candidate.y + MAX_UP, Chunk.HEIGHT - 1) + 1):
        var id: int = block_at.call(candidate.x, y, candidate.z)
        if id == Ids.AIR:
            continue
        # O primeiro obstáculo encerra a sonda. Não atravessa água, um
        # veio ou uma construção para alcançar pedra do outro lado.
        if id != Ids.STONE:
            return {}
        ceiling_y = y
        break
    if ceiling_y < 0:
        return {}

    var floor_y := -1
    for y in range(candidate.y - 1, maxi(candidate.y - MAX_DOWN, 0) - 1, -1):
        var id: int = block_at.call(candidate.x, y, candidate.z)
        if id == Ids.AIR:
            continue
        if id not in NATURAL_FLOORS:
            return {}
        floor_y = y
        break
    if floor_y < 0:
        return {}

    var clearance := float(ceiling_y - floor_y - 1) - root_drop
    if clearance < min_headroom:
        return {}
    var cells: Array[Vector3i] = []
    for y in range(floor_y, ceiling_y + 1):
        var dependency := Vector3i(candidate.x, y, candidate.z)
        if dependency != candidate and not allowed_cell.call(dependency):
            return {}
        cells.append(dependency)
    var support := Vector3i(candidate.x, ceiling_y, candidate.z)
    return {
        "cell": support + Vector3i.DOWN,
        "support": support,
        "floor": cells[0],
        "cells": cells,
        "position": Vector3(support) + Vector3(0.5, 0.0, 0.5),
        "clearance": clearance,
    }
