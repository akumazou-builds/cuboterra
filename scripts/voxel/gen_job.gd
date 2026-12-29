extends RefCounted
## Job de worker: gera (ou carrega do disco) os dados de um chunk. Não toca na SceneTree.

const Gen = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Volume = preload("res://scripts/living/volume.gd")
var region_chunks := 0
var living := false

var key: Vector2i = Vector2i.ZERO
var chunk_id: int = 0
var seed_value: int = 0
var cave_layout := 0
var silent_lakes_layout := 0
var enchanter_layout := 0
var farm_water_layout := 0
var allow_cbt2 := false
var legacy_biomes := false
var biome_scale: float = 1.0
var world_dir: String = ""
var has_ram_chunk := false
var ram_blocks := PackedByteArray()
var results: RefCounted = null
var finished: bool = false


func run() -> void:
    if results.cancelled:
        return
    var gen = Gen.new(seed_value, biome_scale, legacy_biomes, cave_layout,
        silent_lakes_layout if not allow_cbt2 else 0, enchanter_layout if not allow_cbt2 else 0,
        farm_water_layout if not allow_cbt2 else 0)
    var chunk = Chunk.new(key.x, key.y)
    var loaded: bool = false
    if living:
        chunk.living = Volume.new()
        loaded = chunk.living.load_column(chunk,seed_value,world_dir,region_chunks)
    elif has_ram_chunk:
        if ram_blocks.size() != Chunk.VOLUME:
            results.push({"type": 0, "key": key, "chunk_id": chunk_id, "invalid_ram": true})
            finished = true
            return
        chunk.allocate()
        chunk.blocks = ram_blocks
        gen.fill_biomes(chunk)
        loaded = true
    elif world_dir != "":
        var record := Storage.read_checked(world_dir, key.x, key.y, allow_cbt2)
        chunk.storage_error = record.error
        var data: PackedByteArray = record.blocks
        if data.size() == Chunk.VOLUME:
            chunk.allocate()
            chunk.blocks = data
            gen.fill_biomes(chunk)
            loaded = true
    if not loaded and not living:
        gen.generate_chunk(chunk)
    chunk.compute_heights()
    chunk.scan_torches()
    if world_dir != "" and chunk.storage_error == OK:
        chunk.build_simulation_index(loaded)
    results.push({"type": 0, "key": key, "chunk_id": chunk_id, "chunk": chunk, "loaded": loaded})
    finished = true
