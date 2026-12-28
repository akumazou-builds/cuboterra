extends RefCounted
## Gera as malhas de cada seção (16x16x16) de um chunk: remoção de faces ocultas, oclusão ambiente
## por vértice, luz do céu, luz de tochas e cor de bioma. Roda em threads de trabalho (somente dados).
## Entrada: arrays "acolchoados" 18 x 130 x 18 (borda de 1 bloco vinda dos chunks vizinhos).

const Ids = preload("res://scripts/core/ids.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")
const Geo = preload("res://scripts/voxel/voxel_geometry.gd")

const BiomeAtlas = preload("res://scripts/voxel/texture_atlas.gd")
const PLANE := 324
const ROW := 18
const PETAL_CENTERS := [
    Vector2(.45,.44), Vector2(.81,.71), Vector2(.19,.20), Vector2(.24,.81),
    Vector2(.74,.19), Vector2(.14,.51), Vector2(.55,.83)
]
const PETAL_CORNERS := [
    Vector2(-.5,0), Vector2(-.1,-.5), Vector2(.4,-.5),
    Vector2(.5,.1), Vector2(.15,.5), Vector2(-.22,.4)
]
const PETAL_TRIANGLES := [0,1,2, 0,2,3, 0,3,4, 0,4,5]
const AO_LEVELS: Array = [0.5, 0.68, 0.84, 1.0]

static var SKY_HARD: PackedFloat32Array = _make_sky_table(0.5, 0.07, 0.03)
static var SKY_SOFT: PackedFloat32Array = _make_sky_table(0.92, 0.06, 0.25)

var _ov := PackedVector3Array()
var _ouv := PackedVector2Array()
var _oc := PackedColorArray()
var _oi := PackedInt32Array()
var occluder_tiles := PackedByteArray()
var transparent_leaves := false
var _occluder_indices := PackedInt32Array()
var _water_only := true
var underground := false
var wood_axes := {}
var wood_base := 0
var _tv := PackedVector3Array()
var _tuv := PackedVector2Array()
var _tc := PackedColorArray()
var _ti := PackedInt32Array()
var _torches := PackedInt32Array()


static func _make_sky_table(start: float, slope: float, floor_v: float) -> PackedFloat32Array:
    var t := PackedFloat32Array()
    t.resize(130)
    for d in range(130):
        t[d] = maxf(floor_v, start - slope * float(d))
    return t


## Monta o array de blocos 18 x 130 x 18 (índice = (x+1) + (z+1)*18 + (y+1)*324).
static func build_padded(own: PackedByteArray, xm: PackedByteArray, xp: PackedByteArray, zm: PackedByteArray, zp: PackedByteArray, first: int = 0, last: int = 127, offset_y := 0) -> PackedByteArray:
    var pad := PackedByteArray()
    # resize inicializa o espaço com zeros. Manter os índices absolutos de Y.
    pad.resize((first + 1) * PLANE)
    for y in range(first, last + 1):
        var yo: int = (y+offset_y) << 8
        pad.append(0)
        pad.append_array(zm.slice(yo + 240, yo + 256))
        pad.append(0)
        for z in range(16):
            var o: int = (z << 4) + yo
            pad.append(xm[o + 15])
            pad.append_array(own.slice(o, o + 16))
            pad.append(xp[o])
        pad.append(0)
        pad.append_array(zp.slice(yo, yo + 16))
        pad.append(0)
    pad.resize(130 * PLANE)
    return pad


## Mapa de alturas 18 x 18 (índice = (x+1) + (z+1)*18).
static func build_padded_heights(c: PackedByteArray, xm: PackedByteArray, xp: PackedByteArray, zm: PackedByteArray, zp: PackedByteArray) -> PackedByteArray:
    var out := PackedByteArray()
    out.append(0)
    out.append_array(zm.slice(240, 256))
    out.append(0)
    for z in range(16):
        out.append(xm[15 + (z << 4)])
        out.append_array(c.slice(z << 4, (z << 4) + 16))
        out.append(xp[z << 4])
    out.append(0)
    out.append_array(zp.slice(0, 16))
    out.append(0)
    return out


func _reset_arrays() -> void:
    _water_only = true
    _ov = PackedVector3Array()
    _ouv = PackedVector2Array()
    _oc = PackedColorArray()
    _oi = PackedInt32Array()
    _occluder_indices = PackedInt32Array()
    _tv = PackedVector3Array()
    _tuv = PackedVector2Array()
    _tc = PackedColorArray()
    _ti = PackedInt32Array()


