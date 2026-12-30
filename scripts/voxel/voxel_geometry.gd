extends RefCounted
## Tabelas de geometria compartilhadas (faces do cubo, UVs, AO) e utilitários de malha.
## FACE_VERTS / FACE_UVS / AO_* foram geradas e validadas por tools/gen_geometry.py
## (sentido horário visto de fora, UV sem espelhamento).

const Ids = preload("res://scripts/core/ids.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")
const Bow = preload("res://scripts/voxel/bow_mesh.gd")
const BrewingLook = preload("res://scripts/systems/brewing_look.gd")
const IndustrialLook = preload("res://scripts/systems/industrial_look.gd")
const HandToolDetail = preload("res://scripts/voxel/hand_tool_detail.gd")
const Blade = preload("res://scripts/voxel/forged_blade.gd")
const HeldIcons = preload("res://scripts/voxel/held_icon_mesh.gd")
const HeldBlocks = preload("res://scripts/voxel/held_block_parts.gd")
const ShieldMesh = preload("res://scripts/player/shield_mesh.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")

const TILE_UV := 0.0625
const UV_INSET := 0.5 / Atlas.ATLAS_SIZE

# Faces: 0:+X 1:-X 2:+Y 3:-Y 4:+Z 5:-Z
const FACE_DX: Array = [1, -1, 0, 0, 0, 0]
const FACE_DY: Array = [0, 0, 1, -1, 0, 0]
const FACE_DZ: Array = [0, 0, 0, 0, 1, -1]
## Deslocamento no array "acolchoado" 18 x 130 x 18 (índice = x + z*18 + y*324).
const FACE_OFF: Array = [1, -1, 324, -324, 18, -18]
const FACE_SHADE: Array = [0.78, 0.78, 1.0, 0.55, 0.88, 0.88]

const FACE_VERTS: Array = [
    [Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(1, 1, 0)],
    [Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(0, 0, 1)],
    [Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(0, 1, 1)],
    [Vector3(0, 0, 0), Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 0, 0)],
    [Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 0, 1)],
    [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0)],
]
const FACE_UVS: Array = [
    [Vector2(1, 1), Vector2(0, 1), Vector2(0, 0), Vector2(1, 0)],
    [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)],
    [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)],
    [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)],
    [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)],
    [Vector2(1, 1), Vector2(0, 1), Vector2(0, 0), Vector2(1, 0)],
]
const AO_S1: Array = [-323, -323, 325, 325, -325, 323, 323, -325, 323, 325, 325, 323, -325, -325, -323, -323, 17, 17, 19, 19, -19, -17, -17, -19]
const AO_S2: Array = [-17, 19, 19, -17, -19, -19, 17, 17, 306, 306, 342, 342, -342, -306, -306, -342, -306, 342, 342, -306, -342, -342, 306, 306]
const AO_C: Array = [-341, -305, 343, 307, -343, 305, 341, -307, 305, 307, 343, 341, -343, -307, -305, -341, -307, 341, 343, -305, -343, -341, 307, 305]

static var _item_meshes: Dictionary = {}
static var _hand_blocks: Dictionary = {}
static var RECTS: Array = _make_rects()


static func _make_rects() -> Array:
    var out: Array = []
    for t in range(512):
        var x: float = float(t & 15) * TILE_UV
        var y: float = float(t >> 4) * TILE_UV
        out.append(Rect2(x + UV_INSET, (y + UV_INSET)*.5, TILE_UV - 2.0 * UV_INSET, (TILE_UV - 2.0 * UV_INSET)*.5))
    return out


static func tile_rect(tile: int) -> Rect2:
    return RECTS[tile]


static func _finish(verts: PackedVector3Array, uvs: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = verts
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_COLOR] = cols
    arrays[Mesh.ARRAY_INDEX] = idx
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    return mesh


