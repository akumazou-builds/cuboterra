extends Node3D
## A instalação nova guarda o bloco de apoio, a face e a quantidade de pás.
## As duas versões da torre já salvas continuam desmontáveis.
const Ids = preload("res://scripts/core/ids.gd")
const Model = preload("res://scripts/living/voxel_model.gd")
const Trail = preload("res://scripts/living/lantern_trail.gd")
const LIMIT := 64
static var DATA: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/windmill.json"))
var game
var mounts := {}
var occupied := {}
var owners := {}
var full := {}
var blades := {}
var _writing := false
const FRONTS := [Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.LEFT, Vector3i.BACK]
var active := {}
var town_rotor: MultiMeshInstance3D
var town_hub := Vector3i.ZERO
var _town := Vector3i.ZERO
var _next := 0.


func setup(session: Node) -> void:
    game = session
    var rows = game.meta.get("windmills",[])
    if rows is Array:
        for row in rows:
            if row is Array and row.size() in [4,5,7] and mounts.size()<LIMIT:
                var pos := Vector3i(row[0],row[1],row[2])
                if not mounts.has(pos) and int(row[3]) in [0,1,2,3]:
                    if row.size()==7:
                        if row[4]==2 and int(row[5]) in [1,2,3,4] and int(row[6])>=0 and int(row[6])<=int(row[5]):
                            _bind(pos,int(row[3]),int(row[5]),int(row[6]))
                    else:
                        _index(pos,int(row[3]),row.size()==5)
    game.world.block_changed.connect(_changed)


static func _cell(at: Vector3i, front: Vector3i, row: Array) -> Vector3i:
    return at + front*int(row[0]) + Vector3i.UP*int(row[1]) + Vector3i(-front.z,0,front.x)*int(row[2])


func has_mill(at: Vector3i) -> bool:
    return owners.has(at)


func reserved(at: Vector3i) -> bool:
    return occupied.has(at)


func _index(at: Vector3i, turn: int, large: bool) -> void:
    mounts[at] = turn
    if large:
        full[at] = true
        for row: Array in DATA.full.blocks:
            var cell := _cell(at,FRONTS[turn],row)
            owners[cell] = at
            occupied[cell] = at
        for row: Array in DATA.full.swept:
            occupied[_cell(at,FRONTS[turn],row)] = at
    else:
        owners[at] = at
        for x in range(-1,2):
            for z in range(-1,2):
                for y in 3:
                    occupied[at+Vector3i(x,y,z)] = at


func _forget(at: Vector3i) -> void:
    _remove_model(at)
    if blades.erase(at):
        _sweep(at,int(mounts[at]),false)
    elif full.erase(at):
        var facing: Vector3i = FRONTS[mounts[at]]
        for row: Array in DATA.full.blocks:
            var cell := _cell(at,facing,row)
            owners.erase(cell)
            occupied.erase(cell)
        for row: Array in DATA.full.swept:
            occupied.erase(_cell(at,facing,row))
    else:
        owners.erase(at)
        for x in range(-1,2):
            for z in range(-1,2):
                for y in 3:
                    occupied.erase(at+Vector3i(x,y,z))
    mounts.erase(at)
    _store()


func blade_count(at: Vector3i) -> int:
    return int(blades[at].x) if blades.has(at) else 0


func paid(at: Vector3i) -> int:
    return int(blades[at].y) if blades.has(at) else 0


func _sweep(at: Vector3i, turn: int, reserve: bool) -> void:
    var front: Vector3i = FRONTS[turn]
    var origin := at-Vector3i.UP*9
    for row: Array in DATA.full.swept:
        var p := _cell(origin,front,row)
        if reserve:
            occupied[p] = at
        elif occupied.get(p)==at:
            occupied.erase(p)


func _bind(at: Vector3i, turn: int, n: int, cost: int) -> void:
    mounts[at] = turn
    blades[at] = Vector2i(n,cost)
    _sweep(at,turn,true)


func install(at: Vector3i, face: Vector3i, creative := false) -> bool:
    var turn := FRONTS.find(face)
    var n := blade_count(at)
    var w = game.world
    if turn<0 or n>=4 or (n==0 and mounts.size()>=LIMIT):
        return false
    if mounts.get(at,turn)!=turn or has_mill(at) or reserved(at) or not w.is_solid(at.x,at.y,at.z):
        return false
    if (w.living and at==Vector3i(-9,73,25)) or (town_rotor and at==town_hub):
        return false
    for row: Array in DATA.full.swept:
        var p := _cell(at-Vector3i.UP*9,face,row)
        if not w.build_height(p.y) or not w.is_simulation_active(p.x,p.z):
            return false
        if occupied.get(p,at)!=at or w.get_block(p.x,p.y,p.z)!=Ids.AIR:
            return false
    _remove_model(at)
    _bind(at,turn,n+1,paid(at)+int(not creative))
    _store()
    _show_mill(at)
    return true


func detach(at: Vector3i) -> bool:
    var n := blade_count(at)
    if n==0:
        return false
    var refund := paid(at)==n
    if n==1:
        _forget(at)
    else:
        _remove_model(at)
        blades[at] = Vector2i(n-1,paid(at)-int(refund))
        _store()
        _show_mill(at)
    return refund


