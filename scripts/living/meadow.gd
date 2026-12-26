extends MultiMeshInstance3D
## Pequena fauna ambiente. Um único lote de cubos a 30 Hz.
const Perch := [Vector2i(5,4),Vector2i(11,3),Vector2i(10,26),Vector2i(5,30),Vector2i(35,12),Vector2i(75,39)]
const Rabbit := [Vector2i(3,5),Vector2i(14,4),Vector2i(12,27),Vector2i(6,34),Vector2i(32,10)]
const Animal = preload("res://scripts/systems/animal.gd")
const Ids = preload("res://scripts/core/ids.gd")
var game: Node
var birds: Array[Dictionary] = []
var _clock := 0.0
var _elapsed := 0.0
var _count := 0
var _root := Transform3D.IDENTITY
var _next_rabbit := 0.0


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
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material_override = mat
    for i in Perch.size():
        birds.append({"pos":Vector3.INF,"end":Vector3.INF,"from":Vector3.INF,
            "yaw":i*2.33,"next":i*.8,"start":-2.0,"alert":0.0})


func _landing(x: int, z: int) -> Vector3:
    var h: int = game.world.ground_y(x,z)
    if h < 0 or game.world.get_block(x,h,z) not in [Ids.GRASS,Ids.SAND,Ids.DIRT,Ids.GRAVEL,Ids.COBBLE]:
        return Vector3.INF
    if game.world.is_solid(x,h+1,z) or game.world.is_solid(x,h+2,z):
        return Vector3.INF
    return Vector3(x+.5,h+1,z+.5)


func _fly(b: Dictionary, home: Vector2i, eye: Vector3, flee: bool) -> void:
    var base: float = atan2(b.pos.x-eye.x,b.pos.z-eye.z) if flee else b.yaw+1.7
    b.alert = _clock+.8
    b.next = b.alert
    for turn: float in [0.0,.7,-.7,1.5,-1.5,PI]:
        var yaw := base+turn
        var to := _landing(floori(b.pos.x+sin(yaw)*5),floori(b.pos.z+cos(yaw)*5))
        if not to.is_finite() or absf(to.y-b.pos.y)>1.0 or to.distance_squared_to(eye)<2:
            continue
        if Vector2(to.x-.5,to.z-.5).distance_squared_to(Vector2(home))>64:
            continue
        var clear := true
        for i in range(1,15):
            var p := _arc(b.pos,to,i/15.0).floor()
            if game.world.is_solid(p.x,p.y,p.z) or game.world.is_solid(p.x,p.y+1,p.z):
                clear = false
                break
        if clear:
            b.yaw = yaw
            b.from = b.pos
            b.end = to
            b.start = _clock
            b.next = _clock+10.65
            return


static func _arc(a: Vector3,b: Vector3,t: float) -> Vector3:
    return a.lerp(b,t)+Vector3.UP*(9.2*t*(1.0-t))


func _box(p: Vector3, size: Vector3, color: Color, roll := 0.0) -> void:
    var basis := Basis(Vector3.BACK,roll)*Basis.from_scale(size)
    multimesh.set_instance_transform(_count,_root*Transform3D(basis,p))
    multimesh.set_instance_color(_count,color)
    _count += 1


