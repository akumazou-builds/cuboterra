extends MultiMeshInstance3D
## Um lote para os moradores da água. Os ovos persistem pelo ponto de
## soltura, os naturais são reconstituídos da semente ao visitar a margem.
const Ids = preload("res://scripts/core/ids.gd")
const Cove = preload("res://scripts/living/cove.gd")
const SEA := 56
const LIMIT := 24
const WILD_LIMIT := 32
const FAMILY_LIMIT := 20
const VIEW_RANGE := 112
const SAVE_KEY := "aquatic_homes"
var game: Node
var _homes := []
var _nearby: Array[Dictionary] = []
var _models: Array[Array] = []
var _clock := 0.0
var _elapsed := 0.0
var _scan := 0.0
var _count := 0


func setup(session: Node) -> void:
    game = session
    var saved: Variant = game.meta.get(SAVE_KEY, [])
    if saved is Array:
        for row: Variant in saved.slice(0, LIMIT):
            if row is Array and row.size() == 4 and row.all(_coordinate):
                if int(row[0]) >= 0 and int(row[0]) < Ids.WATER_SPECIES.size():
                    _homes.append([int(row[0]), int(row[1]), int(row[2]), int(row[3])])
    game.meta[SAVE_KEY] = _homes
    var largest := 0
    for kind in Ids.WATER_SPECIES.size():
        var template: Dictionary = Cove.DATA.aquatic[kind]
        var parts: Array = Cove.DATA.parts if kind == 0 else template.parts
        var model := []
        for r: Array in parts:
            var tint := String(r[6])
            if tint in ["shell", "light"]:
                tint = "2f7460" if tint == "shell" else "85b665"
            var tail := float(r[7]) if kind > 0 and r.size() > 7 else 0.0
            var fin := float(r[7]) if kind == 0 and r.size() > 7 else float(r[8]) if r.size() > 8 else 0.0
            model.append([Vector3(r[0],r[1],r[2]),Basis.from_scale(Vector3(r[3],r[4],r[5])),Color(tint),tail,fin])
        largest = maxi(largest, model.size())
        _models.append(model)
    multimesh = MultiMesh.new()
    multimesh.transform_format = MultiMesh.TRANSFORM_3D
    multimesh.use_colors = true
    multimesh.mesh = BoxMesh.new()
    multimesh.instance_count = (LIMIT + WILD_LIMIT + FAMILY_LIMIT + Cove.DATA.shoal.size()) * largest
    multimesh.visible_instance_count = 0
    cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var mat := StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo = true
    mat.vertex_color_is_srgb = true
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material_override = mat
    hide()


static func _coordinate(value: Variant) -> bool:
    return (value is int or value is float) and is_finite(value) and absf(value) < 2147483647 and value == floorf(value)


func _wet(cell: Vector3i, turtle: bool) -> bool:
    var block: int = game.world.get_block(cell.x,cell.y,cell.z)
    if not Ids.is_water(block) or Ids.water_height(block) < .85:
        return false
    if turtle:
        var above: int = game.world.get_block(cell.x,cell.y+1,cell.z)
        return above == Ids.AIR or Ids.is_water(above)
    return true


func release(kind: int, origin: Vector3, facing: Vector3, reach: float) -> String:
    if kind < 0 or kind >= _models.size():
        return tr("Mire na água para usar este ovo.")
    if not Settings.coast_animals:
        return tr("Ative Tartarugas e peixes em Efeitos.")
    if _homes.size() >= LIMIT:
        return tr("Limite de animais aquáticos atingido.")
    for step in range(1,ceili(reach*8)+1):
        var p := origin + facing * minf(reach,step*.125)
        if not game.world.water_contains(p):
            continue
        var cell := Vector3i(p.floor())
        if not game.world.is_simulation_active(cell.x,cell.z) or not _wet(cell,kind == 0):
            break
        _homes.append([kind,cell.x,cell.y,cell.z])
        _scan = 0.0
        return ""
    return tr("Mire na água para usar este ovo.")


