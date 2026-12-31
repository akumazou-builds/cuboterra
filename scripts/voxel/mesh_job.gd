extends RefCounted
## Job de worker: monta os arrays de malha das seções sujas de um chunk (apenas dados).

const Sight = preload("res://scripts/voxel/section_visibility.gd")
const Mesher = preload("res://scripts/voxel/chunk_mesher.gd")
const Volume = preload("res://scripts/living/volume.gd")
const Mounts = preload("res://scripts/living/cable_mounts.gd")
var floors := PackedInt32Array()
var tops := []
var focus_y := 0

var wood_axes := {}
var key: Vector2i = Vector2i.ZERO
var mask: int = 0
var section_order: Array[int] = []
var chunk_id: int = 0
var surface_only: bool = false
## Cópias (snapshots) [centro, -X, +X, -Z, +Z]
var blocks_n: Array = []
var diagonals: Array[PackedByteArray] = []
var hard_n: Array = []
var soft_n: Array = []
var biomes: PackedByteArray = PackedByteArray()
var biome_revision := 0
var torches: PackedInt32Array = PackedInt32Array()
var ymax: int = 0
var use_ao: bool = true
var occluder_tiles := PackedByteArray()
var transparent_leaves := false
var results: RefCounted = null
var finished: bool = false


func run() -> void:
    if results.cancelled:
        return
    var hard: PackedByteArray = Mesher.build_padded_heights(hard_n[0], hard_n[1], hard_n[2], hard_n[3], hard_n[4])
    var soft: PackedByteArray = Mesher.build_padded_heights(soft_n[0], soft_n[1], soft_n[2], soft_n[3], soft_n[4])
    if not floors.is_empty():
        _living_sections(hard,soft)
        return
    # Só copiar seções solicitadas e uma camada vizinha para luz, água e oclusão.
    var first := 128
    var last := -1
    for sy in range(8):
        if mask & (1 << sy):
            first = mini(first, sy * 16)
            last = sy * 16 + 15
    var floor_by_column := PackedByteArray()
    if surface_only:
        floor_by_column = Mesher._surface_floor(hard)
        var lowest := 127
        for y in floor_by_column:
            lowest = mini(lowest, y)
        first = maxi(first, lowest)
    var pad := Mesher.build_padded(blocks_n[0], blocks_n[1], blocks_n[2], blocks_n[3], blocks_n[4],
        maxi(0,first-1), mini(127,mini(last,ymax)+1))
    _fill_corners(pad,maxi(0,first-1),mini(127,mini(last,ymax)+1),0)
    var mesher = Mesher.new()
    mesher.wood_axes = wood_axes
    mesher.occluder_tiles = occluder_tiles
    mesher.transparent_leaves = transparent_leaves
    var sections: Array = mesher.mesh_chunk(pad, hard, soft, biomes, torches, key.x * 16, key.y * 16, mask, ymax, use_ao, surface_only, section_order, floor_by_column)
    _publish(sections)


func _publish(sections: Array) -> void:
    if not surface_only and not results.cancelled:
        var solid := Sight.blockers(occluder_tiles)
        for sec in sections:
            sec.portals = Sight.build(blocks_n[0],int(sec.sy)*4096,solid)
    results.push({"type": 1, "key": key, "chunk_id": chunk_id, "biome_revision": biome_revision, "surface_only": surface_only, "mask": mask, "sections": sections})
    finished = true


# O mesher opera sobre oito seções locais por vez. Os planos de borda leem
# o volume completo, inclusive em Y = -128, 0 e 128. A superfície distante
# fica sempre presente e os andares profundos acompanham o jogador.
func _fill_corners(pad: PackedByteArray, first: int, last: int, offset: int) -> void:
    for i in diagonals.size():
        var column := diagonals[i]
        if column.is_empty():
            continue
        var edge: int = [0,17,306,323][i]
        var col: int = [255,240,15,0][i]
        for j in range(first,last+1):
            pad[(j+1)*324+edge] = column[(j+offset)*256+col]


func _living_sections(hard: PackedByteArray, soft: PackedByteArray) -> void:
    var output := []
    var high := Volume.max_column(tops[0])
    for base in range(0,Volume.COUNT,8):
        var bits := (mask>>base)&255
        if bits == 0:
            continue
        var offset := base*16
        var y := offset+Volume.LOW
        var roof := mini(high-y,127)
        if y<0 and (surface_only or focus_y>y+127+64):
            roof = -1
        if roof<0:
            for s in 8:
                if bits & (1<<s):
                    output.append({"sy":base+s,"o":null,"t":null})
            continue
        var h := hard
        var light := soft
        if y!=0:
            h = PackedByteArray()
            h.resize(324)
            light = h.duplicate()
            if y<0:
                h.fill(127)
            else:
                var maps := []
                for top: PackedInt32Array in tops:
                    var map := PackedByteArray()
                    map.resize(256)
                    for j in 256:
                        map[j] = clampi(top[j]-y,0,127)
                    maps.append(map)
                h = Mesher.build_padded_heights(maps[0],maps[1],maps[2],maps[3],maps[4])
        var lowest := 0
        var floor_map := PackedByteArray()
        if surface_only and y==0:
            floor_map = Mesher._surface_floor(hard)
            for col in 256:
                floor_map[col] = mini(floor_map[col],clampi(floors[col]-1,0,127))
            lowest = 127
            for value in floor_map:
                lowest = mini(lowest,value)
        var start := maxi(-1 if offset>0 else 0,lowest-1)
        var last := mini(128 if y<384 else 127,roof+1)
        var pad := Mesher.build_padded(blocks_n[0],blocks_n[1],blocks_n[2],blocks_n[3],blocks_n[4],start,last,offset)
        if y==0 and key==Mounts.REGION:
            Mounts.apply_surface(pad)
        _fill_corners(pad,start,last,offset)
        var lamps := torches.duplicate()
        for i in range(1,lamps.size(),3):
            lamps[i] -= y
        var mesher := Mesher.new()
        mesher.wood_axes = wood_axes
        mesher.wood_base = y
        mesher.underground = y < 0
        mesher.transparent_leaves = transparent_leaves
        mesher.occluder_tiles = occluder_tiles
        var sections := mesher.mesh_chunk(pad,h,light,biomes,lamps,key.x*16,key.y*16,bits,roof,use_ao,
            not floor_map.is_empty(),[],floor_map)
        for sec in sections:
            sec.sy += base
            output.append(sec)
    _publish(output)
