extends RefCounted
## Gerador procedural determinístico (mesma seed = mesmo terreno): relevo, biomas, rios, lagos,
## cavernas, minérios, árvores, vegetação e rochas. Pode rodar em threads de trabalho.

const Ids = preload("res://scripts/core/ids.gd")
const Villages = preload("res://scripts/voxel/villages.gd")

const CaveNetwork = preload("res://scripts/voxel/cave_network.gd")
const CaveAccess = preload("res://scripts/voxel/cave_access.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const SilentLake = preload("res://scripts/voxel/silent_lake_plan.gd")
const SEA_LEVEL := 40

var seed_value: int = 0
var n_cont: FastNoiseLite
var n_hill: FastNoiseLite
var n_detail: FastNoiseLite
var n_mount: FastNoiseLite
var n_ridge: FastNoiseLite
var n_temp: FastNoiseLite
var n_humid: FastNoiseLite
var n_river: FastNoiseLite
var n_lake: FastNoiseLite
var n_cave1: FastNoiseLite
var n_cave2: FastNoiseLite
var n_cave3: FastNoiseLite
var n_fungi: FastNoiseLite


var cave_layout := 0
var silent_lakes_layout := 0
var enchanter_layout := 0
var farm_water_layout := 0
var legacy_biomes := false
var biome_scale: float = 1.0
var n_cherry: FastNoiseLite
var regions: FastNoiseLite
const REGION_SIZE := 512
const REGIONS := [
    Ids.BIOME_PLAINS, Ids.BIOME_FOREST, Ids.BIOME_DENSE_FOREST, Ids.BIOME_DESERT,
    Ids.BIOME_MOUNTAINS, Ids.BIOME_SAVANNA, Ids.BIOME_FUNGI, Ids.BIOME_CHERRY,
    Ids.BIOME_MEADOW, Ids.BIOME_SWAMP, Ids.BIOME_AUTUMN, Ids.BIOME_LAVENDER,
    Ids.BIOME_PLAINS, Ids.BIOME_FOREST, Ids.BIOME_CHERRY, Ids.BIOME_MEADOW
]


func _init(p_seed: int = 0, scale: float = 1.0, legacy_layout: bool = false, caves: int = 0,
        lake_layout: int = 0, houses: int = 0, irrigation: int = 0) -> void:
    cave_layout = caves
    silent_lakes_layout = 1 if caves == 2 and lake_layout == 1 else 0
    enchanter_layout = 1 if houses == 1 and not legacy_layout else 0
    farm_water_layout = 1 if irrigation == 1 and not legacy_layout else 0
    legacy_biomes = legacy_layout
    biome_scale = clampf(scale,1.0,2.0)
    seed_value = p_seed & 0x7fffffff
    n_cont = _make_noise(1, 0.0022, 4)
    n_hill = _make_noise(2, 0.012, 3)
    n_detail = _make_noise(3, 0.045, 2)
    n_mount = _make_noise(4, 0.0035, 3)
    n_ridge = _make_noise(5, 0.008, 1)
    n_temp = _make_noise(6, 0.0028 / biome_scale, 2)
    n_humid = _make_noise(7, 0.0031 / biome_scale, 2)
    n_river = _make_noise(8, 0.0032, 1)
    n_lake = _make_noise(9, 0.004, 2)
    n_cave1 = _make_noise(10, 0.022, 1)
    n_cave2 = _make_noise(11, 0.022, 1)
    n_cave3 = _make_noise(12, 0.011, 2)
    n_fungi = _make_noise(13, 0.0039 / biome_scale, 2)
    n_cherry = _make_noise(14, 0.0043 / biome_scale, 2)
    if not legacy_biomes:
        # Uma célula por 32 ou 64 chunks em média. Não muda a altura do terreno.
        regions = _make_noise(15, 1.0 / (REGION_SIZE * biome_scale), 1)
        regions.noise_type = FastNoiseLite.TYPE_CELLULAR
        regions.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN_SQUARED
        regions.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
        regions.domain_warp_enabled = true
        regions.domain_warp_amplitude = 55.0 * biome_scale
        regions.domain_warp_frequency = 0.004 / biome_scale
        regions.domain_warp_fractal_octaves = 2


func _make_noise(offset: int, freq: float, octaves: int) -> FastNoiseLite:
    var n := FastNoiseLite.new()
    n.seed = (seed_value + offset * 7919) & 0x7fffffff
    n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
    n.frequency = freq
    if octaves > 1:
        n.fractal_type = FastNoiseLite.FRACTAL_FBM
        n.fractal_octaves = octaves
        n.fractal_gain = 0.5
        n.fractal_lacunarity = 2.0
    else:
        n.fractal_type = FastNoiseLite.FRACTAL_NONE
    return n


## Hash inteiro determinístico (>= 0) de duas coordenadas + sal.
func _hash3(a: int, b: int, salt: int) -> int:
    var h: int = (a * 374761393 + b * 668265263 + salt * 1274126177 + seed_value * 2246822519) & 0xffffffff
    h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff
    h = h ^ (h >> 16)
    return h & 0x7fffffff


## Retorna Vector2i(altura da superfície, bioma) da coluna (wx, wz).
func column(wx: int, wz: int) -> Vector2i:
    var x: float = float(wx)
    var z: float = float(wz)
    var c: float = n_cont.get_noise_2d(x, z)
    var hl: float = n_hill.get_noise_2d(x, z)
    var dt: float = n_detail.get_noise_2d(x, z)
    var m: float = n_mount.get_noise_2d(x, z)
    var mf: float = smoothstep(0.12, 0.45, m)
    var h: float = float(SEA_LEVEL) + 5.0 + c * 22.0 + hl * 6.0 + dt * 1.8
    if mf > 0.0:
        var rg: float = clampf(1.0 - absf(n_ridge.get_noise_2d(x, z)) * 1.6, 0.0, 1.0)
        h += mf * (14.0 + rg * rg * 52.0 + hl * 8.0)
    var lk: float = smoothstep(0.35, 0.6, n_lake.get_noise_2d(x, z))
    if lk > 0.0:
        h -= lk * (1.0 - mf) * 16.0
    var rv: float = absf(n_river.get_noise_2d(x, z))
    if rv < 0.045:
        var rf: float = (1.0 - smoothstep(0.0, 0.045, rv)) * (1.0 - mf)
        var bed: float = float(SEA_LEVEL) - 3.5
        if h > bed:
            h = lerpf(h, bed, rf * 0.9)
    var hi: int = clampi(roundi(h), 4, 122)
    if not legacy_biomes:
        var region := regions.get_noise_2d(x, z)
        var index := clampi(floori((region + 1.0) * 0.5 * REGIONS.size()), 0, REGIONS.size() - 1)
        return Vector2i(hi, REGIONS[index])
    var t: float = n_temp.get_noise_2d(x, z)
    var hu: float = n_humid.get_noise_2d(x, z)
    var biome: int = Ids.BIOME_PLAINS
    if mf > 0.55:
        biome = Ids.BIOME_MOUNTAINS
    elif t > 0.22:
        biome = Ids.BIOME_DESERT if hu < 0.02 else Ids.BIOME_SAVANNA
    elif hi > SEA_LEVEL + 2 and hu > 0.07 and n_fungi.get_noise_2d(x, z) > 0.30:
        biome = Ids.BIOME_FUNGI
    elif hi > SEA_LEVEL + 2 and t > -0.21 and n_cherry.get_noise_2d(x,z) > 0.33:
        biome = Ids.BIOME_CHERRY
    elif hu > 0.2:
        biome = Ids.BIOME_DENSE_FOREST
    elif hu > -0.02:
        biome = Ids.BIOME_FOREST
    return Vector2i(hi, biome)


func height_at(wx: int, wz: int) -> int:
    return column(wx, wz).x


## Procura um ponto de nascimento em terra firme perto da origem.
func find_spawn() -> Vector2i:
    for ring in range(0, 90):
        for i in range(-ring, ring + 1):
            var cands: Array = [Vector2i(i, -ring), Vector2i(i, ring), Vector2i(-ring, i), Vector2i(ring, i)]
            for p in cands:
                var wx: int = p.x * 6
                var wz: int = p.y * 6
                var col: Vector2i = column(wx, wz)
                if col.x >= SEA_LEVEL + 3 and col.x <= SEA_LEVEL + 30 and col.y != Ids.BIOME_MOUNTAINS:
                    return Vector2i(wx, wz)
    return Vector2i(0, 0)


func fill_biomes(chunk) -> void:
    var x0: int = chunk.cx * 16
    var z0: int = chunk.cz * 16
    var bio: PackedByteArray = chunk.biomes
    for lz in range(16):
        for lx in range(16):
            bio[lx + (lz << 4)] = column(x0 + lx, z0 + lz).y
    chunk.biomes = bio


func surface_access(region: Vector2i) -> Dictionary:
    return CaveAccess.plan(self, region) if cave_layout == 2 else {}


func generate_chunk(chunk) -> void:
    chunk.allocate()
    var blocks: PackedByteArray = chunk.blocks
    var bio: PackedByteArray = chunk.biomes
    var x0: int = chunk.cx * 16
    var z0: int = chunk.cz * 16
    var hmap := PackedInt32Array()
    hmap.resize(256)
    for lz in range(16):
        for lx in range(16):
            var col: Vector2i = column(x0 + lx, z0 + lz)
            hmap[lx + (lz << 4)] = col.x
            bio[lx + (lz << 4)] = col.y
            _fill_column(blocks, lx, lz, x0 + lx, z0 + lz, col.x, col.y)
    var rng := RandomNumberGenerator.new()
    rng.seed = _hash3(chunk.cx, chunk.cz, 9001)
    if (cave_layout == 1 or cave_layout == 2):
        CaveNetwork.carve(blocks, hmap, x0, z0, seed_value)
    _place_ores(blocks, rng)
    if (cave_layout == 1 or cave_layout == 2):
        Mine.stamp(blocks, hmap, x0, z0, seed_value)
    _place_rocks(blocks, hmap, bio, rng)
    _place_trees(blocks, x0, z0)
    _place_plants(blocks, hmap, bio, x0, z0)
    if not legacy_biomes:
        Villages.new().stamp(self, blocks, hmap, Vector2i(x0,z0))
    if cave_layout == 2:
        CaveAccess.stamp(self, blocks, x0, z0)
    if silent_lakes_layout == 1:
        var lake := SilentLake.plan_for_chunk(self, x0, z0)
        if not lake.is_empty():
            SilentLake.stamp(blocks, hmap, x0, z0, lake)
    chunk.blocks = blocks
    chunk.biomes = bio


func _fill_column(blocks: PackedByteArray, lx: int, lz: int, wx: int, wz: int, h: int, biome: int) -> void:
    var base: int = lx + (lz << 4)
    for y in range(1, h + 1):
        blocks[base + (y << 8)] = Ids.STONE
    var top_block: int = Ids.GRASS
    var fill_block: int = Ids.DIRT
    var fill_depth: int = 3 + (_hash3(wx, wz, 5) & 1)
    if biome == Ids.BIOME_DESERT:
        top_block = Ids.SAND
        fill_block = Ids.SAND
    elif biome == Ids.BIOME_FUNGI:
        top_block = Ids.MYCELIUM
    elif biome == Ids.BIOME_SNOWY:
        top_block = Ids.SNOW
    elif biome == Ids.BIOME_MOUNTAINS:
        if h > 92:
            top_block = Ids.SNOW
            fill_block = Ids.STONE
        elif h > 70:
            top_block = Ids.STONE
            fill_block = Ids.STONE
            if _hash3(wx, wz, 6) % 6 == 0:
                top_block = Ids.GRAVEL
    if biome == Ids.BIOME_SWAMP and h >= SEA_LEVEL - 3:
        top_block = Ids.DIRT if h < SEA_LEVEL else Ids.GRASS
    elif h <= SEA_LEVEL + 1 and biome != Ids.BIOME_MOUNTAINS:
        top_block = Ids.SAND
        fill_block = Ids.SAND
        fill_depth = 3
    if h < SEA_LEVEL - 5:
        top_block = Ids.GRAVEL if (_hash3(wx, wz, 7) & 1) == 0 else Ids.SAND
    blocks[base + (h << 8)] = top_block
    for d in range(1, fill_depth + 1):
        var yy: int = h - d
        if yy > 0:
            blocks[base + (yy << 8)] = fill_block
    if biome == Ids.BIOME_DESERT:
        for d2 in range(fill_depth + 1, fill_depth + 5):
            var y2: int = h - d2
            if y2 > 0:
                blocks[base + (y2 << 8)] = Ids.SANDSTONE
    if h < SEA_LEVEL:
        for yw in range(h + 1, SEA_LEVEL + 1):
            blocks[base + (yw << 8)] = Ids.WATER
    # cavernas e túneis (3D)
    var cave_top: int = h - 1
    if h <= SEA_LEVEL + 2:
        cave_top = h - 7
    elif h > SEA_LEVEL + 3:
        cave_top = h
    cave_top = mini(cave_top, 118)
    var fx: float = float(wx)
    var fz: float = float(wz)
    for y in range(4, cave_top + 1):
        var fy: float = float(y) * 1.3
        var depth: int = h - y
        var thr: float = 0.075
        if depth < 8:
            thr = 0.075 * clampf(float(depth) / 8.0, 0.25, 1.0)
        var carve: bool = false
        if absf(n_cave1.get_noise_3d(fx, fy, fz)) < thr:
            if absf(n_cave2.get_noise_3d(fx, fy, fz)) < thr:
                carve = true
        if not carve and y > 6 and y < 46:
            if n_cave3.get_noise_3d(fx, float(y) * 1.6, fz) > 0.62:
                carve = true
        if carve:
            blocks[base + (y << 8)] = Ids.AIR
    # rocha-base irregular
    blocks[base] = Ids.BEDROCK
    var r: int = _hash3(wx, wz, 3) % 12
    if r < 8:
        blocks[base + 256] = Ids.BEDROCK
    if r < 3:
        blocks[base + 512] = Ids.BEDROCK


func _place_ores(blocks: PackedByteArray, rng: RandomNumberGenerator) -> void:
    _vein(blocks, rng, Ids.COAL_ORE, 14, 6, 96, 8)
    _vein(blocks, rng, Ids.IRON_ORE, 9, 5, 64, 6)
    _vein(blocks, rng, Ids.COPPER_ORE, 7, 14, 72, 6)
    _vein(blocks, rng, Ids.GOLD_ORE, 3, 5, 32, 5)
    _vein(blocks, rng, Ids.DIAMOND_ORE, 2, 3, 16, 4)
    _vein(blocks, rng, Ids.GRAVEL, 4, 10, 70, 14)
    _vein(blocks, rng, Ids.DIRT, 4, 20, 90, 12)
    _vein(blocks, rng, Ids.DEBORITE_ORE, 3, 3, 18, 5)
    _vein(blocks, rng, Ids.PLATINUM_ORE, 3, 6, 29, 6)


## Veio por "caminhada aleatória" dentro do chunk (não ultrapassa as bordas).
func _vein(blocks: PackedByteArray, rng: RandomNumberGenerator, id: int, attempts: int, ymin: int, ymax: int, size: int) -> void:
    for a in range(attempts):
        var x: int = rng.randi_range(2, 13)
        var z: int = rng.randi_range(2, 13)
        var y: int = rng.randi_range(ymin, ymax)
        for i in range(size):
            var idx: int = x + (z << 4) + (y << 8)
            if blocks[idx] == Ids.STONE:
                blocks[idx] = id
            var axis: int = rng.randi_range(0, 2)
            var step: int = 1 if rng.randi_range(0, 1) == 1 else -1
            if axis == 0:
                x = clampi(x + step, 1, 14)
            elif axis == 1:
                y = clampi(y + step, 1, 126)
            else:
                z = clampi(z + step, 1, 14)


## Pequenas formações rochosas na superfície.
func _place_rocks(blocks: PackedByteArray, hmap: PackedInt32Array, bio: PackedByteArray, rng: RandomNumberGenerator) -> void:
    for a in range(2):
        if rng.randf() > 0.2:
            continue
        var lx: int = rng.randi_range(2, 13)
        var lz: int = rng.randi_range(2, 13)
        var h: int = hmap[lx + (lz << 4)]
        var biome: int = bio[lx + (lz << 4)]
        if h <= SEA_LEVEL + 2 or h > 95 or biome == Ids.BIOME_DESERT:
            continue
        var surf: int = blocks[lx + (lz << 4) + (h << 8)]
        if surf == Ids.AIR or surf == Ids.WATER:
            continue
        for i in range(5):
            var ox: int = rng.randi_range(-1, 1)
            var oz: int = rng.randi_range(-1, 1)
            var oy: int = 1
            if ox == 0 and oz == 0:
                oy = rng.randi_range(1, 2)
            var idx: int = (lx + ox) + ((lz + oz) << 4) + ((h + oy) << 8)
            if blocks[idx] == Ids.AIR:
                blocks[idx] = Ids.STONE


func _tree_chance(biome: int, h: int) -> float:
    if biome == Ids.BIOME_FUNGI:
        return 0.21
    if biome == Ids.BIOME_CHERRY:
        return 0.39 if legacy_biomes else 0.12
    if biome == Ids.BIOME_AUTUMN:
        return 0.52
    if biome == Ids.BIOME_SWAMP:
        return 0.29
    if biome == Ids.BIOME_MEADOW or biome == Ids.BIOME_LAVENDER:
        return 0.025
    if biome == Ids.BIOME_FOREST:
        return 0.55
    if biome == Ids.BIOME_DENSE_FOREST:
        return 0.9
    if biome == Ids.BIOME_PLAINS:
        return 0.05
    if biome == Ids.BIOME_SAVANNA:
        return 0.09
    if biome == Ids.BIOME_SNOWY:
        return 0.22
    if biome == Ids.BIOME_MOUNTAINS:
        return 0.12 if h < 82 else 0.0
    return 0.0


# Mantém o candidato de menor sorteio em um raio de sete blocos.
# A mesma decisão vale nas bordas dos chunks e na malha do horizonte.
func cherry_spacing(tx: int, tz: int, candidate: int) -> bool:
    if legacy_biomes:
        return true
    var rank := (candidate >> 4) & 1023
    for cz in range((tz - 7) >> 2, ((tz + 7) >> 2) + 1):
        for cx in range((tx - 7) >> 2, ((tx + 7) >> 2) + 1):
            var other := _hash3(cx, cz, 101)
            var priority := (other >> 4) & 1023
            if priority > rank:
                continue
            var dx := cx * 4 + (other & 3) - tx
            var dz := cz * 4 + ((other >> 2) & 3) - tz
            if dx * dx + dz * dz >= 49:
                continue
            if priority < rank or dx < 0 or (dx == 0 and dz < 0):
                return false
    return true


## Árvores por células de 4x4: determinísticas e consistentes entre chunks vizinhos.
# A superfície distante e os blocos locais usam o mesmo candidato de cada célula 4 × 4.
func tree_allowed(tx: int, tz: int, col: Vector2i, hs: int) -> bool:
    var chance := _tree_chance(col.y, col.x)
    var minimum := SEA_LEVEL - 1 if col.y == Ids.BIOME_SWAMP else SEA_LEVEL + 1
    if col.x <= minimum or col.x > 100 or chance <= 0.0 or float((hs >> 4) & 1023) / 1023.0 > chance:
        return false
    return col.y != Ids.BIOME_CHERRY or cherry_spacing(tx, tz, hs)


func tree_height(biome: int, hs: int) -> int:
    var hr := (hs >> 14) & 7
    match biome:
        Ids.BIOME_CHERRY:
            return 4 + (hs & 1) + (0 if legacy_biomes else ((hs >> 10) & 1))
        Ids.BIOME_FUNGI:
            return 3 + (hs & 3)
        Ids.BIOME_SNOWY, Ids.BIOME_MOUNTAINS:
            return 6 + hr % 4
        Ids.BIOME_SAVANNA, Ids.BIOME_SWAMP:
            return 4 + hr % 2
    return 4 + hr % 3 + int(biome == Ids.BIOME_DENSE_FOREST)


func _place_trees(blocks: PackedByteArray, x0: int, z0: int) -> void:
    var c0x: int = floori(float(x0 - 3) / 4.0)
    var c1x: int = floori(float(x0 + 19) / 4.0)
    var c0z: int = floori(float(z0 - 3) / 4.0)
    var c1z: int = floori(float(z0 + 19) / 4.0)
    for cz in range(c0z, c1z + 1):
        for cx in range(c0x, c1x + 1):
            var h1: int = _hash3(cx, cz, 101)
            var tx: int = cx * 4 + (h1 & 3)
            var tz: int = cz * 4 + ((h1 >> 2) & 3)
            if tx < x0 - 3 or tx > x0 + 18 or tz < z0 - 3 or tz > z0 + 18:
                continue
            var col: Vector2i = column(tx, tz)
            if not tree_allowed(tx, tz, col, h1):
                continue
            _build_tree(blocks, x0, z0, tx, tz, col.x + 1, col.y, h1)
            if col.y in [Ids.BIOME_PLAINS,Ids.BIOME_FOREST,Ids.BIOME_CHERRY,Ids.BIOME_MEADOW,Ids.BIOME_LAVENDER] and _hash3(tx,tz,913)%23==0:
                _put(blocks,x0,z0,tx+1,col.x+2,tz,Ids.NATURAL_HIVE,false)


func _build_tree(blocks: PackedByteArray, x0: int, z0: int, tx: int, tz: int, by: int, biome: int, hs: int) -> void:
    if biome == Ids.BIOME_CHERRY:
        var height := tree_height(biome, hs)
        if not legacy_biomes:
            for sign_x in [-1, 1]:
                _put(blocks, x0, z0, tx+sign_x, by+height-2, tz, Ids.CHERRY_LOG, true)
                _put(blocks, x0, z0, tx+sign_x*2, by+height-1, tz, Ids.CHERRY_LOG, true)
        for y in range(height):
            _put(blocks,x0,z0,tx,by+y,tz,Ids.CHERRY_LOG,true)
        for y in range(height-2,height+2):
            var radius: int = 1 if y == height+1 else 3
            for dz in range(-radius,radius+1):
                for dx in range(-radius,radius+1):
                    if absi(dx)+absi(dz) < radius+2:
                        _put(blocks,x0,z0,tx+dx,by+y,tz+dz,Ids.CHERRY_LEAVES,false)
                        if not legacy_biomes and y == height - 2 and maxi(absi(dx),absi(dz)) == 3 and _hash3(tx+dx,tz+dz,201)%3 == 0:
                            _put(blocks,x0,z0,tx+dx,by+y-1,tz+dz,Ids.CHERRY_LEAVES,false)
        return
    if biome == Ids.BIOME_FUNGI:
        var height := tree_height(biome, hs)
        for y in range(height):
            _put(blocks, x0, z0, tx, by + y, tz, Ids.MUSHROOM_STEM, true)
        for z in range(-2, 3):
            for x in range(-2, 3):
                if absi(x) + absi(z) < 4:
                    _put(blocks, x0, z0, tx + x, by + height, tz + z, Ids.MUSHROOM_CAP, false)
        for z in range(-1, 2):
            for x in range(-1, 2):
                _put(blocks, x0, z0, tx + x, by + height + 1, tz + z, Ids.MUSHROOM_CAP, false)
        return
    var kind: int = 0
    if biome == Ids.BIOME_SNOWY or biome == Ids.BIOME_MOUNTAINS:
        kind = 1
    elif biome == Ids.BIOME_SAVANNA or biome == Ids.BIOME_SWAMP:
        kind = 2
    if kind == 0:
        var th := tree_height(biome, hs)
        var top: int = by + th - 1
        var trunk := forest_log(biome,hs)
        for y in range(by, top + 1):
            _put(blocks, x0, z0, tx, y, tz, trunk, true)
        for ly in range(top - 2, top + 2):
            var r: int = 2 if ly < top else 1
            for dz in range(-r, r + 1):
                for dx in range(-r, r + 1):
                    if absi(dx) == r and absi(dz) == r:
                        if r == 1:
                            continue
                        if ((hs >> 3) + dx * 5 + dz * 11 + ly) % 2 == 0:
                            continue
                    _put(blocks, x0, z0, tx + dx, ly, tz + dz, Ids.LEAVES, false)
    elif kind == 1:
        var th2 := tree_height(biome, hs)
        var top2: int = by + th2 - 1
        for y2 in range(by, top2 + 1):
            _put(blocks, x0, z0, tx, y2, tz, Ids.LOG_PINE, true)
        var k: int = 0
        var ly2: int = top2 + 1
        while ly2 >= by + 2:
            var r2: int = mini(2, (k + 1) >> 1)
            for dz2 in range(-r2, r2 + 1):
                for dx2 in range(-r2, r2 + 1):
                    if r2 > 0 and absi(dx2) == r2 and absi(dz2) == r2:
                        continue
                    _put(blocks, x0, z0, tx + dx2, ly2, tz + dz2, Ids.LEAVES_PINE, false)
            ly2 -= 1
            k += 1
    else:
        var th3 := tree_height(biome, hs)
        var top3: int = by + th3 - 1
        for y3 in range(by, top3 + 1):
            _put(blocks, x0, z0, tx, y3, tz, Ids.LOG_OAK, true)
        for ly3 in range(top3, top3 + 2):
            var r3: int = 3 if ly3 == top3 else 2
            for dz3 in range(-r3, r3 + 1):
                for dx3 in range(-r3, r3 + 1):
                    if absi(dx3) == r3 and absi(dz3) == r3:
                        continue
                    _put(blocks, x0, z0, tx + dx3, ly3, tz + dz3, Ids.LEAVES, false)
                    if biome == Ids.BIOME_SWAMP and ly3 == top3 and maxi(absi(dx3),absi(dz3)) == 3:
                        var drape := _hash3(tx+dx3,tz+dz3,115) % 4
                        for below in range(1, drape+1):
                            _put(blocks, x0, z0, tx+dx3, ly3-below, tz+dz3, Ids.LEAVES, false)


func _put(blocks: PackedByteArray, x0: int, z0: int, wx: int, y: int, wz: int, id: int, is_log: bool) -> void:
    var lx: int = wx - x0
    var lz: int = wz - z0
    if lx < 0 or lx > 15 or lz < 0 or lz > 15 or y < 1 or y > 126:
        return
    var i: int = lx + (lz << 4) + (y << 8)
    var cur: int = blocks[i]
    if cur == Ids.AIR or (is_log and (cur == Ids.LEAVES or cur == Ids.LEAVES_PINE)):
        blocks[i] = id


## Flores, grama alta e arbustos sobre o solo (por bioma).
func _place_plants(blocks: PackedByteArray, hmap: PackedInt32Array, bio: PackedByteArray, x0: int, z0: int) -> void:
    for lz in range(16):
        for lx in range(16):
            var col: int = lx + (lz << 4)
            var h: int = hmap[col]
            if h >= 120 or h < SEA_LEVEL or (h <= SEA_LEVEL + 1 and bio[col] != Ids.BIOME_SWAMP):
                continue
            var surf: int = blocks[col + (h << 8)]
            if blocks[col + ((h + 1) << 8)] != Ids.AIR:
                continue
            var biome: int = bio[col]
            var hv: int = _hash3(x0 + lx, z0 + lz, 77)
            var pid := plant_for(biome,surf,hv,x0+lx,z0+lz)
            if pid == Ids.TALL_GRASS and ((hv >> 17) & 3) == 0 and blocks[col + ((h + 2) << 8)] == Ids.AIR:
                pid = Ids.LONG_GRASS
                blocks[col + ((h + 2) << 8)] = Ids.LONG_GRASS_TOP
            if pid != 0:
                blocks[col + ((h + 1) << 8)] = pid



static func forest_log(biome: int, hs: int) -> int:
    if biome in [Ids.BIOME_FOREST,Ids.BIOME_DENSE_FOREST,Ids.BIOME_AUTUMN]:
        match (hs >> 12) & 3:
            1: return Ids.BIRCH
            2: return Ids.WALNUT
    return Ids.LOG_OAK


func plant_for(biome: int, surf: int, hv: int, wx: int, wz: int) -> int:
    var r: float = float(hv & 0xffff) / 65535.0
    var flower: int = [Ids.FLOWER_RED,Ids.FLOWER_YELLOW,Ids.BLUE_FLOWER,Ids.WHITE_FLOWER][(hv >> 16) & 3]
    var pid: int = 0
    if surf == Ids.MYCELIUM and r < 0.19:
        pid = Ids.MUSHROOM_RED if (hv & 1) == 0 else Ids.MUSHROOM_BROWN
    elif surf == Ids.GRASS:
        if biome == Ids.BIOME_MEADOW:
            if r < 0.24:
                pid = flower
            elif r < 0.37:
                pid = Ids.TALL_GRASS
        elif biome == Ids.BIOME_LAVENDER:
            # Faixas largas e ligeiramente sinuosas de flores.
            var row := posmod(wx + floori(2.0 * sin(wz * 0.11)), 6)
            if r < (0.52 if row < 4 else 0.09):
                pid = Ids.FLOWER_RED
            elif r < 0.18:
                pid = Ids.TALL_GRASS
        elif biome == Ids.BIOME_SWAMP:
            if r < 0.25:
                pid = Ids.TALL_GRASS
            elif r < 0.32:
                pid = Ids.MUSHROOM_BROWN
        elif biome == Ids.BIOME_AUTUMN:
            if r < 0.08:
                pid = Ids.BERRY_BUSH
            elif r < 0.15:
                pid = Ids.MUSHROOM_RED
        elif biome == Ids.BIOME_CHERRY and not legacy_biomes:
            if r < 0.11:
                pid = flower
            elif r < 0.18:
                pid = Ids.TALL_GRASS
        elif biome == Ids.BIOME_PLAINS:
            if r < 0.14:
                pid = Ids.TALL_GRASS
            elif r < 0.17:
                pid = flower
            elif r < 0.172:
                pid = Ids.BERRY_BUSH
        elif biome == Ids.BIOME_FOREST:
            if r < 0.08:
                pid = Ids.TALL_GRASS
            elif r < 0.09:
                pid = flower
            elif r < 0.105:
                pid = Ids.BERRY_BUSH
        elif biome == Ids.BIOME_DENSE_FOREST:
            if r < 0.04:
                pid = Ids.TALL_GRASS
            elif r < 0.055:
                pid = Ids.BERRY_BUSH
        elif biome == Ids.BIOME_SAVANNA:
            if r < 0.10:
                pid = Ids.TALL_GRASS
            elif r < 0.108:
                pid = Ids.DEAD_BUSH
            elif r < 0.110:
                pid = flower
        elif biome == Ids.BIOME_MOUNTAINS:
            if r < 0.03:
                pid = Ids.TALL_GRASS
    elif surf == Ids.SAND and biome == Ids.BIOME_DESERT:
        if r < 0.008:
            pid = Ids.DEAD_BUSH
    return pid