func _add(kind: int, cell: Vector3i, phase: float, natural: bool, juvenile := false) -> bool:
    var spec: Dictionary = Cove.DATA.aquatic[kind]
    var radius := float(spec.radius)*(.67 if juvenile else 1.)
    var jump := kind != 0
    # Em aquários estreitos os animais giram no lugar. Não atravessam as paredes.
    for dx in range(-1,2):
        for dz in range(-1,2):
            if jump and (game.world.get_block(cell.x+dx,cell.y+1,cell.z+dz) != Ids.AIR or game.world.get_block(cell.x+dx,cell.y+2,cell.z+dz) != Ids.AIR):
                jump = false
            if not _wet(cell + Vector3i(dx,0,dz),kind == 0):
                if natural:
                    return false
                jump = false
                radius = 0.0
                break
        if radius == 0.0:
            break
    _nearby.append({"kind":kind,"center":Vector3(cell)+Vector3(.5,.90 if kind == 0 else .64,.5),
        "phase":phase,"radius":radius,"jump":jump,"juvenile":juvenile})
    return true


func _refresh(eye: Vector3) -> void:
    _nearby.clear()
    for i in range(_homes.size()-1,-1,-1):
        var row: Array = _homes[i]
        var cell := Vector3i(row[1],row[2],row[3])
        if Vector3(cell).distance_squared_to(eye) > VIEW_RANGE*VIEW_RANGE or not game.world.is_simulation_active(cell.x,cell.z):
            continue
        if not _wet(cell,row[0] == 0):
            # Uma região descarregada nunca desfaz a soltura.
            if game.world.get_block(cell.x,cell.y,cell.z) >= 0 and not Ids.is_water(game.world.get_block(cell.x,cell.y,cell.z)):
                _homes.remove_at(i)
            continue
        _add(row[0],cell,i*2.39996,false)
    if not game.world.living or absf(eye.y-SEA) > 72.0:
        return
    # Os filhotes do píer têm posições fixas no mundo e orçamento próprio.
    # A troca de célula do jogador só renova os grupos naturais distantes.
    if eye.distance_squared_to(Cove.PIER) <= VIEW_RANGE*VIEW_RANGE:
        for i in Cove.DATA.shoal.size():
            var row: Array = Cove.DATA.shoal[i]
            _add(int(row[0]),Vector3i(row[1],SEA,row[2]),i*2.39996+.53,true,row[0]==0)
    var seed_value := int(game.meta.get("seed",0))
    var families := 0
    for dx in [0,-1,1,-2,2,-3,3]:
        for dz in [0,-1,1,-2,2,-3,3]:
            if families >= FAMILY_LIMIT:
                break
            var x: int = floori(eye.x/24.)+dx
            var z: int = floori(eye.z/24.)+dz
            var h := ((x*73856093) ^ (z*19349663) ^ seed_value) & 0xffffffff
            var origin := Vector3i(x*24+4+h%16,SEA,z*24+4+(h>>5)%16)
            if Vector3(origin).distance_squared_to(eye)>80*80 or Vector3(origin).distance_squared_to(Cove.PIER)<14*14:
                continue
            if _add(0,origin,h%12,true):
                families += 1
                if families < FAMILY_LIMIT and _add(0,origin+Vector3i(2,0,1),h%12+.9,true,true):
                    families += 1
    var cap := _nearby.size()+WILD_LIMIT
    var gx := floori(eye.x/7.0)
    var gz := floori(eye.z/7.0)
    for dx in [0,-1,1,-2,2,-3,3]:
        for dz in [0,-1,1,-2,2,-3,3]:
            if _nearby.size() >= cap:
                return
            var x: int = gx + dx
            var z: int = gz + dz
            var h := ((x*73856093) ^ (z*19349663) ^ seed_value) & 0xffffffff
            var kind := (h >> 9) % 9
            kind = 3 if kind == 0 else 1 + (kind - 1) % 4
            var cell := Vector3i(x*7+1+h%5,SEA,z*7+1+(h>>5)%5)
            if game.world.get_block(cell.x,SEA,cell.z) != Ids.WATER:
                continue
            if game.world.get_block(cell.x,SEA+1,cell.z) == Ids.AIR:
                if _add(kind,cell,float(h%628)*.01,true) and kind == 3:
                    for j in [1,2]:
                        if _nearby.size()<cap:
                            _add(3,cell+Vector3i(j,0,0),float(h%628)*.01+j*1.8,true)


