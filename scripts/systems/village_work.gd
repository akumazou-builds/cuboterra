extends RefCounted
## Lotes fixos da vila e referência fraca à vaca da ordenha atual.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const PRICE := {Ids.WHEAT:1, Ids.HONEY_BOTTLE:3, Ids.MILK:2}
const CAPACITY := 32
var dairy := -1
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
    dairy = -1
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

    if not adults.is_empty():
        dairy = adults.back()


func stock(actor) -> Dictionary:
    var key := str(actor.manager.info.center) + "/" + str(actor.who.index)
    return game.meta.get_or_add("village_stock",{}).get_or_add(key,{})


func product(actor) -> int:
    if actor.who.index == dairy:
        return Ids.MILK
    if plots.has(actor.who.index):
        return Ids.HONEY_BOTTLE if plots[actor.who.index].apiary else Ids.WHEAT
    return 0


func amount(actor, item: int) -> int:
    return int(stock(actor).get(str(item),0))


func deposit(actor, item: int, bin_cell: Vector3i) -> void:
    var n := amount(actor,item)
    if n < CAPACITY:
        stock(actor)[str(item)] = n+1
    elif item != Ids.MILK:
        store_goods(bin_cell,item,actor.position)


func buy(actor, item: int) -> String:
    if not is_instance_valid(actor) or actor.is_queued_for_deletion() or actor.hp <= 0 or actor.sleeping or actor._flee > 0 or not actor.visible:
        return "Vendedor indisponível."
    if actor.manager.wanted() or actor.manager.people.get(actor.who.index) != actor or actor.position.distance_squared_to(game.player.position)>36:
        return "Negociação indisponível."
    if not PRICE.has(item) or product(actor)!=item or amount(actor,item)<=0:
        return "Produto esgotado."
    var inv = game.inventory
    if inv.count_of(Ids.COPPER_INGOT) < PRICE[item]:
        return "Faltam lingotes de cobre."
    if not inv.can_add(item,1):
        return "Libere espaço na mochila."
    var left := amount(actor,item)-1
    stock(actor)[str(item)] = left
    inv.remove_item(Ids.COPPER_INGOT,PRICE[item])
    inv.add_item(item,1)
    actor.say("Agradeço a compra! Volte depois do próximo turno.")
    return "Compra concluída · " + Items.item_name(item)


func offer(actor) -> void:
    if actor.sleeping or actor._flee>0 or actor.manager.wanted():
        return
    var item := product(actor)
    if item == 0:
        actor.greet(game.player.eye_position())
        return
    if amount(actor,item) == 0:
        actor.say("Ainda não tenho mercadoria. Volte depois do trabalho.")
        return
    game.open_trade(actor,item,Items.item_name(item),PRICE[item])


func start(actor) -> void:
    actor.work_queue.clear()
    if actor.who.index == dairy:
        _pasture(actor)
        seek_cow(actor)
        return
    var plot: Dictionary = plots[actor.who.index]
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
    if actor.who.index == dairy:
        var cow = pair[2].get_ref()
        if is_instance_valid(cow) and cow.position.distance_squared_to(actor.position)<6.25 and cow._flee_time<=0:
            cow.pause_grazing()
    actor.busy = true
    actor.rotation.y = atan2(pair[1].x-p.x,pair[1].z-p.z)
    actor.work_timer.start(1.35)


