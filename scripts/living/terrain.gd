extends RefCounted
## Gerador do Mundo Vivo. Mesma grade de web/src/terrain.js, sem alterar os
## mundos antigos. Cada chamada produz arrays independentes para o worker.

const Village = preload("res://scripts/living/village.gd")
const Ids = preload("res://scripts/core/ids.gd")
const MIN_Y := -256
const MAX_Y := 511
const SEA := 56
const DEFAULT_SEED := 121126
const VOLUME := (MAX_Y - MIN_Y + 1) * 256
# A vila fica no centro da primeira região. A borda segue limites de
# chunks inclusive a oeste e ao norte. Zero conserva o gerador da Brisa.
const REGIONS := [Ids.BIOME_MEADOW,Ids.BIOME_FOREST,Ids.BIOME_DESERT,
    Ids.BIOME_CHERRY,Ids.BIOME_SNOWY,Ids.BIOME_DENSE_FOREST,Ids.BIOME_PLAINS]
const LIFT := [-3,2,5,7,0,18,0,0,4,0]
const FOREST_BIAS := [-79,44,91,-256,0,-32,0,0,33,0]
var region_chunks: int


func _init(chunks := 0) -> void:
    region_chunks = chunks


static func region_at(x: int, z: int, seed: int, chunks: int) -> int:
    if chunks==0:
        return Ids.BIOME_MEADOW
    var shift := 10 if chunks==64 else 9
    var half := 1 << (shift-1)
    var rx := (x+half) >> shift
    var rz := (z+half) >> shift
    if rx==0 and rz==0:
        return Ids.BIOME_MEADOW
    # Passos 2 e 4 com variação de um índice garantem que duas regiões
    # vizinhas por uma face nunca se fundam, qualquer que seja a seed.
    var jitter := (_hash(rx,rz,seed+617)&1)-(_hash(0,0,seed+617)&1)
    return REGIONS[posmod(2*rx+4*rz+jitter,REGIONS.size())]


func _lift(x: int, z: int, biome: int) -> int:
    if biome==Ids.BIOME_MEADOW:
        return 0
    var span := region_chunks*16
    var u := (x+(span>>1)) & (span-1)
    var v := (z+(span>>1)) & (span-1)
    var edge := mini(64,mini(mini(u,v),span-1-maxi(u,v)))
    return (int(LIFT[biome])*edge+32)>>6


const ISLANDS := [
    [91, -17, 34, 24, 33], [106, -10, 20, 13, 21],
    [75, 34, 17, 14, 25], [123, 73, 31, 26, 38],
    [161, 34, 44, 28, 75], [167, -66, 41, 37, 59],
    [205, -5, 25, 22, 28], [119, -87, 19, 21, 25],
]


# Math.imul e >>> de JavaScript operam em 32 bits. Manter os bits baixos
# após cada multiplicação também garante o deslocamento lógico à direita.
static func _hash(x: int, z: int, seed: int) -> int:
    var h := ((x * 0x1f1f1f1f) ^ (z * 0x6c8e9cf5) ^ seed) & 0xffffffff
    h = ((h ^ (h >> 16)) * 0x7feb352d) & 0xffffffff
    h = ((h ^ (h >> 15)) * (0x846ca68b - 0x100000000)) & 0xffffffff
    return h ^ (h >> 16)


static func _sq(value: float) -> float:
    return value * value


static func _noise(x: int, z: int, scale: float, seed: int) -> float:
    var u := x / scale
    var v := z / scale
    var a := floori(u)
    var b := floori(v)
    var t := smoothstep(0.0, 1.0, u - a)
    var left := lerpf(_hash(a, b, seed), _hash(a + 1, b, seed), t)
    var right := lerpf(_hash(a, b + 1, seed), _hash(a + 1, b + 1, seed), t)
    return lerpf(left, right, smoothstep(0.0, 1.0, v - b)) / 2147483648.0 - 1.0


