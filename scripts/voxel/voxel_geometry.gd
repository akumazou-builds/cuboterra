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
static func cube_mesh(tile_top: int, tile_bottom: int, tile_side: int, size: float, block_light: float, facing_tile: int = -1) -> ArrayMesh:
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
            verts.push_back((v - Vector3(0.5, 0.5, 0.5)) * size)
            uvs.push_back(Vector2(rect.position.x + u.x * rect.size.x, rect.position.y + u.y * rect.size.y))
            cols.push_back(Color(1.0, block_light, shade, 0.0))
        idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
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
    if id == Ids.BOW:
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
    if ItemDB.is_block(id):
        var pieces: Array = HeldBlocks.layout(id)
        if not pieces.is_empty():
            var detailed := item_parts_mesh(pieces)
            _hand_blocks[id] = detailed
            return detailed
        if BlockDB.shape_of(id) != BlockDB.SHAPE_CROSS and id != Ids.TORCH:
            var cube := cube_mesh(BlockDB.tile_for_face(id,2), BlockDB.tile_for_face(id,3),
                BlockDB.tile_for_face(id,0), .28, .35, BlockDB.icon_tile(id))
            _hand_blocks[id] = cube
            return cube
    if (Ids.boat_item(id) or ItemDB.is_tool_item(id) or not Ids.industrial_kind(id).is_empty()
            or id in [Ids.STICK,Ids.TORCH,Ids.BREWING_STAND,Ids.SHIELD,Ids.BOW]):
        return item_mesh(id)
    var tile := ItemDB.icon_tile(id)
    return HeldIcons.mesh(tile,tile_rect(tile))


static func _tool_style(id: int) -> int:
    return 3+((id-Ids.EXTRA_TOOL_FIRST)>>2) if id>=Ids.EXTRA_TOOL_FIRST else clampi(ItemDB.tool_tier(id)-1,0,2)


