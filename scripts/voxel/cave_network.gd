extends RefCounted
## Um salão por região de 128×128 e galerias que unem vizinhos cardinais.
## Estado exclusivamente local ao worker. As coordenadas das curvas são
## relativas ao chunk para manter a precisão longe da origem.

const Ids = preload("res://scripts/core/ids.gd")
const REGION := 128
const ROOF := 8


static func _mix(rx: int, rz: int, world_seed: int) -> int:
    var h := (rx * 374761393 + rz * 668265263 + world_seed * 2246822519) & 0xffffffff
    h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff
    return h ^ (h >> 16)


## A margem de 40 blocos contém o salão e a curva transversal das galerias.
static func center(rx: int, rz: int, world_seed: int) -> Vector3i:
    var h := _mix(rx, rz, world_seed)
    return Vector3i(rx * REGION + 40 + h % 49, 13 + ((h >> 8) % 13),
            rz * REGION + 40 + ((h >> 16) % 49))


## Chamar após preencher as colunas naturais e antes de sortear os veios.
## Cada trecho segue a mesma ordem canônica nos dois lados de uma divisa.
static func carve(blocks: PackedByteArray, hmap: PackedInt32Array, x0: int, z0: int, world_seed: int) -> void:
    var rx := x0 >> 7
    var rz := z0 >> 7
    var origin := Vector3i(x0, 0, z0)
    var c := center(rx, rz, world_seed) - origin
    var h := _mix(rx, rz, world_seed ^ 6821)
    var rare := (h & 7) == 0
    var width := (27 if rare else 13) + ((h >> 4) % 10)
    var depth := (21 if rare else 10) + ((h >> 9) % 11)
    var height := (10 if rare else 6) + ((h >> 14) % 4)
    _hall(blocks, hmap, c, width, depth, height)
    # Um segundo lobo deslocado forma uma varanda em parte dos salões.
    if (h & 0x100000) != 0:
        var offset := Vector3i(10 if (h & 0x200000) else -10, 3, 8 if (h & 0x400000) else -8)
        _hall(blocks, hmap, c + offset, 14, 12, 6)
    if c.x >= 0:
        _link(blocks, hmap, center(rx - 1, rz, world_seed) - origin, c, true, _mix(rx - 1, rz, world_seed ^ 1351))
    if c.x <= 15:
        _link(blocks, hmap, c, center(rx + 1, rz, world_seed) - origin, true, _mix(rx, rz, world_seed ^ 1351))
    if c.z >= 0:
        _link(blocks, hmap, center(rx, rz - 1, world_seed) - origin, c, false, _mix(rx, rz - 1, world_seed ^ 9133))
    if c.z <= 15:
        _link(blocks, hmap, c, center(rx, rz + 1, world_seed) - origin, false, _mix(rx, rz, world_seed ^ 9133))


static func _cut(blocks: PackedByteArray, hmap: PackedInt32Array, column: int, y: int, span: int) -> void:
    var bottom := maxi(4, y - span)
    var top := mini(hmap[column] - ROOF, y + span)
    for level in range(bottom, top + 1):
        var index := column + (level << 8)
        if blocks[index] == Ids.STONE:
            blocks[index] = Ids.AIR


static func _hall(blocks: PackedByteArray, hmap: PackedInt32Array, c: Vector3i, width: int, depth: int, height: int) -> void:
    if c.x + width < 0 or c.x - width > 15 or c.z + depth < 0 or c.z - depth > 15:
        return
    for z in range(maxi(0, c.z - depth), mini(16, c.z + depth + 1)):
        var dz := float(z - c.z) / depth
        var slice := 1.0 - dz * dz
        for x in range(maxi(0, c.x - width), mini(16, c.x + width + 1)):
            var dx := float(x - c.x) / width
            var room := slice - dx * dx
            if room > 0.0:
                _cut(blocks, hmap, x + (z << 4), c.y, floori(height * sqrt(room)))


## Seções elípticas por coluna ao longo do eixo principal. A interpolação
## suaviza o encontro com o salão. A oscilação tem desvio máximo de 15.
static func _link(blocks: PackedByteArray, hmap: PackedInt32Array, a: Vector3i, b: Vector3i, along_x: bool, h: int) -> void:
    var start := a.x if along_x else a.z
    var end := b.x if along_x else b.z
    var u := a.z if along_x else a.x
    var v := b.z if along_x else b.x
    if mini(u, v) > 35 or maxi(u, v) < -20:
        return
    var bend := (h % 31) - 15
    var swell := 2.0 + 0.5 * ((h >> 7) % 4)
    for i in range(maxi(0, start), mini(16, end + 1)):
        var t := float(i - start) / (end - start)
        var blend := t * t * (3.0 - 2.0 * t)
        var wave := sin(TAU * t)
        var lateral := u + (v - u) * blend + bend * wave
        var radius := swell + wave * wave
        var y := roundi(a.y + (b.y - a.y) * blend + wave * 2.0)
        for j in range(maxi(0, ceili(lateral - radius)), mini(16, floori(lateral + radius) + 1)):
            var delta := (j - lateral) / radius
            var span := floori(3.0 * sqrt(maxf(0.0, 1.0 - delta * delta)))
            var column := i + (j << 4) if along_x else j + (i << 4)
            _cut(blocks, hmap, column, y, span)