## Retorna uma lista de {"sy": int, "o": [v, uv, cor, idx] | null, "t": [...] | null}.
func mesh_chunk(pad: PackedByteArray, hard: PackedByteArray, soft: PackedByteArray, biomes: PackedByteArray, torches: PackedInt32Array, ox: int, oz: int, mask: int, ymax: int, use_ao: bool, surface_only: bool = false, section_order: Array[int] = [], surface_floor := PackedByteArray()) -> Array:
    _torches = PackedInt32Array()
    var min_y: int = 0
    if surface_only:
        if surface_floor.is_empty():
            surface_floor = _surface_floor(hard)
        min_y = 127
        for y in surface_floor:
            min_y = mini(min_y, y)
    var out: Array = []
    var order: Array = range(8) if section_order.is_empty() else section_order
    for sy: int in order:
        if (mask & (1 << sy)) == 0:
            continue
        if sy * 16 > ymax or sy * 16 + 15 < min_y:
            out.append({"sy": sy, "o": null, "t": null})
            continue
        # A luz de um fungo subterrâneo nunca alcança uma seção distante.
        _torches.clear()
        for i in range(0,torches.size(),3):
            if torches[i+1] >= sy*16-11 and torches[i+1] <= sy*16+26:
                _torches.append(torches[i])
                _torches.append(torches[i+1])
                _torches.append(torches[i+2])
        _reset_arrays()
        _mesh_section(sy, pad, hard, soft, biomes, ox, oz, use_ao, surface_floor, min_y, ymax)
        var o = null
        var t = null
        if _ov.size() > 0:
            o = [_ov, _ouv, _oc, _oi]
        if _tv.size() > 0:
            if _water_only and _tv.size() >= 8:
                _merge_water()
            t = [_tv, _tuv, _tc, _ti]
        out.append({"sy": sy, "o": o, "t": t, "occlusion": _occluder_indices})
    return out


## Mantém o topo e a faixa que pode formar uma encosta exposta acima da coluna vizinha.
static func _surface_floor(hard: PackedByteArray) -> PackedByteArray:
    var floor_by_column := PackedByteArray()
    floor_by_column.resize(256)
    for z in range(16):
        for x in range(16):
            var i: int = (z + 1) * ROW + x + 1
            var neighbor: int = mini(mini(hard[i - 1], hard[i + 1]), mini(hard[i - ROW], hard[i + ROW]))
            floor_by_column[x + (z << 4)] = mini(hard[i], neighbor + 1)
    return floor_by_column


func _sky(th: int, ts: int, ny: int) -> float:
    var s: float = 1.0
    if ny <= th:
        s = SKY_HARD[th - ny]
    if ny <= ts:
        var s2: float = SKY_SOFT[ts - ny]
        if s2 < s:
            s = s2
    return s


func _block_light(wx: int, wy: int, wz: int) -> float:
    var best: float = 0.0
    var n: int = _torches.size()
    var i: int = 0
    while i < n:
        var dx: int = wx - _torches[i]
        var dy: int = wy - _torches[i + 1]
        var dz: int = wz - _torches[i + 2]
        var d2: int = dx * dx + dy * dy + dz * dz
        if d2 < 100:
            var v: float = 1.0 - sqrt(float(d2)) / 10.0
            if v > best:
                best = v
        i += 3
    return best


func _ao(pad: PackedByteArray, idx: int, k: int, opaque_tbl: PackedByteArray, s1_t: Array, s2_t: Array, c_t: Array) -> int:
    var o1: int = s1_t[k]
    var o2: int = s2_t[k]
    var o3: int = c_t[k]
    var s1: int = opaque_tbl[pad[idx + o1]]
    var s2: int = opaque_tbl[pad[idx + o2]]
    var cc: int = opaque_tbl[pad[idx + o3]]
    if s1 == 1 and s2 == 1:
        return 0
    return 3 - (s1 + s2 + cc)


