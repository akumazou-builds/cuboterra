extends RefCounted
## Oficina de ferro fundido, madeira de topo e cobre rebitado.
## Malha pura: X/Z no centro da célula, piso em Y=0 e frente em +Z.
## A casca do mundo mascara o bloco-suporte de 1m; a miniatura não precisa dela.

const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const KINDS := ["piston", "sticky", "bench", "press", "crusher", "hopper", "dispenser",
    "switch", "repeater", "inverter", "plate", "button", "cable", "hoist"]
const MOVING := ["piston", "sticky", "switch", "repeater", "inverter", "plate", "button", "cable", "hoist"]
const COVER := 1.005
const FACE := 0.504
const HAND_SCALE := 0.36
const RAM_STROKE := 0.795
const CRANK_PIVOT := Vector3(-.041, .404, 0.0)
const DIRECTIONAL := ["repeater", "inverter", "dispenser"]
const FACE_RECESS := .0015

enum Ink { OAK, END_GRAIN, IRON, FORGE, SOOT, COPPER, BRASS, RESIN, STONE, SIGNAL,
    INSULATOR, SIGNAL_IDLE, SIGNAL_LIVE, COPPER_RIM, AMBER }
const WIRE_FACES := [Vector3i.BACK, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN]

# Tiles do atlas original, amostras pequenas só para metais e resina.
const TILES := [Atlas.PLANKS, Atlas.OAK_LOG_TOP, Atlas.POLISHED, Atlas.FURNACE_TOP,
    Atlas.BREWING_STAND, Atlas.ENERGY_OFF, Atlas.ENERGY_OFF, Atlas.ENCHANT_MINOR_RENEWAL_BOOK, Atlas.STONE, Atlas.ENERGY_ON, Atlas.ENERGY_OFF, Atlas.ENERGY_OFF,
    Atlas.ENERGY_OFF, Atlas.ENERGY_OFF, Atlas.ENERGY_ON]
const SWATCH := {
    Ink.SOOT: Vector2i(15, 22), Ink.COPPER: Vector2i(9, 12), Ink.BRASS: Vector2i(10, 9),
    Ink.RESIN: Vector2i(10, 11), Ink.SIGNAL: Vector2i(16, 16),
    Ink.INSULATOR: Vector2i(17, 24), Ink.SIGNAL_IDLE: Vector2i(13, 13),
    Ink.SIGNAL_LIVE: Vector2i(15, 15), Ink.COPPER_RIM: Vector2i(13, 9), Ink.AMBER: Vector2i(13, 13),
}

static var _world_meshes: Dictionary[String, ArrayMesh] = {}
static var _item_meshes: Dictionary[String, ArrayMesh] = {}
static var _cube: Array = []


static func item_mesh(kind: String) -> ArrayMesh:
    if kind not in KINDS:
        return null
    if not _item_meshes.has(kind):
        _item_meshes[kind] = _make(kind, false, true, true)
    return _item_meshes[kind]


static func world_mesh(kind: String, extended: bool = false, sky_exposed: bool = true, crank_turns: int = 0) -> ArrayMesh:
    if kind not in KINDS:
        return null
    var active := extended and kind in MOVING
    var key := "%s:%d:%d" % [kind, int(active), int(sky_exposed)]
    var phase := 0
    if kind == "hoist":
        phase = clampi(crank_turns, 0, 2)
        key += ":%d" % phase
    if not _world_meshes.has(key):
        _world_meshes[key] = _make(kind, active, false, sky_exposed, phase)
    return _world_meshes[key]


## Um mesh compartilhado por máscara, potência e céu; jamais um mesh por célula.
static func signal_cable_mesh(mask: int, active: bool, sky: bool) -> ArrayMesh:
    var key := "signal-wire:%d:%d:%d" % [mask, int(active), int(sky)]
    if not _world_meshes.has(key):
        var pieces := []
        _cable(pieces, active, mask)
        _world_meshes[key] = _mesh(pieces, Ink.STONE, false, sky, .5, "cable")
    return _world_meshes[key]