# Interpolar os mesmos vértices da grade uma vez por faixa, em vez de
# recalcular quatro hashes em cada coluna para cada camada de ruído.
static func _field(x0: int, z0: int, scale: int, seed: int) -> PackedFloat64Array:
    var first_z := floori(z0 / float(scale))
    var last_z := floori((z0 + 15) / float(scale))
    var first_x := floori(x0 / float(scale))
    var last_x := floori((x0 + 15) / float(scale))
    var rows := PackedFloat64Array()
    rows.resize(16 * (last_z - first_z + 2))
    for b in range(first_z, last_z + 2):
        var row := 16 * (b - first_z)
        var left := _hash(first_x, b, seed)
        for a in range(first_x, last_x + 1):
            var right := _hash(a + 1, b, seed)
            for x in range(maxi(a * scale, x0), mini((a + 1) * scale, x0 + 16)):
                var t := smoothstep(0.0, 1.0, x / float(scale) - a)
                rows[row + x - x0] = lerpf(left, right, t)
            left = right
    var result := PackedFloat64Array()
    result.resize(256)
    for z in 16:
        var v := (z0 + z) / float(scale)
        var b := floori(v)
        var blend := smoothstep(0.0, 1.0, v - b)
        var index := (b - first_z) * 16
        for x in 16:
            result[z * 16 + x] = lerpf(rows[index + x], rows[index + x + 16], blend) / 2147483648.0 - 1.0
    return result


static func _archipelago(x: int, z: int, y: float, hills: float, ridge: float, detail: float) -> float:
    var water := smoothstep(28.0, 60.0, x) * smoothstep(0.0, 80.0, 320 - x) * smoothstep(0.0, 72.0, 188 - absi(z))
    var rise := 0.0
    for island: Array in ISLANDS:
        var ix: int = x - island[0]
        var iz: int = z - island[1]
        var rx: int = island[2]
        var rz: int = island[3]
        if absi(ix) > rx + 6 or absi(iz) > rz + 6:
            continue
        var t := 1.0 - _sq((ix + detail) / rx) - _sq((iz + hills * 5.0) / rz)
        if t > 0.0:
            rise = maxf(rise, t * sqrt(t) * island[4])
    return lerpf(y, 45.0 + detail + hills * 2.0 + rise * (1.0 - ridge * 0.42), water)


static func _clearing(x: int, z: int, y: float, detail: float) -> float:
    var bay := _sq((x - 38) / 29.0) + _sq((z + 8) / 32.0)
    if bay < 2.0:
        y = lerpf(y, 46.0 + bay * 11.0 + detail, smoothstep(0.0, 1.0, 2.0 - bay) * smoothstep(0.0, 20.0, 60 - x))
    var hill := _sq((x + 26) / 42.0) + _sq((z + 45) / 46.0)
    if hill < 1.5:
        y = lerpf(y, 65.0 + (1.5 - hill) * 13.0 + detail, smoothstep(0.0, 1.0, 1.5 - hill))
    var meadow := sqrt((x - 8) * (x - 8) + (z - 8) * (z - 8))
    var lip := smoothstep(0.0, 8.0, -z) * smoothstep(0.0, 12.0, 17 - absi(x - 8))
    y = lerpf(64.0 + (9.5 + detail * 0.25) * lip, y, smoothstep(13.0, 36.0, meadow))
    if z < -4 and z > -43:
        var cover := 74.0 + (z + 12) * 0.49 - maxi(0, absi(x - 7) - 8) * 1.4
        y = lerpf(y, maxf(y, cover), smoothstep(4.0, 12.0, -z) * smoothstep(-43.0, -36.0, z))
    var shelf := maxi(absi(x - 20), absi(z + 8))
    if shelf < 7:
        y = lerpf(66.0, y, smoothstep(4.0, 7.0, shelf))
    var lookout := _sq((x - 34) / 12.0) + _sq((z - 12) / 21.0)
    if lookout < 1.8:
        y = lerpf(y, 73.0, smoothstep(0.0, 1.0, 1.33 - sqrt(lookout)))
    return y


func height(x: int, z: int, seed: int = DEFAULT_SEED) -> int:
    var hills := _noise(x, z, 60, seed + 1)
    var ridge := absf(_noise(x, z, 38, seed + 2))
    var peaks := clampf(_noise(x, z, 135, seed + 3) * 1.6 - 0.12, 0.0, 1.0)
    var detail := _noise(x, z, 14, seed + 4) * 3.4 + _noise(x, z, 6, seed + 5)
    return _elevation(x, z, hills, ridge, peaks, detail) + _lift(x,z,region_at(x,z,seed,region_chunks))


static func _elevation(x: int, z: int, hills: float, ridge: float, peaks: float, detail: float) -> int:
    var y := 65.0 + 17.0 * hills + 95.0 * (peaks * peaks) * (1.0 - ridge * 0.82) + detail
    if x > 28 and x < 320 and absi(z) < 188:
        y = _archipelago(x, z, y, hills, ridge, detail)
    if absi(x) < 112 and absi(z) < 112:
        y = _clearing(x, z, y, detail)
    var edge := maxi(absi(x - 8) - 16, absi(z - 35) - 13)
    if edge < 6:
        y = lerpf(64.0, y, smoothstep(0.0, 6.0, edge))
    return floori(y + 0.5)


