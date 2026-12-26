extends RefCounted
## Faces desenhadas em pixels para armadura equipada. Nada usa o atlas de ícones.
## Reusa malhas por dimensão e materiais por ID, sem trabalho a cada quadro.
const Geo = preload("res://scripts/voxel/voxel_geometry.gd")
const Ids = preload("res://scripts/core/ids.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const PX := 32
const PALETTES := [
    ["241e30", "42395c", "756c87", "b2afc4", "c36432"],
    ["2c364c", "65728d", "a6b6ce", "e2edef", "cb984d"],
    ["783929", "b27128", "e5ad3c", "ffe389", "9059a1"],
    ["1a465c", "25899c", "48c5bf", "a7f1df", "bc863e"],
    ["3b2253", "713795", "a46dcc", "dbaff4", "68d2ba"],
    ["643941", "a65e61", "e2917b", "f7ceb2", "5ba982"],
    ["2b203f", "54326e", "8861ad", "d5b1ef", "e2a944"],
]
static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}


static func mesh_for(dimensions: Vector3) -> ArrayMesh:
    if _meshes.has(dimensions):
        return _meshes[dimensions]
    var vertices := PackedVector3Array()
    var normals := PackedVector3Array()
    var uv := PackedVector2Array()
    var indices := PackedInt32Array()
    for face in range(6):
        var base := vertices.size()
        for index in range(4):
            vertices.append((Geo.FACE_VERTS[face][index] - Vector3.ONE * .5) * dimensions)
            normals.append(Vector3(Geo.FACE_DX[face], Geo.FACE_DY[face], Geo.FACE_DZ[face]))
            var point: Vector2 = Geo.FACE_UVS[face][index]
            uv.append(Vector2((face * PX + .5 + point.x * (PX - 1)) / float(PX * 6),
                (.5 + point.y * (PX - 1)) / float(PX)))
        indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_TEX_UV] = uv
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    _meshes[dimensions] = mesh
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
        # Rebites de latão na borda comum.
        for corner in [3,26]:
            _rect(cel,corner,3,3,2,Color("72452a"))
            _rect(cel,corner,3,2,1,Color("e3ae60"))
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


static func _plate(image: Image, p: Array[Color], piece: int, face: int, family: int) -> void:
    image.fill(p[0])
    _rect(image, 1, 1, 30, 29, p[1])
    _rect(image, 2, 2, 28, 1, p[2])
    _rect(image, 1, 2, 1, 27, p[2])
    _rect(image, 3, 28, 26, 1, p[0])
    # Estrias agrupadas, não ruído; destacam as bordas forjadas.
    for n in range(8):
        var x := 4 + (n * 7 + piece * 3 + face * 5) % 22
        var y := 5 + (n * 11 + face * 3) % 19
        _rect(image, x, y, 3, 1, p[1].lerp(p[2], .18))
    if face == 2 or face == 3:
        _rect(image, 13, 3, 6, 26, p[0])
        _rect(image, 14, 4, 4, 24, p[2])
        _rect(image, 15, 7, 2, 13, p[4])
        return
    match piece:
        0: # Campana, faixa inferior e rebites nas têmporas.
            _rect(image, 2, 22, 28, 5, p[0])
            _rect(image, 2, 23, 28, 2, p[2])
            _rect(image, 6, 24, 20, 1, p[4])
            _rect(image, 5, 5, 18, 2, p[2])
            _rect(image, 5, 7, 9, 1, p[3])
            if face == 5:
                _rect(image, 14, 11, 4, 8, p[0])
                _rect(image, 15, 12, 2, 6, p[4])
            _rivet(image, 4, 24, p)
            _rivet(image, 25, 24, p)
        1: # Peitoral arredondado em degraus e três juntas da barriga.
            for y in range(5, 20):
                var inset := 4 + maxi(0, 8 - y) + maxi(0, y - 16)
                _rect(image, inset, y, PX - inset * 2, 1, p[2] if y < 11 else p[1].lerp(p[2], .54))
                if y < 13:
                    _rect(image, inset, y, 2, 1, p[3])
            for y in [20, 23, 26]:
                _rect(image, 4, y, 24, 1, p[0])
                _rect(image, 5, y + 1, 22, 1, p[2])
            if face == 5:
                _insignia(image, p, family)
            _rivet(image, 4, 5, p)
            _rivet(image, 25, 5, p)
        2: # Coxeira com placas sobrepostas e joelheira central.
            for y in [6, 12, 18]:
                _rect(image, 4, y, 24, 4, p[2])
                _rect(image, 4, y + 4, 24, 1, p[0])
                _rect(image, 5, y, 14, 1, p[3])
            _rect(image, 12, 23, 8, 5, p[0])
            _rect(image, 13, 23, 6, 4, p[4])
            _rivet(image, 15, 23, p)
        3: # Greva/toe cap e sola sob a ponta.
            _rect(image, 5, 10, 22, 12, p[2])
            _rect(image, 8, 8, 16, 3, p[2])
            _rect(image, 7, 10, 16, 1, p[3])
            _rect(image, 7, 14, 18, 2, p[4])
            _rect(image, 2, 24, 28, 5, p[0])
            _rect(image, 3, 24, 26, 1, p[2])
            _rivet(image, 3, 7, p)
            _rivet(image, 26, 7, p)


static func _insignia(image: Image, p: Array[Color], family: int) -> void:
    for y in range(7, 17):
        var width := 10 - absi(y - 11) * 2
        if width > 0:
            @warning_ignore("integer_division")
            _rect(image, 16 - width / 2, y, width, 1, p[0])
    match family:
        0, 1:
            _rect(image, 13, 11, 6, 2, p[4])
        2, 3:
            _rect(image, 14, 10, 4, 4, p[4])
            _rect(image, 15, 10, 2, 2, p[3])
        4:
            _rect(image, 15, 8, 2, 7, p[4])
            _rect(image, 12, 12, 8, 1, p[4])
        5, 6:
            _rect(image, 13, 10, 2, 3, p[4])
            _rect(image, 15, 12, 2, 3, p[4])
            _rect(image, 17, 10, 2, 3, p[4])