static func conductor_mesh(mask: int, charged: bool, sky: bool) -> ArrayMesh:
    var key := "power-wire:%d:%d:%d" % [mask, int(charged), int(sky)]
    if not _world_meshes.has(key):
        var pieces := []
        _conductor(pieces, charged, mask)
        _world_meshes[key] = _mesh(pieces, Ink.IRON, false, sky, 1.0, "", false)
    return _world_meshes[key]


static func _make(kind: String, active: bool, held: bool, sky: bool, crank_phase: int = 0) -> ArrayMesh:
    var chassis: int
    var pieces: Array = []
    match kind:
        "piston", "sticky":
            chassis = Ink.OAK
            _piston(pieces, kind == "sticky", active)
        "bench":
            chassis = Ink.OAK
            _bench(pieces)
            if not held:
                _bench_buffers(pieces)
        "press":
            chassis = Ink.IRON
            _press(pieces)
        "crusher":
            chassis = Ink.STONE
            _crusher(pieces)
        "hopper":
            chassis = Ink.FORGE
            _hopper(pieces)
        "dispenser":
            chassis = Ink.OAK
            _dispenser(pieces, held)
        "switch":
            chassis = Ink.OAK
            _switch(pieces, active)
        "repeater":
            chassis = Ink.OAK
            _repeater(pieces, active, held)
        "inverter":
            # Tampa de fornalha nas laterais parecia uma segunda entrada de sinal.
            chassis = Ink.FORGE if held else Ink.IRON
            _inverter(pieces, active, held)
        "plate":
            chassis = Ink.STONE
            _plate(pieces, active)
        "cable":
            chassis = Ink.FORGE
            _cable(pieces, active)
        "hoist":
            chassis = Ink.FORGE
            _hoist(pieces, active, crank_phase)
        _:
            chassis = Ink.STONE
            _button(pieces, active)
    return _mesh(pieces, chassis, held, sky, .50 if kind in ["plate","cable"] else 1.0, kind)


static func _front(parts: Array, width: float, height: float, x: float, y: float, ink: int,
        z: float = FACE, depth: float = .018) -> void:
    parts.append([Vector3(width,height,depth), Vector3(x,y,z), ink])


static func _nuts(parts: Array, ink: int) -> void:
    for x in [-.407,.407]:
        for y in [.165,.837]:
            _front(parts,.058,.052,x,y,ink,.527,.025)


static func _piston(parts: Array, sticky: bool, stroke: bool) -> void:
    for x in [-.343,.343]:
        parts.append([Vector3(.082,.050,.88), Vector3(x,1.005,0), Ink.IRON])
        parts.append([Vector3(.035,.047,.81), Vector3(x,1.022,0), Ink.COPPER])
    _front(parts,.874,.743,0,.521,Ink.FORGE,.507,.020)
    _front(parts,.601,.610,0,.535,Ink.SOOT,.520,.020)
    _nuts(parts, Ink.BRASS)
    var shift := RAM_STROKE if stroke else 0.0
    if stroke:
        parts.append([Vector3(.186,.188,.84), Vector3(0,.535,.912), Ink.IRON])
        parts.append([Vector3(.278,.275,.119), Vector3(0,.535,.571), Ink.COPPER])
    _front(parts,.564,.559,0,.535,Ink.IRON,.543 + shift,.058)
    _front(parts,.462,.455,0,.535,Ink.OAK if not sticky else Ink.RESIN,.574 + shift,.010)
    if sticky:
        for x in [-.121,.121]:
            for y in [.413,.657]:
                _front(parts,.077,.074,x,y,Ink.BRASS,.578 + shift,.004)
    else:
        _front(parts,.307,.043,0,.534,Ink.COPPER,.579 + shift,.004)