func ground_map(cx: int, cz: int, seed: int = DEFAULT_SEED) -> PackedInt32Array:
    var x0 := cx * 16
    var z0 := cz * 16
    var biome := region_at(x0,z0,seed,region_chunks)
    var hills := _field(x0, z0, 60, seed + 1)
    var ridge := _field(x0, z0, 38, seed + 2)
    var peaks := _field(x0, z0, 135, seed + 3)
    var coarse := _field(x0, z0, 14, seed + 4)
    var fine := _field(x0, z0, 6, seed + 5)
    var result := PackedInt32Array()
    result.resize(256)
    for c in 256:
        var peak := clampf(peaks[c] * 1.6 - 0.12, 0.0, 1.0)
        result[c] = _elevation(x0 + (c & 15), z0 + (c >> 4), hills[c], absf(ridge[c]), peak, coarse[c] * 3.4 + fine[c])
        if biome!=Ids.BIOME_MEADOW:
            result[c] += _lift(x0+(c&15),z0+(c>>4),biome)
    return result


static func _mineral(y: int, h: int) -> int:
    var n := h & 31
    if n < 8:
        return Ids.IRON_ORE
    if n < 15:
        return Ids.PLATINUM_ORE if y < -100 else Ids.COPPER_ORE
    if n < 23 or y > 32:
        return Ids.COAL_ORE
    if n < 28 or y > -30:
        return Ids.GOLD_ORE
    return Ids.DIAMOND_ORE if n < 31 or y > -120 else Ids.DEBORITE_ORE


static func _veins(blocks: PackedByteArray, x0: int, z0: int, seed: int, ceiling: int) -> void:
    for y in range(MIN_Y + 8, ceiling + 8, 8):
        for z in range(-8, 17, 8):
            for x in range(-8, 17, 8):
                var h := _hash(x0 + x, z0 + z, seed ^ (y * 103687))
                var a := x + ((h >> 5) & 7)
                var b := z + ((h >> 8) & 7)
                if a < -3 or b < -3 or a > 18 or b > 18:
                    continue
                var level := y + ((h >> 11) & 7)
                var id := _mineral(level, h)
                var slope := ((h >> 16) % 3) - 1
                var length := 1 + ((h >> 19) & 1)
                for i in range(-length, length + 1):
                    var lx := a + i
                    # Math.round(-0.5) retorna zero, diferente de roundi.
                    var lz := b + ((i * slope + 1) >> 1)
                    if lx < 0 or lx >= 16 or lz < -1 or lz >= 16:
                        continue
                    var ly := level + (1 if i > 0 else 0)
                    var index := (ly - MIN_Y) * 256 + lz * 16 + lx
                    if lz >= 0:
                        if blocks[index] == Ids.STONE:
                            blocks[index] = id
                        if blocks[index - 256] == Ids.STONE:
                            blocks[index - 256] = id
                    if lz < 15 and blocks[index + 16] == Ids.STONE:
                        blocks[index + 16] = id


static func _cut(blocks: PackedByteArray, col: int, y: int, roof: int, ore: int) -> void:
    var i := (y - MIN_Y) * 256 + col
    if ore and blocks[i] == Ids.STONE:
        blocks[i] = ore
    for j in range(y, roof):
        i += 256
        blocks[i] = Ids.AIR
    if ore and blocks[i + 256] == Ids.STONE:
        blocks[i + 256] = ore