func _mesh_section(sy: int, pad: PackedByteArray, hard: PackedByteArray, soft: PackedByteArray, biomes: PackedByteArray, ox: int, oz: int, use_ao: bool, surface_floor: PackedByteArray, min_y: int, ymax: int) -> void:
    var shape_tbl: PackedByteArray = BlockDB.SHAPE
    var opaque_tbl: PackedByteArray = BlockDB.OPAQUE
    var hard_tbl: PackedByteArray = BlockDB.HARD_BLOCK
    var tinted_tbl: PackedByteArray = BlockDB.TINTED
    var tiles: PackedInt32Array = BlockDB.TILES
    var rects: Array = Geo.RECTS
    var f_off: Array = Geo.FACE_OFF
    var f_dx: Array = Geo.FACE_DX
    var f_dy: Array = Geo.FACE_DY
    var f_dz: Array = Geo.FACE_DZ
    var f_shade: Array = Geo.FACE_SHADE
    var ao_s1: Array = Geo.AO_S1
    var ao_s2: Array = Geo.AO_S2
    var ao_c: Array = Geo.AO_C
    var have_torches: bool = _torches.size() > 0

    # A malha usa Y local; o nó da seção aplica a altura sy * 16.
    var base_y: int = sy * 16
    var surface_only: bool = not surface_floor.is_empty()
    for y in range(maxi(base_y, min_y), mini(base_y + 15, ymax) + 1):
        var ly: int = y - base_y
        var py: int = (y + 1) * PLANE
        for z in range(16):
            var prow: int = py + (z + 1) * ROW + 1
            for x in range(16):
                if surface_only and y < surface_floor[x + (z << 4)]:
                    continue
                var idx: int = prow + x
                var b: int = pad[idx]
                if b == 0:
                    continue
                var shape: int = shape_tbl[b]
                if Ids.is_petal(b):
                    var column := x + 1 + (z + 1) * ROW
                    var sun := _sky(hard[column], soft[column], y)
                    var light := _block_light(ox+x, y, oz+z) if have_torches else 0.0
                    _petals(b, Vector3(x,ly,z), ox+x, oz+z, rects[tiles[b*3]], Color(sun,light,1,0))
                    continue
                if shape == BlockDB.SHAPE_DETAIL:
                    var ci_detail := x + 1 + (z + 1) * ROW
                    var sky_detail := _sky(hard[ci_detail], soft[ci_detail], y)
                    var light_detail := _block_light(ox+x, y, oz+z) if have_torches else 0.0
                    _detail(b, Vector3(x,ly,z), sky_detail, light_detail, rects[tiles[b*3+2]], pad, idx)
                    continue
                if shape == BlockDB.SHAPE_CROSS:
                    _emit_cross(b, x, y, ly, z, hard, soft, biomes, ox, oz, have_torches, tiles, rects, tinted_tbl)
                    continue
                var axis := 0
                if not wood_axes.is_empty() and b in Ids.ORIENTABLE_WOOD:
                    axis = wood_axes.get(x+(z<<4)+((y+wood_base)*256),0)
                var is_liquid: bool = shape == BlockDB.SHAPE_LIQUID
                var trans: bool = is_liquid or shape == BlockDB.SHAPE_GLASS
                var ytop: float = 1.0
                var is_layer: bool = shape == BlockDB.SHAPE_LAYER
                if is_liquid:
                    ytop = _water_top(pad, idx)
                elif is_layer:
                    ytop = Ids.layer_height(b)
                var tint: float = 0.0
                if tinted_tbl[b] == 1:
                    tint = float(biomes[x + (z << 4)]) / 16.0
                for f in range(6):
                    var off: int = f_off[f]
                    var nb: int = pad[idx + off]
                    var ybottom: float = 0.0
                    if opaque_tbl[nb] == 1:
                        # As frestas podem revelar um tronco ou o chão. Faces
                        # internas entre dois blocos de folhas continuam ocultas.
                        if not transparent_leaves or hard_tbl[nb] == 1 or (opaque_tbl[b] == 1 and hard_tbl[b] == 0):
                            continue
                    if is_liquid and Ids.is_water(nb):
                        continue
                    elif is_layer and Ids.is_layer(nb) and f != 2 and f != 3:
                        ybottom = Ids.layer_height(nb)
                        if ybottom >= ytop:
                            continue
                    elif trans and not is_liquid and nb == b:
                        continue
                    var nx: int = x + int(f_dx[f])
                    var ny: int = y + int(f_dy[f])
                    var nz: int = z + int(f_dz[f])
                    var ci: int = (nx + 1) + (nz + 1) * ROW
                    var sky: float = _sky(hard[ci], soft[ci], ny)
                    var blk: float = 0.0
                    if have_torches:
                        blk = _block_light(ox + nx, ny, oz + nz)
                    var shade: float = f_shade[f]
                    var tile: int = tiles[b * 3 + 2]
                    var turn := false
                    if axis:
                        # Faces ±X, ±Y, ±Z nessa ordem. O veio acompanha o eixo.
                        if (axis == 1 and f < 2) or (axis == 2 and f >= 4):
                            tile = tiles[b * 3] if b != Ids.CHERRY_LOG else tiles[Ids.LOG_OAK*3]
                        else:
                            turn = axis == 1 or f < 2
                    elif f == 2:
                        tile = tiles[b * 3]
                    elif f == 3:
                        tile = tiles[b * 3 + 1]
                    if b == Ids.LEAVES and biomes[x + (z << 4)] == Ids.BIOME_AUTUMN:
                        tile = BiomeAtlas.MAPLE_AMBER if (((ox+x) >> 2) + ((oz+z) >> 2)) % 2 == 0 else BiomeAtlas.MAPLE_SCARLET
                    if underground and b == Ids.DEEP_LAVA:
                        tile = 365
                    # Meio passo no canal de bioma marca apenas solo sob folhas.
                    # A água e os tetos opacos não devem receber manchas solares.
                    var face_tint := tint
                    if f == 2 and b == Ids.GRASS and hard[ci] == y and soft[ci] > y+1:
                        var top_id := pad[idx+(soft[ci]-y)*PLANE]
                        if top_id in BlockDB.FOLIAGE:
                            face_tint += 1.0/32.0
                    var rect: Rect2 = rects[tile]
                    # As copas têm frestas menores do que a grade de oclusão.
                    var occludes := not occluder_tiles.is_empty() and hard_tbl[b] != 0 and occluder_tiles[tile] != 0
                    if trans:
                        var alpha: float = (.62 if b == Ids.WATER else .56) if is_liquid else 1.0
                        var ct := Color(sky, blk, shade, alpha)
                        if _water_only and (b != Ids.WATER or f != 2 or (not _tv.is_empty()
                                and (_tc[0] != ct or not is_equal_approx(_tv[0].y, ly+ytop)))):
                            _water_only = false
                        _emit_face(true, f, x, ly, z, rect, ct, ct, ct, ct, ytop, false, ybottom)
                        if is_liquid and b != Ids.WATER and f != 3:
                            _slope(pad,idx,x,ly,z)
                    elif use_ao:
                        var k0: int = f * 4
                        var a0: int = _ao(pad, idx, k0, opaque_tbl, ao_s1, ao_s2, ao_c)
                        var a1: int = _ao(pad, idx, k0 + 1, opaque_tbl, ao_s1, ao_s2, ao_c)
                        var a2: int = _ao(pad, idx, k0 + 2, opaque_tbl, ao_s1, ao_s2, ao_c)
                        var a3: int = _ao(pad, idx, k0 + 3, opaque_tbl, ao_s1, ao_s2, ao_c)
                        var c0 := Color(sky, blk, shade * float(AO_LEVELS[a0]), face_tint)
                        var c1 := Color(sky, blk, shade * float(AO_LEVELS[a1]), face_tint)
                        var c2 := Color(sky, blk, shade * float(AO_LEVELS[a2]), face_tint)
                        var c3 := Color(sky, blk, shade * float(AO_LEVELS[a3]), face_tint)
                        _emit_face(false, f, x, ly, z, rect, c0, c1, c2, c3, ytop, (a1 + a3) > (a0 + a2), ybottom, occludes, turn)
                    else:
                        var cn := Color(sky, blk, shade, face_tint)
                        _emit_face(false, f, x, ly, z, rect, cn, cn, cn, cn, ytop, false, ybottom, occludes, turn)