static func _bench(parts: Array) -> void:
    parts.append([Vector3(.980,.047,.989), Vector3(0,1.005,0), Ink.END_GRAIN])
    for x in [-.301,.301]:
        parts.append([Vector3(.069,.024,.678), Vector3(x,1.039,.02), Ink.COPPER])
    _front(parts,.864,.113,0,.766,Ink.IRON,.514,.034)
    _front(parts,.698,.398,0,.462,Ink.END_GRAIN,.508,.023)
    _front(parts,.579,.136,0,.474,Ink.SOOT,.524,.016)
    _front(parts,.244,.071,-.139,.478,Ink.COPPER,.542,.022)
    _front(parts,.223,.071,.150,.478,Ink.IRON,.544,.026)
    _front(parts,.071,.120,.165,.425,Ink.BRASS,.556,.024)
    _front(parts,.132,.032,.166,.372,Ink.IRON,.555,.030)
    _nuts(parts, Ink.SOOT)


static func _bench_buffers(parts: Array) -> void:
    # Os compartimentos são estoques, não bocas direcionais de automação.
    for side in [-1.0,1.0]:
        var x := float(side)*.277
        var metal := Ink.BRASS if side < 0.0 else Ink.COPPER
        _front(parts,.135,.145,x,.337,Ink.SOOT,.535,.023)
        _front(parts,.033,.057,x,.337-float(side)*.023,metal,.553,.009)
        _front(parts,.082,.019,x,.337+float(side)*.022,metal,.555,.009)
        _front(parts,.043,.019,x,.337+float(side)*.041,metal,.554,.009)


static func _press(parts: Array) -> void:
    _front(parts,.733,.779,0,.554,Ink.SOOT,.509,.027)
    for x in [-.348,.348]:
        _front(parts,.123,.774,x,.546,Ink.IRON,.532,.068)
        _front(parts,.047,.213,x,.546,Ink.COPPER,.571,.014)
    _front(parts,.574,.081,0,.260,Ink.IRON,.560,.081)
    _front(parts,.506,.107,0,.555,Ink.COPPER,.558,.087)
    _front(parts,.163,.275,0,.748,Ink.IRON,.553,.063)
    for y in [.696,.762,.828]:
        _front(parts,.206,.021,0,y,Ink.FORGE,.591,.018)
    parts.append([Vector3(.57,.029,.478), Vector3(0,1.007,.025), Ink.FORGE])
    _nuts(parts, Ink.BRASS)


static func _crusher(parts: Array) -> void:
    _front(parts,.840,.665,0,.543,Ink.FORGE,.510,.025)
    _front(parts,.718,.488,0,.563,Ink.SOOT,.527,.026)
    for y in [.439,.671]:
        _front(parts,.641,.102,0,y,Ink.IRON,.547,.042)
    for col in range(5):
        var x := -.258 + col * .129
        _front(parts,.073,.088,x,.520,Ink.IRON,.575,.059)
        _front(parts,.073,.082,x+.047,.595,Ink.COPPER,.574,.054)
    parts.append([Vector3(.582,.027,.540), Vector3(0,1.008,.0), Ink.FORGE])
    _nuts(parts, Ink.BRASS)


static func _hopper(parts: Array) -> void:
    # Quatro degraus conduzem ao bocal; aro escuro superior lê como uma tremonha.
    for side in [-1,1]:
        parts.append([Vector3(.095,.044,.906), Vector3(side*.402,1.011,0), Ink.IRON])
        parts.append([Vector3(.708,.044,.094), Vector3(0,1.011,side*.405), Ink.IRON])
    parts.append([Vector3(.712,.013,.717), Vector3(0,1.008,0), Ink.SOOT])
    _front(parts,.784,.167,0,.788,Ink.IRON,.513,.026)
    _front(parts,.630,.166,0,.622,Ink.IRON,.514,.027)
    _front(parts,.479,.164,0,.457,Ink.COPPER,.515,.029)
    _front(parts,.147,.113,0,.319,Ink.IRON,.525,.043)
    _front(parts,.271,.115,0,.217,Ink.SOOT,.542,.053)
    _front(parts,.227,.049,0,.171,Ink.COPPER,.555,.028)
    _nuts(parts, Ink.BRASS)


