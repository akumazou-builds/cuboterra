extends RefCounted
## Um responsável por lote. A fila contém apenas posições da planta da vila.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
var plots := {}
var hives := {}
var game: Node


func index(session: Node, town: Dictionary) -> void:
    game = session
    plots.clear()
    hives.clear()
    var adults := []
    for i in range(town.population):
        if i%7 != 4:
            adults.append(i)
    for role in ["Apiário","Fazenda"]:
        for plot in town.plots.values():
            if town.roles[plot[2]] != role or adults.is_empty():
                continue
            var owner: int = plot[2] if plot[2] in adults else adults.back()
            adults.erase(owner)
            var at: Vector3i = plot[0]
            var front := Vector3i(plot[1].x,0,plot[1].y)
            var side := Vector3i(front.z,0,-front.x)
            var tasks := []
            for z in range(3,-4,-1):
                if role=="Apiário" and z%3!=0:
                    continue
                for x in ([-2,2] if role=="Apiário" else [-1,1,-2,2,-3,3]):
                    var cell: Vector3i = at+side*x+front*z
                    tasks.append([cell,cell-side*signi(x)])
                    if role=="Apiário":
                        hives[cell] = owner
            plots[owner] = {"apiary":role=="Apiário","entry":at+front*5,"bin":at+side*2+front*5,"tasks":tasks}


func start(actor) -> void:
    var plot: Dictionary = plots[actor.who.index]
    actor.work_queue.clear()
    var crops: Dictionary = game.meta.get_or_add("village_crops",{})
    var offsets: Dictionary = game.meta.get_or_add("village_rows",{})
    var offset: int = int(offsets.get(str(plot.entry),0))
    for i in plot.tasks.size():
        var pair: Array = plot.tasks[(i+offset)%plot.tasks.size()]
        var p: Vector3i = pair[0]
        if not game.world.is_simulation_active(p.x,p.z):
            continue
        var id: int = game.world.get_block(p.x,p.y,p.z)
        if plot.apiary:
            if id == Ids.FULL_HIVE:
                actor.work_queue.append(pair)
            elif id == Ids.HIVE:
                var colonies: Dictionary = game.meta.get_or_add("village_bees",{})
                var key := str(plot.entry)
                if not colonies.has(key) and game.mobs.animals.size()<16:
                    var door: Vector3 = game.mobs.apiary.entrance(p)
                    if door.is_finite():
                        var bee = game.mobs.spawn_animal(8,door)
                        bee.persistent = true
                        colonies[key] = true
        else:
            var key := str(p)
            if crops.has(key) and game.play_time >= float(crops[key]):
                if id==Ids.AIR and game.world.get_block(p.x,p.y-1,p.z)==Ids.DIRT:
                    game.world.set_block(p.x,p.y,p.z,Ids.WHEAT)
                    id = Ids.WHEAT
                crops.erase(key)
            if id==Ids.WHEAT and actor.work_queue.size()<6:
                actor.work_queue.append(pair)
    if not plot.apiary:
        offsets[str(plot.entry)] = (offset+6)%plot.tasks.size()


func arrive(actor) -> void:
    if actor.busy or actor.work_queue.is_empty():
        return
    var pair: Array = actor.work_queue.front()
    var p: Vector3i = pair[0]
    if actor.goal != pair[1]:
        actor.goal = pair[1]
        actor._segments = 0
        actor._stalls = 0
        actor.manager.enqueue(actor)
        return
    actor.busy = true
    actor.rotation.y = atan2(pair[1].x-p.x,pair[1].z-p.z)
    actor.work_timer.start(1.35)


func finish(actor) -> void:
    actor.busy = false
    if actor.work_queue.is_empty() or actor.phase!=1 or actor._flee>0 or actor.hp<=0 or actor.sleeping:
        return
    var pair: Array = actor.work_queue.pop_front()
    var p: Vector3i = pair[0]
    var plot: Dictionary = plots[actor.who.index]
    if Vector3i(actor.position.floor())==pair[1] and game.world.is_simulation_active(p.x,p.z):
        var id: int = game.world.get_block(p.x,p.y,p.z)
        if plot.apiary and id==Ids.FULL_HIVE and game.mobs.apiary.harvest(p):
            store_goods(plot.bin,Ids.HONEY_BOTTLE,actor.position)
            actor.say("Mel novo! Deixei um pouco para a vila.")
        elif not plot.apiary and id==Ids.WHEAT and game.world.get_block(p.x,p.y-1,p.z)==Ids.DIRT:
            if game.world.set_block(p.x,p.y,p.z,Ids.AIR):
                game.meta.get_or_add("village_crops",{})[str(p)] = game.play_time+120.0
                store_goods(plot.bin,Ids.WHEAT,actor.position)
                if actor.work_queue.is_empty():
                    actor.say("Já semeei a próxima safra.")
    if not actor.work_queue.is_empty():
        arrive(actor)
    else:
        actor.goal = actor.work
        actor._segments = 0
        actor.manager.enqueue(actor)


func store_goods(bin_cell: Vector3i, item: int, origin: Vector3) -> void:
    if game.world.get_block(bin_cell.x,bin_cell.y,bin_cell.z)==Ids.BARREL:
        var slots: Array = game.get_chest_slots(bin_cell)
        for i in slots.size():
            var entry = slots[i]
            if entry==null or (entry.id==item and entry.count<entry.max_count()):
                if entry==null:
                    slots[i] = Stack.new(item,1)
                else:
                    entry.count += 1
                if game.inv_ui.visible:
                    game.inv_ui.refresh()
                return
    game.drops.spawn(origin+Vector3.UP,item,1)