# A ordem é estável. Cada estágio acrescenta só uma folha à superfície.
func _petals(id: int, at: Vector3, wx: int, wz: int, rect: Rect2, color: Color) -> void:
    var pattern := (wx * 73) ^ (wz * 151)
    for i in range(Ids.petal_count(id)):
        var center: Vector2 = PETAL_CENTERS[i]
        if pattern & 1:
            center.x = 1.0 - center.x
        if pattern & 2:
            center.y = 1.0 - center.y
        var angle := float((pattern + i * 5) & 15) * TAU / 16.0
        var axis := Vector2.from_angle(angle) * 0.20
        var across := Vector2(-axis.y, axis.x) * 0.65
        var start := _ov.size()
        for corner: Vector2 in PETAL_CORNERS:
            var point := center + axis * corner.x + across * corner.y
            _ov.append(at + Vector3(point.x, 0.009, point.y))
            _ouv.append(rect.position + rect.size * (corner + Vector2(.5,.5)))
            _oc.append(color)
        for index: int in PETAL_TRIANGLES:
            _oi.append(start + index)


# Só entra aqui uma superfície inteira de topos de água parada, na mesma
# altura e luz. Vidro, cascatas e laterais mantêm a ordem original.
func _merge_water() -> void:
    var grid := PackedByteArray()
    grid.resize(256)
    for i in range(0,_tv.size(),4):
        var point := _tv[i]
        grid[int(point.z)*16+int(point.x)] = 1
    var y := _tv[0].y
    var color := _tc[0]
    _tv.clear()
    _tuv.clear()
    _tc.clear()
    _ti.clear()
    for cell in 256:
        if grid[cell] == 0:
            continue
        var x := cell & 15
        var z := cell >> 4
        var width := 1
        while x+width < 16 and grid[cell+width]:
            width += 1
        var depth := 0
        while z+depth < 16:
            var row := cell+depth*16
            var valid := true
            for dx in width:
                if not grid[row+dx]:
                    valid = false
                    break
            if not valid:
                break
            for dx in width:
                grid[row+dx] = 0
            depth += 1
        var base := _tv.size()
        for v: Vector3 in Geo.FACE_VERTS[2]:
            _tv.append(Vector3(x+v.x*width,y,z+v.z*depth))
            _tuv.append(Vector2(-1.0-v.x*width,v.z*depth))
            _tc.append(color)
        _ti.append_array(PackedInt32Array([base,base+1,base+2,base,base+2,base+3]))