# Células globais evitam recortes nas fronteiras. Faixa central livre para a
# espiral e o trajeto até a jazida. Copas contíguas, um único foco por árvore.
static func _grove(blocks: PackedByteArray, col: int, u: int, v: int, level: int, y: int, roof: int, h: int, vein: int, hub: bool) -> void:
    var i := (y - MIN_Y) * 256 + col
    var cell := _hash(u >> 3, v >> 3, h)
    var dx := (u & 7) - 3 - ((cell >> 3) & 1)
    var dz := (v & 7) - 3 - ((cell >> 4) & 1)
    var r := dx*dx + dz*dz
    var stem := level + 5 + (cell % 3) - y
    # O centro de cada copa precisa pertencer à mata. Aplicar a mesma
    # decisão a todas as colunas, inclusive na passagem para outro chunk.
    var center := u-dx
    var across := v-dz
    var radius := 18.0 if hub else float(13 + ((h >> 16) % 7))
    var extent := _sq((center+6.0) / (23.0 if hub else 18.0)) + _sq((across+1.7*sin(center*.19+(h&255))) / radius)
    var tree := (cell & 7) > 1 and extent < .51 and (not hub or center <= -10)
    var oak := ((cell >> 7) % 5) < 2
    var trunk := Ids.LOG_OAK if oak else Ids.MUSHROOM_STEM
    var crown := Ids.LEAVES if oak else Ids.MUSHROOM_CAP
    if blocks[i] == Ids.STONE:
        blocks[i] = Ids.MYCELIUM
    if stem >= 2 and roof-y >= stem+2 and tree and r <= 5:
        if r == 0:
            for k in range(1,stem+1):
                blocks[i+256*k] = trunk
        if r <= 2 or oak:
            blocks[i+256*(stem+1)] = crown
        if oak and r <= 2:
            blocks[i+256*(stem+2)] = crown
        if r >= 1:
            blocks[i+256*stem] = crown
        if r >= 4 and oak and (dx+dz)%2 == 0:
            blocks[i+256*(stem-1)] = crown
    if r == 0 and not tree:
        blocks[i+256] = Ids.MUSHROOM_RED
    elif dx == 1 and dz == 0 and tree:
        blocks[i+256] = Ids.MUSHROOM_RED
    elif r > 0 and vein % 5 == 0:
        blocks[i+256] = Ids.TALL_GRASS if (vein & 24) else Ids.MUSHROOM_BROWN
    if roof-y > 10 and vein % 14 == 0:
        for k in range(1 + ((vein >> 12) % 3)):
            blocks[(roof-k-MIN_Y)*256+col] = Ids.LEAVES_PINE


static func _galleries(blocks: PackedByteArray, col: int, x: int, z: int, seed: int, ground: int, west: int, north: int, fields: Array[PackedFloat64Array]) -> void:
    var a := posmod(x + 98, 96) - 48
    var b := posmod(z + 60, 96) - 48
    if absi(a) > 43 or absi(b) > 32:
        return
    var hub := west == a - 29 and north == b
    var landing := clampf((55 + west) / 16.0, 0.0, 1.0) * clampf((-west - 4) / 12.0, 0.0, 1.0) if hub else 0.0
    var step := 32 - floori((PI + atan2(north, -west)) * 64.0 / TAU) if landing else 0
    for level in range(31, MIN_Y, -64):
        var h := _hash(x-a,z-b,seed+level)
        var u := a if hub else a + (h % 13) - 6
        var v := b if hub else b + ((h >> 7) % 19) - 9
        var n := fields[(31 - level) >> 6][col]
        var wave := sin(u*.19+(h & 255))
        var branch := absf(v - wave*4.0) / (2.7 + .7*n)
        var spur := 1.0 - branch*branch - _sq(u / 36.0)
        var radius := 13 + ((h >> 16) % 7)
        var room := 1.0 - _sq((u + 6.0) / (23.0 if hub else 18.0)) - _sq((v + 1.7*wave) / (18.0 if hub else float(radius))) + n*.11
        # Variedade por bacia. Mantenha a rampa no eixo e o primeiro bosque
        # da clareira. As outras minas têm planta, teto e desníveis próprios.
        var kind := ((31-level)>>6) if hub else ((h>>13)%5)
        if level > 0 and kind == 2:
            kind = 3
        var side := float(absi(v))
        var clear := clampf((side-2.)*.25,0.,1.)
        var ceiling := 15.0
        var relief := 0.
        if kind == 1: # Dois arcos de pedra com uma ilha entre os canais.
            var ring := absf(sqrt(_sq((u+5.)/16.)+_sq(v/12.))-.87)
            room = lerpf(room,1.-_sq(ring/.39)+n*.29,clear)
            ceiling = 8.
            relief = clear*2.*cos(u*.21)
        elif kind == 2: # Caldeira e margens de minério no lado oeste.
            room = 1.-_sq((u+6.)/23.)-_sq((v+wave*2.)/16.)+n*.21
            ceiling = 19.
            relief = clear*maxf(0.,1.-room)*3.
        elif kind == 3: # Fenda alta, sinuosa e estreita.
            var fissure := v-sin(u*.14)*7.
            room = lerpf(room,1.-_sq(u/28.)-_sq(fissure/6.)+n*.24,clear)
            ceiling = 24.
            relief = clear*(-4.+absf(fissure)*.74)
        elif kind == 4: # Salões geminados com raízes e um pilar central.
            var twins := 1.-_sq((u+4.)/18.)-_sq((side-8.)/9.)+n*.18
            room = lerpf(room,twins,clear)
            if _sq(u+6.)+_sq(v-8.) < 7.+n*3.:
                room = -1.
                spur = -1.
            ceiling = 13.
        if room <= 0 and spur <= 0:
            continue
        var y := level + floori(lerpf(n*1.25+wave*.5,step,landing)+relief+.5)
        var span := maxf(5.0*sqrt(maxf(0,spur)),ceiling*sqrt(maxf(0,room)))
        var roof := mini(ground-5,y+floori(span+n*1.7+.5))
        if roof <= y:
            continue
        var vein := _hash(x >> 1,z >> 1,seed-level)
        var end := absi(u) >= 28
        var ore := _mineral(y,vein >> 8) if vein % 12 == 0 or (end and vein % 3 != 0) else 0
        var pool := kind == 2 and u < -4 and side > 3 and room > .22 and _sq((u+13.)/8.) + _sq((side-7.)/4.) < .91+n*.42
        if pool:
            y = level-2
        _cut(blocks,col,y,roof,ore)
        if pool:
            blocks[(y+1-MIN_Y)*256+col] = Ids.DEEP_LAVA
        elif kind == 2 and room > .1 and roof-y >= 5 and side > 3 and vein%8 == 1:
            blocks[(roof-MIN_Y)*256+col] = _mineral(level,vein>>10)
        elif kind in [0,4] and room > .13 and roof-y >= 5 and absi(v)>1 and (not hub or u <= -10) and (hub or h%3 != 0):
            _grove(blocks,col,u,v,level,y,roof,h,_hash(x,z,seed-level),hub)
        elif room > .2 and roof-y >= 4 and not ore and (u & 7)==3 and (v & 7)==3 and (not hub or u>6):
            blocks[(y+1-MIN_Y)*256+col] = Ids.MUSHROOM_RED


