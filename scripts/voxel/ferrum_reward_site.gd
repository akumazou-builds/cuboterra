extends RefCounted
## O selo precisa de um pedestal seco e sua aproximação, não do patamar
## inteiro do Ferrúm. Portanto alterações no duelo não apagam a coleta.
const Arena = preload("res://scripts/voxel/ferrum_arena_plan.gd")
const Site = preload("res://scripts/voxel/cave_reward_site.gd")

const EAST_ALTAR: Vector2i = Arena.OFFSETS[1] + Arena.PEDESTAL
const OFFSETS := [EAST_ALTAR, EAST_ALTAR + Vector2i.LEFT, EAST_ALTAR + Vector2i.RIGHT,
    EAST_ALTAR + Vector2i.UP, EAST_ALTAR + Vector2i.DOWN, EAST_ALTAR + Vector2i(-1, -1),
    Arena.PEDESTAL]
const APPROACHES := [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]


## Retorna {cell, approach, watch} ou apenas {watch} para retentar por evento.
## As posições são células aos pés; não há alteração de voxel ou luz.
static func resolve(ferruginosa_plan: Dictionary, block_at: Callable, is_active: Callable) -> Dictionary:
    return Site.resolve(ferruginosa_plan, block_at, is_active, OFFSETS, APPROACHES, 9, Arena.FLOOR_DROP)