func _water_top(pad: PackedByteArray, index: int) -> float:
    return 1.0 if Ids.is_water(pad[index + PLANE]) else Ids.water_height(pad[index])


# Mesma altura em todos os vértices que compartilham o canto. A fonte
# permanece plana e mesclável. As faces laterais seguem a mesma borda.
func _slope(pad: PackedByteArray, idx: int, x: int, y: int, z: int) -> void:
    for j in range(_tv.size()-4,_tv.size()):
        var p := _tv[j]
        if p.y <= y:
            continue
        var corner := idx + int(p.x)-x-1 + (int(p.z)-z-1)*ROW
        var total := 0.0
        var count := 0
        var fixed := 0.0
        for d: int in [0,1,ROW,ROW+1]:
            var id := pad[corner+d]
            if not Ids.is_water(id):
                continue
            var height := _water_top(pad,corner+d)
            if id == Ids.WATER:
                fixed = height
                break
            if height >= 1.:
                fixed = 1.
            total += height
            count += 1
        p.y = y + (fixed if fixed > 0 else total/maxi(1,count))
        _tv[j] = p


func _emit_face(trans: bool, f: int, x: int, y: int, z: int, rect: Rect2, c0: Color, c1: Color, c2: Color, c3: Color, ytop: float, flip: bool, ybottom: float, occludes := false, turn := false) -> void:
    var fv: Array = Geo.FACE_VERTS[f]
    var fu: Array = Geo.FACE_UVS[f]
    var fx: float = float(x)
    var fy: float = float(y)
    var fz: float = float(z)
    var cs: Array = [c0, c1, c2, c3]
    var base := _tv.size() if trans else _ov.size()
    for k in range(4):
        var v: Vector3 = fv[k]
        var u: Vector2 = fu[(k+1)&3] if turn else fu[k]
        var vertex := Vector3(fx + v.x, fy + lerpf(ybottom, ytop, v.y), fz + v.z)
        var uv := rect.position + u * rect.size
        if trans:
            _tv.push_back(vertex)
            _tuv.push_back(uv)
            _tc.push_back(cs[k])
        else:
            _ov.push_back(vertex)
            _ouv.push_back(uv)
            _oc.push_back(cs[k])
    var indices := PackedInt32Array([base + 1, base + 2, base + 3, base + 1, base + 3, base]) if flip else PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3])
    if trans:
        _ti.append_array(indices)
    else:
        _oi.append_array(indices)
        if occludes:
            _occluder_indices.append_array(indices)


