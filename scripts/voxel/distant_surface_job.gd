extends RefCounted
## Malha voxel leve, gerada somente a partir do relevo e do bioma da semente.

const Ids = preload("res://scripts/core/ids.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Villages = preload("res://scripts/voxel/villages.gd")
const DB = preload("res://scripts/voxel/block_database.gd")
const Geo = preload("res://scripts/voxel/voxel_geometry.gd")
const SIZE := 256
const COLORS: Array[Color] = [
    Color("#67823b"), Color("#486735"), Color("#3f5e32"), Color("#bda777"),
    Color("#777671"), Color("#d6dfde"), Color("#82904b"), Color("#785d75"), Color("#426887"), Color("#6c773e"), Color("#826353"),
    Color("#90a44a"), Color("#42674d"), Color("#9b793b"), Color("#9679ae"),
    Color("#786e61"), Color("#af874f"), Color("#785436"),
]

const TILES: Array[int] = [Atlas.GRASS_TOP, Atlas.GRASS_TOP, Atlas.GRASS_TOP, Atlas.SAND,
    Atlas.STONE, Atlas.SNOW, Atlas.GRASS_TOP, Atlas.MYCELIUM, Atlas.WATER, Atlas.GRASS_TOP, Atlas.GRASS_TOP,
    Atlas.GRASS_TOP, Atlas.GRASS_TOP, Atlas.GRASS_TOP, Atlas.GRASS_TOP, 238, Atlas.PLANKS, Atlas.DIRT]

# Mesmo índice de tonalidade do terreno próximo no componente UV livre.
const TINT := [0, 1, 2, 0, 0, 0, 6, 0, 0, 4, 8, 9, 10, 11, 12, 0, 0, 0]

# As cores e os tiles dependem apenas da cobertura e da orientação.
# Montar uma vez e compartilhar as tabelas de leitura entre os workers.
const GRASSY := [0,1,2,6,9,10,11,12,13,14]
static var TOP_COLORS := _top_colors()
static var WALL_BASE: Array[PackedColorArray] = [_wall_colors(0.17,false),_wall_colors(0.08,false)]
static var WALL_CAP: Array[PackedColorArray] = [_wall_colors(0.17,true),_wall_colors(0.08,true)]
static var STONE_WALL: Array[Color] = [
    _with_tile(Color("#706b5f").darkened(0.17),Atlas.STONE),
    _with_tile(Color("#706b5f").darkened(0.08),Atlas.STONE)]


const Living = preload("res://scripts/living/terrain.gd")
var region_chunks := 0
var living := false
var _sea := Terrain.SEA_LEVEL


static func _top_colors() -> PackedColorArray:
    var palette := PackedColorArray()
    for cover in COLORS.size():
        palette.append(_with_tile(COLORS[cover],TILES[cover]))
    return palette


static func _wall_colors(shade: float, cap: bool) -> PackedColorArray:
    var palette := PackedColorArray()
    for cover in COLORS.size():
        var color: Color = COLORS[cover]
        var tile := Atlas.STONE
        if cap:
            tile = Atlas.GRASS_SIDE if cover in GRASSY else Atlas.SNOW_SIDE
        elif cover in GRASSY:
            color = Color("#7b6349")
            tile = Atlas.DIRT
        elif cover == Ids.BIOME_SNOWY:
            color = Color("#777671")
        else:
            color = color.lerp(Color("#625d53"),0.43 if cover != 8 else 0.0)
            tile = TILES[cover] if cover in [3,8] else Atlas.STONE
        palette.append(_with_tile(color.darkened(shade),tile))
    return palette


# Cada setor contém faces inteiras. As caixas de visibilidade incluem copas e
# superfícies que atravessam o limite. As coordenadas continuam relativas à página.
class Faces:
    var v := PackedVector3Array()
    var colors := PackedColorArray()
    var uv := PackedVector2Array()
    var indices := PackedInt32Array()

    func copy_model(model: Dictionary, shift: Transform3D) -> void:
        v.append_array(shift * model.v)
        colors.append_array(model.colors)
        uv.append_array(model.uv)

    func model_from(first: int) -> Dictionary:
        return {"v":v.slice(first),"colors":colors.slice(first),"uv":uv.slice(first)}


class Sector extends Faces:
    var flowers := PackedFloat32Array()
    var back := Faces.new()
    var bottom := Faces.new()
    var side := Vector2i.ZERO

    # Normal interna da parede voltada para longe da posição de referência.
    # Na mesma faixa da câmera, manter as duas orientações no lote principal.
    func orient(offset: Vector2, half_size: int) -> void:
        side.x = signi(int(offset.x)) if absf(offset.x)>half_size+16 else 0
        side.y = signi(int(offset.y)) if absf(offset.y)>half_size+16 else 0


# Todas as faces usam quatro vértices consecutivos. Copiar uma única vez
# por lote, inclusive quando as árvores foram montadas a partir de modelos.
const INDEX_FACES := 16384
static var QUAD_INDICES := _index_table(INDEX_FACES)


static func _batch_indices(faces: int) -> PackedInt32Array:
    if faces <= INDEX_FACES:
        return QUAD_INDICES.slice(0,faces*6)
    # Somente a cópia local recebe os índices excedentes.
    return _index_table(faces,QUAD_INDICES.duplicate())


static func _index_table(faces: int, data := PackedInt32Array()) -> PackedInt32Array:
    @warning_ignore("integer_division")
    var first := data.size()/6
    data.resize(faces*6)
    for n in range(first,faces):
        var base := n*4
        var i := n*6
        data[i] = base
        data[i+1] = base+1
        data[i+2] = base+2
        data[i+3] = base
        data[i+4] = base+2
        data[i+5] = base+3
    return data


var eye := Vector2.ZERO
var _shift := 6
var _batching := false
var sectors: Array[Sector] = []
var _flowers := PackedFloat32Array()
var _vertices := PackedVector3Array()
var _colors := PackedColorArray()
var _uv := PackedVector2Array()
var _indices := PackedInt32Array()


func build(key: Vector3i, seed_value: int, results: RefCounted, biome_scale: float = 1.0,
        legacy_layout: bool = false, partition: bool = false, enchanter_layout: int = 0,
        farm_water_layout: int = 0) -> void:
    if results.cancelled:
        return
    _batching = partition
    var spacing: int = key.y
    # A faixa com árvores mais distante agrupa quatro setores. O relevo
    # provisório de passo 8 cabe em um único par de lotes por página.
    if partition and spacing <= 8:
        _shift = 6 if spacing == 1 else (7 if spacing == 4 else 8)
        var size := 1 << _shift
        var width := SIZE >> _shift
        for z in width:
            for x in width:
                var sector := Sector.new()
                var center := Vector2(key.x*SIZE+x*size+(size>>1),key.z*SIZE+z*size+(size>>1))
                sector.orient(eye-center,size>>1)
                sectors.append(sector)
    var half_spacing := spacing >> 1
    @warning_ignore("integer_division")
    var grid: int = SIZE / spacing
    var stride: int = grid + 2
    var heights := PackedInt32Array()
    var biomes := PackedByteArray()
    heights.resize(stride * stride)
    biomes.resize(stride * stride)
    var samples := PackedInt32Array()
    if spacing == 1 or living:
        samples.resize(stride * stride)
    var gen := Terrain.new(seed_value, biome_scale, legacy_layout, 0, 0, enchanter_layout, farm_water_layout)
    var live := Living.new(region_chunks) if living else null
    _sea = Living.SEA if living else Terrain.SEA_LEVEL
    var maps := {}
    var town := {} if living else Villages.plan(gen, Vector2i(key.x, key.z))
    var pieces := {}
    if not town.is_empty() and spacing <= 4:
        pieces = Villages.new().skyline(town,Vector2i(key.x,key.z)*SIZE)
    var plaza := Vector2i.ZERO
    if not town.is_empty():
        plaza = Vector2i(town.center.x, town.center.z) - Vector2i(key.x,key.z) * SIZE
    var town_limit: int = -1 if town.is_empty() else town.radius+8
    var first_x := key.x*SIZE + half_spacing
    for z in range(-1, grid + 1):
        if results.cancelled:
            return
        var row := 1 + (z+1)*stride
        var wz := key.z*SIZE + z*spacing + half_spacing
        var dz := z*spacing + half_spacing - plaza.y
        var near_town := absi(dz) <= town_limit
        for x in range(-1, grid + 1):
            var wx := first_x + x*spacing
            var col: Vector2i
            if living and spacing == 1:
                var cell := Vector2i(wx >> 4,wz >> 4)
                if not maps.has(cell):
                    maps[cell] = live.ground_map(cell.x,cell.y,seed_value)
                col = Vector2i(maps[cell][(wx&15)+((wz&15)<<4)],Ids.BIOME_MEADOW)
            elif living:
                col = Vector2i(live.height(wx,wz,seed_value),Ids.BIOME_MEADOW)
            else:
                col = gen.column(wx,wz)
            if living and region_chunks>0:
                col.y = Living.region_at(wx,wz,seed_value,region_chunks)
            var i := x + row
            if not samples.is_empty():
                samples[i] = (col.y << 8) | col.x
            heights[i] = maxi(col.x, _sea) + 1
            biomes[i] = _cover(col)
            if near_town:
                var dx := x * spacing + half_spacing - plaza.x
                if absi(dx) <= town_limit:
                    var floor_cell := Villages.surface(gen,town.center,town.slope,town.plots,town.radius,town.biome,dx,dz,col.x)
                    if floor_cell.x >= 0:
                        heights[i] = floor_cell.x + 1
                        var ground: int = pieces.get(Vector3i(x*spacing+half_spacing,floor_cell.x,z*spacing+half_spacing),floor_cell.y)
                        match ground:
                            Ids.COBBLE: biomes[i] = 15
                            Ids.PLANKS: biomes[i] = 16
                            Ids.DIRT: biomes[i] = 17
                            Ids.SAND: biomes[i] = 3
                            _: biomes[i] = _cover(Vector2i(maxi(heights[i],_sea+2),col.y))
                        continue
            if spacing == 1 and (col.y == Ids.BIOME_MEADOW or col.y == Ids.BIOME_LAVENDER) and col.x >= _sea+2 and x >= 0 and z >= 0 and x < grid and z < grid:
                _flower(gen,wx,wz,col.y,Vector3(x,heights[i],z))
    _mesh_tops(grid, spacing, heights, biomes)
    _mesh_walls(grid,spacing,heights,biomes,results)
    if spacing <= 4 and not results.cancelled:
        _mesh_trees(key, gen, samples, grid, town, plaza)
    if not pieces.is_empty() and not results.cancelled:
        _buildings(pieces,heights,stride,spacing)
    if not results.cancelled:
        if partition and sectors.is_empty():
            _indices = _batch_indices(_vertices.size()>>2)
        var bytes := _flowers.size()*4 + _vertices.size()*36 + _indices.size()*4
        for part in sectors:
            part.indices = _batch_indices(part.v.size()>>2)
            part.back.indices = _batch_indices(part.back.v.size()>>2)
            part.bottom.indices = _batch_indices(part.bottom.v.size()>>2)
            bytes += part.bottom.v.size()*36 + part.bottom.indices.size()*4
            bytes += part.back.v.size()*36 + part.back.indices.size()*4
            bytes += part.v.size()*36 + part.indices.size()*4 + part.flowers.size()*4
        results.push({"key": key, "v": _vertices, "colors": _colors, "uv": _uv, "indices": _indices,
            "flowers": _flowers, "bytes": bytes, "sectors":sectors})


func _mesh_walls(grid: int, spacing: int, heights: PackedInt32Array, biomes: PackedByteArray, results, merge: bool = true) -> void:
    var stride := grid+2
    for z in range(grid):
        if results.cancelled:
            return
        for x in range(grid):
            var i: int = x + 1 + (z + 1) * stride
            var level: int = heights[i]
            if (x > 0 and z > 0 and x < grid-1 and z < grid-1 and heights[i-1] >= level
                    and heights[i+1] >= level and heights[i-stride] >= level and heights[i+stride] >= level):
                continue
            _sides(x,z,grid,spacing,i,heights,biomes,merge)


func _cover(col: Vector2i) -> int:
    if col.x < _sea:
        return 8
    if col.y == Ids.BIOME_MOUNTAINS:
        if col.x > 92:
            return Ids.BIOME_SNOWY
        return Ids.BIOME_MOUNTAINS if col.x > 70 else 9
    if col.y == Ids.BIOME_CHERRY:
        return 10
    if col.y == Ids.BIOME_SWAMP:
        return 12
    if col.x < _sea + 2:
        return Ids.BIOME_DESERT
    return col.y + 2 if col.y >= Ids.BIOME_MEADOW else col.y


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
            var level := float(y) - (1.0 - Ids.water_height(Ids.WATER) if cover == 8 else 0.0)
            _quad(Vector3(l,level,n), Vector3(r,level,n), Vector3(r,level,f), Vector3(l,level,f), TOP_COLORS[cover], 2, TINT[cover])


# Unir apenas trechos coplanares de mesmo material e mesmas alturas. A textura
# se repete em coordenadas do mundo. Não atravessar limites de setores de 64.
func _span(i: int, step: int, neighbor: int, pos: int, cells: int, heights: PackedInt32Array, biomes: PackedByteArray) -> int:
    var y: int = heights[i]
    var low: int = heights[i+neighbor]
    var cover: int = biomes[i]
    var offset := pos % cells
    if offset>0 and heights[i-step]==y and heights[i-step+neighbor]==low and biomes[i-step]==cover:
        return 0
    var length := 1
    while offset+length < cells:
        var next := i+length*step
        if heights[next]!=y or heights[next+neighbor]!=low or biomes[next]!=cover:
            break
        length += 1
    return length


func _sides(x: int, z: int, grid: int, spacing: int, i: int, h: PackedInt32Array, biomes: PackedByteArray, merge: bool) -> void:
    var stride := grid+2
    @warning_ignore("integer_division")
    var cells := 64 / spacing if merge else 1
    var l := x*spacing
    var r := l+spacing
    var n := z*spacing
    var f := n+spacing
    var cover: int = biomes[i]
    var y: int = h[i]
    var skirt := spacing+12
    var low := mini(h[i-1],y-skirt) if x==0 else h[i-1]
    var width: int
    if low < y:
        width = _span(i,stride,-1,z,cells,h,biomes)*spacing
        if width>0:
            _wall(Vector2(l,n),Vector2(l,n+width),low,y,cover,0)
    low = mini(h[i+1],y-skirt) if x==grid-1 else h[i+1]
    if low < y:
        width = _span(i,stride,1,z,cells,h,biomes)*spacing
        if width>0:
            _wall(Vector2(r,n+width),Vector2(r,n),low,y,cover,0)
    low = mini(h[i-stride],y-skirt) if z==0 else h[i-stride]
    if low < y:
        width = _span(i,1,-stride,x,cells,h,biomes)*spacing
        if width>0:
            _wall(Vector2(l+width,n),Vector2(l,n),low,y,cover,1)
    low = mini(h[i+stride],y-skirt) if z==grid-1 else h[i+stride]
    if low < y:
        width = _span(i,1,stride,x,cells,h,biomes)*spacing
        if width>0:
            _wall(Vector2(l,f),Vector2(l+width,f),low,y,cover,1)


func _wall(start: Vector2, end: Vector2, low: int, high: int, cover: int, axis: int) -> void:
    if low >= high:
        return
    var grassy := cover in GRASSY
    var cap := high
    if grassy:
        cap = maxi(low,high-1)
    elif cover == Ids.BIOME_SNOWY:
        cap = maxi(low,high-2)
    if low < cap:
        var base: Color = STONE_WALL[axis] if grassy and high-low>=6 else WALL_BASE[axis][cover]
        _wall_face(start,end,low,cap,base,axis)
    if cap < high:
        _wall_face(start,end,cap,high,WALL_CAP[axis][cover],axis,TINT[cover] if grassy else 0)


func _wall_face(start: Vector2, end: Vector2, low: int, high: int, color: Color, axis: int, tint: int = 0) -> void:
    _quad(Vector3(start.x,low,start.y), Vector3(start.x,high,start.y),
        Vector3(end.x,high,end.y), Vector3(end.x,low,end.y), color, axis, tint)


# Só o contorno visível, sem instanciar os nós de jogo.
func _buildings(pieces: Dictionary, heights: PackedInt32Array, stride: int, spacing: int) -> void:
    var roofs := {}
    for p: Vector3i in pieces:
        var col := Vector2i(p.x,p.z)
        roofs[col] = maxi(roofs.get(col,0),p.y)
    for p: Vector3i in pieces:
        var block: int = pieces[p]
        var index := floori(float(p.x)/spacing)+1 + (floori(float(p.z)/spacing)+1)*stride
        if p.y < heights[index]:
            continue
        var box := DB.selection_box(block)
        var base := Vector3(p) + box.position
        var shade := 16 if roofs[Vector2i(p.x,p.z)] > p.y else 0
        for face in range(6):
            var q := p + Vector3i(Geo.FACE_DX[face],Geo.FACE_DY[face],Geo.FACE_DZ[face])
            if face == 3 and p.y == heights[index]:
                continue
            var neighbor: int = pieces.get(q,Ids.AIR)
            if DB.shape_of(neighbor) in [DB.SHAPE_CUBE,DB.SHAPE_GLASS] and box.size == Vector3.ONE:
                continue
            var corners: Array = Geo.FACE_VERTS[face]
            var axis := 0 if face < 2 else (2 if face < 4 else 1)
            var tile: int = DB.tile_for_face(block, face)
            # ArrayMesh guarda COLOR em 8 bits; a segunda metade do atlas
            # usa um bit livre nos dados auxiliares desta face.
            var tone := Color("#896b51")
            if block >= Ids.COLOR_GLASS and block < Ids.COLOR_GLASS + Ids.COLORS.size():
                tone = Color(Ids.PAINTS[block - Ids.COLOR_GLASS])
            elif block >= Ids.COLOR_STONE and block < Ids.COLOR_STONE + Ids.COLORS.size():
                tone = Color(Ids.PAINTS[block - Ids.COLOR_STONE])
            var color := _with_tile(tone, tile & 255)
            _quad(base+box.size*corners[0],base+box.size*corners[1],base+box.size*corners[2],
                base+box.size*corners[3],color,axis,(shade if face != 2 else 0) + (32 if tile >= 256 else 0))


func _flower(gen: Terrain, wx: int, wz: int, biome: int, origin: Vector3) -> void:
    var hv: int = gen._hash3(wx,wz,77)
    var id: int = gen.plant_for(biome,Ids.GRASS,hv,wx,wz)
    if id not in [Ids.FLOWER_RED,Ids.FLOWER_YELLOW,Ids.BLUE_FLOWER,Ids.WHITE_FLOWER]:
        return
    var tile := Atlas.LAVENDER if biome == Ids.BIOME_LAVENDER else DB.icon_tile(id)
    # Mesma transformação e cor. O lote segue a visibilidade do seu setor.
    var buffer := _flowers if sectors.is_empty() else sectors[(int(origin.x)>>6)+4*(int(origin.z)>>6)].flowers
    buffer.append_array(PackedFloat32Array([
        1,0,0,origin.x, 0,1,0,origin.y, 0,0,1,origin.z, .60,.45,.75,float(tile)/255.0]))


func flower_mesh() -> ArrayMesh:
    var indices := PackedInt32Array([0,1,2,0,2,3,4,5,6,4,6,7])
    var vertices := PackedVector3Array()
    var uv := PackedVector2Array()
    var colors := PackedColorArray()
    for z in range(2):
        var a := Vector3(0,0,z)
        var b := Vector3(1,0,1-z)
        vertices.append_array(PackedVector3Array([a,b,b+Vector3.UP,a+Vector3.UP]))
        for i in range(4):
            uv.append(Vector2(3,0))
            colors.append(Color.WHITE)
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_TEX_UV] = uv
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return mesh


