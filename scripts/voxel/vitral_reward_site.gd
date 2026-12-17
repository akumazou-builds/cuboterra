extends RefCounted
## Oferece o Selo do Prisma no salão conhecido, mesmo que o piso do duelo
## tenha perdido sua área plana. Mantém o ponto do pedestal leste prioritário.
const Arena = preload("res://scripts/voxel/vitral_arena_plan.gd")
const Site = preload("res://scripts/voxel/cave_reward_site.gd")
const EAST_FOCUS: Vector2i = Arena.OFFSETS[1] + Vector2i(Arena.RADIUS, -2)
const OFFSETS := [
    EAST_FOCUS, EAST_FOCUS + Vector2i.DOWN, EAST_FOCUS + Vector2i.UP,
    EAST_FOCUS + Vector2i.LEFT, EAST_FOCUS + Vector2i.RIGHT,
    EAST_FOCUS + Vector2i(-1, 1), EAST_FOCUS + Vector2i(-1, -1),
    Vector2i(6, -2), Vector2i(4, -2), Vector2i(2, -2),
]
const APPROACHES := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT]


## block_at(x,y,z) e is_active(x,z) consultam voxels já prontos.
## Devolve {cell, approach, watch} ou só {watch} sem patamar seguro.
static func resolve(plan: Dictionary, block_at: Callable, is_active: Callable) -> Dictionary:
    return Site.resolve(plan, block_at, is_active, OFFSETS, APPROACHES, 12, Arena.MAX_FLOOR_DROP)
