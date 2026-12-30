extends Node3D
## A bancada é o bloco físico. O mapa guarda apenas base e orientação.
const Ids = preload("res://scripts/core/ids.gd")
const Model = preload("res://scripts/living/voxel_model.gd")
const Trail = preload("res://scripts/living/lantern_trail.gd")
const LIMIT := 64
static var DATA: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/windmill.json"))
var game
var mounts := {}
var occupied := {}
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
            if row is Array and row.size()==4 and mounts.size()<LIMIT:
                var pos := Vector3i(row[0],row[1],row[2])
                if not mounts.has(pos) and int(row[3]) in [0,1,2,3]:
                    _index(pos,int(row[3]))
    game.world.block_changed.connect(_changed)


func has_mill(at: Vector3i) -> bool:
    return mounts.has(at) and game.world.get_block(at.x,at.y,at.z)==Ids.WORKBENCH


func reserved(at: Vector3i) -> bool:
    return occupied.has(at)


func can_place(at: Vector3i) -> bool:
    if mounts.size()>=LIMIT or not game.world.build_height(at.y+2) or not game.world.is_solid(at.x,at.y-1,at.z):
        return false
    for x in range(at.x-1,at.x+2):
        for z in range(at.z-1,at.z+2):
            if not game.world.is_simulation_active(x,z):
                return false
            for y in range(at.y,at.y+3):
                var id: int = game.world.get_block(x,y,z)
                if reserved(Vector3i(x,y,z)) or (id!=Ids.AIR and not (y==at.y and Ids.is_grass_plant(id))):
                    return false
    return true


func _index(at: Vector3i, turn: int) -> void:
    mounts[at] = turn
    for x in range(-1,2):
        for z in range(-1,2):
            for y in 3:
                var cell := at + Vector3i(x,y,z)
                if turn>=0:
                    occupied[cell] = at
                else:
                    occupied.erase(cell)
    if turn<0:
        mounts.erase(at)


func install(at: Vector3i, toward: Vector3) -> void:
    var turn := posmod(roundi(atan2(-toward.z,toward.x)/(PI*.5)),4)
    _index(at,turn)
    _store()
    _show_mill(at)


func _store() -> void:
    var rows := []
    for at: Vector3i in mounts:
        rows.append([at.x,at.y,at.z,mounts[at]])
    game.meta["windmills"] = rows


func _changed(at: Vector3i, _before: int, now: int) -> void:
    if now!=Ids.WORKBENCH and mounts.has(at):
        _remove_model(at)
        _index(at,-1)
        _store()


func _remove_model(at: Vector3i) -> void:
    if active.has(at):
        active[at].get_parent().queue_free()
        active.erase(at)


func _show_mill(at: Vector3i) -> void:
    if active.has(at):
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
            town_hub = plot[0]+front*5+Vector3i.UP*6
            town_rotor = Model.create(self,Trail.MODELS.rotor)
            town_rotor.position = Vector3(town_hub)+Vector3.ONE*.5+Vector3(front)*.65
            town_rotor.rotation = Vector3(0,atan2(-front.z,front.x),0)
            town_rotor.scale = Vector3.ONE*.74
            break
    if town_rotor:
        var h := town_hub
        town_rotor.visible = feet.distance_squared_to(Vector3(h))<10000 and game.world.get_block(h.x,h.y,h.z)==Ids.TIMBER


func _process(delta: float) -> void:
    if not game.started:
        return
    if Settings.mill_sails:
        for at: Vector3i in active:
            active[at].rotation.x += delta*.62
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
        if feet.distance_squared_to(Vector3(at))<4096 and has_mill(at):
            _show_mill(at)
        else:
            _remove_model(at)
