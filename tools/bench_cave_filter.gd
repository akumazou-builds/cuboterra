extends SceneTree
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Access = preload("res://scripts/voxel/cave_access.gd")
const TESTS := [[1557406479, Vector2i(-2, 2)], [121126, Vector2i(-8, 2)], [1, Vector2i(-7, 3)]]

func _initialize() -> void:
    call_deferred("_run")


func _run() -> void:
    for t in TESTS:
        for scale: float in [1.0, 2.0]:
            var context := HashingContext.new()
            context.start(HashingContext.HASH_SHA256)
            var seed_value: int = t[0]
            var region: Vector2i = t[1]
            var coords: Array[Vector2i] = []
            for i in 64:
                coords.append(region * 8 + Vector2i(i % 8, i >> 3))
            var plan_times: Array[int] = []
            var gen_times: Array[int] = []
            var accepted_count := 0
            var begin := Time.get_ticks_usec()
            for iteration in 20:
                var terrain := Terrain.new(seed_value, scale, false, 2)
                for k in coords:
                    var start := Time.get_ticks_usec()
                    var plan := Access.plan(terrain, region, k * 16)
                    plan_times.append(Time.get_ticks_usec() - start)
                    if iteration == 0 and not plan.is_empty():
                        accepted_count += 1
                    if iteration > 5:
                        continue
                    var c := Chunk.new(k.x, k.y)
                    start = Time.get_ticks_usec()
                    terrain.generate_chunk(c)
                    gen_times.append(Time.get_ticks_usec() - start)
                    if iteration == 0:
                        context.update(c.blocks)
                        context.update(c.biomes)
            print("CAVE_PREFILTER seed=", seed_value," scale=",scale," region=",region,
                " elapsed_us=",Time.get_ticks_usec() - begin, " plan=", _summary(plan_times),
                " gen=", _summary(gen_times), " planner_nonempty=", accepted_count,
                " digest=",context.finish().hex_encode())
    quit()


func _summary(samples: Array[int]) -> Array:
    samples.sort()
    return [samples.size(), samples[samples.size() >> 1], samples[ceili(samples.size() * .95) - 1]]