static func _descent(blocks: PackedByteArray, col: int, x: int, z: int, seed: int, ground: int, dx: int, dz: int) -> int:
    var lower := ground - 6
    var distance_sq := dx * dx + dz * dz
    if distance_sq < 400 or distance_sq > 1444:
        return lower
    var distance := sqrt(distance_sq)
    var angle := atan2(-dz, dx)
    if angle < 0.0:
        angle += TAU
    var bend := 2.4 * sin(3.0 * angle) + 1.2 * sin(5.0 * angle)
    var offset := absf(distance - 29.0 - bend)
    if offset > 5.5:
        return lower
    var start := 63 - floori(angle * 64.0 / TAU)
    for y in range(start, MIN_Y + 3, -64):
        var width := 4.3 + 1.1 * cos(angle * 7.0 + y * 0.025)
        if offset >= width:
            continue
        var fraction := offset / width
        var roof := y + 3 + floori(4.0 * sqrt(1.0 - fraction * fraction) + 0.5)
        if x > -24 and x < 24 and z > -55 and z <= -12 and y >= 46:
            lower = mini(lower, y - 1)
        else:
            roof = mini(roof, ground - 5)
        if roof > y and not blocks.is_empty():
            var vein := _hash(x >> 1, z >> 1, seed + y)
            _cut(blocks, col, y, roof, _mineral(y, vein >> 8) if vein % 7 == 0 else 0)
    return lower


static func _at_portal(x: int, z: int) -> bool:
    return z >= -11 and z <= 0 and absi(x - 8) <= 5.25 + (z + 12) / 9.0


# Uma coluna gravada já traz os blocos. A malha de superfície só precisa
# do piso original, que muda junto ao portal e à primeira volta da rampa.
func saved_floors(cx: int, cz: int, seed: int) -> PackedInt32Array:
    var lower := ground_map(cx, cz, seed)
    var empty := PackedByteArray()
    for col in 256:
        var x := cx * 16 + (col & 15)
        var z := cz * 16 + (col >> 4)
        if _at_portal(x,z):
            lower[col] = 61
        elif x > -24 and x < 24 and z > -55 and z <= -12:
            lower[col] = _descent(empty,col,x,z,seed,lower[col],x+21,z+12)
        else:
            lower[col] -= 6
    return lower


static func _portal(blocks: PackedByteArray, col: int, x: int, z: int, ground: int) -> void:
    var dx := absi(x - 8)
    var width := 5.25 + (z + 12) / 9.0
    var y := 64 if z > -9 else 63
    var roof := y + floori(7.0 * sqrt(1.0 - _sq(dx / width)) + 0.5)
    _cut(blocks, col, y, roof, 0)
    for ly in range(roof + 1, ground):
        blocks[(ly - MIN_Y) * 256 + col] = Ids.STONE
    if dx >= 4 and z <= -6 and z >= -10:
        for ly in range(roof + 1, mini(ground, roof + 2) + 1):
            blocks[(ly - MIN_Y) * 256 + col] = Ids.IRON_ORE if x < 8 else Ids.COPPER_ORE


