extends RefCounted
## A recompensa continua acessível mesmo sem uma arena de duelo intacta.
const Arena = preload("res://scripts/voxel/dona_brota_arena.gd")
const Site = preload("res://scripts/voxel/cave_reward_site.gd")

const OFFSETS := [
    Arena.PEDESTAL_OFFSET, Arena.PEDESTAL_OFFSET + Vector2i.RIGHT,
    Arena.PEDESTAL_OFFSET + Vector2i.LEFT, Arena.PEDESTAL_OFFSET + Vector2i.UP,
    Vector2i(1, 3), Vector2i(-1, 3), Vector2i(1, 2), Vector2i(1, 0),
    Vector2i(2, -2), Vector2i(3, -3), Arena.START_OFFSET,
]
# Para o jogador já estar no caminho da chegada, tente primeiro o lado norte.
const APPROACHES := [Vector2i.UP, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN]


## Devolve {cell, approach, watch} ou só {watch} se o piso não estiver disponível.
static func resolve(plan: Dictionary, block_at: Callable, is_active: Callable) -> Dictionary:
    return Site.resolve(plan, block_at, is_active, OFFSETS, APPROACHES, 7, Arena.MAX_FLOOR_DROP)
