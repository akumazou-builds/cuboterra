extends RefCounted
## Bonecos de feira. As peças com o mesmo pivô compõem uma única superfície.

static var cube: Array = []
static var cloth: StandardMaterial3D
var _vertices := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


func _box(size: Vector3, center: Vector3, color: Color) -> void:
    if cube.is_empty():
        var shape := BoxMesh.new()
        shape.size = Vector3.ONE
        cube = shape.get_mesh_arrays()
    var offset := _vertices.size()
    for i in range(cube[Mesh.ARRAY_VERTEX].size()):
        var normal: Vector3 = cube[Mesh.ARRAY_NORMAL][i]
        var shade := 0.9 + normal.y * 0.1 - absf(normal.x) * 0.14
        _vertices.append(cube[Mesh.ARRAY_VERTEX][i] * size + center)
        _colors.append(Color(color.r * shade, color.g * shade, color.b * shade))
    for index in cube[Mesh.ARRAY_INDEX]:
        _indices.append(offset + index)


func _part(parent: Node3D, at: Vector3) -> MeshInstance3D:
    if cloth == null:
        cloth = StandardMaterial3D.new()
        cloth.vertex_color_use_as_albedo = true
        cloth.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = _vertices
    arrays[Mesh.ARRAY_COLOR] = _colors
    arrays[Mesh.ARRAY_INDEX] = _indices
    var surface := ArrayMesh.new()
    surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var part := MeshInstance3D.new()
    part.mesh = surface
    part.position = at
    part.material_override = cloth
    part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(part)
    _vertices.clear()
    _colors.clear()
    _indices.clear()
    return part


