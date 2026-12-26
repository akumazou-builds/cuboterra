extends MultiMeshInstance3D
## Fauna costeira de observação. Um lote local, sem corpos físicos extras.
const Ids = preload("res://scripts/core/ids.gd")
static var DATA: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/cove.json"))
const PIER := Vector3(55.5,58,20.5)
var game: Node
var _elapsed := 0.0
var _clock := 0.0
var _watch := 0.0
var _warm := 0.0
var _count := 0
var _root := Transform3D.IDENTITY
var _colors: Array[Array] = []
var _hint := false


func setup(session: Node) -> void:
    game = session
    multimesh = MultiMesh.new()
    multimesh.transform_format = MultiMesh.TRANSFORM_3D
    multimesh.use_colors = true
    multimesh.mesh = BoxMesh.new()
    multimesh.instance_count = 128
    multimesh.visible_instance_count = 0
    cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var mat := StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo = true
    mat.vertex_color_is_srgb = true
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material_override = mat
    for animal: Array in DATA.turtles:
        var palette := []
        for part: Array in DATA.parts:
            palette.append(Color(animal[3] if part[6]=="shell" else animal[4] if part[6]=="light" else part[6]))
        _colors.append(palette)


static func count(mask: int) -> int:
    return (mask&1)+((mask>>1)&1)+((mask>>2)&1)


func _box(p: Vector3, size: Vector3, tint: Color, roll := 0.0) -> void:
    var basis := Basis(Vector3.BACK,roll)*Basis.from_scale(size)
    multimesh.set_instance_transform(_count,_root*Transform3D(basis,p))
    multimesh.set_instance_color(_count,tint)
    _count += 1


func _spot(i: int, p: Vector3, eye: Vector3) -> void:
    var mask := int(game.meta.get("turtles",0))
    if game.spectator or not game.player.input_enabled or mask & (1<<i):
        return
    var delta := p-eye
    if delta.length_squared()>144 or -game.player.camera.global_basis.z.dot(delta.normalized())<.992:
        return
    var steps := ceili(delta.length()*3)
    for n in range(1,steps):
        var q := eye.lerp(p,float(n)/steps).floor()
        if game.world.is_solid(int(q.x),int(q.y),int(q.z)):
            return
    mask |= 1<<i
    game.meta["turtles"] = mask
    game.hud.add_message(tr(DATA.turtles[i][0])+"   ·   %d / 3" % count(mask),true)
    if mask==7:
        game.hud.add_message(tr("Volte à enseada à noite para ver as lanternas."),true)
    Sfx.play("open",-8.0)


func _swim(eye: Vector3, motion: bool, scan: bool) -> void:
    for i: int in DATA.turtles.size():
        var a: Array = DATA.turtles[i]
        var t := _clock*.49+i*2.1
        var p := Vector3(a[1]+cos(t)*.94,56.99+sin(t*3)*.055,a[2]+sin(t)*1.16)
        if game.world.get_block(floori(p.x),56,floori(p.z))!=Ids.WATER or game.world.get_block(floori(p.x),57,floori(p.z))!=0:
            continue
        if scan:
            _spot(i,p+Vector3.UP*.25,eye)
        _root = Transform3D(Basis(Vector3.UP,-t),p)
        var wave := sin(t*5)*.5 if motion else 0.0
        for j in DATA.parts.size():
            var r: Array = DATA.parts[j]
            var roll: float = wave*r[7] if r.size()>7 else 0.0
            _box(Vector3(r[0],r[1]+absf(roll)*.19,r[2]),Vector3(r[3],r[4],r[5]),_colors[i][j],roll)
    # Os peixes saltam em arcos curtos, em momentos diferentes.
    if motion:
        for i in 6:
            var f := fposmod(_clock*.24+i*.39,1.0)
            if f>.28:
                continue
            var u := f/.28
            var p := Vector3(49.0+i*1.85+u*3,56.8+4.8*u*(1.0-u),11.8+sin(i*7.1)*1.1)
            if game.world.get_block(floori(p.x),56,floori(p.z))!=Ids.WATER:
                continue
            _root = Transform3D(Basis(Vector3.BACK,atan2(4.8*(1-2*u),3.0)),p)
            _box(Vector3.ZERO,Vector3(.58,.24,.21),Color("#fb883b"))
            _box(Vector3(-.32,0,0),Vector3(.13,.35,.1),Color("#ffd673"))
            _box(Vector3(-.06,0,0),Vector3(.16,.25,.22),Color("#fff2ce"))
            _box(Vector3(.18,.04,.11),Vector3.ONE*.054,Color("#211822"))


func _lanterns() -> void:
    for i in 16:
        var phase := fposmod(i*.618+_warm*.032,1.0)
        var p := Vector3(45+i*1.44+sin(_warm*.32+i),57.3+phase*12,6+cos(i*3.81)*5)
        _root = Transform3D(Basis(Vector3.UP,phase),p)
        _box(Vector3.ZERO,Vector3(.56,.76,.56),Color("#ffaf45") if i%3 else Color("#ff8063"))
        _box(Vector3(0,-.12,0),Vector3(.58,.24,.58),Color("#fff3ae"))
        _box(Vector3(0,.42,0),Vector3(.62,.10,.62),Color("#ac4834"))


func _process(delta: float) -> void:
    if not game.started:
        return
    _elapsed += delta
    if _elapsed<1.0/30:
        return
    var dt := _elapsed
    _elapsed = 0.0
    var eye: Vector3 = game.player.camera.global_position
    if eye.distance_squared_to(PIER)>46*46:
        if visible:
            hide()
        return
    _count = 0
    if Settings.coast_animals:
        if Settings.animate_animals:
            _clock += dt
        _watch -= dt
        if not _hint and eye.distance_squared_to(PIER)<20 and int(game.meta.get("turtles",0))!=7:
            game.hud.add_message(tr("No píer da ponte, mire nas três tartarugas."),true)
            _hint = true
        _swim(eye,Settings.animate_animals,_watch<=0)
        if _watch<=0:
            _watch = .15
    if Settings.sky_lanterns and int(game.meta.get("turtles",0))==7 and game.sky.is_night():
        _warm += dt
        _lanterns()
    multimesh.visible_instance_count = _count
    visible = _count>0