## Plantas e tochas: dois planos diagonais de dupla face.
func _emit_cross(b: int, x: int, y: int, local_y: int, z: int, hard: PackedByteArray, soft: PackedByteArray, biomes: PackedByteArray, ox: int, oz: int, have_torches: bool, tiles: PackedInt32Array, rects: Array, tinted_tbl: PackedByteArray) -> void:
    var ci: int = (x + 1) + (z + 1) * ROW
    var sky: float = _sky(hard[ci], soft[ci], y)
    var blk: float = 0.0
    if have_torches:
        blk = _block_light(ox + x, y, oz + z)
    var tint: float = 0.0
    if tinted_tbl[b] == 1:
        tint = float(biomes[x + (z << 4)]) / 16.0
    var col := Color(sky, blk, 1.0, tint)
    if b == Ids.TORCH:
        col = Color(0.0, 1.0, 1.0, 0.0)
    var rect: Rect2 = rects[tiles[b * 3 + 2]]
    if b == Ids.FLOWER_RED and biomes[x + (z << 4)] == Ids.BIOME_LAVENDER:
        rect = rects[BiomeAtlas.LAVENDER]
    var fx: float = float(x)
    var fy: float = float(local_y)
    var fz: float = float(z)
    var qa: Array = [Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 1), Vector3(1, 0, 1)]
    var qb: Array = [Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 1), Vector3(0, 0, 1)]
    var uvs4: Array = [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)]
    var quads: Array = [qa, qb]
    for q in quads:
        var qbase: int = _ov.size()
        for k in range(4):
            var v: Vector3 = q[k]
            var u: Vector2 = uvs4[k]
            _ov.push_back(Vector3(fx + v.x, fy + v.y, fz + v.z))
            _ouv.push_back(Vector2(rect.position.x + u.x * rect.size.x, rect.position.y + u.y * rect.size.y))
            _oc.push_back(col)
        _oi.append_array(PackedInt32Array([qbase, qbase + 1, qbase + 2, qbase, qbase + 2, qbase + 3, qbase, qbase + 2, qbase + 1, qbase, qbase + 3, qbase + 2]))

const BedPose = preload("res://scripts/voxel/bed_pose.gd")


