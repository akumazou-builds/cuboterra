extends Node
## Índices locais para busca no voo. Uma colmeia ocupada mantém um único temporizador.
const Ids=preload("res://scripts/core/ids.gd")
const NO_CELL := Vector3i(0,-999,0)
const BEE := 8
const SIDES := [Vector3i.FORWARD,Vector3i.RIGHT,Vector3i.BACK,Vector3i.LEFT,Vector3i.UP]
var manager: Node3D
var world: Node3D
var rows: Dictionary = {}
var _timers: Dictionary = {}
var _blocked: Dictionary = {}

func setup(owner_node: Node3D) -> void:
    manager=owner_node
    world=manager.world
    world.block_changed.connect(_edited)
    world.simulation_activated.connect(_activated)

func _now() -> float:
    return float(manager.get_parent().play_time)

func _row(p: Vector3i) -> Dictionary:
    if not rows.has(p):
        var id: int=world.get_block(p.x,p.y,p.z)
        var base: int=Ids.NATURAL_HIVE if id==Ids.NATURAL_HIVE else Ids.HIVE
        rows[p]={"base":base,"level":5 if id==Ids.FULL_HIVE else 0,"guests":[]}
    return rows[p]

func level(p: Vector3i) -> int:
    return int(rows[p].level) if rows.has(p) else (5 if world.get_block(p.x,p.y,p.z)==Ids.FULL_HIVE else 0)

func _activated(key: Vector2i) -> void:
    var chunk=world.chunks.get(key)
    if chunk==null: return
    for i: int in chunk.bee_homes:
        var p: Vector3i=chunk.world_cell(i)
        if manager.natural_spawning and not rows.has(p) and chunk.blocks[i]==Ids.NATURAL_HIVE:
            _row(p).guests.append({"ready":_now()+1.5,"nectar":false,"data":{"persistent":true}})
        if rows.has(p) and not rows[p].guests.is_empty():
            _schedule(p)

func _edited(p: Vector3i, old: int, id: int) -> void:
    if Ids.is_hive(old) and not Ids.is_hive(id) and rows.has(p):
        _cancel_timer(p)
        _blocked.erase(p)
        var occupants: Array=rows[p].guests.duplicate()
        rows.erase(p)
        # Usar saídas distintas quando possível. O bloco removido fica como reserva.
        var exits := [Vector3(p) + Vector3(.5,.2,.5)]
        for side: Vector3i in SIDES:
            var face := p + side
            if world.get_block(face.x,face.y,face.z) == Ids.AIR and not manager.cell_blocked(face):
                exits.append(Vector3(face) + Vector3(.5,.24,.5))
        for i in range(occupants.size()):
            var guest: Dictionary = occupants[i]
            guest.data["persistent"] = true
            guest.data["nectar"] = guest.nectar
            manager.spawn_animal(BEE, exits[i % exits.size()], guest.data)
    if not Ids.is_hive(old) and Ids.is_hive(id):
        _row(p)
    # Uma saída liberada acorda apenas colmeias vizinhas.
    if not _blocked.is_empty() and (id==Ids.AIR or Ids.is_grass_plant(id) or id in [Ids.FLOWER_RED,Ids.FLOWER_YELLOW,Ids.BLUE_FLOWER,Ids.WHITE_FLOWER]):
        for d: Vector3i in SIDES:
            var home:=p-d
            if _blocked.erase(home):
                _schedule(home)

func entrance(p: Vector3i, origin:=Vector3.INF) -> Vector3:
    var result:=Vector3.INF
    var best:=INF
    for d: Vector3i in SIDES:
        var face:=p+d
        var id: int=world.get_block(face.x,face.y,face.z)
        if id==Ids.AIR or Ids.is_grass_plant(id) or id in [Ids.FLOWER_RED,Ids.FLOWER_YELLOW,Ids.BLUE_FLOWER,Ids.WHITE_FLOWER]:
            var candidate:=Vector3(face)+Vector3(.5,.24,.5)
            if not origin.is_finite():
                return candidate
            var distance:=origin.distance_squared_to(candidate)
            if distance<best:
                best=distance
                result=candidate
    return result

