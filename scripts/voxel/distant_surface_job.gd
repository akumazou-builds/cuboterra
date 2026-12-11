extends RefCounted
## Malha voxel leve, gerada somente a partir do relevo e do bioma da semente.

const Ids = preload("res://scripts/core/ids.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const SIZE := 256
const COLORS: Array[Color] = [
    Color("#67823b"), Color("#486735"), Color("#3f5e32"), Color("#bda777"),
    Color("#777671"), Color("#d6dfde"), Color("#82904b"), Color("#785d75"), Color("#426887"), Color("#6c773e"), Color("#826353"),
]

const TILES: Array[int] = [Atlas.GRASS_TOP, Atlas.GRASS_TOP, Atlas.LEAVES, Atlas.SAND,
    Atlas.STONE, Atlas.SNOW, Atlas.GRASS_TOP, Atlas.MYCELIUM, Atlas.WATER, Atlas.GRASS_TOP, Atlas.GRASS_TOP]

var _vertices := PackedVector3Array()
var _colors := PackedColorArray()
var _uv := PackedVector2Array()
var _indices := PackedInt32Array()


func build(key: Vector3i, seed_value: int, results: RefCounted, biome_scale: float = 1.0) -> void:
    if results.cancelled:
        return
    var spacing: int = key.y
    var grid: int = SIZE / spacing
    var stride: int = grid + 2
    var heights := PackedInt32Array()
    var biomes := PackedByteArray()
    heights.resize(stride * stride)
    biomes.resize(stride * stride)
    var gen = Terrain.new(seed_value,biome_scale)
    for z in range(-1, grid + 1):
        for x in range(-1, grid + 1):
            var col: Vector2i = gen.column(key.x * SIZE + x * spacing + spacing / 2, key.z * SIZE + z * spacing + spacing / 2)
            var i: int = x + 1 + (z + 1) * stride
            heights[i] = maxi(col.x, Terrain.SEA_LEVEL) + 1
            biomes[i] = _cover(col)
    _mesh_tops(grid, spacing, heights, biomes)
    for z in range(grid):
        for x in range(grid):
            var i: int = x + 1 + (z + 1) * stride
            _sides(x, z, grid, spacing, heights[i], [heights[i - 1], heights[i + 1], heights[i - stride], heights[i + stride]], biomes[i])
    if spacing <= 4 and not results.cancelled:
        _mesh_trees(key, gen, heights, grid)
    if not results.cancelled:
        results.push({"key": key, "v": _vertices, "colors": _colors, "uv": _uv, "indices": _indices,
            "bytes": _vertices.size() * 12 + _colors.size() * 16 + _uv.size() * 8 + _indices.size() * 4})


func _cover(col: Vector2i) -> int:
    if col.x < Terrain.SEA_LEVEL:
        return 8
    if col.y == Ids.BIOME_MOUNTAINS:
        if col.x > 92:
            return Ids.BIOME_SNOWY
        return Ids.BIOME_MOUNTAINS if col.x > 70 else 9
    if col.y == Ids.BIOME_CHERRY:
        return 10
    if col.x < Terrain.SEA_LEVEL + 2:
        return Ids.BIOME_DESERT
    return col.y


## Une superfícies planas de um mesmo material em retângulos, inclusive o oceano.
func _mesh_tops(grid: int, cell: int, heights: PackedInt32Array, biomes: PackedByteArray) -> void:
    var stride: int = grid + 2
    var used := PackedByteArray()
    used.resize(stride * stride)
    for z in range(grid):
        var row: int = (z + 1) * stride + 1
        for x in range(grid):
            var i: int = row + x
            if used[i] != 0:
                continue
            var y: int = heights[i]
            var cover: int = biomes[i]
            var width: int = 1
            while x + width < grid and used[i + width] == 0 and heights[i + width] == y and biomes[i + width] == cover:
                width += 1
            var depth: int = 1
            while z + depth < grid:
                var next: int = i + depth * stride
                var matches: bool = true
                for dx in range(width):
                    if used[next + dx] != 0 or heights[next + dx] != y or biomes[next + dx] != cover:
                        matches = false
                        break
                if not matches:
                    break
                depth += 1
            for dz in range(depth):
                for dx in range(width):
                    used[i + dz * stride + dx] = 1
            var l: int = x * cell
            var r: int = (x + width) * cell
            var n: int = z * cell
            var f: int = (z + depth) * cell
            _quad(Vector3(l,y,n), Vector3(r,y,n), Vector3(r,y,f), Vector3(l,y,f), _with_tile(COLORS[cover], TILES[cover]))


func _sides(x: int, z: int, grid: int, spacing: int, y: int, neighbors: Array, cover: int) -> void:
    var l: float = float(x * spacing)
    var r: float = l + spacing
    var n: float = float(z * spacing)
    var f: float = n + spacing
    # Bainhas verticais nas bordas mantêm níveis de detalhe adjacentes fechados.
    var skirt: int = spacing + 12
    var left: int = mini(neighbors[0], y-skirt) if x == 0 else neighbors[0]
    var right: int = mini(neighbors[1], y-skirt) if x == grid-1 else neighbors[1]
    var near: int = mini(neighbors[2], y-skirt) if z == 0 else neighbors[2]
    var far: int = mini(neighbors[3], y-skirt) if z == grid-1 else neighbors[3]
    _wall(Vector2(l,n), Vector2(l,f), left, y, cover, 0)
    _wall(Vector2(r,f), Vector2(r,n), right, y, cover, 0)
    _wall(Vector2(r,n), Vector2(l,n), near, y, cover, 1)
    _wall(Vector2(l,f), Vector2(r,f), far, y, cover, 1)


func _wall(start: Vector2, end: Vector2, low: int, high: int, cover: int, axis: int) -> void:
    if low >= high:
        return
    var grassy: bool = cover in [0, 1, 2, 6, 9]
    var cap: int = high
    var lower_color: Color = COLORS[cover].lerp(Color("#625d53"), 0.43 if cover != 8 else 0.0)
    var lower_tile: int = TILES[cover] if cover in [3, 8] else Atlas.STONE
    if grassy:
        cap = maxi(low, high - 1)
        lower_tile = Atlas.DIRT if high - low < 6 else Atlas.STONE
        lower_color = Color("#7b6349") if lower_tile == Atlas.DIRT else Color("#706b5f")
    elif cover == Ids.BIOME_SNOWY:
        cap = maxi(low, high - 2)
        lower_color = Color("#777671")
    var shade: float = 0.17 if axis == 0 else 0.08
    if low < cap:
        _wall_face(start, end, low, cap, _with_tile(lower_color.darkened(shade), lower_tile), axis)
    if cap < high:
        var tile: int = Atlas.GRASS_SIDE if grassy else Atlas.SNOW_SIDE
        _wall_face(start, end, cap, high, _with_tile(COLORS[cover].darkened(shade), tile), axis)


func _wall_face(start: Vector2, end: Vector2, low: int, high: int, color: Color, axis: int) -> void:
    _quad(Vector3(start.x,low,start.y), Vector3(start.x,high,start.y),
        Vector3(end.x,high,end.y), Vector3(end.x,low,end.y), color, axis)


## Copas leves apenas na faixa visual próxima. A posição deriva da mesma semente das árvores completas.
func _mesh_trees(key: Vector3i, gen, heights: PackedInt32Array, grid: int) -> void:
    var base_x: int = key.x * SIZE
    var base_z: int = key.z * SIZE
    for z in range(0, SIZE, 8):
        for x in range(0, SIZE, 8):
            var cell_x: int = (base_x + x) >> 2
            var cell_z: int = (base_z + z) >> 2
            var seed_value: int = gen._hash3(cell_x, cell_z, 101)
            var px: int = x + (seed_value & 3)
            var pz: int = z + ((seed_value >> 2) & 3)
            var col: Vector2i = gen.column(base_x + px, base_z + pz)
            var chance: float = gen._tree_chance(col.y, col.x)
            if col.x <= Terrain.SEA_LEVEL + 1 or col.x > 99 or col.y == Ids.BIOME_FUNGI or float((seed_value >> 4) & 1023) / 1023.0 > chance:
                continue
            var y: int = heights[(pz / key.y + 1) * (grid + 2) + px / key.y + 1]
            var pine: bool = col.y in [Ids.BIOME_MOUNTAINS, Ids.BIOME_SNOWY]
            var crown: Color = _with_tile(Color("#426137") if pine else Color("#55723a"), Atlas.LEAVES_PINE if pine else Atlas.LEAVES)
            if col.y == Ids.BIOME_CHERRY:
                crown = _with_tile(Color("#ba7894"), 184)
            var bark: Color = _with_tile(Color("#614934"), Atlas.PINE_LOG_SIDE if pine else Atlas.OAK_LOG_SIDE)
            var crown_y: int = y + 3 + ((seed_value >> 15) & 1)
            _box(px, pz, y, 1, crown_y - y, bark)
            _box(px - 1, pz - 1, crown_y - 1, 3, 2, crown)
            _box(px, pz, crown_y + 1, 1 if pine else 2, 2 if pine else 1, crown)


func _box(x: int, z: int, y: int, size: int, height: int, color: Color) -> void:
    var right: int = x + size
    var far: int = z + size
    var top: int = y + height
    _quad(Vector3(x,top,z), Vector3(right,top,z), Vector3(right,top,far), Vector3(x,top,far), color)
    var dark: Color = Color(color.r * 0.78, color.g * 0.78, color.b * 0.78, color.a)
    _wall_face(Vector2(x,z), Vector2(x,far), y, top, dark, 0)
    _wall_face(Vector2(right,far), Vector2(right,z), y, top, dark, 0)
    _wall_face(Vector2(right,z), Vector2(x,z), y, top, dark, 1)
    _wall_face(Vector2(x,far), Vector2(right,far), y, top, dark, 1)


func _with_tile(color: Color, tile: int) -> Color:
    return Color(color.r, color.g, color.b, float(tile) / 255.0)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, axis: int = 2) -> void:
    var i: int = _vertices.size()
    _vertices.append_array(PackedVector3Array([a,b,c,d]))
    _colors.append_array(PackedColorArray([color,color,color,color]))
    var face := Vector2(axis, 0.0)
    _uv.append_array(PackedVector2Array([face,face,face,face]))
    _indices.append_array(PackedInt32Array([i,i+1,i+2,i,i+2,i+3]))
