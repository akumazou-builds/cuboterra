extends RefCounted
## Ligações entre as seis faces de cada seção de 16³. As seis primeiras
## posições indicam as saídas por face de entrada. Em seções mistas, os
## bytes seguintes identificam as saídas da região de ar de cada voxel.
const DB = preload("res://scripts/voxel/block_database.gd")
const DIR := [Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK,Vector3i.DOWN,Vector3i.UP]
const STEP := [-1,1,-16,16,-256,256]
const OPEN := [63,63,63,63,63,63]
const WALL := 255
const VISITED := 128
var links := {}
var nodes := {}
var dirty := true
var hidden := 0
var _eye := Vector3i.MAX
var _exits := -1
var _seen := {}
var _lo := Vector3i.MAX
var _hi := Vector3i.MIN
var _refresh_links := true
var _bounds_dirty := true


static func blockers(tiles: PackedByteArray) -> PackedByteArray:
    var solid := DB.HARD_BLOCK.duplicate()
    for i in 256:
        if solid[i]==0:
            continue
        if not DB.OPAQUE[i]:
            solid[i]=0
        elif not tiles.is_empty():
            for side in 3:
                if not tiles[DB.TILES[i*3+side]]:
                    solid[i]=0
                    break
    return solid


static func _edges() -> PackedByteArray:
    var faces := PackedByteArray()
    faces.resize(4096)
    for i in 4096:
        faces[i] = int((i&15)==0) | (int((i&15)==15)<<1) | (int((i&240)==0)<<2) | (int((i&240)==240)<<3) | (int(i<256)<<4) | (int(i>=3840)<<5)
    return faces


static var edges := _edges()


# Executado no worker com o mesmo snapshot que gerou as faces da malha.
static func build(blocks: PackedByteArray, offset: int, solid: PackedByteArray) -> PackedByteArray:
    var voxels := blocks.slice(offset,offset+4096)
    if voxels.count(0)==4096:
        return PackedByteArray(OPEN)
    if solid[voxels[0]] and voxels.count(voxels[0])==4096:
        return PackedByteArray([0,0,0,0,0,0])
    var data := PackedByteArray()
    data.resize(4102)
    var count := 0
    for i in 4096:
        if solid[voxels[i]]:
            data[6+i] = WALL
            count += 1
    if count==4096:
        return PackedByteArray([0,0,0,0,0,0])
    if count==0:
        return PackedByteArray(OPEN)
    var queue := PackedInt32Array()
    queue.resize(4096)
    for start in 4096:
        if data[start+6]!=0:
            continue
        queue[0] = start
        data[start+6] = VISITED
        var end := 1
        var head := 0
        var exits := 0
        while head<end:
            var i := queue[head]
            head += 1
            var edge := edges[i]
            exits |= edge
            for d in 6:
                if edge & (1<<d):
                    continue
                var j: int = i + STEP[d]
                if data[j+6]==0:
                    data[j+6] = VISITED
                    queue[end] = j
                    end += 1
        for k in end:
            data[queue[k]+6] = VISITED | exits
        for d in 6:
            if exits & (1<<d):
                data[d] |= exits
    return data


func drop_column(key: Vector2i, count: int, base: int) -> void:
    for y in range(base,base+count):
        var p := Vector3i(key.x,y,key.y)
        if nodes.has(p):
            nodes[p].layers = 1
            nodes.erase(p)
        if links.erase(p):
            _refresh_links = true
            _bounds_dirty = true
            dirty = true


func connect_section(p: Vector3i, data: PackedByteArray) -> void:
    if links.has(p):
        var previous: PackedByteArray = links[p]
        if previous==data:
            return
    links[p] = data
    _refresh_links = true
    dirty = true


func track(p: Vector3i, node) -> void:
    if nodes.get(p)==node:
        return
    if node == null:
        nodes.erase(p)
        _bounds_dirty = true
    else:
        nodes[p] = node
        if _lo!=_lo.min(p) or _hi!=_hi.max(p):
            _lo = _lo.min(p)
            _hi = _hi.max(p)
            _refresh_links = true
    dirty = true


func _origin_mask(p: Vector3i, cell: Vector3i) -> int:
    if not links.has(p):
        return 63
    var data: PackedByteArray = links[p]
    if data.size()==6:
        return 63 if data[0] else -1
    var label := data[6+(cell.x&15)+((cell.z&15)<<4)+((cell.y&15)<<8)]
    return -1 if label==WALL else label&63


# Um raio reto nunca inverte o sentido de um eixo. A fila por distância
# reúne todas as entradas de uma seção antes de propagar as saídas.
# A seção de destino ainda é visível se só apresenta uma parede ao raio.
func reachable(origin: Vector3i, mask: int, lo: Vector3i, hi: Vector3i) -> Dictionary:
    var seen := {origin:mask}
    var queue: Array[Vector3i] = [origin]
    var head := 0
    while head<queue.size():
        var p := queue[head]
        head += 1
        var exits: int = seen[p]
        if not exits:
            continue
        for d in 6:
            if not (exits & (1<<d)):
                continue
            var q: Vector3i = p + DIR[d]
            if q.x<lo.x or q.x>hi.x or q.z<lo.z or q.z>hi.z or q.y<lo.y or q.y>hi.y:
                continue
            if (q-origin).length_squared() < (p-origin).length_squared():
                continue
            if not seen.has(q):
                seen[q] = 0
                queue.append(q)
            seen[q] |= links[q][d^1] if links.has(q) else 63
    return seen


func update(eye: Vector3, enabled: bool) -> void:
    var cell := Vector3i(eye.floor())
    var at := Vector3i(cell.x>>4,cell.y>>4,cell.z>>4)
    var exits := _origin_mask(at,cell) if enabled else -1
    if not dirty and at==_eye and exits==_exits:
        return
    dirty = false
    # A integração de uma malha que já tinha ligações prontas não requer
    # percorrer o grafo outra vez, inclusive numa virada rápida de câmera.
    if _bounds_dirty:
        _lo = Vector3i.MAX
        _hi = Vector3i.MIN
        for p: Vector3i in nodes:
            _lo = _lo.min(p)
            _hi = _hi.max(p)
        _refresh_links = true
        _bounds_dirty = false
    if _refresh_links or at!=_eye or exits!=_exits:
        _eye = at
        _exits = exits
        _refresh_links = false
        _seen = {}
        if exits>=0 and at.x>=_lo.x and at.x<=_hi.x and at.z>=_lo.z and at.z<=_hi.z and at.y>=_lo.y-1 and at.y<=_hi.y+1:
            _seen = reachable(at,exits,_lo.min(at),_hi.max(at))
    hidden = 0
    for p: Vector3i in nodes:
        var show_section := _seen.is_empty() or _seen.has(p)
        if not show_section:
            hidden += 1
        # Ocultar o nó também retiraria seu oclusor da cena e reconstruiria
        # a estrutura de aceleração. Alterar apenas a camada de desenho.
        var layer := int(show_section)
        if nodes[p].layers!=layer:
            nodes[p].layers = layer