# Peças pequenas usam as mesmas texturas e o mesmo lote opaco da seção.
func _detail(b: int, at: Vector3, sky: float, light: float, rect: Rect2, pad: PackedByteArray, idx: int) -> void:
    var parts: Array[AABB] = []
    var bed_direction := -1
    var foot := b >= Ids.BED_END and b <= Ids.LAST_STATE
    if foot:
        bed_direction = b - Ids.BED_END
    elif b == Ids.BED:
        for i in range(4):
            if pad[idx+Geo.FACE_OFF[[0,1,4,5][i]]] == Ids.BED_END+i:
                bed_direction = i
                break
    var form := b
    if Ids.is_stair(b):
        form = Ids.STAIRS
    elif b >= Ids.RAILS and b < Ids.FLOORS:
        form = Ids.FENCE
    elif b >= Ids.PILLARS and b < Ids.RAILS:
        form = Ids.PILLARS
    match form:
        Ids.PILLARS:
            parts.append(AABB(Vector3(.05,0,.05),Vector3(.9,.15,.9)))
            parts.append(AABB(Vector3(.17,.15,.17),Vector3(.66,.7,.66)))
            parts.append(AABB(Vector3(.05,.85,.05),Vector3(.9,.15,.9)))
        Ids.FALLEN_NUT:
            parts.append(AABB(Vector3(.42,0,.42),Vector3(.16,.13,.16)))
            parts.append(AABB(Vector3(.39,.13,.39),Vector3(.22,.06,.22)))
        Ids.BED_END, Ids.BED_END+1, Ids.BED_END+2, Ids.BED_END+3:
            parts.append(AABB(Vector3(.06,.13,0),Vector3(.88,.10,.97)))
            for dx in [.09,.80]:
                parts.append(AABB(Vector3(dx,0,.80),Vector3(.11,.13,.11)))
            parts.append(AABB(Vector3(.08,.23,0),Vector3(.84,.18,.97)))
            parts.append(AABB(Vector3(.06,0,.93),Vector3(.88,.43,.07)))
        Ids.BED:
            # Estrado, cabeceira, quatro pés, colcha e travesseiro dentro da colisão antiga.
            parts.append(AABB(Vector3(.06,.13,.03),Vector3(.88,.10,.94)))
            parts.append(AABB(Vector3(.06,0,.01),Vector3(.88,.50,.07)))
            for dx in [.09,.80]:
                for dz in [.09,.80]:
                    parts.append(AABB(Vector3(dx,0,dz),Vector3(.11,.13,.11)))
            parts.append(AABB(Vector3(.08,.23,.08),Vector3(.84,.18,.92 if bed_direction >= 0 else .89)))
            parts.append(AABB(BedPose.PILLOW_AT, BedPose.PILLOW_SIZE))
        Ids.TABLE, Ids.CHAIR, Ids.BENCH:
            var level := 0.84 if b == Ids.TABLE else 0.5
            var thickness := 0.15
            var inset := 0.16 if b == Ids.CHAIR else 0.0
            var depth := 0.18 if b == Ids.BENCH else inset
            parts.append(AABB(Vector3(inset,level-thickness,depth),Vector3(1-2*inset,thickness,1-2*depth)))
            for dx in [inset+0.035, 0.84-inset]:
                for dz in [depth+0.035, 0.84-depth]:
                    parts.append(AABB(Vector3(dx,0,dz),Vector3(0.125,level-thickness,0.125)))
            if b == Ids.CHAIR:
                parts.append(AABB(Vector3(0.16,0.5,0.16),Vector3(0.68,0.5,0.12)))
        Ids.LANTERN:
            parts.append(AABB(Vector3(0.25,0.06,0.25),Vector3(0.5,0.63,0.5)))
            parts.append(AABB(Vector3(0.2,0.69,0.2),Vector3(0.6,0.1,0.6)))
            parts.append(AABB(Vector3(0.42,0.79,0.42),Vector3(0.16,0.21,0.16)))
        Ids.POT:
            parts.append(AABB(Vector3(0.3,0,0.3),Vector3(0.4,0.37,0.4)))
            parts.append(AABB(Vector3(0.25,0.37,0.25),Vector3(0.5,0.12,0.5)))
        Ids.SIGN:
            parts.append(AABB(Vector3(0.44,0,0.44),Vector3(0.12,0.45,0.12)))
            parts.append(AABB(Vector3(0,0.45,0.43),Vector3(1,0.54,0.14)))
        Ids.FENCE:
            parts.append(AABB(Vector3(0.39,0,0.39),Vector3(0.22,1,0.22)))
            for f in [0,1,4,5]:
                var adjacent: int = pad[idx + Geo.FACE_OFF[f]]
                if adjacent != Ids.GATE_OPEN and not BlockDB.is_solid_block(adjacent):
                    continue
                for h in [0.3,0.74]:
                    if f < 2:
                        parts.append(AABB(Vector3(0.61 if f == 0 else 0.0,h,0.43),Vector3(0.39,0.13,0.14)))
                    else:
                        parts.append(AABB(Vector3(0.43,h,0.61 if f == 4 else 0.0),Vector3(0.14,0.13,0.39)))
        Ids.STAIRS:
            parts.append(AABB(Vector3.ZERO,Vector3(1,0.5,1)))
            var high := Ids.stair_direction(b)
            var size := Vector3(.5,.5,1) if high.x != 0 else Vector3(1,.5,.5)
            parts.append(AABB(Vector3(maxi(0,high.x)*.5,.5,maxi(0,high.z)*.5),size))
        _:
            parts.append(BlockDB.selection_box(b))
    for part_index in range(parts.size()):
        var piece: AABB = parts[part_index]
        var uv := rect
        if b == Ids.FALLEN_NUT and part_index == 0:
            uv = Geo.tile_rect(BiomeAtlas.PLANKS)
        if (b == Ids.BED and part_index != 6) or (foot and part_index != 3):
            uv = Geo.tile_rect(BiomeAtlas.SNOW if part_index == 7 else BiomeAtlas.PLANKS)
        if bed_direction >= 0:
            if bed_direction in [1,3]:
                piece.position.z = 1.0 - piece.end.z
            if bed_direction < 2:
                piece = AABB(Vector3(piece.position.z,piece.position.y,piece.position.x),
                    Vector3(piece.size.z,piece.size.y,piece.size.x))
        for face in range(6):
            var start := _ov.size()
            var color := Color(sky, light, Geo.FACE_SHADE[face], 0.0)
            for corner in range(4):
                _ov.append(at + piece.position + piece.size * Geo.FACE_VERTS[face][corner])
                _ouv.append(uv.position + uv.size * Geo.FACE_UVS[face][corner])
                _oc.append(color)
            _oi.append_array(PackedInt32Array([start,start+1,start+2,start,start+2,start+3]))