static func _dispenser(parts: Array, held: bool) -> void:
    _front(parts,.881,.756,0,.559,Ink.FORGE,.512,.022)
    _front(parts,.669,.565,0,.573,Ink.IRON,.530,.040)
    _front(parts,.472,.451,0,.572,Ink.SOOT,.556,.037)
    # Oito lados no perfil visual, feitos com três bancos quadrados empilhados.
    _front(parts,.331,.114,0,.744,Ink.COPPER,.574,.069)
    _front(parts,.477,.231,0,.572,Ink.COPPER,.576,.071)
    _front(parts,.331,.113,0,.400,Ink.COPPER,.574,.068)
    _front(parts,.261,.211,0,.578,Ink.SOOT,.616,.045)
    _front(parts,.177,.128,0,.576,Ink.FORGE,.643,.017)
    _front(parts,.536,.050,0,.268,Ink.BRASS,.560,.046)
    parts.append([Vector3(.55,.027,.73), Vector3(0,1.008 if held else 1.008-FACE_RECESS,0), Ink.END_GRAIN])
    _nuts(parts, Ink.BRASS)


static func _pilot(parts: Array, x: float, y: float, active: bool, z: float = .557) -> void:
    _front(parts,.101,.101,x,y,Ink.COPPER,z-.013,.025)
    _front(parts,.060,.060,x,y,Ink.SIGNAL if active else Ink.SOOT,z,.019)


static func _output_flag(parts: Array, x: float, y: float, active: bool, z: float) -> void:
    _front(parts,.155,.151,x,y,Ink.SOOT,z-.016,.023)
    # A lingueta em pé e o traço deitado se distinguem sem depender da cor.
    _front(parts,.046 if active else .111,.109 if active else .035,
        x,y,Ink.SIGNAL if active else Ink.IRON,z,.019)


static func _switch(parts: Array, active: bool) -> void:
    # Alavanca no topo: a sapata fica rente ao módulo legado e o manche muda
    # de lado, além de cor. A base/salvamento do equipamento não mudam.
    parts.append([Vector3(.49, .042, .64), Vector3(0, 1.022, 0), Ink.FORGE])
    parts.append([Vector3(.34, .055, .39), Vector3(0, 1.053, 0), Ink.INSULATOR])
    parts.append([Vector3(.226, .084, .152), Vector3(0, 1.091, 0), Ink.IRON])
    for x in [-.162, .162]:
        for z in [-.236, .236]:
            parts.append([Vector3(.045, .022, .045), Vector3(x, 1.055, z), Ink.COPPER_RIM])
    # O braço alto fica para trás e o baixo repousa à frente, legíveis sem cor.
    var tilt := Basis(Vector3.RIGHT, -.36 if active else .93)
    var pivot := Vector3(0, 1.107, 0)
    parts.append([Vector3(.088, .213, .09), pivot + tilt * Vector3(0, .117, 0), Ink.IRON, tilt])
    parts.append([Vector3(.174, .104, .138), pivot + tilt * Vector3(0, .252, 0), Ink.END_GRAIN, tilt])
    parts.append([Vector3(.119, .018, .142), pivot + tilt * Vector3(0, .284, 0), Ink.COPPER_RIM, tilt])
    for z in [-.258,.258]:
        parts.append([Vector3(.08, .011, .059), Vector3(0, 1.051, z),
            Ink.SIGNAL if active else Ink.SIGNAL_IDLE])
    # Pequena placa frontal de nível; clicar no módulo continua acionando.
    _front(parts,.283,.180,0,.556,Ink.SOOT,.511,.023)
    _output_flag(parts,0,.556,active,.531)


