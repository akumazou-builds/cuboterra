extends RefCounted
## Gera as malhas de cada seção (16x16x16) de um chunk: remoção de faces ocultas, oclusão ambiente
## por vértice, luz do céu, luz de tochas e cor de bioma. Roda em threads de trabalho (somente dados).
## Entrada: arrays "acolchoados" 18 x 130 x 18 (borda de 1 bloco vinda dos chunks vizinhos).

const Ids = preload("res://scripts/core/ids.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")
const Geo = preload("res://scripts/voxel/voxel_geometry.gd")

const PLANE := 324
const ROW := 18
const AO_LEVELS: Array = [0.5, 0.68, 0.84, 1.0]

static var SKY_HARD: PackedFloat32Array = _make_sky_table(0.5, 0.07, 0.03)
static var SKY_SOFT: PackedFloat32Array = _make_sky_table(0.92, 0.06, 0.25)

var _ov := PackedVector3Array()
var _ouv := PackedVector2Array()
var _oc := PackedColorArray()
var _oi := PackedInt32Array()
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
static func build_padded(own: PackedByteArray, xm: PackedByteArray, xp: PackedByteArray, zm: PackedByteArray, zp: PackedByteArray) -> PackedByteArray:
    var pad := PackedByteArray()
    var zero_row := PackedByteArray()
    zero_row.resize(ROW)
    for i in range(ROW):
        pad.append_array(zero_row)
    for y in range(128):
        var yo: int = y << 8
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
    for i in range(ROW):
        pad.append_array(zero_row)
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
    _ov = PackedVector3Array()
    _ouv = PackedVector2Array()
    _oc = PackedColorArray()
    _oi = PackedInt32Array()
    _tv = PackedVector3Array()
    _tuv = PackedVector2Array()
    _tc = PackedColorArray()
    _ti = PackedInt32Array()


## Retorna uma lista de {"sy": int, "o": [v, uv, cor, idx] | null, "t": [...] | null}.
func mesh_chunk(pad: PackedByteArray, hard: PackedByteArray, soft: PackedByteArray, biomes: PackedByteArray, torches: PackedInt32Array, ox: int, oz: int, mask: int, ymax: int, use_ao: bool, surface_only: bool = false, section_order: Array[int] = []) -> Array:
    _torches = torches
    var surface_floor := PackedByteArray()
    var min_y: int = 0
    if surface_only:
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
        _reset_arrays()
        _mesh_section(sy, pad, hard, soft, biomes, ox, oz, use_ao, surface_floor, min_y, ymax)
        var o = null
        var t = null
        if _ov.size() > 0:
            o = [_ov, _ouv, _oc, _oi]
        if _tv.size() > 0:
            t = [_tv, _tuv, _tc, _ti]
        out.append({"sy": sy, "o": o, "t": t})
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
                if shape == BlockDB.SHAPE_CROSS:
                    _emit_cross(b, x, y, ly, z, hard, soft, biomes, ox, oz, have_torches, tiles, rects, tinted_tbl)
                    continue
                var is_liquid: bool = shape == BlockDB.SHAPE_LIQUID
                var trans: bool = is_liquid or shape == BlockDB.SHAPE_GLASS
                var ytop: float = 1.0
                var is_layer: bool = shape == BlockDB.SHAPE_LAYER
                if is_liquid:
                    ytop = _water_top(pad, idx)
                elif is_layer:
                    ytop = Ids.snow_height(b)
                var tint: float = 0.0
                if tinted_tbl[b] == 1:
                    tint = float(biomes[x + (z << 4)]) / 8.0
                for f in range(6):
                    var off: int = f_off[f]
                    var nb: int = pad[idx + off]
                    var ybottom: float = 0.0
                    if opaque_tbl[nb] == 1:
                        continue
                    if is_liquid and Ids.is_water(nb):
                        if f == 2 or f == 3:
                            continue
                        ybottom = _water_top(pad, idx + off)
                        if ybottom >= ytop:
                            continue
                    elif is_layer and Ids.is_snow_layer(nb) and f != 2 and f != 3:
                        ybottom = Ids.snow_height(nb)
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
                    if f == 2:
                        tile = tiles[b * 3]
                    elif f == 3:
                        tile = tiles[b * 3 + 1]
                    var rect: Rect2 = rects[tile]
                    if trans:
                        var alpha: float = 0.62 if is_liquid else 1.0
                        var ct := Color(sky, blk, shade, alpha)
                        _emit_face(true, f, x, ly, z, rect, ct, ct, ct, ct, ytop, false, ybottom)
                    elif use_ao:
                        var k0: int = f * 4
                        var a0: int = _ao(pad, idx, k0, opaque_tbl, ao_s1, ao_s2, ao_c)
                        var a1: int = _ao(pad, idx, k0 + 1, opaque_tbl, ao_s1, ao_s2, ao_c)
                        var a2: int = _ao(pad, idx, k0 + 2, opaque_tbl, ao_s1, ao_s2, ao_c)
                        var a3: int = _ao(pad, idx, k0 + 3, opaque_tbl, ao_s1, ao_s2, ao_c)
                        var c0 := Color(sky, blk, shade * float(AO_LEVELS[a0]), tint)
                        var c1 := Color(sky, blk, shade * float(AO_LEVELS[a1]), tint)
                        var c2 := Color(sky, blk, shade * float(AO_LEVELS[a2]), tint)
                        var c3 := Color(sky, blk, shade * float(AO_LEVELS[a3]), tint)
                        _emit_face(false, f, x, ly, z, rect, c0, c1, c2, c3, ytop, (a1 + a3) > (a0 + a2), ybottom)
                    else:
                        var cn := Color(sky, blk, shade, tint)
                        _emit_face(false, f, x, ly, z, rect, cn, cn, cn, cn, ytop, false, ybottom)