func finish(actor) -> void:
    actor.busy = false
    if actor.work_queue.is_empty() or actor.phase!=1 or actor._flee>0 or actor.hp<=0 or actor.sleeping:
        return
    var pair: Array = actor.work_queue.pop_front()
    var p: Vector3i = pair[0]
    if actor.who.index == dairy:
        var cow = pair[2].get_ref()
        if is_instance_valid(cow) and not cow.is_queued_for_deletion() and cow.hp>0 and not cow.juvenile and cow.milk_ready<=game.play_time and cow._flee_time<=0 and cow.position.distance_squared_to(actor.position)<6.25 and amount(actor,Ids.MILK)<CAPACITY:
            var ray: Vector3 = cow.position-actor.position
            if game.world.raycast(actor.position+Vector3.UP,ray,ray.length(),true).is_empty():
                cow.milk_ready = game.play_time+120.0
                cow.persistent = true
                deposit(actor,Ids.MILK,Vector3i.ZERO)
                actor.say("Leite fresco! Acabei de tirar.")
        actor.goal = actor.work
        actor._segments = 0
        actor.manager.enqueue(actor)
        return
    var plot: Dictionary = plots[actor.who.index]
    if Vector3i(actor.position.floor())==pair[1] and game.world.is_simulation_active(p.x,p.z):
        var id: int = game.world.get_block(p.x,p.y,p.z)
        if plot.apiary and id==Ids.FULL_HIVE and game.mobs.apiary.harvest(p):
            deposit(actor,Ids.HONEY_BOTTLE,plot.bin)
            actor.say("Mel fresco à venda! As abelhas já voltaram às flores.")
        elif not plot.apiary and id==Ids.WHEAT and game.world.get_block(p.x,p.y-1,p.z)==Ids.DIRT:
            if game.world.set_block(p.x,p.y,p.z,Ids.AIR):
                game.meta.get_or_add("village_crops",{})[str(p)] = game.play_time+120.0
                deposit(actor,Ids.WHEAT,plot.bin)
                if actor.work_queue.is_empty():
                    actor.say("Já semeei a próxima safra.")
    if not actor.work_queue.is_empty():
        arrive(actor)
    else:
        actor.goal = actor.work
        actor._segments = 0
        actor.manager.enqueue(actor)


# Um animal por vila, sem reposição ao descarregar a área ou perder o animal.
func _pasture(actor) -> void:
    var center: Vector3i = actor.manager.info.center
    var herds: Dictionary = game.meta.get_or_add("village_herds",{})
    if herds.has(str(center)) or game.mobs.animals.size() >= 16:
        return
    var w = game.world
    for offset in [Vector3i(3,0,4),Vector3i(-3,0,4),Vector3i(3,0,-4),Vector3i(-3,0,-4)]:
        var p: Vector3i = center+offset
        if not w.is_simulation_active(p.x,p.z) or not w.is_solid(p.x,p.y-1,p.z):
            continue
        if w.get_block(p.x,p.y,p.z)!=Ids.AIR or w.get_block(p.x,p.y+1,p.z)!=Ids.AIR or game.mobs.cell_blocked(p) or game.player.body.intersects_cell(p.x,p.y,p.z):
            continue
        var point := Vector3(p)+Vector3(.5,.002,.5)
        game.mobs.spawn_animal(1,point,{"persistent":true,"pasture":[p.x,p.y,p.z]})
        herds[str(center)] = true
        return


# Consulta somente os animais ativos ao começar o turno ou no temporizador do tratador.
func seek_cow(actor) -> void:
    if amount(actor,Ids.MILK) >= CAPACITY:
        return
    var chosen = null
    var best := 24.0*24.0
    for animal in game.mobs.animals:
        if animal.kind != 1 or animal.juvenile or animal.hp<=0 or animal._flee_time>0 or animal.milk_ready>game.play_time:
            continue
        var gap: float = actor.position.distance_squared_to(animal.position)
        if gap < best and game.world.is_simulation_active(floori(animal.position.x),floori(animal.position.z)):
            best = gap
            chosen = animal
    if chosen == null:
        return
    var cell := Vector3i(chosen.position.floor())
    for dir: Vector3i in Ids.BED_DIR:
        var spot := cell+dir
        if game.world.is_solid(spot.x,spot.y-1,spot.z) and not actor.body.overlaps(game.world,Vector3(spot)+Vector3(.5,.002,.5)):
            actor.work_queue.append([cell,spot,weakref(chosen)])
            return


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
