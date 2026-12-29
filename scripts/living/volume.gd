extends RefCounted
## Colunas de 768 blocos. A fatia 0..127 continua indexada pelos sistemas
## de simulação, a malha pode acessar qualquer uma das 48 seções.
const Terrain = preload("res://scripts/living/terrain.gd")
const Store = preload("res://scripts/voxel/chunk_storage.gd")
const Ids = preload("res://scripts/core/ids.gd")
const LOW := -256
const HIGH := 511
const COUNT := 48
const ALL := (1 << COUNT)-1
const OFFSET := 65536
const MAGIC := 0x43563134
var blocks: PackedByteArray
var top: PackedInt32Array
var floor_y: PackedInt32Array
var highest := 0
var shared := false


func load_column(ch, seed_value: int, dir: String, region_chunks := 0) -> bool:
    var generator := Terrain.new(region_chunks)
    var loaded := false
    var path := Store.chunk_path(dir,ch.cx,ch.cz)
    if not dir.is_empty() and FileAccess.file_exists(path):
        var f := FileAccess.open(path,FileAccess.READ)
        if f and f.get_length()>4 and f.get_length()<=Terrain.VOLUME+1024 and f.get_32()==MAGIC:
            blocks = f.get_buffer(f.get_length()-4).decompress(Terrain.VOLUME,FileAccess.COMPRESSION_DEFLATE)
            loaded = blocks.size()==Terrain.VOLUME
        if not loaded:
            ch.storage_error = ERR_FILE_CORRUPT
    if loaded:
        floor_y = generator.saved_floors(ch.cx,ch.cz,seed_value)
        top.resize(256)
        for col in 256:
            var y := HIGH
            while y>LOW and not blocks[OFFSET+col+(y<<8)]:
                y -= 1
            top[col] = y
    else:
        var terrain := generator.generate(ch.cx,ch.cz,seed_value)
        floor_y = terrain.floor
        top = terrain.top
        blocks = terrain.blocks
    highest = max_column(top)
    ch.allocate()
    ch.blocks = blocks.slice(OFFSET,OFFSET+32768)
    if region_chunks>0:
        ch.biomes.fill(Terrain.region_at(ch.cx*16,ch.cz*16,seed_value,region_chunks))
        return loaded
    for col in 256:
        var id := blocks[OFFSET+col+(top[col]<<8)]
        ch.biomes[col] = Ids.BIOME_CHERRY if id == Ids.CHERRY_LEAVES else Ids.BIOME_MEADOW
    return loaded


func save(dir: String, x: int, z: int) -> bool:
    if dir.is_empty() or blocks.size() != Terrain.VOLUME:
        return false
    var path := Store.chunk_path(dir,x,z)
    if FileAccess.file_exists(path):
        var old := FileAccess.open(path,FileAccess.READ)
        if not old or old.get_32() != MAGIC:
            return false
        old.close()
    var data := PackedByteArray()
    data.resize(4)
    data.encode_u32(0,MAGIC)
    var compressed := blocks.compress(FileAccess.COMPRESSION_DEFLATE)
    if compressed.is_empty():
        return false
    data.append_array(compressed)
    return Store.atomic_write_bytes(path,data)


func put(col: int, y: int, id: int) -> void:
    # Os workers mantêm referências aos arrays. Copiar uma vez na
    # primeira edição após a publicação de cada snapshot.
    if shared:
        blocks = blocks.duplicate()
        top = top.duplicate()
        shared = false
    blocks[OFFSET+col+(y<<8)] = id
    var old := top[col]
    if id != 0:
        top[col] = maxi(old,y)
    elif y==old:
        while top[col]>LOW and blocks[OFFSET+col+(top[col]<<8)]==0:
            top[col] -= 1
    if old != top[col]:
        highest = max_column(top)


static func max_column(values: PackedInt32Array) -> int:
    var result := LOW
    for y in values:
        result = maxi(result,y)
    return result


static func order(eye: float, ceiling: int, surface: bool) -> Array[int]:
    var first := clampi((ceiling if surface else floori(eye)) - LOW,0,HIGH-LOW)>>4
    var result: Array[int] = [first]
    for d in range(1,maxi(first,COUNT-1-first)+1):
        if first+d < COUNT:
            result.append(first+d)
        if first-d >= 0:
            result.append(first-d)
    return result