static func _repeater(parts: Array, active: bool, held: bool) -> void:
    _front(parts,.818,.643,0,.532,Ink.FORGE,.513,.039)
    for x in [-.190,.190]:
        _front(parts,.181,.356,x,.559,Ink.IRON,.554,.056)
        for y in [.458,.528,.598,.668]:
            _front(parts,.235,.038,x,y,Ink.COPPER,.587,.050)
    _front(parts,.579,.047,0,.328,Ink.IRON,.546,.043)
    if held:
        _pilot(parts,-.192,.322,true,.571)
        _pilot(parts,.192,.322,active,.571)
    else:
        _front(parts,.112,.064,-.192,.322,Ink.COPPER,.554,.026)
        _output_flag(parts,.192,.322,active,.571)
    _nuts(parts, Ink.BRASS)


static func _inverter(parts: Array, active: bool, held: bool) -> void:
    _front(parts,.816,.680,0,.536,Ink.IRON,.517,.042)
    _front(parts,.661,.525,0,.549,Ink.SOOT,.545,.039)
    _front(parts,.048,.366,0,.538,Ink.COPPER,.574,.048)
    _front(parts,.331,.058,-.125,.676,Ink.BRASS,.580,.034)
    _front(parts,.331,.058,.125,.394,Ink.BRASS,.581,.039)
    if held:
        _pilot(parts,-.230,.676,not active,.613)
        _pilot(parts,.230,.394,active,.613)
    else:
        _front(parts,.113,.095,-.230,.676,Ink.COPPER,.604,.023)
        _output_flag(parts,.230,.394,active,.613)
    _nuts(parts, Ink.COPPER)


static func _plate(parts: Array, active: bool) -> void:
    parts.append([Vector3(.950,.021,.950), Vector3(0,.509,0), Ink.FORGE])
    var level := .524 if active else .557
    parts.append([Vector3(.774,.038,.776), Vector3(0,level,0), Ink.IRON])
    for x in [-.288,.288]:
        parts.append([Vector3(.057,.018,.678), Vector3(x,level+.024,0), Ink.COPPER])
    _front(parts,.275,.070,0,.373,Ink.COPPER,.515,.030)
    _front(parts,.165,.039,0,.372,Ink.SIGNAL if active else Ink.SOOT,.536,.021)


# Isolação azul no sinal: uma trilha sobre suportes de ardósia, sem saídas fictícias.
static func _cable(parts: Array, active: bool, mask: int = 15) -> void:
    var state := Ink.SIGNAL_LIVE if active else Ink.SIGNAL_IDLE
    parts.append([Vector3(.166, .033, .166), Vector3(0, .516, 0), Ink.SOOT])
    parts.append([Vector3(.125, .035, .125), Vector3(0, .535, 0), Ink.INSULATOR])
    parts.append([Vector3(.064, .006, .064), Vector3(0, .556, 0), state])
    if active: # Dois traços curtos distinguem nível alto inclusive sem cor.
        for x: float in [-.042, .042]:
            parts.append([Vector3(.016, .006, .069), Vector3(x, .556, 0), Ink.SIGNAL_LIVE])
    for index in range(4):
        var rising := (mask & (1 << (index + 6))) != 0
        var falling := (mask & (1 << (index + 10))) != 0
        if (mask & (1 << index)) == 0 and not rising and not falling:
            continue
        var facing := Vector3(WIRE_FACES[index])
        _track_strip(parts, facing, .5, .11, .036, Ink.SOOT)
        _track_strip(parts, facing, .525, .063, .024, state)
        parts.append([Vector3(.105, .02, .105), facing * .325 + Vector3.UP * .523, Ink.INSULATOR])
        # A perna sobe pela face voltada ao nível inferior. O cabo de cima
        # fecha a junta pelo chão, sem desenhar duas tiras no mesmo espelho.
        if rising:
            var resin := Vector3(.118, 1.018, .024) if facing.z != 0.0 else Vector3(.024, 1.018, .118)
            var trace := Vector3(.060, 1.015, .009) if facing.z != 0.0 else Vector3(.009, 1.015, .060)
            parts.append([resin, facing * .488 + Vector3.UP * 1.018, Ink.SOOT])
            parts.append([trace, facing * .472 + Vector3.UP * 1.018, state])
    # O cabo empilhado, válido no circuito, recebe uma subida de lateral. Só o
    # cabo inferior desenha o montante inteiro para não sobrepor o vizinho.
    if mask & (1 << 4):
        parts.append([Vector3(.07, .06, .48), Vector3(0, .531, -.258), state])
        parts.append([Vector3(.103, .998, .024), Vector3(0, 1.027, -.504), Ink.SOOT])
        parts.append([Vector3(.053, .998, .009), Vector3(0, 1.027, -.520), state])
    if mask & (1 << 5):
        parts.append([Vector3(.07, .06, .48), Vector3(0, .531, -.258), state])


