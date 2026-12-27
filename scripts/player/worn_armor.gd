extends RefCounted
## Faces desenhadas em pixels para armadura equipada. Nada usa o atlas de ícones.
## Reusa malhas por dimensão e materiais por ID, sem trabalho a cada quadro.
const Geo = preload("res://scripts/voxel/voxel_geometry.gd")
const Ids = preload("res://scripts/core/ids.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const PX := 32
const SHOULDER := 4
const GILT := Color("c88a3c")
const EDGE := Color("f4cf7c")
const STRAP := Color("522c23")
# Tons da matriz medieval.py sob a mesma luz, incluindo gema e pluma.
const PALETTES := [
    ["381f23", "783d29", "ab612f", "e1a457", "8b9c4d"],
    ["2c364c", "65728d", "a6b6ce", "e2edef", "bd3134"],
    ["783929", "b27128", "e5ad3c", "ffe389", "ac48d5"],
    ["1a465c", "25899c", "48c5bf", "a7f1df", "bd3134"],
    ["3b2253", "713795", "a46dcc", "dbaff4", "42c9c1"],
    ["643941", "a65e61", "e2917b", "f7ceb2", "5ba982"],
    ["2b203f", "54326e", "8861ad", "d5b1ef", "e2a944"],
]
static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}


class Shell:
    var vertices := PackedVector3Array()
    var normals := PackedVector3Array()
    var uv := PackedVector2Array()
    var indices := PackedInt32Array()

    func box(dimensions: Vector3, center: Vector3, role: int, detail := Rect2i()) -> void:
        for face in range(6):
            var base := vertices.size()
            var region := Rect2i(face * PX, 0, PX, PX)
            # A face inferior abriga os detalhes do elmo e das ombreiras. A
            # própria base usa só a faixa escura para não repetir os desenhos.
            if detail.has_area():
                region = Rect2i(detail.position + Vector2i(PX * 3, 0), detail.size)
            elif role == SHOULDER and face != 2:
                region = Rect2i(PX * 3, 0, PX, PX)
            elif face == 3 and role in [0, 1]:
                region = Rect2i(PX * 3, 0, 1, 1)
            for index in range(4):
                vertices.append(center + (Geo.FACE_VERTS[face][index] - Vector3.ONE * .5) * dimensions)
                normals.append(Vector3(Geo.FACE_DX[face], Geo.FACE_DY[face], Geo.FACE_DZ[face]))
                var point: Vector2 = Geo.FACE_UVS[face][index]
                var pixel := Vector2(region.position) + Vector2(.5,.5) + point * Vector2(region.size - Vector2i.ONE)
                uv.append(pixel / Vector2(PX * 6, PX))
            indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))

    func append_to(mesh: ArrayMesh) -> void:
        var arrays := []
        arrays.resize(Mesh.ARRAY_MAX)
        arrays[Mesh.ARRAY_VERTEX] = vertices
        arrays[Mesh.ARRAY_NORMAL] = normals
        arrays[Mesh.ARRAY_TEX_UV] = uv
        arrays[Mesh.ARRAY_INDEX] = indices
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


static func mesh_for(dimensions: Vector3, role: int) -> ArrayMesh:
    var key := Vector4(dimensions.x, dimensions.y, dimensions.z, role)
    if _meshes.has(key):
        return _meshes[key]
    var mesh := ArrayMesh.new()
    var shell := Shell.new()
    shell.box(dimensions, Vector3.ZERO, role)
    shell.append_to(mesh)
    if role == 0:
        # Abertura da viseira deixa visíveis os olhos, piscadas e a boca.
        var guard := Shell.new()
        for side in [-1.0, 1.0]:
            guard.box(Vector3(.086,.282,.083), Vector3(side*.201,-.217,-.207), role, Rect2i(1,1,13,14))
            guard.box(Vector3(.024,.239,.415), Vector3(side*.238,-.199,.025), role, Rect2i(16,17,14,14))
        guard.box(Vector3(.486,.256,.025), Vector3(0,-.203,.229), role, Rect2i(16,17,14,14))
        guard.box(Vector3(.048,.152,.025), Vector3(0,-.105,-.246), role, Rect2i(1,17,13,14))
        # Uma única crista em degraus, presa à campana e curvada para trás.
        var plume := Rect2i(16,1,14,14)
        guard.box(Vector3(.068,.092,.092), Vector3(0,.125,-.041), role, plume)
        guard.box(Vector3(.076,.081,.195), Vector3(0,.174,.028), role, plume)
        guard.box(Vector3(.058,.055,.122), Vector3(0,.152,.173), role, plume)
        guard.append_to(mesh)
    _meshes[key] = mesh
    return mesh


