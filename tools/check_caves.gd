extends SceneTree
const Gen = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Network = preload("res://scripts/voxel/cave_network.gd")
# SHA-256 dos blocos e biomas em (-2,3), revisão 36a6faa, Godot 4.7.2.
const BASE := {
    1: "f1e7a4aff8acedca955d5bf86d2af17d8e6b1ea447136d3943c11522be94c0bd",
    121126: "7e562829ff44d4f90c80a1c12cba36ea56476381d5cf1be7c31354416d371e01",
    1557406479: "64552ee6ddee7cf9fd9af89e0d3ce8d6f64d4c8690b22c611ca06c8a962171d6",
}
var failures := 0


func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func fingerprint(chunk) -> String:
    var ctx := HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    ctx.update(chunk.blocks)
    ctx.update(chunk.biomes)
    return ctx.finish().hex_encode()


func _initialize() -> void:
    for s in BASE:
        var old := Gen.new(s)
        var gen := Gen.new(s, 1.0, false, 1)
        var first := Chunk.new(-2,3)
        old.generate_chunk(first)
        check(fingerprint(first) == BASE[s], "legado %d" % s)
        var points := [Network.center(-1,0,s), Network.center(0,0,s)]
        var samples := {}
        for c in points:
            var a := Chunk.new(c.x >> 4, c.z >> 4)
            var b := Chunk.new(a.cx, a.cz)
            old.generate_chunk(a)
            gen.generate_chunk(b)
            samples[c] = fingerprint(b)
            check(a.biomes == b.biomes and a.blocks.slice(0,1024) == b.blocks.slice(0,1024), "biomas e base %d %s" % [s,c])
            var same := true
            for i in range(256):
                var h := old.height_at(a.cx*16+(i&15), a.cz*16+(i>>4))
                for y in range(h,128):
                    if a.blocks[i+(y<<8)] != b.blocks[i+(y<<8)]:
                        same = false
            check(same, "superfície %d %s" % [s,c])
            check(b.blocks.count(0) > a.blocks.count(0), "salão escavado %d %s" % [s,c])
        points.reverse()
        var reverse := Gen.new(s, 1.0, false, 1)
        for c in points:
            var b := Chunk.new(c.x >> 4, c.z >> 4)
            reverse.generate_chunk(b)
            check(fingerprint(b) == samples[c], "ordem inversa %d %s" % [s,c])
    quit(int(failures > 0))