# Cada construção ou copa é escrita em coordenadas mundiais. O recorte é
# local, sem depender dos chunks vizinhos nem da ordem de geração.
class Decoration:
    var x0: int
    var z0: int
    var blocks: PackedByteArray
    var top: PackedInt32Array

    func _init(x: int, z: int, data: PackedByteArray, levels: PackedInt32Array) -> void:
        x0 = x
        z0 = z
        blocks = data
        top = levels

    func put(x: int, y: int, z: int, id: int, leaf: int = 0) -> void:
        var lx := x - x0
        var lz := z - z0
        if lx < 0 or lx >= 16 or lz < 0 or lz >= 16:
            return
        var col := lx + 16 * lz
        var i := (y - MIN_Y) * 256 + col
        var old := blocks[i]
        if leaf and old:
            if id == leaf:
                return
            if old != Ids.LEAVES and old != Ids.LEAVES_PINE and old != Ids.CHERRY_LEAVES and not (old >= Ids.FLOWER_RED and old <= Ids.TALL_GRASS):
                return
        blocks[i] = id
        if id and y > top[col]:
            top[col] = y


const DIRECTIONS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const PINE_RADII := [0, 1, 1, 2, 1, 2, 1, 3]


static func _disk(d: Decoration, x: int, y: int, z: int, radius: int, leaf: int, branch: Vector2i = Vector2i.ZERO, h: int = 0) -> void:
    for a in range(maxi(-radius, d.x0 - x), mini(radius, d.x0 + 15 - x) + 1):
        for b in range(maxi(-radius, d.z0 - z), mini(radius, d.z0 + 15 - z) + 1):
            var dist := a * a + b * b
            if dist > radius * radius + 1:
                continue
            d.put(x + a, y, z + b, leaf, leaf)
            if branch != Vector2i.ZERO and dist >= 4 and (_hash(branch.x + a, branch.y + b, h) & 3) == 0:
                d.put(x + a, y - 1, z + b, leaf, leaf)


static func _tree(d: Decoration, x: int, z: int, y: int, h: int, trunk: int) -> void:
    var cherry := trunk == Ids.CHERRY_LOG
    var leaf := Ids.CHERRY_LEAVES if cherry else (Ids.LEAVES_PINE if trunk == Ids.LOG_PINE else Ids.LEAVES)
    var high := y + (4 if trunk == Ids.LOG_OAK else 6) + ((h >> 17) & 3)
    for ly in range(y + 1, high + 1):
        d.put(x, ly, z, trunk, leaf)
    if trunk == Ids.LOG_PINE:
        var levels := PINE_RADII.size() if high - y >= 8 else PINE_RADII.size() - 2
        for i in levels:
            _disk(d, x, high + 1 - i, z, PINE_RADII[i], leaf)
        return
    var dir: Vector2i = DIRECTIONS[(h >> 20) & 3]
    for i in range(3 if cherry else 2):
        var side := dir if i == 0 else (-dir if i == 1 else Vector2i(-dir.y, dir.x))
        var length := 3 if i == 0 and cherry else 2
        var base := high - (2 if i == 0 else 1)
        for j in range(1, length + 1):
            d.put(x + side.x * j, base, z + side.y * j, trunk, leaf)
        var branch := side * length
        var a := x + branch.x
        var b := z + branch.y
        d.put(a, base + 1, b, trunk, leaf)
        _disk(d, a, base + 1, b, 2 if cherry else 1, leaf, branch if cherry else Vector2i.ZERO, h)
        _disk(d, a, base + 2, b, 1, leaf)
    _disk(d, x, high - 1, z, 2, leaf)
    _disk(d, x, high, z, 2, leaf)
    _disk(d, x, high + 1, z, 1, leaf)
    if cherry:
        _disk(d, x - dir.x, high + 2, z - dir.y, 1, leaf)