## Cubo centrado na origem (itens largados no mundo). Cores: (céu, luz de bloco, sombra, tint).
static func cube_mesh(tile_top: int, tile_bottom: int, tile_side: int, size: float, block_light: float, facing_tile: int = -1, bevel := false) -> ArrayMesh:
    var verts := PackedVector3Array()
    var uvs := PackedVector2Array()
    var cols := PackedColorArray()
    var idx := PackedInt32Array()
    for f in range(6):
        var tile: int = tile_side
        if f == 2:
            tile = tile_top
        elif f == 3:
            tile = tile_bottom
        elif f == 5 and facing_tile >= 0:
            tile = facing_tile
        var rect: Rect2 = RECTS[tile]
        var fv: Array = FACE_VERTS[f]
        var fu: Array = FACE_UVS[f]
        var shade: float = FACE_SHADE[f]
        var base: int = verts.size()
        for k in range(4):
            var v: Vector3 = fv[k]
            var u: Vector2 = fu[k]
            var corner := (v - Vector3.ONE*.5)*size
            if bevel:
                var axis := Vector3(FACE_DX[f],FACE_DY[f],FACE_DZ[f])
                corner = corner*.925 + axis*size*.0375
                u = u*.925 + Vector2.ONE*.0375
            verts.push_back(corner)
            uvs.push_back(rect.position+u*rect.size)
            cols.push_back(Color(1.,block_light,shade,0.))
        idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
        # Os seis contornos se encontram no mesmo anel de oito cantos.
        # A textura continua até a aresta e mantém a transparência do vidro.
        if bevel:
            for k in 4:
                var b := base+k
                var next := base+(k+1)%4
                verts.append((fv[k]-Vector3.ONE*.5)*size*.969)
                uvs.append(rect.position+fu[k]*rect.size)
                cols.append(Color(1.,block_light,shade*.79,0.))
                idx.append_array(PackedInt32Array([b,b+4,next+4,b,next+4,next]))
    return _finish(verts, uvs, cols, idx)


## Quadrado de dupla face centrado na origem (itens que não são blocos).
static func sprite_mesh(tile: int, size: float, block_light: float) -> ArrayMesh:
    var rect: Rect2 = RECTS[tile]
    var h: float = size * 0.5
    var verts := PackedVector3Array([Vector3(-h, -h, 0.0), Vector3(-h, h, 0.0), Vector3(h, h, 0.0), Vector3(h, -h, 0.0)])
    var us: Array = [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)]
    var uvs := PackedVector2Array()
    var cols := PackedColorArray()
    for k in range(4):
        var u: Vector2 = us[k]
        uvs.push_back(Vector2(rect.position.x + u.x * rect.size.x, rect.position.y + u.y * rect.size.y))
        cols.push_back(Color(1.0, block_light, 1.0, 0.0))
    var idx := PackedInt32Array([0, 1, 2, 0, 2, 3, 0, 2, 1, 0, 3, 2])
    return _finish(verts, uvs, cols, idx)


static func item_mesh(id: int) -> ArrayMesh:
    if _item_meshes.has(id):
        return _item_meshes[id]
    var m: ArrayMesh
    if id in [Ids.APPLE_PIE,Ids.BERRY_TART,Ids.MUSHROOM_STEW]:
        m = preload("res://scripts/player/held_consumables.gd").mesh_for(id)
    elif id == Ids.BOW:
        m = Bow.mesh()
    elif id == Ids.BREWING_STAND:
        m = BrewingLook.item_mesh()
    elif not Ids.industrial_kind(id).is_empty():
        m = IndustrialLook.item_mesh(Ids.industrial_kind(id))
    elif id == Ids.SHIELD:
        m = ShieldMesh.mesh(tile_rect, FACE_VERTS, FACE_UVS, FACE_SHADE)
    elif Ids.boat_item(id):
        m = item_parts_mesh(HeldBlocks.boat(id))
    elif ItemDB.is_tool_item(id) or id in [Ids.STICK,Ids.TORCH]:
        m = _tool_mesh(id)
    elif ItemDB.is_block(id) and BlockDB.shape_of(id) != BlockDB.SHAPE_CROSS:
        m = cube_mesh(BlockDB.tile_for_face(id, 2), BlockDB.tile_for_face(id, 3), BlockDB.tile_for_face(id, 0), 0.28, 0.35)
    else:
        m = sprite_mesh(ItemDB.icon_tile(id), 0.4, 0.35)
    _item_meshes[id] = m
    return m