static func material_for(id: int) -> StandardMaterial3D:
    if _materials.has(id):
        return _materials[id]
    var piece: int = ItemDB.armor_piece(id)
    if piece < 0:
        return null
    @warning_ignore("integer_division")
    var family := 6 if id >= Ids.TULAMEENITE_TRANSMUTED_FIRST else (id - Ids.ARMOR_FIRST) / Ids.ARMOR_PIECES
    var colors: Array[Color] = []
    for hex: String in PALETTES[family]:
        colors.append(Color(hex))
    var image := Image.create_empty(PX * 6, PX, false, Image.FORMAT_RGB8)
    for f in range(6):
        var cel := Image.create_empty(PX, PX, false, Image.FORMAT_RGB8)
        var p: Array[Color] = []
        var shade: float = [0.84, 0.84, 1.0, 0.69, 0.88, 0.96][f]
        for color: Color in colors:
            p.append(color.darkened(1.0 - shade))
        _plate(cel, p, piece, f, family)
        image.blit_rect(cel, Rect2i(0, 0, PX, PX), Vector2i(f * PX, 0))
    var material := StandardMaterial3D.new()
    # A prévia possui seu próprio viewport sem luzes e usa a mesma cópia do material.
    # A luz direcional é desenhada nos pixels, sem reflexos artificiais.
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
    material.texture_repeat = false
    material.albedo_texture = ImageTexture.create_from_image(image)
    _materials[id] = material
    return material


static func _rect(image: Image, x: int, y: int, w: int, h: int, color: Color) -> void:
    image.fill_rect(Rect2i(x, y, w, h), color)


static func _rivet(image: Image, x: int, y: int, p: Array[Color]) -> void:
    _rect(image, x, y, 3, 3, p[0])
    _rect(image, x, y, 2, 1, p[3])
    _rect(image, x + 1, y + 1, 1, 1, p[2])


static func _buckle(image: Image, x: int, y: int) -> void:
    _rect(image, x - 5, y - 4, 10, 8, STRAP)
    _rect(image, x - 4, y - 3, 8, 6, GILT)
    _rect(image, x - 3, y - 2, 6, 4, STRAP)
    _rect(image, x - 3, y - 3, 5, 1, EDGE)
    _rect(image, x, y, 4, 1, EDGE)


static func _gem(image: Image, p: Array[Color], x: int, y: int, radius: int, color: Color) -> void:
    for row in range(-radius, radius + 1):
        var width := radius - absi(row)
        _rect(image, x - width - 1, y + row, width * 2 + 2, 1, p[0])
        if width > 0:
            _rect(image, x - width, y + row, width * 2, 1, color if row <= 0 else color.darkened(.30))
    _rect(image, x - 2, y - 1, 2, 1, color.lightened(.73))


static func _helm_trim(image: Image, p: Array[Color], leather: bool) -> void:
    image.fill(p[0])
    # Abas da viseira, pluma, nasal, nuca. Coordenadas compartilhadas com mesh_for.
    _rect(image, 2, 1, 12, 13, p[1])
    _rect(image, 2, 1, 8, 12, p[2])
    _rect(image, 2, 1, 11, 1, p[3])
    _rect(image, 2, 13, 11, 1, GILT)
    if leather:
        _buckle(image, 8, 8)
    else:
        for x in [4, 8]:
            _rect(image, x, 4, 2, 6, p[0])
            _rect(image, x, 3, 2, 1, p[3])
    _rect(image, 16, 1, 14, 14, p[4].darkened(.4))
    _rect(image, 16, 1, 14, 9, p[4])
    _rect(image, 16, 1, 14, 2, p[4].lightened(.39))
    for x in [17, 22, 27]:
        _rect(image, x, 6, 2, 5, p[4].lightened(.16))
    _rect(image, 2, 17, 11, 14, STRAP if leather else GILT)
    _rect(image, 3, 17, 3, 12, p[2] if leather else EDGE)
    _rect(image, 16, 17, 14, 13, p[1])
    _rect(image, 16, 17, 14, 6, p[2])
    _rect(image, 16, 28, 14, 1, GILT)
    _rivet(image, 21, 22, p)