## Ferramentas centradas na pegada, com cabo longitudinal e lâmina volumétrica.
static func _tool_mesh(id: int) -> ArrayMesh:
    var kind: int = ItemDB.tool_type(id)
    var sword_style := _tool_style(id)
    var head_tile: int = 209 + sword_style
    var parts: Array = []
    if id == Ids.TORCH:
        parts.append([Vector3(.062,.42,.062),Vector3(0,.08,0),Atlas.OAK_LOG_SIDE])
        parts.append([Vector3(.086,.09,.086),Vector3(0,.29,0),216])
        parts.append([Vector3(.095,.12,.095),Vector3(0,.38,0),211])
        parts.append([Vector3(.05,.06,.05),Vector3(0,.47,0),Atlas.SNOW])
    elif id == Ids.STICK:
        parts.append([Vector3(0.063, 0.38, 0.058), Vector3(0, 0.08, 0), Atlas.OAK_LOG_SIDE])
    else:
        var handle_height: float = 0.24 if kind == BlockDB.TOOL_SWORD else 0.45
        var handle_y: float = 0.0 if kind == BlockDB.TOOL_SWORD else 0.11
        parts.append([Vector3(0.066, handle_height, 0.062), Vector3(0, handle_y, 0), Atlas.OAK_LOG_SIDE])
        parts.append([Vector3(0.076, 0.075, 0.069), Vector3(0, -0.10, 0), Atlas.WOOD_BLOCK])
        var collar := 212 if sword_style >= 2 else 216
        if kind != BlockDB.TOOL_SWORD:
            parts.append([Vector3(.078,.041,.075),Vector3(0,.193,0),collar])
        match kind:
            BlockDB.TOOL_AXE:
                # Um pescoço estreito separa o cabo da barba de corte alargada.
                parts.append([Vector3(.086,.092,.09),Vector3(.003,.285,0),head_tile])
                parts.append([Vector3(.097,.064,.064),Vector3(-.079,.29,0),head_tile])
                parts.append([Vector3(.068,.097,.066),Vector3(-.13,.281,0),head_tile])
                parts.append([Vector3(.059,.165,.063),Vector3(-.167,.266,0),head_tile])
                parts.append([Vector3(.041,.229,.054),Vector3(-.201,.251,0),head_tile])
                parts.append([Vector3(.046,.156,.048),Vector3(-.235,.254,0),head_tile,Vector2(.96,1),true])
                parts.append([Vector3(.048,.055,.046),Vector3(-.193,.133,0),head_tile,Vector2(1.15,1),true])
                parts.append([Vector3(.029,.046,.039),Vector3(-.157,.113,0),head_tile,Vector2(.81,1),true])
                parts.append([Vector3(.034,.037,.096),Vector3(0,.283,0),collar])
            BlockDB.TOOL_PICKAXE:
                parts.append([Vector3(.265,.065,.072),Vector3(0,.295,0),head_tile])
                parts.append([Vector3(.089,.104,.084),Vector3(0,.289,0),collar])
                parts.append([Vector3(.041,.047,.093),Vector3(0,.288,0),head_tile])
                for side in [-1.0,1.0]:
                    parts.append([Vector3(.079,.064,.061),Vector3(side*.157,.273,0),head_tile])
                    parts.append([Vector3(.055,.060,.048),Vector3(side*.205,.233,0),head_tile])
                    parts.append([Vector3(.014,.069,.014),Vector3(side*.221,.176,0),head_tile,Vector2(3.1,2.8)])
            BlockDB.TOOL_SHOVEL:
                parts.append([Vector3(.198,.142,.073),Vector3(0,.342,0),head_tile,Vector2(.91,.86)])
                parts.append([Vector3(.042,.142,.084),Vector3(0,.313,0),head_tile])
                parts.append([Vector3(.18,.087,.059),Vector3(0,.452,0),head_tile,Vector2(.23,.57)])
                for side in [-1.0,1.0]:
                    parts.append([Vector3(.028,.095,.045),Vector3(side*.069,-.151,0),collar])
                parts.append([Vector3(.168,.036,.048),Vector3(0,-.195,0),216])
                parts.append([Vector3(.16,.027,.048),Vector3(0,-.111,0),collar])
            BlockDB.TOOL_SWORD:
                var width: float = [0.10, 0.14, 0.09, 0.12, 0.10, 0.135, 0.16][sword_style]
                var blade: float = [0.30, 0.32, 0.46, 0.38, 0.49, 0.43, 0.48][sword_style]
                var guard: float = [0.16, 0.19, 0.23, 0.25, 0.22, 0.27, 0.29][sword_style]
                parts.append([Vector3(guard, 0.046, 0.088), Vector3(0, 0.126, 0), collar])
                # Perfil da lâmina em cinco segmentos: sabre curvo, folha de diamante e gumes de deborita.
                const WIDTHS := [[1,.96,.89,.75,.47], [1,1,.98,.80,.56], [.95,.90,.85,.76,.48],
                    [.80,.86,1.05,1.15,.64], [.70,.91,1.16,.88,.48], [1.16,1,.80,.67,.51], [1.16,.78,1.03,.72,.49]]
                for segment in range(5):
                    var bend: float = (0.004 * segment * segment) if sword_style == 3 else 0.0
                    var span: float = blade / 5.0
                    parts.append([Vector3(width * WIDTHS[sword_style][segment],span,0.040),
                        Vector3(bend,0.15+span*(segment+0.5),0),head_tile,
                        Vector2(float(WIDTHS[sword_style][segment+1])/WIDTHS[sword_style][segment] if segment<4 else 0.45,1.0)])
                parts.append([Vector3(width*0.22,0.048,0.028),
                    Vector3(0.067 if sword_style == 3 else 0.0,0.174+blade,0),head_tile,Vector2(0.08,0.12)])
                parts.append([Vector3(0.078, 0.046, 0.074), Vector3(0, -0.134, 0), 216])
                if sword_style >= 3:
                    for side in [-1, 1]:
                        parts.append([Vector3(0.037, 0.078, 0.070), Vector3(side * (guard * 0.5 - 0.016), 0.148, 0), head_tile])
        HandToolDetail.polish(parts, kind, sword_style, head_tile)
    return item_parts_mesh(parts)


static func item_parts_mesh(parts: Array, blade_style := -1) -> ArrayMesh:
    var vertices := PackedVector3Array()
    var uvs := PackedVector2Array()
    var colors := PackedColorArray()
    var indices := PackedInt32Array()
    for part in parts:
        var size: Vector3 = part[0]
        var center: Vector3 = part[1]
        var rect: Rect2 = tile_rect(part[2])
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
                vertices.append(center + local)
                uvs.append(rect.position + uv * rect.size)
                colors.append(Color(1, 0.25, FACE_SHADE[face] * (float(part[5]) if part.size() > 5 else 1.0), 0))
            indices.append_array(PackedInt32Array([start, start + 1, start + 2, start, start + 2, start + 3]))
    if blade_style >= 0:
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