func _write(changes: Array) -> bool:
    # A simulação não avança entre validação e escrita. Em caso de falha,
    # restaure apenas as células que esta operação chegou a alterar.
    _writing = true
    var old := []
    for change: Array in changes:
        var p: Vector3i = change[0]
        var before: int = game.world.get_block(p.x,p.y,p.z)
        if not game.world.set_block(p.x,p.y,p.z,change[1]):
            for undo: Array in old:
                var q: Vector3i = undo[0]
                game.world.set_block(q.x,q.y,q.z,undo[1])
            _writing = false
            return false
        old.append([p,before])
    _writing = false
    return true


func dismantle(pos: Vector3i) -> bool:
    if not owners.has(pos):
        return false
    var at: Vector3i = owners[pos]
    var changes := []
    if full.has(at):
        for row: Array in DATA.full.blocks:
            var p := _cell(at,FRONTS[mounts[at]],row)
            var id: int = game.world.get_block(p.x,p.y,p.z)
            if id<0:
                return false
            if id==int(row[3]):
                changes.append([p,Ids.AIR])
    else:
        changes.append([at,Ids.AIR])
    if not _write(changes):
        return false
    _forget(at)
    return true


func _store() -> void:
    var rows := []
    for at: Vector3i in mounts:
        var row := [at.x,at.y,at.z,mounts[at]]
        if blades.has(at):
            row.append_array([2,blade_count(at),paid(at)])
        elif full.has(at):
            row.append(1)
        rows.append(row)
    game.meta["windmills"] = rows


func _changed(at: Vector3i, _before: int, now: int) -> void:
    if blades.has(at) and not (Ids.is_energy_module(_before) and Ids.is_energy_module(now)):
        _forget(at)
        return
    if _writing or not owners.has(at):
        return
    var origin: Vector3i = owners[at]
    if not full.has(origin) and now!=Ids.WORKBENCH:
        _forget(origin)
    elif full.has(origin):
        # Uma edição externa nunca transforma um bloco novo em parte do kit.
        owners.erase(at)
        if at==origin:
            _forget(origin)


func _remove_model(at: Vector3i) -> void:
    if active.has(at):
        if full.has(at) or blades.has(at):
            active[at].queue_free()
        else:
            active[at].get_parent().queue_free()
        active.erase(at)


func _show_mill(at: Vector3i) -> void:
    if active.has(at):
        return
    if full.has(at) or blades.has(at):
        var front: Vector3i = FRONTS[mounts[at]]
        var count := blade_count(at)
        var parts: Array = Trail.MODELS.rotor
        if count>0 and count<4:
            parts = parts.slice(0,count*int(DATA.sailParts))+parts.slice(-2)
        var rotor := Model.create(self,parts)
        var center := at if count>0 else _cell(at,front,DATA.full.hub)
        rotor.position = Vector3(center)+Vector3.ONE*.5+Vector3(front)*.76
        rotor.rotation.y = mounts[at]*PI*.5
        rotor.rotate_object_local(Vector3.RIGHT,.46)
        rotor.show()
        active[at] = rotor
        return
    var body := Model.create(self,DATA.tower)
    body.position = Vector3(at)+Vector3(.5,0,.5)
    body.rotation.y = mounts[at]*PI*.5
    var rotor := Model.create(body,Trail.MODELS.rotor)
    rotor.position = Vector3(DATA.hub[0],DATA.hub[1],DATA.hub[2])
    rotor.scale = Vector3.ONE*float(DATA.scale)
    rotor.rotation.x = .46
    rotor.show()
    body.show()
    active[at] = rotor


func _village(plots: Dictionary, feet: Vector3) -> void:
    if (plots.is_empty() and town_rotor) or (not plots.is_empty() and _town!=plots.center):
        if town_rotor:
            town_rotor.queue_free()
            town_rotor = null
        _town = plots.get("center",Vector3i.ZERO)
        for plot: Array in plots.get("plots",{}).values():
            if plots.roles[plot[2]]!="Moinho":
                continue
            var front := Vector3i(plot[1].x,0,plot[1].y)
            town_hub = plot[0]+front*4+Vector3i.UP*8
            town_rotor = Model.create(self,Trail.MODELS.rotor)
            town_rotor.position = Vector3(town_hub)+Vector3.ONE*.5+Vector3(front)*.76
            town_rotor.rotation = Vector3(0,atan2(-front.z,front.x),0)
            town_rotor.rotate_object_local(Vector3.RIGHT,.46)
            break
    if town_rotor:
        var h := town_hub
        town_rotor.visible = feet.distance_squared_to(Vector3(h))<10000 and game.world.get_block(h.x,h.y,h.z)==Ids.TIMBER


func _process(delta: float) -> void:
    if not game.started:
        return
    if Settings.mill_sails:
        for at: Vector3i in active:
            if not blades.has(at) or blade_count(at)==4:
                active[at].rotate_object_local(Vector3.RIGHT,delta*.38)
        if town_rotor and town_rotor.visible:
            town_rotor.rotate_object_local(Vector3.RIGHT,delta*.38)
    _next -= delta
    if _next>0.:
        return
    _next = .35
    var feet: Vector3 = game.player.global_position
    if not game.world.living and is_instance_valid(game.residents):
        _village(game.residents.info,feet)
    for at: Vector3i in mounts:
        var expected := Ids.COBBLE if full.has(at) else Ids.WORKBENCH
        var in_range := feet.distance_squared_to(Vector3(at))<10000
        if in_range and (game.world.is_solid(at.x,at.y,at.z) if blades.has(at) else game.world.get_block(at.x,at.y,at.z)==expected):
            _show_mill(at)
        else:
            _remove_model(at)
