extends RefCounted
## Abaulamento do desenho pelos contornos opacos. Preserva rostos dos ovos,
## recortes internos e textura ativa nas duas faces, sem cubos internos.
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const TILE := 32
const SIZE := .36
const HALF_Z := .012
static var _cache: Dictionary = {}
static var _source: Image


static func mesh(tile: int, rect: Rect2, depth := .034) -> ArrayMesh:
    var image := Atlas.get_image()
    if image != _source:
        _cache.clear()
        _source = image
    if _cache.has(tile):
        return _cache[tile]
    var offset := Vector2i((tile & 15) * TILE, (tile >> 4) * TILE)
    var mask := PackedByteArray()
    mask.resize(TILE*TILE)
    for y in TILE:
        for x in TILE:
            mask[y*TILE+x] = int(image.get_pixelv(offset + Vector2i(x,y)).a >= .5)
    var surf := SurfaceTool.new()
    surf.begin(Mesh.PRIMITIVE_TRIANGLES)
    _relief(surf,mask,rect,depth)
    # Percorre quatro fronteiras e agrega trechos lineares em um quad por trecho.
    for direction in 4:
        var dx := [-1,1,0,0][direction] as int
        var dy := [0,0,-1,1][direction] as int
        for line in TILE:
            var row := 0
            while row < TILE:
                var x := line if dx != 0 else row
                var y := row if dx != 0 else line
                if not _boundary(mask,x,y,dx,dy):
                    row += 1
                    continue
                var start := row
                row += 1
                while row < TILE and _boundary(mask,line if dx != 0 else row,
                    row if dx != 0 else line,dx,dy):
                    row += 1
                var a := Vector2(float(x), float(y))
                var b := Vector2(float(x + (0 if dx != 0 else row-start)),float(y + (row-start if dx != 0 else 0)))
                var tex0 := rect.position + rect.size * ((a + Vector2(.07,.07)) / float(TILE))
                var tex1 := rect.position + rect.size * ((b + Vector2(.07,.07) - Vector2(0,.11) if dx != 0 else b + Vector2(-.04,.07)) / float(TILE))
                a += Vector2(maxi(dx,0),maxi(dy,0))
                b += Vector2(maxi(dx,0),maxi(dy,0))
                var from := Vector2((a.x/TILE-.5)*SIZE,(.5-a.y/TILE)*SIZE)
                var to := Vector2((b.x/TILE-.5)*SIZE,(.5-b.y/TILE)*SIZE)
                _quad(surf,PackedVector3Array([Vector3(from.x,from.y,HALF_Z),
                    Vector3(to.x,to.y,HALF_Z),Vector3(to.x,to.y,-HALF_Z),
                    Vector3(from.x,from.y,-HALF_Z)]), PackedVector2Array([tex0,tex1,tex1,tex0]),
                    dx > 0 or dy < 0,.67 if dx != 0 else (.91 if dy < 0 else .61))
    surf.index()
    var result := surf.commit()
    _cache[tile] = result
    return result


# Distância de cada canto ao recorte. As duas passadas calculam toda a
# superfície ao equipar, inclusive para um anel com abertura no centro.
static func _relief(surf: SurfaceTool, mask: PackedByteArray, rect: Rect2, depth: float) -> void:
    const W := TILE+1
    var levels := PackedInt32Array()
    levels.resize(W*W)
    for y in range(1,TILE):
        for x in range(1,TILE):
            var p := y*TILE+x
            if mask[p]*mask[p-1]*mask[p-TILE]*mask[p-TILE-1]:
                var i := y*W+x
                levels[i] = 1+mini(levels[i-1],levels[i-W])
    var radius := 3
    for y in range(TILE-1,0,-1):
        for x in range(TILE-1,0,-1):
            var i := y*W+x
            levels[i] = mini(levels[i],1+mini(levels[i+1],levels[i+W]))
            radius = maxi(radius,levels[i])
    var heights := PackedFloat32Array()
    for level in radius+1:
        var t := float(level)/radius
        heights.append(HALF_Z+depth*sqrt(t*(2.-t)))
    for y in TILE:
        var x := 0
        while x<TILE:
            var a := x
            x += 1
            if not mask[y*TILE+a]:
                continue
            var j := y*W+a
            var top := levels[j]
            var bot := levels[j+W]
            if levels[j+1]==top and levels[j+W+1]==bot:
                while x<TILE and mask[y*TILE+x] and levels[y*W+x+1]==top and levels[(y+1)*W+x+1]==bot:
                    x += 1
            var right := y*W+x
            var shine := clampf(.94+.07*(bot-top)+.045*(top-levels[right]),.72,1.)
            for side in [-1.,1.]:
                var points := PackedVector3Array()
                var uv := PackedVector2Array()
                for k: int in [j+W,j,right,right+W]:
                    var st := Vector2(k%W,floorf(float(k)/W))/TILE
                    points.append(Vector3((st.x-.5)*SIZE,(.5-st.y)*SIZE,side*heights[levels[k]]))
                    uv.append(rect.position+rect.size*st)
                _quad(surf,points,uv,side<0.,shine)


static func _boundary(mask: PackedByteArray, x: int, y: int, dx: int, dy: int) -> bool:
    if mask[y*TILE+x] == 0:
        return false
    var nx := x+dx
    var ny := y+dy
    return nx < 0 or nx >= TILE or ny < 0 or ny >= TILE or mask[ny*TILE+nx] == 0


static func _quad(surf: SurfaceTool, points: PackedVector3Array, uv: PackedVector2Array,
        reverse: bool, shade: float) -> void:
    surf.set_color(Color(1,.30,shade,0))
    for i: int in ([0,2,1,0,3,2] if reverse else [0,1,2,0,2,3]):
        surf.set_uv(uv[i])
        surf.add_vertex(points[i])
