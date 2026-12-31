extends RefCounted
## Dados de uma coluna de chunk (16 x 128 x 16) e seu estado de malha.

const Ids = preload("res://scripts/core/ids.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")

const SIZE := 16
const HEIGHT := 128
const VOLUME := 32768
const SECTIONS := 8

var cx: int = 0
var cz: int = 0
var living: RefCounted
## Índice = x + (z << 4) + (y << 8)
var blocks: PackedByteArray = PackedByteArray()
## Altura do bloco que bloqueia a luz do céu (cubos opacos, exceto folhas) por coluna.
var top_hard: PackedByteArray = PackedByteArray()
## Altura de folhas/água por coluna (atenuação suave da luz do céu).
var top_soft: PackedByteArray = PackedByteArray()
var top_occupied: PackedByteArray = PackedByteArray()
var biomes: PackedByteArray = PackedByteArray()
var biome_revision := 0
var ymax: int = 0
## 0 = aguardando dados, 1 = dados prontos.
var state: int = 0
var simulating: bool = false
var mine_barrier_count := 0
var requested: bool = false
var dirty_mask: int = 0
var meshing: bool = false
var meshing_mask: int = 0
var meshed: bool = false
var surface_ready := false
var surface_only: bool = false
var storage_error: int = OK
var modified: bool = false
## Posições (mundo) de tochas neste chunk.
var torches: Array = []
var root: Node3D = null
var section_nodes: Array = []


func _init(p_cx: int = 0, p_cz: int = 0) -> void:
    cx = p_cx
    cz = p_cz
    section_nodes.resize(SECTIONS)


func allocate() -> void:
    blocks.resize(VOLUME)
    top_hard.resize(256)
    top_soft.resize(256)
    top_occupied.resize(256)
    biomes.resize(256)


func _column_heights(i: int, start_y := HEIGHT - 1) -> void:
    var hard_tbl: PackedByteArray = BlockDB.HARD_BLOCK
    var soft_tbl: PackedByteArray = BlockDB.SOFT_BLOCK
    var th: int = 0
    var ts: int = 0
    var occupied: int = -1
    var y: int = start_y
    while y >= 0:
        var b: int = blocks[i + (y << 8)]
        if occupied < 0 and b != Ids.AIR:
            occupied = y
        if ts == 0 and soft_tbl[b] == 1:
            ts = y
        if hard_tbl[b] == 1:
            th = y
            break
        y -= 1
    top_hard[i] = th
    top_soft[i] = ts
    top_occupied[i] = maxi(occupied, 0)


func compute_heights() -> void:
    for i in range(256):
        _column_heights(i)
    _update_ymax()


func recompute_column(lx: int, lz: int) -> void:
    _column_heights(lx + (lz << 4))
    _update_ymax()


## Caminho de uma edição conhecida, depois de alterar o byte. Se ela não
## toca os atributos da superfície, os índices já calculados continuam válidos.
func update_edited_column(lx: int, lz: int, y: int, old_id: int, new_id: int) -> void:
    var column := lx + (lz << 4)
    if y < top_hard[column]:
        return
    if ((old_id != Ids.AIR) == (new_id != Ids.AIR)
            and BlockDB.HARD_BLOCK[old_id] == BlockDB.HARD_BLOCK[new_id]
            and BlockDB.SOFT_BLOCK[old_id] == BlockDB.SOFT_BLOCK[new_id]):
        return
    var previous_top: int = top_occupied[column]
    _column_heights(column, maxi(previous_top, y))
    var current_top: int = top_occupied[column]
    if current_top > ymax:
        ymax = current_top
    elif previous_top == ymax and current_top < previous_top:
        # Se outra coluna ainda alcança o teto antigo, ninguém passou dele.
        var next_max := 0
        for top: int in top_occupied:
            if top == ymax:
                return
            next_max = maxi(next_max, top)
        ymax = next_max


func _update_ymax() -> void:
    var m: int = 0
    for i in range(256):
        m = maxi(m, top_occupied[i])
    ymax = m


func scan_torches() -> void:
    torches.clear()
    var data: PackedByteArray = living.blocks if living != null else blocks
    var start_y := -256 if living != null else 0
    if living != null:
        var hot := data.find(Ids.DEEP_LAVA)
        while hot >= 0 and hot < 65536:
            var p := Vector3i(cx * 16 + (hot & 15), start_y + (hot >> 8), cz * 16 + ((hot >> 4) & 15))
            if Ids.lava_emitter(p):
                torches.append(p)
            hot = data.find(Ids.DEEP_LAVA,hot+1)
    for light_id in [Ids.TORCH, Ids.LANTERN, Ids.ENERGY_LIT, Ids.MUSHROOM_RED]:
        var i: int = data.find(light_id)
        while i >= 0:
            torches.append(Vector3i(cx * 16 + (i & 15), start_y + (i >> 8), cz * 16 + ((i >> 4) & 15)))
            i = data.find(light_id, i + 1)

# Índices esparsos montados no worker. Durante o jogo, só uma edição altera o índice.
# Um único ponto de coleta por chunk. O índice é calculado no worker.
var oak_root := -1

func _index_oak() -> void:
    oak_root = -1
    var i := blocks.find(Ids.LOG_OAK, 256)
    while i >= 0 and i < VOLUME - 8 * 256:
        if (i & 15) <= 13 and blocks[i-256] in [Ids.GRASS, Ids.DIRT] and blocks[i+256] == Ids.LOG_OAK:
            if (blocks[i+1] == Ids.AIR and blocks[i+2] in [Ids.AIR, Ids.FALLEN_NUT]
                    and blocks[i+257] == Ids.AIR and blocks[i+258] == Ids.AIR
                    and blocks[i-255] in [Ids.GRASS, Ids.DIRT] and blocks[i-254] in [Ids.GRASS, Ids.DIRT]):
                for h in range(2,8):
                    var above: int = blocks[i+2+(h<<8)]
                    if above == Ids.LEAVES:
                        oak_root = i
                        return
                    if above != Ids.AIR:
                        break
        i = blocks.find(Ids.LOG_OAK, i+1)


