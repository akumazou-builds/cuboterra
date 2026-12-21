extends RefCounted
## Job de worker: monta os arrays de malha das seções sujas de um chunk (apenas dados).

const Mesher = preload("res://scripts/voxel/chunk_mesher.gd")

var key: Vector2i = Vector2i.ZERO
var mask: int = 0
var section_order: Array[int] = []
var chunk_id: int = 0
var surface_only: bool = false
## Cópias (snapshots) [centro, -X, +X, -Z, +Z]
var blocks_n: Array = []
var hard_n: Array = []
var soft_n: Array = []
var biomes: PackedByteArray = PackedByteArray()
var biome_revision := 0
var torches: PackedInt32Array = PackedInt32Array()
var ymax: int = 0
var use_ao: bool = true
var occluder_tiles := PackedByteArray()
var transparent_leaves := false
var results: RefCounted = null
var finished: bool = false


func run() -> void:
    if results.cancelled:
        return
    var hard: PackedByteArray = Mesher.build_padded_heights(hard_n[0], hard_n[1], hard_n[2], hard_n[3], hard_n[4])
    var soft: PackedByteArray = Mesher.build_padded_heights(soft_n[0], soft_n[1], soft_n[2], soft_n[3], soft_n[4])
    # Só copiar seções solicitadas e uma camada vizinha para luz, água e oclusão.
    var first := 128
    var last := -1
    for sy in range(8):
        if mask & (1 << sy):
            first = mini(first, sy * 16)
            last = sy * 16 + 15
    var floor_by_column := PackedByteArray()
    if surface_only:
        floor_by_column = Mesher._surface_floor(hard)
        var lowest := 127
        for y in floor_by_column:
            lowest = mini(lowest, y)
        first = maxi(first, lowest)
    var pad := Mesher.build_padded(blocks_n[0], blocks_n[1], blocks_n[2], blocks_n[3], blocks_n[4],
        maxi(0,first-1), mini(127,mini(last,ymax)+1))
    var mesher = Mesher.new()
    mesher.occluder_tiles = occluder_tiles
    mesher.transparent_leaves = transparent_leaves
    var sections: Array = mesher.mesh_chunk(pad, hard, soft, biomes, torches, key.x * 16, key.y * 16, mask, ymax, use_ao, surface_only, section_order, floor_by_column)
    results.push({"type": 1, "key": key, "chunk_id": chunk_id, "biome_revision": biome_revision, "surface_only": surface_only, "mask": mask, "sections": sections})
    finished = true