func _mesh_trees(key: Vector3i, gen: Terrain, samples: PackedInt32Array, grid: int, town: Dictionary, plaza: Vector2i) -> void:
    var models := {}
    var edge := (1 << _shift)-1
    var base_x: int = key.x * SIZE
    var base_z: int = key.z * SIZE
    for z in range(0, SIZE, 4):
        for x in range(0, SIZE, 4):
            var cell_x: int = (base_x + x) >> 2
            var cell_z: int = (base_z + z) >> 2
            var seed_value: int = gen._hash3(cell_x, cell_z, 101)
            var px: int = x + (seed_value & 3)
            var pz: int = z + ((seed_value >> 2) & 3)
            var col: Vector2i
            if not samples.is_empty():
                var sample: int = samples[(floori(float(pz)/key.y)+1)*(grid+2)+floori(float(px)/key.y)+1]
                col = Vector2i(sample & 255, sample >> 8)
            else:
                col = gen.column(base_x + px, base_z + pz)
            if living and col.x < _sea+2:
                continue
            if not gen.tree_allowed(base_x+px, base_z+pz, col, seed_value):
                continue
            if not town.is_empty() and maxi(absi(px-plaza.x),absi(pz-plaza.y)) <= town.radius+8:
                var ground := Villages.surface(gen,town.center,town.slope,town.plots,town.radius,town.biome,px-plaza.x,pz-plaza.y,col.x)
                if ground.x >= 0:
                    continue
            var y := col.x + 1
            # As copas que cruzam setores continuam sendo distribuídas face a face.
            # As demais podem reutilizar o mesmo modelo transladado em lote.
            var height: int = gen.tree_height(col.y, seed_value)
            var part: Sector
            var before := 0
            var back_start := 0
            var bottom_start := 0
            var variant := Vector3i(col.y,height,((seed_value>>12)&3)*2+(seed_value&1))
            if not sectors.is_empty() and (px&edge)>=3 and (px&edge)<=edge-4 and (pz&edge)>=3 and (pz&edge)<=edge-4:
                part = sectors[(px>>_shift)+(SIZE>>_shift)*(pz>>_shift)]
                before = part.v.size()
                back_start = part.back.v.size()
                bottom_start = part.bottom.v.size()
                variant.z += 8*(part.side.x+3*part.side.y)
                if models.has(variant):
                    var model: Dictionary = models[variant]
                    var shift := Transform3D(Basis.IDENTITY,Vector3(px,y,pz)-model.origin)
                    part.copy_model(model.front,shift)
                    part.back.copy_model(model.back,shift)
                    part.bottom.copy_model(model.bottom,shift)
                    continue
            var pine: bool = col.y in [Ids.BIOME_MOUNTAINS, Ids.BIOME_SNOWY]
            var crown: Color = _with_tile(Color("#426137") if pine else Color("#55723a"), Atlas.LEAVES_PINE if pine else Atlas.LEAVES)
            if col.y == Ids.BIOME_CHERRY:
                crown = _with_tile(Color("#ba7894"), Atlas.CHERRY_LEAVES)
            elif col.y == Ids.BIOME_AUTUMN:
                crown = _with_tile(Color("#c3622e"), Atlas.MAPLE_AMBER if seed_value % 2 else Atlas.MAPLE_SCARLET)
            elif col.y == Ids.BIOME_SWAMP:
                crown = _with_tile(Color("#396449"), Atlas.LEAVES)
            var bark: Color = _with_tile(Color("#614934"), Atlas.PINE_LOG_SIDE if pine else DB.icon_tile(Terrain.forest_log(col.y,seed_value)))
            if col.y == Ids.BIOME_CHERRY:
                bark = _with_tile(Color("#764339"), Atlas.CHERRY_LOG)
            var top := y + height
            var tint := 0 if col.y == Ids.BIOME_CHERRY else col.y
            if col.y == Ids.BIOME_FUNGI:
                bark = _with_tile(Color("#d1b69c"), Atlas.MUSHROOM_STEM)
                crown = _with_tile(Color("#a63835"), Atlas.MUSHROOM_CAP)
            _box(px, pz, y, 1, height, bark)
            if pine:
                _box(px-2,pz-2,y+2,5,height-4,crown,tint)
                _box(px-1,pz-1,top-2,3,2,crown,tint)
                _box(px,pz,top,1,1,crown,tint)
            elif col.y in [Ids.BIOME_SAVANNA, Ids.BIOME_SWAMP]:
                _box(px-3,pz-3,top-1,7,1,crown,tint)
                _box(px-2,pz-2,top,5,1,crown,tint)
            elif col.y == Ids.BIOME_CHERRY:
                _box(px-3,pz-3,top-2,7,3,crown)
                _box(px-1,pz-1,top+1,3,1,crown)
            elif col.y == Ids.BIOME_FUNGI:
                _box(px-2,pz-2,top,5,1,crown)
                _box(px-1,pz-1,top+1,3,1,crown)
            else:
                _box(px-2,pz-2,top-3,5,2,crown,tint)
                _box(px-1,pz-1,top-1,3,2,crown,tint)
            if part != null and not models.has(variant):
                models[variant] = {"origin":Vector3(px,y,pz),"front":part.model_from(before),
                    "back":part.back.model_from(back_start),"bottom":part.bottom.model_from(bottom_start)}