func nearest(at: Vector3, home: bool) -> Vector3i:
    var cc:=Vector2i(floori(at.x)>>4,floori(at.z)>>4)
    var best:=18.0*18.0
    var result:=NO_CELL
    for dz in range(-2,3):
        for dx in range(-2,3):
            var ch=world.chunks.get(cc+Vector2i(dx,dz))
            if ch==null or not ch.simulating: continue
            var cells: Dictionary=ch.bee_homes if home else ch.flowers
            for i: int in cells:
                var p: Vector3i=ch.world_cell(i)
                var dist:=at.distance_squared_to(Vector3(p)+Vector3.ONE*.5)
                if dist>=best: continue
                if home and ((rows.has(p) and rows[p].guests.size()>=3) or not entrance(p).is_finite()):
                    continue
                result=p
                best=dist
    return result

func enter(bee: Node3D,p: Vector3i) -> bool:
    if not manager.animals.has(bee) or bee.kind!=BEE or bee.is_queued_for_deletion(): return false
    if not Ids.is_hive(world.get_block(p.x,p.y,p.z)): return false
    var door:=entrance(p,bee.position)
    if not door.is_finite() or door.distance_squared_to(bee.position)>1.0: return false
    var row:=_row(p)
    if row.guests.size()>=3: return false
    var data: Dictionary=manager._guard_state(bee)
    row.guests.append({"ready":_now()+12.0,"nectar":bee.nectar,"data":data})
    manager.animals.erase(bee)
    bee.set_physics_process(false)
    bee.hide()
    bee.queue_free()
    _schedule(p)
    return true

func _cancel_timer(p: Vector3i) -> void:
    if _timers.has(p):
        _timers[p].stop()
        _timers[p].queue_free()
        _timers.erase(p)

func _schedule(p: Vector3i) -> void:
    if _timers.has(p) or not rows.has(p) or rows[p].guests.is_empty(): return
    if not world.is_simulation_active(p.x,p.z): return
    var timer:=Timer.new()
    timer.one_shot=true
    add_child(timer)
    _timers[p]=timer
    var first: float=INF
    for guest in rows[p].guests:
        first=minf(first,float(guest.ready))
    timer.timeout.connect(finish_visit.bind(p))
    timer.start(maxf(.06,first-_now()))

func finish_visit(p: Vector3i) -> void:
    _cancel_timer(p)
    if not rows.has(p) or not world.is_simulation_active(p.x,p.z): return
    if not Ids.is_hive(world.get_block(p.x,p.y,p.z)): return
    var row: Dictionary=rows[p]
    var door:=entrance(p)
    if not door.is_finite():
        _blocked[p]=true
        return
    _blocked.erase(p)
    var now:=_now()
    for i in range(row.guests.size()-1,-1,-1):
        var guest: Dictionary=row.guests[i]
        if float(guest.ready)>now+.05: continue
        if guest.nectar: row.level=mini(5,int(row.level)+1)
        guest.data["nectar"]=false
        manager.spawn_animal(BEE,door,guest.data)
        row.guests.remove_at(i)
    if row.level==5 and world.get_block(p.x,p.y,p.z)!=Ids.FULL_HIVE:
        world.set_block(p.x,p.y,p.z,Ids.FULL_HIVE)
    _schedule(p)

func harvest(p: Vector3i) -> bool:
    if world.get_block(p.x,p.y,p.z)!=Ids.FULL_HIVE or level(p)!=5: return false
    var row:=_row(p)
    if not world.set_block(p.x,p.y,p.z,int(row.base)): return false
    row.level=0
    return true

func save_to(out: Dictionary) -> void:
    for p: Vector3i in rows:
        var row: Dictionary=rows[p]
        out["%d,%d,%d"%[p.x,p.y,p.z]]={"type":6,"base":row.base,"level":row.level,"guests":row.guests}

func restore(p: Vector3i,data: Dictionary) -> void:
    rows[p]={"base":int(data.get("base",Ids.HIVE)),"level":clampi(int(data.get("level",0)),0,5),"guests":data.get("guests",[])}
    if world.is_simulation_active(p.x,p.z): _schedule(p)