# Condutor de bateria: par de barramentos de cobre com isoladores claros.
# O volume CBT1, a colisão e o bloco iluminado ficam intocados.
static func _conductor(parts: Array, charged: bool, mask: int) -> void:
    var copper := Ink.COPPER_RIM if charged else Ink.COPPER
    parts.append([Vector3(.211, .021, .211), Vector3(0, 1.012, 0), Ink.SOOT])
    parts.append([Vector3(.16, .024, .16), Vector3(0, 1.033, 0), Ink.INSULATOR])
    parts.append([Vector3(.092, .011, .092), Vector3(0, 1.05, 0), Ink.AMBER if charged else Ink.COPPER])
    for index in range(4):
        if (mask & (1 << index)) == 0:
            continue
        var facing := Vector3(WIRE_FACES[index])
        var aside := Vector3(facing.z, 0, -facing.x)
        _track_strip(parts, facing, 1.009, .188, .015, Ink.SOOT)
        for side in [-.053, .053]:
            _track_strip(parts, facing, 1.019, .036, .022, copper, aside * side)
        var clip := Vector3(.19, .022, .071) if facing.z != 0.0 else Vector3(.071, .022, .19)
        parts.append([clip, facing * .338 + Vector3.UP * 1.022, Ink.INSULATOR])
    if mask & 48:
        for side in [-.053, .053]:
            var height := 1.00 if (mask & 48) == 48 else .54
            var y := .5 if height > .9 else (.735 if mask & 16 else .265)
            parts.append([Vector3(.036, height, .017), Vector3(side, y, -.506), copper])


static func _track_strip(parts: Array, facing: Vector3, y: float, width: float, height: float, ink: int, lateral := Vector3.ZERO) -> void:
    var dim := Vector3(width, height, .506) if facing.z != 0.0 else Vector3(.506, height, width)
    parts.append([dim, facing * .247 + Vector3.UP * y + lateral, ink])


static func _hoist(parts: Array, open: bool, crank_phase: int) -> void:
    # Viga, mancais e tambor prensados contra a fachada. Sem cabo pendurado no vão.
    _front(parts,.871,.656,0,.562,Ink.IRON,.513,.037)
    _front(parts,.789,.122,0,.849,Ink.IRON,.538,.058)
    _front(parts,.665,.359,0,.578,Ink.SOOT,.545,.052)
    for side in [-1,1]:
        var x := float(side)*.285
        _front(parts,.117,.302,x,.577,Ink.IRON,.567,.082)
        _front(parts,.070,.216,x,.579,Ink.FORGE,.612,.021)
    _front(parts,.435,.216,0,.586,Ink.FORGE,.581,.090)
    for j in range(5):
        _front(parts,.036,.198,-.160+j*.079,.585,Ink.COPPER,.627,.022)
    _crank(parts, crank_phase)
    _front(parts,.223,.097,.217,.336,Ink.SOOT,.543,.031)
    _front(parts,.056,.054,.263 if open else .170,.337,Ink.BRASS if open else Ink.IRON,.565,.025)
    _nuts(parts, Ink.COPPER)


