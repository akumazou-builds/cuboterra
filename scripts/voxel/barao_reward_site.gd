extends RefCounted
## O Selo da Maré precisa de margem seca, não de um lago ou duelo intacto.
const Lake = preload("res://scripts/voxel/silent_lake_plan.gd")
const Site = preload("res://scripts/voxel/cave_reward_site.gd")
const MAX_DROP := 0 # Preserva o nível da margem; a queda do apoio leva ao lado oeste.


## VoxelWorld.get_block e is_simulation_active entram por callback. Devolve
## {cell, approach, watch}, ou só {watch} até que o trecho fique seguro.
static func resolve(lake_plan: Dictionary, block_at: Callable, is_active: Callable) -> Dictionary:
    if not lake_plan.get("lake_center") is Vector3i or not lake_plan.get("_u") is Vector2i:
        return {}
    var center: Vector3i = lake_plan.lake_center
    var into_lake: Vector2i = lake_plan._u
    if int(lake_plan.get("water_y", -1)) != center.y - 1 or absi(into_lake.x) + absi(into_lake.y) != 1:
        return {}

    var outward := -into_lake
    var side := Vector2i(-into_lake.y, into_lake.x)
    var dock := outward * Lake.HALF.x
    # Mesmo altar leste do duelo; depois a outra margem da entrada, sem
    # passar pela coluna central com cascalho. Os demais recuos são curtos.
    var offsets := [dock + side, dock - side, dock + side * 2, dock - side * 2,
        dock + side * 3, dock - side * 3]
    # As posturas de coleta não apontam para dentro da bacia.
    var approaches := [side, -side, outward]
    var local := {"center": center, "radius": lake_plan.get("radius", 0)}
    return Site.resolve(local, block_at, is_active, offsets, approaches, 10, MAX_DROP)