static func _plate(image: Image, p: Array[Color], piece: int, face: int, family: int) -> void:
    var leather := family == 0
    var front := face == 5
    image.fill(p[0])
    _rect(image, 1, 1, 30, 29, p[1])
    _rect(image, 2, 2, 28, 1, p[2])
    _rect(image, 1, 2, 1, 27, p[2])
    for n in range(8):
        var x := 4 + (n * 7 + piece * 3 + face * 5) % 22
        var y := 5 + (n * 11 + face * 3) % 19
        _rect(image, x, y, 3, 1, p[1].lerp(p[2], .18))
    if face == 3 and piece == 0:
        _helm_trim(image, p, leather)
        return
    if face == 3 and piece == 1:
        # Ombreiras separadas do desenho do peitoral e de seu brasão.
        _rect(image, 1, 1, 30, 13, p[2])
        _rect(image, 3, 2, 18, 3, p[3])
        _rect(image, 1, 22, 30, 5, STRAP if leather else GILT)
        for x in range(4, 30, 5):
            _rect(image, x, 23, 2, 1, p[3] if leather else EDGE)
        _rivet(image, 4, 10, p)
        _rivet(image, 25, 10, p)
        return
    if face == 2 or face == 3:
        _rect(image, 13, 3, 6, 26, p[0])
        _rect(image, 14, 4, 4, 24, p[2])
        _rect(image, 15, 7, 2, 13, p[3])
        return
    for corner in [3,26]:
        _rivet(image, corner, 3, p)
    match piece:
        0:
            _rect(image, 3, 6, 16, 13, p[2])
            _rect(image, 4, 6, 7, 5, p[3])
            _rect(image, 0, 21, PX, 7, STRAP if leather else GILT)
            _rect(image, 0, 21, PX, 2, p[3] if leather else EDGE)
            if front:
                _rect(image, 14, 0, 4, PX, STRAP if leather else GILT)
                _rect(image, 14, 0, 1, PX, p[3] if leather else EDGE)
                if leather:
                    _buckle(image, 16, 24)
                else:
                    _gem(image, p, 16, 23, 4, p[4])
        1:
            _rect(image, 3, 5, 26, 12, p[2])
            _rect(image, 4, 7, 8, 2, p[3])
            if leather:
                for i in range(22):
                    var x := 25 - i if front else i + 4
                    _rect(image, x - 2, i + 3, 5, 1, STRAP)
                    _rect(image, x - 2, i + 3, 1, 1, p[3])
            else:
                for x in range(2, 30):
                    var arch := absi(x - 16)
                    _rect(image, x, 10 - (arch >> 1), 1, 2, GILT)
                    for y in [19, 24]:
                        _rect(image, x, y - (arch >> 2), 1, 1, p[0])
                        _rect(image, x, y + 1 - (arch >> 2), 1, 1, GILT if family == 6 else p[2])
            _rect(image, 0, 26, PX, 5, STRAP)
            if front:
                if leather:
                    _buckle(image, 16, 13)
                else:
                    _gem(image, p, 16, 13, 6, p[4])
                _buckle(image, 16, 28)
        2:
            _rect(image, 0, 1, PX, 4, STRAP)
            _rect(image, 1, 1, 30, 1, p[3])
            if leather:
                _rect(image, 5, 6, 19, 22, p[2])
                for y in range(7, 27, 4):
                    _rect(image, 8, y, 1, 2, p[3])
                _rect(image, 2, 18, 28, 10, p[0])
                _rect(image, 4, 19, 24, 7, p[1])
                _rect(image, 5, 19, 22, 1, p[3])
            else:
                for y in [6, 12, 18]:
                    _rect(image, 3, y, 26, 4, p[2])
                    _rect(image, 3, y + 4, 26, 1, p[0])
                    _rect(image, 4, y, 14, 1, p[3])
                if front:
                    _gem(image, p, 16, 22, 6, p[4] if family == 6 else p[2])
            _rect(image, 1, 28, 30, 2, STRAP if leather else GILT)
        3:
            _rect(image, 0, 1, PX, 4, p[2] if leather else GILT)
            _rect(image, 0, 1, PX, 1, p[3] if leather else EDGE)
            _rect(image, 4, 15, 24, 9, p[2])
            _rect(image, 5, 16, 14, 2, GILT if family == 6 else p[3])
            _rect(image, 0, 9, PX, 4, STRAP)
            _rect(image, 0, 25, PX, 7, p[0])
            _rect(image, 0, 25, PX, 2, STRAP if leather else GILT)
            if front:
                _buckle(image, 16, 11)