## Os drops baratos mantêm a malha anterior. Só o rig usa este LOD detalhado.
static func hand_mesh(id: int) -> ArrayMesh:
    if _hand_blocks.has(id):
        return _hand_blocks[id]
    if ItemDB.is_sword(id):
        var style := _tool_style(id)
        var sword := item_parts_mesh(Blade.hilt(style,Atlas.OAK_LOG_SIDE),style)
        _hand_blocks[id] = sword
        return sword
    if ItemDB.tool_type(id) in [BlockDB.TOOL_AXE,BlockDB.TOOL_PICKAXE,BlockDB.TOOL_SHOVEL]:
        var tool := _tool_mesh(id,true)
        _hand_blocks[id] = tool
        return tool
    if ItemDB.is_block(id):
        var pieces: Array = HeldBlocks.layout(id)
        if not pieces.is_empty():
            var detailed := item_parts_mesh(pieces)
            _hand_blocks[id] = detailed
            return detailed
        if BlockDB.shape_of(id) != BlockDB.SHAPE_CROSS and id != Ids.TORCH:
            var cube := cube_mesh(BlockDB.tile_for_face(id,2), BlockDB.tile_for_face(id,3),
                BlockDB.tile_for_face(id,0), .28, .35, BlockDB.icon_tile(id),true)
            _hand_blocks[id] = cube
            return cube
    if (Ids.boat_item(id) or ItemDB.is_tool_item(id) or not Ids.industrial_kind(id).is_empty()
            or id in [Ids.STICK,Ids.TORCH,Ids.BREWING_STAND,Ids.SHIELD,Ids.BOW]):
        return item_mesh(id)
    var tile := ItemDB.icon_tile(id)
    return HeldIcons.mesh(tile,tile_rect(tile),.109 if rounded_item(id) else .035)


static func rounded_item(id: int) -> bool:
    return (id >= Ids.EGG_FIRST and id < Ids.EGG_FIRST+Ids.EGG_COUNT
        or id in [Ids.ZOMBIE_EGG,Ids.SKELETON_EGG,Ids.SQUIRREL_EGG,Ids.GAS_BALLOON]
        or Ids.boss_egg(id) or id>=Ids.WATER_EGG_FIRST and id<Ids.WATER_EGG_FIRST+Ids.WATER_SPECIES.size())


static func _tool_style(id: int) -> int:
    return 3+((id-Ids.EXTRA_TOOL_FIRST)>>2) if id>=Ids.EXTRA_TOOL_FIRST else clampi(ItemDB.tool_tier(id)-1,0,2)


## Ferramentas centradas na pegada, com cabo longitudinal e lâmina volumétrica.
static func _tool_mesh(id: int, detailed := false) -> ArrayMesh:
    var kind: int = ItemDB.tool_type(id)
    var sword_style := _tool_style(id)
    var parts: Array = []
    if kind == BlockDB.TOOL_SWORD:
        # Silhueta de baixo custo para os drops, com o mesmo acabamento do punho.
        var metal := 209+sword_style
        var h: float = Blade.LENGTH[sword_style]
        var w: float = Blade.WIDTH[sword_style]
        return item_parts_mesh([
            [Vector3(.06,.285,.061),Vector3.ZERO,216],
            [Vector3(.08,.044,.08),Vector3(0,-.149,0),metal],
            [Vector3(w*2.,.043,.076),Vector3(0,.126,0),212 if sword_style>=2 else metal],
            [Vector3(w,h*.81,.042),Vector3(0,.145+h*.405,0),metal,Vector2(.76,.92)],
            [Vector3(w*.76,h*.19,.039),Vector3(0,.145+h*.905,0),metal,Vector2(.04,.15)]])
    if id == Ids.TORCH:
        parts.append([Vector3(.062,.42,.062),Vector3(0,.08,0),Atlas.OAK_LOG_SIDE])
        parts.append([Vector3(.086,.09,.086),Vector3(0,.29,0),216])
        parts.append([Vector3(.095,.12,.095),Vector3(0,.38,0),211])
        parts.append([Vector3(.05,.06,.05),Vector3(0,.47,0),Atlas.SNOW])
    elif id == Ids.STICK:
        parts.append([Vector3(0.063, 0.38, 0.058), Vector3(0, 0.08, 0), Atlas.OAK_LOG_SIDE])
    else:
        parts = HandToolDetail.fittings(kind,sword_style,Atlas.OAK_LOG_SIDE,detailed)
        return item_parts_mesh(parts,sword_style,kind)
    return item_parts_mesh(parts)


