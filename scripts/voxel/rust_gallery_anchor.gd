extends RefCounted
## Sonda uma parede pronta para uma mancha decorativa. Não altera o terreno.
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")

const MAX_STEPS := 4
const CARDINALS := [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]


## `candidate` é ar; `cardinal` aponta do ar para a parede. `block_at(x,y,z)`
## lê um voxel pronto; `allowed_cell(cell)` exclui dados ausentes, construção/
## edição e rotas protegidas. `cells` inclui cada dependência lida e a frente
## do visual é `cell - support`. A mancha fica dentro de uma face do voxel,
## avança no máximo 1/16 de bloco e não tem colisão nem altera minério.
static func find(candidate: Vector3i, cardinal: Vector3i,
        block_at: Callable, allowed_cell: Callable) -> Dictionary:
    if not block_at.is_valid() or not allowed_cell.is_valid() or cardinal not in CARDINALS:
        return {}
    if candidate.y <= 0 or candidate.y >= Chunk.HEIGHT - 1:
        return {}

    var cells: Array[Vector3i] = []
    for step in range(MAX_STEPS + 1):
        var probe := candidate + cardinal * step
        if not allowed_cell.call(probe):
            return {}
        var block: int = block_at.call(probe.x, probe.y, probe.z)
        cells.append(probe)
        if block == Ids.AIR:
            continue
        # A primeira obstrução encerra a busca: jamais passa por água,
        # construção ou outro minério para marcar uma face oculta.
        if step == 0 or (block != Ids.STONE and block != Ids.IRON_ORE):
            return {}
        var face := probe - cardinal
        var tangent := Vector3i(-cardinal.z, 0, cardinal.x)
        for edge: Vector3i in [face + Vector3i.UP, face + Vector3i.DOWN, face + tangent, face - tangent]:
            if not allowed_cell.call(edge):
                return {}
            var adjacent: int = block_at.call(edge.x, edge.y, edge.z)
            if adjacent < 0 or Ids.is_water(adjacent):
                return {}
            cells.append(edge)
        return {"cell": face, "support": probe, "cells": cells}
    return {}
