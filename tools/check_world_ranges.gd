extends SceneTree
## Vetores comuns ao Godot e ao worker Web. Inclui bordas negativas.
const Terrain = preload("res://scripts/living/terrain.gd")


func _initialize() -> void:
    var samples: Array = JSON.parse_string(FileAccess.get_file_as_string("res://web/tests/biomes.json"))
    var failed := 0
    for row in samples:
        var width := int(row[0])
        var x := int(row[1])
        var z := int(row[2])
        var seed_value := int(row[3])
        var terrain := Terrain.new(width)
        var data := terrain.generate(x,z,seed_value)
        var checksum := HashingContext.new()
        checksum.start(HashingContext.HASH_SHA256)
        checksum.update(data.blocks)
        for key in ["top","ground","floor"]:
            checksum.update(data[key].to_byte_array())
        var result := checksum.finish().hex_encode()
        if result!=row[5] or Terrain.region_at(x*16,z*16,seed_value,width)!=int(row[4]):
            printerr("FAIL ",row," got ",result)
            failed += 1
    for width in [32,64]:
        var half: int = width*8
        for axis in [Vector2i.RIGHT,Vector2i.DOWN]:
            for edge in [-half,half]:
                var a: Vector2i = axis*(edge-1)
                var b: Vector2i = axis*edge
                if Terrain.region_at(a.x,a.y,121126,width)==Terrain.region_at(b.x,b.y,121126,width):
                    failed += 1
    print("BIOMAS ",samples.size()," hashes e 8 bordas, falhas ",failed)
    quit(int(failed>0 or samples.size()<18))
