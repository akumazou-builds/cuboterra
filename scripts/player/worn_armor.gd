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

    func box(dimensions: Vector3, center: Vector3, role: int, detail := Rect2i(), roll := 0.0) -> void:
        var basis := Basis(Vector3.BACK, roll)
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
                vertices.append(center + basis * ((Geo.FACE_VERTS[face][index] - Vector3.ONE * .5) * dimensions))
                normals.append(basis * Vector3(Geo.FACE_DX[face], Geo.FACE_DY[face], Geo.FACE_DZ[face]))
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


    # Rebites e relevos usam a mesma textura e o mesmo lote da peça.
    func trim(x: float, y: float, z: float, w: float, h: float, d: float, tone: int, roll := 0.0) -> void:
        box(Vector3(w,h,d),Vector3(x,y,z),-1,Rect2i(tone*3,28,3,3),roll)


static func family_of(id: int) -> int:
    @warning_ignore("integer_division")
    return 6 if id >= Ids.TULAMEENITE_TRANSMUTED_FIRST else (id - Ids.ARMOR_FIRST) / Ids.ARMOR_PIECES


static func mesh_for(dimensions: Vector3, role: int, family := 1) -> ArrayMesh:
    var key := Vector4(dimensions.x, dimensions.y, dimensions.z, role + 8 * family)
    if _meshes.has(key):
        return _meshes[key]
    var mesh := ArrayMesh.new()
    var s := Shell.new()
    s.box(dimensions, Vector3.ZERO, role)
    var rim := 4 if family in [0,1,4,6] else 3
    match role:
        0:
            _helmet(s,family,rim)
        1:
            # Placas sobrepostas, brasão, cinturão e tabardo nas costas.
            for k in [-1.,1.]:
                s.trim(k*.128,.091,-.17,.242,.097,.04,1,k*.36)
                s.trim(k*.128,.112,-.19,.244,.038,.022,2,k*.36)
                s.trim(k*.128,.13,-.202,.25,.014,.012,rim,k*.36)
                s.trim(k*.203,-.05,-.165,.071,.103,.028,1,k*.18)
                s.trim(k*.172,-.198,.0,.175,.125,.353,1,k*.15)
                s.trim(k*.176,-.246,.0,.183,.02,.36,rim,k*.15)
                s.trim(k*.11,.043,.18,.057,.32,.042,7,k*-.28)
            s.trim(0,.052,-.206,.126,.126,.04,0,PI/4)
            s.trim(0,.052,-.23,.099,.099,.021,rim,PI/4)
            s.trim(0,.052,-.245,.064,.064,.019,6,PI/4)
            s.trim(-.013,.063,-.256,.023,.025,.006,8,PI/4)
            s.trim(0,-.157,0,.55,.061,.374,7)
            s.trim(0,-.157,-.194,.092,.072,.021,4)
            s.trim(0,-.157,-.207,.051,.035,.009,0)
            s.trim(0,.15,.19,.285,.116,.059,0)
            s.trim(0,-.094,.203,.237,.43,.032,6)
            s.trim(0,-.26,.205,.168,.168,.034,6,PI/4)
            s.trim(0,-.045,.226,.11,.11,.022,0,PI/4)
            s.trim(0,-.045,.241,.068,.068,.014,5,PI/4)
        SHOULDER:
            s.trim(0,-.083,0,.223,.047,.258,0)
            s.trim(0,-.105,0,.23,.018,.264,rim)
            s.trim(0,.064,0,.235,.073,.254,2)
            s.trim(0,.036,0,.244,.021,.26,rim)
            s.trim(0,.109,0,.169,.032,.21,1)
            s.trim(0,.131,0,.121,.022,.159,2)
            s.trim(0,-.017,-.13,.058,.058,.023,4,PI/4)
            s.trim(0,-.017,-.147,.032,.032,.015,6,PI/4)
            if family in [3,4,6]:
                for z in [-.065,.055]:
                    s.trim(0,.158,z,.069,.079,.053,1)
                    s.trim(0,.208,z,.041,.034,.036,6)
        2:
            s.trim(0,.079,0,.28,.052,.325,7)
            s.trim(0,.059,0,.281,.014,.329,4)
            s.trim(0,-.132,-.164,.191,.132,.051,0)
            s.trim(0,-.133,-.196,.129,.129,.032,1,PI/4)
            s.trim(0,-.127,-.215,.102,.102,.018,2,PI/4)
            s.trim(0,-.095,-.227,.079,.019,.013,rim)
        3:
            s.trim(0,-.07,0,.291,.052,.402,0)
            s.trim(0,-.012,-.174,.276,.087,.14,1)
            s.trim(0,.017,-.186,.245,.042,.114,2)
            s.trim(0,.034,-.207,.23,.016,.029,3)
            s.trim(0,.109,.038,.281,.045,.314,1)
            s.trim(0,.127,.038,.285,.019,.32,rim)
            s.trim(0,.083,-.13,.054,.054,.061,4,PI/4)
    s.append_to(mesh)
    _meshes[key] = mesh
    return mesh


