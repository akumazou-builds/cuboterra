extends Node3D
## A soleira é a origem. O corpo pertence ao terreno e só o rotor usa instâncias.
## Quatro números identificam a miniatura antiga. O quinto seleciona a planta da vila.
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
            if row is Array and row.size() in [4,5] and mounts.size()<LIMIT:
                var pos := Vector3i(row[0],row[1],row[2])
                if not mounts.has(pos) and int(row[3]) in [0,1,2,3]:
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
    if full.erase(at):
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


func _clear(at: Vector3i, turn: int) -> bool:
    var w = game.world
    if mounts.size()>=LIMIT or not w.build_height(at.y+16) or not w.is_solid(at.x,at.y-1,at.z):
        return false
    var facing: Vector3i = FRONTS[turn]
    for x in range(-8,1):
        for z in range(-4,5):
            var p := _cell(at,facing,[x,0,z])
            if not w.is_simulation_active(p.x,p.z):
                return false
            for y in 17:
                var cell := p+Vector3i.UP*y
                var id: int = w.get_block(cell.x,cell.y,cell.z)
                if reserved(cell) or (id!=Ids.AIR and not (y==0 and id in [Ids.TALL_GRASS,Ids.FLOWER_RED,Ids.FLOWER_YELLOW])):
                    return false
    for row: Array in DATA.full.swept:
        var cell := _cell(at,facing,row)
        if reserved(cell) or w.get_block(cell.x,cell.y,cell.z)!=Ids.AIR:
            return false
    for row: Array in DATA.full.blocks:
        var p := _cell(at,facing,row)
        if row[1]==0 and not w.is_solid(p.x,p.y-1,p.z):
            return false
        if game.player.body.intersects_cell(p.x,p.y,p.z) or (game.mobs!=null and game.mobs.cell_blocked(p)):
            return false
    return true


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


func install(at: Vector3i, toward: Vector3) -> bool:
    var turn := posmod(roundi(atan2(-toward.z,toward.x)/(PI*.5)),4)
    if not _clear(at,turn):
        return false
    var changes := []
    for row: Array in DATA.full.blocks:
        changes.append([_cell(at,FRONTS[turn],row),int(row[3])])
    if not _write(changes):
        return false
    _index(at,turn,true)
    _store()
    _show_mill(at)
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
        if full.has(at):
            row.append(1)
        rows.append(row)
    game.meta["windmills"] = rows


func _changed(at: Vector3i, _before: int, now: int) -> void:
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
        if full.has(at):
            active[at].queue_free()
        else:
            active[at].get_parent().queue_free()
        active.erase(at)


func _show_mill(at: Vector3i) -> void:
    if active.has(at):
        return
    if full.has(at):
        var front: Vector3i = FRONTS[mounts[at]]
        var rotor := Model.create(self,Trail.MODELS.rotor)
        rotor.position = Vector3(_cell(at,front,DATA.full.hub))+Vector3.ONE*.5+Vector3(front)*.76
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
        if feet.distance_squared_to(Vector3(at))<10000 and game.world.get_block(at.x,at.y,at.z)==expected:
            _show_mill(at)
        else:
            _remove_model(at)