func _box(x: int, z: int, y: int, size: int, height: int, color: Color, tint: int = 0) -> void:
    var right: int = x + size
    var far: int = z + size
    var top: int = y + height
    _quad(Vector3(x,top,z), Vector3(right,top,z), Vector3(right,top,far), Vector3(x,top,far), color, 2, tint)
    if size > 1:
        _quad(Vector3(x,y,far), Vector3(right,y,far), Vector3(right,y,z), Vector3(x,y,z), color, 2, tint+16)
    var dark: Color = Color(color.r * 0.78, color.g * 0.78, color.b * 0.78, color.a)
    _wall_face(Vector2(x,z), Vector2(x,far), y, top, dark, 0, tint)
    _wall_face(Vector2(right,far), Vector2(right,z), y, top, dark, 0, tint)
    _wall_face(Vector2(right,z), Vector2(x,z), y, top, dark, 1, tint)
    _wall_face(Vector2(x,far), Vector2(right,far), y, top, dark, 1, tint)


static func _with_tile(color: Color, tile: int) -> Color:
    return Color(color.r, color.g, color.b, float(tile) / 255.0)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, axis: int = 2, tint: int = 0) -> void:
    var face := Vector2(axis, tint)
    # Normais internas para manter a face vertical no chunk que a emitiu.
    if axis < 2:
        var inward := (b-a).cross(c-a)
        face.x += 0.125 * signf(inward.x if axis == 0 else inward.z)
    if sectors.is_empty():
        _append_face(_vertices,_colors,_uv,a,b,c,d,color,face)
    else:
        var width := SIZE >> _shift
        var x := clampi(int(a.x+c.x) >> (_shift+1),0,width-1)
        var z := clampi(int(a.z+c.z) >> (_shift+1),0,width-1)
        var part: Sector = sectors[x+width*z]
        var batch: Faces = part
        if axis < 2 and (face.x-axis)*part.side[axis] > 0.0:
            batch = part.back
        elif axis == 2 and (c-a).cross(b-a).y < 0.0:
            batch = part.bottom
        _append_face(batch.v,batch.colors,batch.uv,a,b,c,d,color,face)


# Sem construir quatro Arrays e quatro PackedArrays temporários a cada face.
func _append_face(v: PackedVector3Array, colors: PackedColorArray, uv: PackedVector2Array,
        a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, face: Vector2) -> void:
    v.append(a)
    v.append(b)
    v.append(c)
    v.append(d)
    for corner in range(4):
        colors.append(color)
        uv.append(face)
    if _batching:
        return
    # A montagem sem partição permanece como referência independente.
    var i := v.size()-4
    _indices.append(i)
    _indices.append(i+1)
    _indices.append(i+2)
    _indices.append(i)
    _indices.append(i+2)
    _indices.append(i+3)
