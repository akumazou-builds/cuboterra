extends RefCounted
## Confirma o chão previsto de uma fornalha mineral. Sem busca, simulação ou escrita.
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")

const NATURAL_SUPPORTS := [
    Ids.STONE, Ids.COAL_ORE, Ids.IRON_ORE, Ids.GOLD_ORE, Ids.DIAMOND_ORE,
    Ids.COPPER_ORE, Ids.DEBORITE_ORE, Ids.PLATINUM_ORE,
]


## O plano dá o primeiro ar e o apoio diretamente abaixo, sempre no mesmo chunk.
## `allowed_cell` rejeita voxels ausentes, editados ou reservados antes de ler
## `block_at(x, y, z)`. `cells` lista todas as dependências do visual.
static func find(site: Dictionary, block_at: Callable, allowed_cell: Callable) -> Dictionary:
    if not block_at.is_valid() or not allowed_cell.is_valid():
        return {}
    var candidate: Variant = site.get("cell")
    var planned_support: Variant = site.get("support")
    if not (candidate is Vector3i and planned_support is Vector3i):
        return {}
    var cell: Vector3i = candidate
    var support: Vector3i = planned_support
    if cell.y <= 0 or cell.y + 2 >= Chunk.HEIGHT or support != cell + Vector3i.DOWN:
        return {}
    var cells: Array[Vector3i] = [support, cell, cell + Vector3i.UP, cell + Vector3i.UP * 2]
    for dependency in cells:
        if not allowed_cell.call(dependency):
            return {}
    if block_at.call(support.x, support.y, support.z) not in NATURAL_SUPPORTS:
        return {}
    # Exige ar, não apenas transparência; isto rejeita todas as variantes de água.
    for air in range(1, cells.size()):
        var probe := cells[air]
        if block_at.call(probe.x, probe.y, probe.z) != Ids.AIR:
            return {}
    return {"cell": cell, "support": support, "cells": cells}