static func item_parts_mesh(parts: Array, blade_style := -1, kind := BlockDB.TOOL_SWORD) -> ArrayMesh:
    var vertices := PackedVector3Array()
    var uvs := PackedVector2Array()
    var colors := PackedColorArray()
    var indices := PackedInt32Array()
    for part in parts:
        var size: Vector3 = part[0]
        var center: Vector3 = part[1]
        var rect: Rect2 = tile_rect(part[2])
        var rotation := Basis(Vector3.BACK,part[6]) if part.size()>6 else Basis.IDENTITY
        for face in range(6):
            var start: int = vertices.size()
            for n in range(4):
                var unit: Vector3 = FACE_VERTS[face][n]
                var uv: Vector2 = FACE_UVS[face][n]
                var local := (unit - Vector3.ONE * 0.5) * size
                if part.size() > 3 and unit.y > 0.5:
                    local.x *= part[3].x
                    local.z *= part[3].y
                if part.size() > 4 and part[4] and unit.x < 0.5:
                    local.z *= 0.18
                vertices.append(center + rotation * local)
                uvs.append(rect.position + uv * rect.size)
                colors.append(Color(1, 0.25, FACE_SHADE[face] * (float(part[5]) if part.size() > 5 else 1.0), 0))
            indices.append_array(PackedInt32Array([start, start + 1, start + 2, start, start + 2, start + 3]))
    if blade_style >= 0 and kind != BlockDB.TOOL_SWORD:
        HandToolDetail.forge(kind,blade_style,tile_rect(209+blade_style),vertices,uvs,colors,indices)
    elif blade_style >= 0:
        Blade.append_blade(blade_style,tile_rect(209+blade_style),vertices,uvs,colors,indices)
    return _finish(vertices, uvs, colors, indices)


# Tórax equino com faces planas e uma faixa UV contínua por flanco.
static func equine_barrel(tile: int) -> ArrayMesh:
    var verts := PackedVector3Array()
    var colors := PackedColorArray()
    var uvs := PackedVector2Array()
    var indices := PackedInt32Array()
    var rect := tile_rect(tile)
    const RING := [Vector2(-0.68,1),Vector2(0.68,1),Vector2(1,0.61),Vector2(1,-0.48),
        Vector2(0.65,-1),Vector2(-0.65,-1),Vector2(-1,-0.48),Vector2(-1,0.61)]
    # z, raio transversal, raio vertical, altura da linha dorsal
    const RIBS := [Vector4(-.52,.35,.36,-.02),Vector4(-.34,.48,.51,.035),
        Vector4(-.12,.50,.50,.025),Vector4(.11,.45,.425,.02),
        Vector4(.33,.515,.50,.055),Vector4(.52,.40,.41,.015)]
    for r in range(RIBS.size()):
        var rib: Vector4 = RIBS[r]
        for pt: Vector2 in RING:
            verts.append(Vector3(pt.x*rib.y,pt.y*rib.z+rib.w,rib.x))
            uvs.append(rect.position+Vector2(clampf(rib.x+.5,0,1),.5-pt.y*.49)*rect.size)
            colors.append(Color(1,0,0.83+pt.y*.13,0))
    for r in range(RIBS.size()-1):
        for n in range(8):
            var a := r*8+n
            var b := r*8+(n+1)%8
            indices.append_array(PackedInt32Array([a,b,a+8,b,b+8,a+8]))
    for n in range(1,7):
        var k := (RIBS.size()-1)*8
        indices.append_array(PackedInt32Array([0,n+1,n,k,k+n,k+n+1]))
    return _finish(verts,uvs,colors,indices)


## Contorno em linhas de um cubo unitário (seleção de bloco).
static func wire_cube_mesh(grow: float) -> ArrayMesh:
    var lo: float = -grow
    var hi: float = 1.0 + grow
    var pts: Array = [
        Vector3(lo, lo, lo), Vector3(hi, lo, lo), Vector3(hi, lo, hi), Vector3(lo, lo, hi),
        Vector3(lo, hi, lo), Vector3(hi, hi, lo), Vector3(hi, hi, hi), Vector3(lo, hi, hi),
    ]
    var edges: Array = [0, 1, 1, 2, 2, 3, 3, 0, 4, 5, 5, 6, 6, 7, 7, 4, 0, 4, 1, 5, 2, 6, 3, 7]
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(pts)
    arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(edges)
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
    return mesh