func _water_top(pad: PackedByteArray, index: int) -> float:
    return 1.0 if Ids.is_water(pad[index + PLANE]) else Ids.water_height(pad[index])


func _emit_face(trans: bool, f: int, x: int, y: int, z: int, rect: Rect2, c0: Color, c1: Color, c2: Color, c3: Color, ytop: float, flip: bool, ybottom: float) -> void:
    var fv: Array = Geo.FACE_VERTS[f]
    var fu: Array = Geo.FACE_UVS[f]
    var fx: float = float(x)
    var fy: float = float(y)
    var fz: float = float(z)
    var cs: Array = [c0, c1, c2, c3]
    if trans:
        var base: int = _tv.size()
        for k in range(4):
            var v: Vector3 = fv[k]
            var u: Vector2 = fu[k]
            _tv.push_back(Vector3(fx + v.x, fy + lerpf(ybottom, ytop, v.y), fz + v.z))
            _tuv.push_back(Vector2(rect.position.x + u.x * rect.size.x, rect.position.y + u.y * rect.size.y))
            _tc.push_back(cs[k])
        if flip:
            _ti.append_array(PackedInt32Array([base + 1, base + 2, base + 3, base + 1, base + 3, base]))
        else:
            _ti.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
    else:
        var base2: int = _ov.size()
        for k in range(4):
            var v2: Vector3 = fv[k]
            var u2: Vector2 = fu[k]
            _ov.push_back(Vector3(fx + v2.x, fy + lerpf(ybottom, ytop, v2.y), fz + v2.z))
            _ouv.push_back(Vector2(rect.position.x + u2.x * rect.size.x, rect.position.y + u2.y * rect.size.y))
            _oc.push_back(cs[k])
        if flip:
            _oi.append_array(PackedInt32Array([base2 + 1, base2 + 2, base2 + 3, base2 + 1, base2 + 3, base2]))
        else:
            _oi.append_array(PackedInt32Array([base2, base2 + 1, base2 + 2, base2, base2 + 2, base2 + 3]))


## Plantas e tochas: dois planos diagonais de dupla face.
func _emit_cross(b: int, x: int, y: int, local_y: int, z: int, hard: PackedByteArray, soft: PackedByteArray, biomes: PackedByteArray, ox: int, oz: int, have_torches: bool, tiles: PackedInt32Array, rects: Array, tinted_tbl: PackedByteArray) -> void:
    var ci: int = (x + 1) + (z + 1) * ROW
    var sky: float = _sky(hard[ci], soft[ci], y)
    var blk: float = 0.0
    if have_torches:
        blk = _block_light(ox + x, y, oz + z)
    var tint: float = 0.0
    if tinted_tbl[b] == 1:
        tint = float(biomes[x + (z << 4)]) / 8.0
    var col := Color(sky, blk, 1.0, tint)
    if b == Ids.TORCH:
        col = Color(0.0, 1.0, 1.0, 0.0)
    var rect: Rect2 = rects[tiles[b * 3 + 2]]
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
