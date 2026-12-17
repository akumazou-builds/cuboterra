extends RefCounted
## A Brasa usa somente o patamar seco da chegada. Alterar o piso da frente
## de calor não reseta uma vitória nem invalida o acesso à recompensa.
const Arena = preload("res://scripts/voxel/ardelume_arena_plan.gd")
const Site = preload("res://scripts/voxel/cave_reward_site.gd")

const WEST_ALTAR := Vector2i.LEFT * (Arena.PAD_OFFSET + Arena.PAD_RADIUS) + Vector2i.UP * 2
const OFFSETS := [WEST_ALTAR, WEST_ALTAR + Vector2i.DOWN, WEST_ALTAR + Vector2i.UP,
    WEST_ALTAR + Vector2i.RIGHT, WEST_ALTAR + Vector2i(1, 1),
    WEST_ALTAR + Vector2i.DOWN * 2, WEST_ALTAR + Vector2i.DOWN * 4]
const APPROACHES := [Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN, Vector2i.RIGHT]


## Retorna {cell, approach, watch} ou apenas {watch} quando a faixa seca
## da chegada não tem piso seguro. Não chama o planejador do duelo.
static func resolve(furnace_plan: Dictionary, block_at: Callable, is_active: Callable) -> Dictionary:
    return Site.resolve(furnace_plan, block_at, is_active, OFFSETS, APPROACHES, 11, Arena.FLOOR_DROP)