static func _crank(parts: Array, phase: int) -> void:
    var stem := [Vector3(.253,.066,.049), Vector3(-.152,.404,.572), Ink.IRON]
    var grip := [Vector3(.068,.133,.053), Vector3(-.239,.438,.607), Ink.OAK]
    # Gira no plano da fachada; preserva a profundidade frente à passagem da porta.
    if phase != 0:
        var spin := Basis(Vector3.BACK, -float(phase) * TAU / 6.0)
        for part: Array in [stem, grip]:
            part[1] = CRANK_PIVOT + spin * (part[1] - CRANK_PIVOT)
            part.append(spin)
    parts.append(stem)
    parts.append(grip)


static func _button(parts: Array, active: bool) -> void:
    _front(parts,.767,.685,0,.534,Ink.FORGE,.512,.033)
    _front(parts,.507,.487,0,.541,Ink.COPPER,.539,.049)
    _front(parts,.421,.400,0,.541,Ink.SOOT,.563,.022)
    var z := .578 if active else .645
    _front(parts,.314,.347,0,.541,Ink.BRASS,z,.052)
    _front(parts,.373,.243,0,.541,Ink.BRASS,z+.006,.062)
    _front(parts,.222,.164,0,.548,Ink.SIGNAL if active else Ink.COPPER,z+.039,.028)
    _nuts(parts, Ink.COPPER)


static func _mesh(pieces: Array, chassis: int, held: bool, sky: bool, height: float, kind: String, backing := true) -> ArrayMesh:
    if _cube.is_empty():
        var box := BoxMesh.new()
        box.size = Vector3.ONE
        _cube = box.get_mesh_arrays()
    var source_vertices: PackedVector3Array = _cube[Mesh.ARRAY_VERTEX]
    var source_normals: PackedVector3Array = _cube[Mesh.ARRAY_NORMAL]
    var source_indices: PackedInt32Array = _cube[Mesh.ARRAY_INDEX]
    var vertices := PackedVector3Array()
    var normals := PackedVector3Array()
    var uvs := PackedVector2Array()
    var colors := PackedColorArray()
    var indices := PackedInt32Array()
    var scale := HAND_SCALE * (.93 / COVER)
    var y_center := height * .5 + (.02 if height > .5 else .03)
    var ports := not held and kind in DIRECTIONAL
    var roof_inset := FACE_RECESS if ports and kind != "dispenser" else 0.0
    var rear_inset := FACE_RECESS if ports else 0.0
    if backing:
        pieces.push_front([Vector3(COVER,height+.005-roof_inset,COVER-rear_inset),
            Vector3(0,(height-roof_inset)*.5,rear_inset*.5), chassis])
    for part: Array in pieces:
        var start := vertices.size()
        var ink: int = part[2]
        var texel: Vector2i = SWATCH.get(ink, Vector2i(-1,-1))
        var rotate := part.size() > 3
        var spin: Basis = part[3] if rotate else Basis.IDENTITY
        for i in source_vertices.size():
            var n := source_normals[i]
            var local := source_vertices[i]
            var point: Vector3 = local * part[0]
            if rotate:
                point = spin * point
            point += part[1]
            vertices.append((point - Vector3.UP*y_center) * scale if held else point)
            normals.append(spin * n if rotate else n)
            var uv := (Vector2(texel) + Vector2(.5,.5)) / Atlas.TILE_SIZE if texel.x >= 0 else _face_uv(local + Vector3.ONE*.5, n)
            uvs.append(_atlas_uv(TILES[ink], uv))
            var shade := .80 if absf(n.x) > .5 else (.91 if absf(n.z) > .5 else (1.0 if n.y > .5 else .56))
            colors.append(Color(1.0 if sky else 0.0, .38 if held else 0.0, shade, 0.0))
        for i in source_indices:
            indices.append(start + i)
    if ports:
        _port_stencils(kind, sky, vertices, normals, uvs, colors, indices)
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    return mesh