var flowers: Dictionary = {}
var bee_homes: Dictionary = {}
# Por coluna, somente a folha de cerejeira inferior pode soltar pétalas.
var cherry_columns: Dictionary = {}

func index_habitat(i: int) -> void:
    var id: int = blocks[i]
    var column := i & 255
    if id == Ids.CHERRY_LEAVES:
        cherry_columns[column] = mini(i >> 8, int(cherry_columns.get(column, HEIGHT)))
    elif cherry_columns.get(column, -1) == (i >> 8):
        cherry_columns.erase(column)
        for j in range(i + 256, VOLUME, 256):
            if blocks[j] == Ids.CHERRY_LEAVES:
                cherry_columns[column] = j >> 8
                break
    if id in [Ids.FLOWER_RED,Ids.FLOWER_YELLOW,Ids.BLUE_FLOWER,Ids.WHITE_FLOWER]:
        flowers[i]=true
    else:
        flowers.erase(i)
    if Ids.is_hive(id):
        bee_homes[i]=true
    else:
        bee_homes.erase(i)

var unstable: Dictionary = {}
var flowing: Dictionary = {}
var wet_edges: Dictionary = {}
var open_sources: Dictionary = {}

static func falls(id: int) -> bool:
    return id in [Ids.SAND, Ids.GRAVEL, Ids.SAND_BLOCK, Ids.CEMENT]

func index_cell(i: int) -> void:
    if i < 0 or i >= VOLUME:
        return
    var id: int = blocks[i]
    unstable.erase(i)
    if i >= 256 and falls(id) and BlockDB.is_replaceable(blocks[i-256]):
        unstable[i] = true
    index_water(i, id)


# Mesmo índice relativo a y=0 na faixa padrão e nas extensões do Mundo Vivo.
func index_water(i: int, id: int) -> void:
    flowing.erase(i)
    wet_edges.erase(i)
    if Ids.is_flowing_water(id):
        flowing[i] = true
    if Ids.is_water(id) and ((i & 15) in [0,15] or ((i >> 4) & 15) in [0,15]):
        wet_edges[i] = true

# Apenas candidatos. O worker não consulta a rede elétrica nem a oficina.
# A confirmação do tipo de fio ocorre no mundo, no passo que troca o bloco.
static func water_open(id: int) -> bool:
    return id == Ids.AIR or Ids.is_layer(id) or id == Ids.ENERGY_MODULE or id == Ids.SLAB \
        or (id != Ids.TORCH and BlockDB.shape_of(id) == BlockDB.SHAPE_CROSS)


# Água parada sustenta uma fonte do nível superior do rio. A queda
# temporária não é suporte: não se deve criar fontes dentro de uma cascata.
static func water_support(id: int) -> bool:
    return id == Ids.WATER or BlockDB.is_solid_block(id)


# A borda externa é tratada por wet_edges quando o vizinho entra na simulação.
func index_source(i: int) -> void:
    open_sources.erase(i)
    var data: PackedByteArray = living.blocks if living != null else blocks
    var p: int = i + (living.OFFSET if living != null else 0)
    if p < 256 or p >= data.size() or data[p] != Ids.WATER:
        return
    var below: int = data[p - 256]
    if p >= 512 and water_open(below):
        open_sources[i] = true
        return
    if not water_support(below):
        return
    var x := i & 15
    var z := (i >> 4) & 15
    if (x > 0 and water_open(data[p - 1])) or (x < 15 and water_open(data[p + 1])) \
            or (z > 0 and water_open(data[p - 16])) or (z < 15 and water_open(data[p + 16])):
        open_sources[i] = true


func build_simulation_index(from_disk: bool = false) -> void:
    _index_oak()
    for id in [Ids.FLOWER_RED,Ids.FLOWER_YELLOW,Ids.BLUE_FLOWER,Ids.WHITE_FLOWER,Ids.CHERRY_LEAVES,Ids.HIVE,Ids.NATURAL_HIVE,Ids.FULL_HIVE]:
        var i: int = blocks.find(id)
        while i>=0:
            index_habitat(i)
            i=blocks.find(id,i+1)
    for id in [Ids.SAND, Ids.GRAVEL, Ids.SAND_BLOCK, Ids.CEMENT]:
        var i: int = blocks.find(id,256)
        while i >= 0:
            index_cell(i)
            i = blocks.find(id,i+1)
    # Só uma coluna reaberta pode ter água editada fora da faixa 0..127.
    var extended := from_disk and living != null
    var data: PackedByteArray = living.blocks if extended else blocks
    var offset: int = living.OFFSET if extended else 0
    for id in [Ids.WATER,
            Ids.FLOW_FIRST, Ids.FLOW_FIRST+1, Ids.FLOW_FIRST+2, Ids.FLOW_FIRST+3,
            Ids.FLOW_FIRST+4, Ids.FLOW_FIRST+5, Ids.FLOW_LAST, Ids.FLOW_FALLING]:
        var p: int = data.find(id,256)
        while p >= 0:
            index_water(p - offset, id)
            if from_disk and id == Ids.WATER:
                index_source(p - offset)
            p = data.find(id,p+1)

func world_cell(i: int) -> Vector3i:
    return Vector3i(cx*16+(i&15),i>>8,cz*16+((i>>4)&15))
