extends SceneTree
## Custo de CPU em série, em microssegundos. Não mede FPS, renderização ou HD.
const Gen = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Network = preload("res://scripts/voxel/cave_network.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")


func _initialize() -> void:
    for s in [1557406479, 121126, 1]:
        var region := Vector2i.ZERO
        for i in 128:
            region = Vector2i(-1 - i % 8, i >> 3)
            if Mine.has_mine(region.x, region.y, s):
                break
        var center := Network.center(region.x, region.y, s)
        var gens := [Gen.new(s), Gen.new(s, 1.0, false, 1)]
        var samples := [[], []]
        var air := [0, 0]
        for layer in 2:
            gens[layer].generate_chunk(Chunk.new())
        # Alterna qual gerador roda primeiro. Mesma área nos dois casos.
        for i in 64:
            for j in 2:
                var layer := (i + j) & 1
                var chunk := Chunk.new((center.x >> 4) + (i & 7) - 4, (center.z >> 4) + (i >> 3) - 4)
                var start := Time.get_ticks_usec()
                gens[layer].generate_chunk(chunk)
                chunk.compute_heights()
                chunk.scan_torches()
                chunk.build_simulation_index(false)
                samples[layer].append(Time.get_ticks_usec() - start)
                air[layer] += chunk.blocks.count(0)
        for layer in 2:
            samples[layer].sort()
            print("seed=%d layout=%d n=64 mediana_us=%d p95_us=%d ar=%d" % [
                s, layer, (samples[layer][31] + samples[layer][32]) >> 1, samples[layer][60], air[layer]])
    quit()