func _forest(d: Decoration, seed: int) -> void:
    for gz in range(floori((d.z0 - 5) / 6.0), floori((d.z0 + 20) / 6.0) + 1):
        for gx in range(floori((d.x0 - 5) / 6.0), floori((d.x0 + 20) / 6.0) + 1):
            var h := _hash(gx, gz, seed + 97)
            var x := gx * 6 + 1 + (h & 3)
            var z := gz * 6 + 1 + ((h >> 2) & 3)
            if x < d.x0 - 5 or x > d.x0 + 20 or z < d.z0 - 5 or z > d.z0 + 20:
                continue
            if Village.in_square(x,z,4):
                continue
            if absi(x - 20) <= 7 and absi(z + 8) <= 7:
                continue
            var dx := absi(x - 8)
            if dx <= 8 and z >= -18 and z <= 14:
                continue
            var lookout := gx == 6 and (gz == 0 or gz == 3)
            var islet := gx == 12 and gz == 5
            if x >= 29 and x <= 48 and z >= -2 and z <= 24 and not lookout:
                continue
            var biome := region_at(x,z,seed,region_chunks)
            if biome==Ids.BIOME_DESERT:
                continue
            var edge := dx <= 15 and z >= -12 and z <= 0
            if not lookout and not islet and ((h >> 6) & 255) > (144.0 if edge else 105.0 + FOREST_BIAS[biome] + 115.0 * _noise(x, z, 31, seed + 22)):
                continue
            var y := height(x, z, seed)
            if y <= SEA + 1 or y > 112:
                continue
            var pine := gz == 3 if lookout else (y > 87 or ((h >> 15) & 7) == 0)
            var cherry := lookout or islet or (x < 0 and x >= -8 and z >= -6 and z <= 1) or (h >> 29) == 0
            if biome!=Ids.BIOME_MEADOW:
                pine = biome==Ids.BIOME_SNOWY or (biome==Ids.BIOME_DENSE_FOREST and (h&4)!=0)
                cherry = biome==Ids.BIOME_CHERRY
            _tree(d, x, z, y, h, Ids.LOG_PINE if pine else (Ids.CHERRY_LOG if cherry else Ids.LOG_OAK))


static func _lodge(d: Decoration) -> void:
    for z in range(-12, -3):
        for x in range(16, 25):
            var dx := absi(x - 20)
            var dz := absi(z + 8)
            var roof := 74 - dx
            d.put(x, roof, z, Ids.ROOF_TILE)
            if dx > 3 or dz > 3:
                continue
            d.put(x, 66, z, Ids.PLANKS)
            d.put(x, 67, z, Ids.AIR)
            if dx < 3 and dz < 3:
                continue
            for y in range(67, roof):
                if z == -5 and dx <= 1 and y <= 69:
                    continue
                if dx == 3 and dz <= 1 and (y == 68 or y == 69):
                    continue
                var beam := (dx == 3 and dz == 3) or y == 70 or (dx == 0 and y > 70)
                d.put(x, y, z, Ids.TIMBER if beam else (Ids.COBBLE if y == 67 else Ids.PLASTER))
    for y in range(67, 76):
        d.put(22, y, -10, Ids.BRICKS)
    d.put(22, 76, -10, Ids.COBBLE)
    for x in range(17, 24):
        var door := absi(x - 20) <= 1
        d.put(x, 66, -4, Ids.COBBLE if door else Ids.GRASS)
        d.put(x, 67, -4, Ids.AIR if door else (Ids.FLOWER_RED if x % 2 else Ids.FLOWER_YELLOW))
    d.put(18, 67, -4, Ids.TORCH)
    d.put(22, 67, -4, Ids.TORCH)


static func _mine_frame(d: Decoration, x: int, y: int, z: int) -> void:
    for u in range(-3, 4):
        d.put(x + u, y + 6, z, Ids.TIMBER)
        if absi(u) == 2:
            d.put(x + u, y + 5, z, Ids.PLANKS)
        if absi(u) != 3:
            continue
        d.put(x + u, y + 1, z, Ids.COBBLE)
        for v in range(2, 6):
            d.put(x + u, y + v, z, Ids.LOG_PINE)
    var beam := x + (3 if x % 2 == 0 else -3)
    d.put(beam, y + 1, z + 1, Ids.COBBLE)
    d.put(beam, y + 2, z + 1, Ids.TORCH)


static func _structures(d: Decoration) -> void:
    if d.z0 != -16 and d.z0 != -32:
        return
    if d.x0 == 16 and d.z0 == -16:
        _lodge(d)
    elif d.x0 == 0:
        _mine_frame(d, 9, 63, -14)
        _mine_frame(d, 10, 61, -19)
        _mine_frame(d, 9, 60, -24)
    elif d.x0 == -64 or d.x0 == -48:
        _mine_frame(d, -51, 33, -16)
        _mine_frame(d, -52, 35, -22)
        d.put(-55, 42, -20, Ids.TORCH)
        for z in range(-24, -12):
            for x in range(-56, -53):
                d.put(x, 41, z, Ids.PLANKS)
            if z == -22 or z == -16:
                for y in range(34, 41):
                    d.put(-56, y, z, Ids.TIMBER)
                d.put(-54, 40, z, Ids.TIMBER)