func _draw_animal(home: Dictionary, motion: bool) -> Vector3:
    var kind: int = home.kind
    var spec: Dictionary = Cove.DATA.aquatic[kind]
    var t: float = _clock*spec.pace+home.phase
    var wave: float = sin(_clock*spec.beat+home.phase) if motion else 0.0
    var center: Vector3 = home.center
    var p := center + Vector3(cos(t)*home.radius,sin(t*2)*spec.rise,sin(t)*home.radius)
    if not _wet(Vector3i(p.floor()),kind == 0):
        return Vector3.INF
    # Um único percurso de nado. Ao sair da água, gira a cabeça na
    # direção da velocidade vertical e volta ao mesmo trajeto sem sumir.
    var pitch := 0.
    if home.jump and motion:
        var duration: float = [0.,.92,1.14,1.28,.66][kind]
        var height: float = [0.,.93,1.14,1.29,.46][kind]
        var cycle: float = [0.,6.1,7.3,5.75,9.8][kind]
        var u := fposmod(_clock+home.phase*1.71,cycle)/duration
        if u < 1.:
            p.y += height*4.*u*(1.-u)
            pitch = -.86*(1.-2.*u)*smoothstep(0.,.11,minf(u,1.-u))
    var size: float = spec.scale*(.59 if home.juvenile else 1.)
    var facing := Basis(Vector3.UP,-t)*Basis(Vector3.RIGHT,pitch)
    var root := Transform3D(facing.scaled(Vector3.ONE*size),p)
    for part: Array in _models[kind]:
        var offset: Vector3 = part[0]
        var basis: Basis = part[1]
        offset.x += wave*part[3]
        if part[4] != 0.0:
            var roll: float = wave*.5*part[4]
            basis = Basis(Vector3.BACK,roll)*basis
            offset.y += absf(roll)*(.19 if kind == 0 else .04)
        multimesh.set_instance_transform(_count,root*Transform3D(basis,offset))
        multimesh.set_instance_color(_count,part[2])
        _count += 1
    return p


func _process(delta: float) -> void:
    if not game.started or not Settings.coast_animals:
        if visible:
            hide()
        return
    _elapsed += delta
    if _elapsed < 1.0/24:
        return
    _scan -= _elapsed
    if Settings.animate_animals:
        _clock += _elapsed
    _elapsed = 0.0
    if _scan <= 0:
        _refresh(game.player.camera.global_position)
        _scan = 1.2
    _count = 0
    var camera: Camera3D = game.player.camera
    var local := camera.global_transform.affine_inverse()
    var size := get_viewport().get_visible_rect().size
    var slope := tan(deg_to_rad(camera.fov)*.5)
    var horizontal := slope*size.x/maxf(1.,size.y)
    for home in _nearby:
        # Rejeição conservadora antes de animar as peças. A margem inclui
        # a volta completa do peixe, a cauda e o salto, mesmo perto da lente.
        var p: Vector3 = local*home.center
        if p.z>3. or absf(p.x)>horizontal*maxf(0.,-p.z)+5. or absf(p.y)>slope*maxf(0.,-p.z)+4.:
            continue
        _draw_animal(home,Settings.animate_animals)
    multimesh.visible_instance_count = _count
    visible = _count > 0