static func _helmet(s: Shell, family: int, rim: int) -> void:
    s.trim(0,.095,.009,.44,.067,.419,1)
    s.trim(0,.131,.009,.338,.032,.304,2)
    s.trim(0,-.21,.232,.503,.269,.052,0)
    s.trim(0,-.332,.24,.505,.038,.055,rim)
    for k in [-1.,1.]:
        s.trim(k*.238,-.181,.018,.047,.246,.432,1)
        s.trim(k*.222,-.217,-.217,.082,.25,.095,0,k*.09)
        s.trim(k*.22,-.217,-.262,.067,.206,.028,2,k*.09)
        s.trim(k*.199,-.269,-.274,.014,.097,.023,rim,-k*.12)
        s.trim(k*.222,-.135,-.281,.031,.031,.021,5,PI/4)
        s.trim(k*.125,-.063,-.256,.271,.046,.047,0,k*.13)
        s.trim(k*.125,-.051,-.277,.272,.022,.021,rim,k*.13)
        s.trim(k*.268,-.04,.005,.043,.126,.126,4)
        s.trim(k*.292,-.04,.005,.021,.083,.083,6)
        match family:
            2,6: # Coroa solar ou diadema de tulameenita transmutada.
                s.trim(k*.188,.102,-.203,.067,.203,.052,4,k*-.24)
                s.trim(k*.213,.207,-.203,.047,.047,.054,6,PI/4)
                s.trim(k*.104,.092,-.239,.069,.112,.034,5,k*-.18)
            3: # Cristais em leque.
                for j in 3:
                    s.trim(k*(.294+j*.021),.083-j*.039,.03+j*.068,.054,.258-j*.051,.05,3-j,k*-.48)
            4: # Chifres de deborita com pontas luminosas pintadas.
                s.trim(k*.313,.042,0,.109,.121,.119,0,k*.36)
                s.trim(k*.381,.122,.008,.082,.165,.084,1,k*-.36)
                s.trim(k*.392,.225,.013,.057,.104,.062,2,k*.23)
                s.trim(k*.371,.302,.013,.038,.074,.046,6,k*.34)
    s.trim(0,-.091,-.26,.046,.159,.043,1)
    s.trim(0,-.014,-.282,.105,.105,.037,4,PI/4)
    s.trim(0,-.014,-.303,.068,.068,.021,6,PI/4)
    s.trim(-.013,0,-.316,.024,.024,.008,8,PI/4)
    match family:
        0:
            for i in 4:
                s.trim(-.21-i*.024,.086+i*.05,.05+i*.03,.052,.082,.067,6,-.07)
            s.trim(-.248,.178,.101,.019,.231,.022,5,.4)
        1,5:
            var count := 1 if family==1 else 3
            for j in count:
                var offset := (j-(count-1)*.5)*.112
                var h := .026 if j==1 else 0.
                s.trim(offset,.167,0,.076,.079,.183,4)
                s.trim(offset,.225+h,.033,.081,.094,.271,6)
                s.trim(offset,.279+h,.08,.059,.034,.244,8)
                s.trim(offset,.18+h,.199,.065,.104,.123,6)
                s.trim(offset,.14+h,.274,.048,.121,.064,6)
        2,6:
            s.trim(0,.127,-.222,.092,.225,.062,4)
            s.trim(0,.223,-.224,.081,.081,.071,5,PI/4)
            s.trim(0,.22,-.267,.055,.055,.027,6,PI/4)
        _:
            s.trim(0,.108,0,.069,.123,.376,0)
            s.trim(0,.171,0,.035,.032,.32,6)


static func material_for(id: int) -> StandardMaterial3D:
    if _materials.has(id):
        return _materials[id]
    var piece: int = ItemDB.armor_piece(id)
    if piece < 0:
        return null
    var family := family_of(id)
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
    var palette := colors.slice(0,4)
    palette.append_array([GILT,EDGE,colors[4],STRAP,colors[4].lightened(.38)])
    for i in palette.size():
        image.fill_rect(Rect2i(PX*3+i*3,28,3,3),palette[i])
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