func make(parent: Node3D, who: Dictionary) -> void:
    var skin: Color = who.skin
    var hair: Color = who.hair
    var tunic: Color = who.tunic
    var trim := Color("#f0d599")
    var boot := Color("#573635")
    var width: float = who.width
    var knight: bool = who.job == "Cavaleiro"
    var iris: Color = who.get("iris",Color("54352d"))
    var heraldry: Color = who.get("livery",tunic)
    var enchanter := String(who.get("enchanter", ""))
    var steel := Color("#92a9be")
    var dark := Color("#44576e")
    var apron: bool = who.job in ["Ferreiro", "Padeira", "Carpinteiro", "Taberneira"]
    _box(Vector3(width,0.51,0.35), Vector3(0,0.78,0), tunic)
    _box(Vector3(width+0.06,0.13,0.40), Vector3(0,0.59,0), tunic.darkened(.13))
    _box(Vector3(width+0.03,0.075,0.37), Vector3(0,0.70,0), boot)
    _box(Vector3(0.085,0.08,0.035), Vector3(0,0.70,-0.19), trim)
    _box(Vector3(width+0.04,0.09,0.38), Vector3(0,1.02,0), trim)
    if knight:
        _box(Vector3(width+.04,.31,.42), Vector3(0,.88,0), steel)
        _box(Vector3(.22,.50,.05), Vector3(0,.76,-.22), heraldry)
        _box(Vector3(.09,.09,.03), Vector3(0,.88,-.26), trim)
        _box(Vector3(width,.61,.06), Vector3(0,.75,.23), heraldry)
    elif who.job == "Arqueiro":
        _box(Vector3(.17,.47,.16),Vector3(-.14,.99,.24),boot)
        _box(Vector3(.18,.09,.17),Vector3(-.14,1.17,.24),heraldry)
        for i in 3:
            _box(Vector3(.03,.18,.034),Vector3(-.19+i*.05,1.28+i*.024,.24),trim)
        _box(Vector3(.12,.12,.04),Vector3(-.10,.92,-.185),heraldry)
    elif enchanter in ["cleric", "mage", "witch"]:
        _box(Vector3(width*.88,.46,.055), Vector3(0,.77,.20), tunic.darkened(.18))
        _box(Vector3(.08,.44,.035), Vector3(-.095,.78,-.19), heraldry)
        _box(Vector3(.12,.11,.035), Vector3(-.095,.94,-.213), heraldry.lightened(.28))
        if enchanter == "mage":
            _box(Vector3(width+.09,.12,.39), Vector3(0,1.0,.035), heraldry.darkened(.24))
        elif enchanter == "witch":
            _box(Vector3(.14,.16,.11), Vector3(width*.44,.65,-.19), heraldry.darkened(.18))
    elif who.job == "Ordenhador":
        _box(Vector3(width*.77,.49,.045),Vector3(0,.745,-.22),Color("e8dcc3"))
        _box(Vector3(.18,.13,.025),Vector3(0,.685,-.251),Color("9eb7af"))
    elif who.job == "Mercador":
        _box(Vector3(.19,.17,.12),Vector3(width*.41,.63,-.194),boot)
        _box(Vector3(.17,.058,.025),Vector3(width*.41,.675,-.259),trim)
    elif apron:
        _box(Vector3(width*0.72,0.46,0.04), Vector3(0,0.69,-0.21), Color("#eee3c5") if who.job == "Padeira" else Color("#8d5739"))
    else:
        for i in range(3):
            _box(Vector3(.035,.04,.025), Vector3(.08,.80+i*.07,-.18), trim)
    _part(parent, Vector3.ZERO).name = "Tronco"
    var ink := Color("#301e28")
    _box(Vector3(.52,.49,.47), Vector3(0,.27,0), skin)
    _box(Vector3(.47,.10,.41), Vector3(0,.045,-.015), skin)
    _box(Vector3(.58,.14,.53), Vector3(0,.50,.01), hair)
    _box(Vector3(.57,.32,.12), Vector3(0,.32,.21), hair)
    _box(Vector3(.24,.09,.07), Vector3(-.14,.42,-.23), hair)
    _box(Vector3(.10,who.nose,.085), Vector3(0,.206,-.259), skin.darkened(.1))
    _box(Vector3(.098,.023,.016), Vector3(0,.109,-.243), ink)
    for side in [-1,1]:
        _box(Vector3(.078,.106,.088), Vector3(.272*side,.22,0), skin)
        _box(Vector3(.105,.098,.02), Vector3(.119*side,.272,-.241), Color("#fff9e5"))
        _box(Vector3(.061,.085,.027), Vector3(.109*side,.266,-.251), iris)
        _box(Vector3(.031,.059,.013),Vector3(.105*side,.261,-.266),ink)
        _box(Vector3(.023,.026,.011), Vector3(.109*side-.011,.289,-.276), Color.WHITE)
        _box(Vector3(.125,.03,.023), Vector3(.116*side,.355+side*who.brow,-.243), hair)
        _box(Vector3(.077,.033,.014), Vector3(.19*side,.184,-.237), skin.lerp(Color("#cd5853"),.48))
        _box(Vector3(.065,.17,.16), Vector3(.26*side,.39,-.12), hair)
    if knight:
        _box(Vector3(.66,.22,.62), Vector3(0,.52,0), steel)
        _box(Vector3(.68,.06,.66), Vector3(0,.42,0), dark)
        _box(Vector3(.07,.23,.05), Vector3(0,.32,-.31), steel)
        _box(Vector3(.09,.16,.33), Vector3(0,.69,.06), tunic)
        for side in [-1,1]:
            _box(Vector3(.09,.33,.49), Vector3(.30*side,.23,.02), dark)
    elif enchanter == "cleric":
        _box(Vector3(.61,.12,.54), Vector3(0,.55,.015), heraldry)
        _box(Vector3(.53,.095,.48), Vector3(0,.63,.02), tunic.lightened(.13))
    elif enchanter == "mage":
        _box(Vector3(.75,.07,.68), Vector3(0,.545,.01), tunic.darkened(.24))
        _box(Vector3(.49,.15,.45), Vector3(0,.63,.025), tunic)
        _box(Vector3(.31,.115,.30), Vector3(.045,.744,.05), tunic.lightened(.12))
        _box(Vector3(.15,.095,.17), Vector3(.087,.83,.065), tunic.lightened(.23))
    elif enchanter == "witch":
        var felt := Color("#403047")
        _box(Vector3(.86,.061,.72), Vector3(.048,.531,-.016), felt)
        _box(Vector3(.60,.095,.49), Vector3(.018,.598,.033), heraldry)
        _box(Vector3(.46,.16,.40), Vector3(-.059,.69,.06), felt)
        _box(Vector3(.30,.12,.28), Vector3(-.16,.789,.071), felt.lightened(.12))
        _box(Vector3(.15,.085,.16), Vector3(-.235,.841,.069), felt.lightened(.18))
    elif who.style == 0:
        _box(Vector3(.46,.13,.11), Vector3(0,.043,-.21), hair)
        _box(Vector3(.29,.10,.095), Vector3(0,-.05,-.22), hair)
    elif who.style == 1:
        _box(Vector3(.22,.20,.21), Vector3(.09,.54,.23), hair)
        _box(Vector3(.224,.05,.214), Vector3(.09,.49,.23), tunic)
    elif who.style == 2:
        for side in [-1,1]:
            _box(Vector3(.1,.44,.12), Vector3(.26*side,.202,.088), hair)
            _box(Vector3(.105,.05,.125), Vector3(.26*side,.03,.088), trim)
    if who.job in ["Lavrador", "Apicultor", "Moleiro", "Pescador"]:
        _box(Vector3(.78,.05,.70), Vector3(0,.555,0), Color("#dcab55"))
        _box(Vector3(.51,.14,.47), Vector3(0,.64,0), trim)
        _box(Vector3(.52,.05,.48), Vector3(0,.61,0), tunic)
    elif who.job in ["Mercador", "Padeira", "Escrivã"]:
        _box(Vector3(.59,.138,.53), Vector3(.045,.59,0), Color("#fff1d5") if apron else tunic)
        _box(Vector3(.36,.086,.39), Vector3(.11,.68,0), trim)
    if who.job == "Apicultor":
        for side in [-1,1]:
            _box(Vector3(.058,.47,.57),Vector3(side*.308,.297,0),Color("dfd5ad"))
        _box(Vector3(.68,.075,.58),Vector3(0,.066,0),trim)
    if who.job == "Arqueiro":
        _box(Vector3(.54,.14,.52),Vector3(0,.57,.02),tunic)
        _box(Vector3(.37,.12,.37),Vector3(0,.68,.03),tunic.darkened(.18))
        _box(Vector3(.065,.22,.065),Vector3(.19,.74,.04),trim)
    _part(parent, Vector3(0,1.064,0)).name = "Rosto"
    for side in [-1,1]:
        _box(Vector3(.17,.40,.18), Vector3(0,-.195,0), boot.darkened(.22))
        _box(Vector3(.203,.165,.30), Vector3(0,-.46,-.041), boot)
        _box(Vector3(.212,.044,.31), Vector3(0,-.524,-.041), ink)
        _part(parent, Vector3(side*.117,.546,0)).name = "Perna%d" % side
        _box(Vector3(.174,.32,.24), Vector3(0,-.136,0), tunic.lightened(.09))
        _box(Vector3(.19,.071,.225), Vector3(0,-.282,0), trim)
        _box(Vector3(.166,.162,.186), Vector3(0,-.39,-.015), skin)
        if who.job == "Ferreiro" and side == 1:
            # O martelo usa a superfície e o pivô do braço.
            _box(Vector3(.06,.06,.41),Vector3(0,-.39,-.15),boot)
            _box(Vector3(.21,.15,.12),Vector3(0,-.39,-.35),steel)
            _box(Vector3(.04,.16,.13),Vector3(.08,-.39,-.35),dark)
        if knight:
            _box(Vector3(.25,.18,.32), Vector3(0,-.04,0), steel)
            _box(Vector3(.20,.17,.22), Vector3(0,-.36,0), dark)
            if side < 0:
                _box(Vector3(.38,.47,.08), Vector3(0,-.32,-.20), trim)
                _box(Vector3(.31,.40,.05), Vector3(0,-.32,-.26), tunic)
                _box(Vector3(.12,.12,.04), Vector3(0,-.32,-.30), trim)
            else:
                _box(Vector3(.27,.06,.07), Vector3(0,-.38,-.19), trim)
                _box(Vector3(.09,.045,.53), Vector3(0,-.38,-.48), steel)
        _part(parent, Vector3(side*(width*.5+.07),.982,0)).name = "Braco%d" % side
    if who.job == "Arqueiro":
        # O punho é o pivô. As pontas se curvam para o arqueiro (+Z).
        for n in range(-5,6):
            _box(Vector3(.052,.082,.060),Vector3(0,n*.076,.007*n*n),trim if absi(n)<2 else boot)
        _box(Vector3(.012,.77,.012),Vector3(0,0,.175),Color("f1dfbd"))
        _part(parent,Vector3.ZERO).name = "Arco"
    parent.scale = Vector3.ONE * (who.height / 1.68)