func generate(cx: int, cz: int, seed: int = DEFAULT_SEED) -> Dictionary:
    var x0 := cx * 16
    var z0 := cz * 16
    var top := PackedInt32Array()
    var ground := ground_map(cx, cz, seed)
    var biome := region_at(x0,z0,seed,region_chunks)
    var lower := PackedInt32Array()
    top.resize(256)
    lower.resize(256)
    var low := MAX_Y
    var high := MIN_Y
    for c in 256:
        var h := ground[c]
        low = mini(low, h)
        high = maxi(high, h)
    # Preencher planos inteiros em código nativo e tratar só a faixa variável.
    var blocks := PackedByteArray()
    blocks.resize((low - MIN_Y + 1) * 256)
    blocks.fill(Ids.STONE)
    var sky := PackedByteArray()
    sky.resize(VOLUME - blocks.size())
    sky.fill(Ids.AIR)
    blocks.append_array(sky)
    var fields: Array[PackedFloat64Array] = []
    for level in range(31, MIN_Y, -64):
        fields.append(_field(x0, z0, 6, seed + level))
    for c in 256:
        blocks[c] = Ids.BEDROCK
        var x := x0 + (c & 15)
        var z := z0 + (c >> 4)
        var y := ground[c]
        var surface := (y - MIN_Y) * 256 + c
        for ly in range(low + 1, y):
            blocks[(ly - MIN_Y) * 256 + c] = Ids.STONE
        var shore := y <= SEA + 1
        var cliff := y > 89 and absf(_noise(x, z, 19, seed + 9)) < 0.42
        if shore:
            blocks[surface] = Ids.GRAVEL if y < SEA - 3 else Ids.SAND
        elif biome==Ids.BIOME_DESERT:
            blocks[surface] = Ids.SAND
        else:
            blocks[surface] = Ids.SNOW if biome==Ids.BIOME_SNOWY or y > 111 else (Ids.STONE if cliff else Ids.GRASS)
        if not cliff and y <= 111:
            blocks[surface - 256] = Ids.SAND if shore or biome==Ids.BIOME_DESERT else Ids.DIRT
            blocks[surface - 512] = blocks[surface - 256]
        for ly in range(y + 1, SEA + 1):
            blocks[(ly - MIN_Y) * 256 + c] = Ids.WATER
        var dx := posmod(x + 21 + 96, 192) - 96
        var dz := posmod(z + 12 + 96, 192) - 96
        _galleries(blocks, c, x, z, seed, y, dx, dz, fields)
        lower[c] = _descent(blocks, c, x, z, seed, y, dx, dz)
        if _at_portal(x,z):
            _portal(blocks, c, x, z, y)
            lower[c] = 61
        top[c] = maxi(y, SEA)
        while not blocks[(top[c] - MIN_Y) * 256 + c]:
            top[c] -= 1
        if Village.in_square(x,z,0):
            continue
        if blocks[surface] != Ids.GRASS or (absi(x - 8) <= 2 and z <= 11 and z >= -16):
            continue
        if (x >= 33 and x <= 40 and z >= 9 and z <= 13) or (absi(x - 20) <= 1 and z >= -4 and z <= 0):
            continue
        var meadow := absi(x - 8) <= 8 and z > -6 and z < 16
        var h := _hash(x, z, seed)
        if (h & 255) < (60 if meadow else 23):
            blocks[surface + 256] = Ids.TALL_GRASS if ((h >> 8) & 3) == 0 else (Ids.FLOWER_YELLOW if (h >> 10) & 1 else Ids.FLOWER_RED)
            top[c] += 1
    _veins(blocks, x0, z0, seed, high)
    var detail := Decoration.new(x0, z0, blocks, top)
    _forest(detail, seed)
    _structures(detail)
    for r: Array in Village.PLANS.get(Vector2i(cx,cz),[]):
        for x in range(maxi(x0,int(r[0])),mini(x0+16,int(r[3])+1)):
            for z in range(maxi(z0,int(r[2])),mini(z0+16,int(r[5])+1)):
                var col := (x-x0) + 16*(z-z0)
                var id := int(r[6])
                for y in range(int(r[1]),int(r[4])+1):
                    blocks[(y-MIN_Y)*256+col] = id
                if id:
                    top[col] = maxi(top[col],int(r[4]))
                else:
                    while not blocks[(top[col]-MIN_Y)*256+col]:
                        top[col] -= 1
    return {"blocks": blocks, "top": top, "ground": ground, "floor": lower}