func _bird(i: int, eye: Vector3) -> void:
    var b: Dictionary = birds[i]
    var h: Vector2i = Perch[i]
    if absf(eye.x-h.x)>32 or absf(eye.z-h.y)>32:
        return
    if not b.pos.is_finite():
        b.pos = _landing(h.x,h.y)
    if b.pos.distance_squared_to(eye)>676:
        return
    var flying: bool = b.end.is_finite()
    if flying:
        var f := minf((_clock-b.start)/1.65,1.0)
        b.pos = _arc(b.from,b.end,f)
        if f>=1:
            b.end = Vector3.INF
            b.alert = _clock+.4
    elif _clock>=b.alert:
        var flee: bool = b.pos.distance_squared_to(eye)<10
        if flee or _clock>=b.next:
            _fly(b,h,eye,flee)
        elif not game.world.is_solid(floori(b.pos.x),floori(b.pos.y)-1,floori(b.pos.z)):
            b.pos = Vector3.INF
            return
    _root = Transform3D(Basis(Vector3.UP,b.yaw),b.pos)
    var t := _clock+i*2.7
    var peck := 0.0 if flying else pow(maxf(0,sin(t*2)),4)*absf(sin(t*8))
    var wing := sin(t*25) if flying else 0.0
    var coat := Color("#3c7188") if i%2==0 else Color("#9f523b")
    _box(Vector3(0,.202,0),Vector3(.264,.22,.376),coat)
    _box(Vector3(0,.19,.139),Vector3(.226,.18,.15),Color("#ffdf99"))
    _box(Vector3(0,.345-.172*peck,.154),Vector3(.23,.22,.23),coat)
    _box(Vector3(0,.317-.235*peck,.3),Vector3(.103,.066,.11),Color("#ffb642"))
    _box(Vector3(0,.226,-.236),Vector3(.14,.062,.19),coat)
    _box(Vector3(0,.269,-.29),Vector3(.126,.029,.087),coat.lightened(.28))
    _box(Vector3(0,.435-.172*peck,.13),Vector3(.19,.056,.21),coat.darkened(.33))
    for s in [-1,1]:
        _box(Vector3(.079*s,.369-.174*peck,.27),Vector3(.035,.04,.018),Color("#191c2b"))
        _box(Vector3(s*(.25 if flying else .14),.231+wing*.091,0),Vector3(.286 if flying else .067,.073,.29),Color("#24475f"),s*wing)
        _box(Vector3(.114*s,.342-.174*peck,.17),Vector3(.024,.049,.11),Color("#ffe2af"))
        _box(Vector3(.121*s,.373-.174*peck,.215),Vector3(.024,.046,.044),Color("#221924"))
        _box(Vector3(s*(.267 if flying else .151),.258+wing*.091,-.041),Vector3(.135 if flying else .062,.041,.14),coat.lightened(.39),s*wing)
        _box(Vector3(.064*s,.056,0),Vector3(.037,.104,.053),Color("#e3924c"))


func _process(delta: float) -> void:
    if not game.started:
        return
    _elapsed += delta
    if _elapsed < 1.0/30.0:
        return
    _clock += _elapsed
    _elapsed = 0.0
    _count = 0
    var eye: Vector3 = game.player.camera.global_position
    if _clock>=_next_rabbit and not game.spectator:
        _next_rabbit = _clock+1.0
        var seen := int(game.meta.get("meadow_rabbits",0))
        for i in Rabbit.size():
            var p: Vector2i = Rabbit[i]
            if seen & (1<<i) or not game.world.is_simulation_active(p.x,p.y):
                continue
            var point := _landing(p.x,p.y)
            if point.distance_squared_to(eye)<625 and game.mobs.spawn_animal(Animal.Kind.RABBIT,point) != null:
                seen |= 1<<i
                game.meta["meadow_rabbits"] = seen
    if Settings.birds_pollen and game.sky.daylight>.5:
        for i in birds.size():
            _bird(i,eye)
        if eye.y>60 and eye.y<95:
            _root = Transform3D.IDENTITY
            for i in 32:
                var t := _clock*.48+i*2.7
                var p := Vector3(floorf(eye.x/16)*16+fposmod(i*17.3+t*.7,24)-4,
                    65.4+sin(t*.8)*.42+fposmod(i*3.4,2),floorf(eye.z/16)*16+fposmod(i*13.25+sin(t),24)-4)
                if p.distance_squared_to(eye)<180:
                    _box(p,Vector3.ONE*(.027+.01*sin(t*3)),Color("#ffe9a1"),t)
    multimesh.visible_instance_count = _count