static func _port_stencils(kind: String, sky: bool, vertices: PackedVector3Array,
        normals: PackedVector3Array, uvs: PackedVector2Array, colors: PackedColorArray, indices: PackedInt32Array) -> void:
    var roof := 1.0215 if kind == "dispenser" else 1.0025
    var rear := -COVER*.5
    # Soquete atrás (recebe comando) e seta no topo apontando para +Z (frente).
    # Micro-rebaixo da casca mantém o volume externo original sem z-fighting.
    var marks: Array = [
        [Vector2(0,.558), Vector2(.476,.333), Ink.SOOT, false, rear+.00055],
        [Vector2(-.176,.560), Vector2(.065,.207), Ink.COPPER, false, rear],
        [Vector2(.176,.560), Vector2(.065,.207), Ink.COPPER, false, rear],
        [Vector2(0,.461), Vector2(.289,.060), Ink.BRASS, false, rear],
        [Vector2(0,.570), Vector2(.063,.126), Ink.IRON, false, rear],
        [Vector2(0,.001), Vector2(.404,.673), Ink.SOOT, true, roof-.00055],
        [Vector2(0,-.133), Vector2(.078,.334), Ink.BRASS, true, roof],
        [Vector2(0,.063), Vector2(.295,.058), Ink.BRASS, true, roof],
        [Vector2(0,.124), Vector2(.233,.064), Ink.BRASS, true, roof],
        [Vector2(0,.188), Vector2(.153,.064), Ink.BRASS, true, roof],
        [Vector2(0,.245), Vector2(.072,.050), Ink.BRASS, true, roof],
    ]
    var corners := [Vector2(-.5,-.5), Vector2(.5,-.5), Vector2(.5,.5), Vector2(-.5,.5)]
    for mark: Array in marks:
        var start := vertices.size()
        var ink: int = mark[2]
        var top: bool = mark[3]
        var plane: float = mark[4]
        var texel: Vector2i = SWATCH.get(ink, Vector2i(11,11))
        var uv := _atlas_uv(TILES[ink], (Vector2(texel)+Vector2(.5,.5))/Atlas.TILE_SIZE)
        for corner: Vector2 in corners:
            var p: Vector2 = mark[0] + corner * mark[1]
            var v := Vector3(p.x,plane,p.y) if top else Vector3(p.x,p.y,plane)
            vertices.append(v)
            normals.append(Vector3.UP if top else Vector3.FORWARD)
            uvs.append(uv)
            colors.append(Color(1.0 if sky else 0.0,0.0,1.0 if top else .91,0.0))
        indices.append_array(PackedInt32Array([start,start+1,start+2,start,start+2,start+3]))


static func _atlas_uv(tile: int, fraction: Vector2) -> Vector2:
    var origin := Vector2((tile & 15) * Atlas.TILE_SIZE, (tile >> 4) * Atlas.TILE_SIZE)
    var point := origin + Vector2(.5,.5) + fraction * (Atlas.TILE_SIZE - 1.0)
    return point / Vector2(Atlas.ATLAS_SIZE, Atlas.ATLAS_SIZE * 2.0)


static func _face_uv(unit: Vector3, normal: Vector3) -> Vector2:
    if absf(normal.x) > .5:
        return Vector2(1.0-unit.z if normal.x > 0.0 else unit.z, 1.0-unit.y)
    if absf(normal.y) > .5:
        return Vector2(unit.x, unit.z if normal.y > 0.0 else 1.0-unit.z)
    return Vector2(unit.x if normal.z > 0.0 else 1.0-unit.x, 1.0-unit.y)
