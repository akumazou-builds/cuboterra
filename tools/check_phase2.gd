extends SceneTree
## Exercita a colocação em mundo descartável sem acesso aos mundos do jogador.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const Village = preload("res://scripts/voxel/villages.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
var failures := 0

func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)

func run() -> void:
    change_scene_to_file("res://scenes/main_menu.tscn")
    await scene_changed
    # A vila de produção usa o gerador anterior. A feira do Mundo Vivo tem testes próprios.
    var saves = root.get_node("SaveManager")
    var legacy: String = saves.create_world("Ofícios",1,Ids.MODE_SURVIVAL,1,6)
    var original: Dictionary = saves.load_meta(legacy)
    original.erase("living_layout")
    original.erase("spawn")
    saves.save_meta(legacy,original)
    root.get_node("Game").start_world(legacy)
    await scene_changed
    var game = current_scene
    while not game.started:
        await physics_frame
    var w = game.world
    var action = game.interaction
    game.set_command_mode(true)
    var origin := Vector3i(floori(game.player.position.x),112,floori(game.player.position.z))
    w.set_block(origin.x,111,origin.z,Ids.STONE)
    game.player.teleport(Vector3(origin) + Vector3(0.5,0.01,0.5))
    var sun: float = w.light_level
    w.light_level = .14
    w.set_block(origin.x,115,origin.z,Ids.STONE)
    check(w.local_light(origin)==1 and w.allows_hostile_light(origin),"escuridão coberta no nível 1")
    w.set_block(origin.x,115,origin.z,Ids.AIR)
    check(w.local_light(origin)==2 and w.allows_hostile_light(origin),"luar no nível 2 permite nascimento")
    w.set_block(origin.x+9,112,origin.z,Ids.TORCH)
    check(w.local_light(origin)==2 and not w.allows_hostile_light(origin),"tocha no limite do luar protege")
    w.set_block(origin.x+9,112,origin.z,Ids.AIR)
    for slot in [0,game.inventory.OFF_HAND]:
        game.inventory.slots[slot] = Stack.new(Ids.TORCH)
        game.inventory.changed.emit()
        check(w.local_light(origin)>=8 and w.portable_light.is_finite(),"luz portátil na mão %d"%slot)
        game.inventory.slots[slot] = null
        game.inventory.changed.emit()
        check(w.local_light(origin)==2,"volta ao luar ao desequipar")
    w.light_level = sun
    check(Ids.world_difficulty({"difficulty":3})==4 and Ids.world_difficulty({"difficulty":3,"difficulty_v2":true})==3,"migração de Difícil")
    for i in range(5):
        game.chat._command("dificuldade "+Ids.DIFFICULTY_NAMES[i])
        check(game.difficulty==i and game.mobs.difficulty==i,"modo "+Ids.DIFFICULTY_NAMES[i])
    game._pause()
    var option = game.pause_menu.difficulty_option
    check(option.item_count == 5 and option.selected == 4, "cinco dificuldades no menu de pausa")
    for level in [0, 1, 2, 3, 4]:
        option.select(level)
        option.item_selected.emit(level)
        var timer = game.mobs._spawn_timer
        var delay_ok: bool = timer.is_stopped() if level == 0 else is_equal_approx(timer.wait_time, [0.0,12.0,8.0,5.5,3.5][level]) and not timer.is_stopped()
        check(game.difficulty == level and game.mobs.SPAWN_LIMIT[level] == [0,4,6,7,8][level] and delay_ok, "limite e intervalo de " + option.get_item_text(level))
    game._resume()
    var seat := origin+Vector3i.RIGHT
    var before: Vector3 = game.player.position
    for id in [Ids.CHAIR,Ids.BENCH]:
        w.set_block(seat.x,seat.y,seat.z,id)
        action.target = {"pos":seat,"id":id}
        action._use_pending = true
        action._handle_use(.016)
        check(game.player.seated,"sentar %d"%id)
        w.set_block(seat.x,seat.y,seat.z,Ids.AIR)
        check(not game.player.seated and game.player.position==before,"levantar ao remover assento")
    check(Blocks.interaction_of(Ids.TABLE)==Blocks.ACT_WORKBENCH,"mesa abre fabricação")
    game.set_command_mode(false)
    for id in [Ids.BREAD,Ids.APPLE_PIE,Ids.BERRY_TART,Ids.MUSHROOM_STEW]:
        game.stats.hunger = 1
        game.inventory.slots[action.active_slot()] = Stack.new(id,1)
        action.target = {}
        Input.action_press("use")
        action._handle_use(1.7)
        Input.action_release("use")
        check(game.stats.hunger>1 and game.inventory.get_stack(action.active_slot())==null,"comer %d"%id)
    game.set_command_mode(true)
    var obstacle := Body.new()
    obstacle.pos = game.player.body.pos+Vector3.RIGHT
    w.contacts.track(obstacle)
    game.player.body.move(w,Vector3.RIGHT*2,true)
    check(game.player.body.pos.distance_to(obstacle.pos)>=.599,"jogador não atravessa corpo hostil em movimento rápido")
    w.contacts.remove(obstacle)
    game.player.teleport(before)
    var painted := shield_test(game,origin)
    await workday(game)
    var stock: Dictionary = game.meta.get("village_stock",{}).duplicate(true)
    game.save_game()
    root.get_node("Game").start_world(game.world_id)
    await scene_changed
    game = current_scene
    while not game.started:
        await physics_frame
    check(game.difficulty == 4 and game.mobs.difficulty == 4, "dificuldade persiste na reabertura")
    for owner in stock:
        for product in stock[owner]:
            check(int(game.meta.get("village_stock",{}).get(owner,{}).get(product,-1))==stock[owner][product],"estoque após reabrir "+owner)
    var saved = game.inventory.get_stack(0)
    check(saved!=null and saved.id==Ids.SHIELD and saved.art==painted and saved.durability==158,"escudo pintado após salvar e reabrir")
    var world_id: String = game.world_id
    game.queue_free()
    await process_frame
    await process_frame
    root.get_node("SaveManager").delete_world(world_id)
    root.get_node("Sfx").stop_playback()
    await create_timer(.6).timeout
    print("PHASE2 failures=",failures)
    quit(int(failures>0))


func workday(game) -> void:
    var town = game.residents
    var w = game.world
    var info := Village.plan(w.generator,Vector2i.ZERO)
    game.mobs.difficulty = 0
    game.weather.kind = 0
    game.sky.time_of_day = .55
    game.player.flying = true
    game.player.teleport(Vector3(info.center)+Vector3(.5,3,.5))
    for tick in range(750):
        await physics_frame
        if town.people.size()==info.population:
            break
    check(town.people.has(1) and town.people.has(13),"lavrador e apicultor na vila")
    if not town.people.has(1) or not town.people.has(13):
        return
    var sun: float = w.light_level
    for tick in range(1000):
        if w.get_block(info.center.x-35,50,info.center.z-35)>=0 and w.get_block(info.center.x+35,50,info.center.z+35)>=0:
            break
        await physics_frame
    w.light_level = .14
    var dark := 0
    var eligible := 0
    for x in range(info.center.x-info.radius,info.center.x+info.radius+1):
        for z in range(info.center.z-info.radius,info.center.z+info.radius+1):
            var y: int = w.hostile_spawn_y(x,z)
            if y>=0:
                eligible+=1
                if w.allows_hostile_light(Vector3i(x,y,z)):
                    dark+=1
                    if dark<=20:
                        print("Escuro ",Vector3i(x,y,z))
    w.light_level = sun
    check(eligible>0 and dark==0,"luz da vila · %d pisos elegíveis, %d escuros"%[eligible,dark])
    var farm: Dictionary = town.production.plots[1]
    var yard: Dictionary = town.production.plots[13]
    var hive: Vector3i = yard.tasks[0][0]
    var crop: Vector3i = farm.tasks[0][0]
    check(w.get_block(hive.x,hive.y,hive.z)==Ids.HIVE and w.get_block(crop.x,crop.y,crop.z)==Ids.WHEAT,"lotes de produção")
    game.mobs.apiary._row(hive).level = 5
    w.set_block(hive.x,hive.y,hive.z,Ids.FULL_HIVE)
    game.sky.time_of_day = .62
    for tick in range(4500):
        town._process(.016)
        for actor in town.people.values():
            actor._physics_process(1.0/60.0)
            if actor.busy:
                actor.work_timer.stop()
                town.production.finish(actor)
    var distinct := true
    for actor in town.people.values():
        if w.contacts.contact(actor.body,actor.body.pos)!=null:
            distinct = false
    check(distinct,"moradores sem sobreposição ao fim do expediente")
    for actor in [town.people[1],town.people[13]]:
        print(actor.who.job," ",actor.position," destino ",actor.goal," tarefas ",actor.work_queue.size()," rota ",actor.route.slice(0,4)," seg ",actor._segments," stalls ",actor._stalls)
    check(w.get_block(crop.x,crop.y,crop.z)==Ids.AIR and town.production.amount(town.people[1],Ids.WHEAT)>0,"trigo retirado e entregue")
    check(w.get_block(hive.x,hive.y,hive.z)==Ids.HIVE and town.production.amount(town.people[13],Ids.HONEY_BOTTLE)>0,"colmeia esvaziada e mel entregue")
    game.play_time+=121
    town.people[1].choose(1)
    check(w.get_block(crop.x,crop.y,crop.z)==Ids.WHEAT,"próxima safra")
    var prod = town.production
    smith_test(game,prod,town)
    var seller = town.people[prod.dairy]
    check(prod.amount(seller,Ids.MILK)>0,"ordenha autônoma no turno")
    for animal in game.mobs.animals:
        if animal.kind==1:
            animal.milk_ready = game.play_time+120
    var base: Vector3i = info.center + Vector3i.UP*8
    for x in range(-4,5):
        for z in range(-3,4):
            w.set_block(base.x+x,base.y-1,base.z+z,Ids.STONE)
    var place := Vector3(base)+Vector3(.5,.002,.5)
    var cow = game.mobs.spawn_animal(1,place+Vector3.RIGHT,{"persistent":true})
    seller.position = place
    seller.body.pos = place
    town.track(seller)
    seller.stop_work()
    seller.phase = 1
    seller._returning = false
    var prior: int = prod.amount(seller,Ids.MILK)
    town._dairy_round(seller)
    check(not seller.work_queue.is_empty(),"ordenhador encontra a vaca")
    if seller.work_queue.is_empty():
        return
    seller.position = Vector3(seller.goal)+Vector3(.5,.002,.5)
    seller.body.pos = seller.position
    town.track(seller)
    town.arrival(seller)
    check(seller.busy,"trabalho junto à vaca")
    seller.work_timer.stop()
    prod.finish(seller)
    check(prod.amount(seller,Ids.MILK)==prior+1 and cow.milk_ready>game.play_time,"ordenha com intervalo")
    town._dairy_round(seller)
    check(seller.work_queue.is_empty(),"vaca em descanso")
    var inv = game.inventory
    game.player.teleport(seller.position+Vector3.BACK*2)
    prod.buy(seller,Ids.MILK)
    check(prod.amount(seller,Ids.MILK)==prior+1,"sem cobre não retira mercadoria")
    inv.add_item(Ids.COPPER_INGOT,2)
    prod.offer(seller)
    var dialog = game.get_child(-1)
    check(dialog is ConfirmationDialog and paused,"confirmação de compra")
    if dialog is ConfirmationDialog:
        dialog.confirmed.emit()
    check(not paused and inv.count_of(Ids.MILK)==1 and inv.count_of(Ids.COPPER_INGOT)==0 and prod.amount(seller,Ids.MILK)==prior,"pagamento e baixa de uma unidade")
    for merchant in [town.people[1],town.people[13]]:
        var item: int = prod.product(merchant)
        var price: int = prod.PRICE[item]
        var quantity: int = prod.amount(merchant,item)
        var owned: int = inv.count_of(item)
        inv.add_item(Ids.COPPER_INGOT,price)
        game.player.teleport(merchant.position+Vector3.BACK)
        prod.buy(merchant,item)
        check(inv.count_of(item)==owned+1 and prod.amount(merchant,item)==quantity-1 and inv.count_of(Ids.COPPER_INGOT)==0,"compra de "+merchant.who.job)
    var victim = town.people[1]
    victim.position = place+Vector3.LEFT*2
    victim.body.pos = victim.position
    town.track(victim)
    game.player.teleport(victim.position+Vector3.BACK*2)
    var knight = town.knights.front()
    knight.position = game.player.position+Vector3.RIGHT
    var archer = town.Resident.new()
    town.add_child(archer)
    var who = town.profile(w.seed_value,town._region,84)
    who.job = "Arqueiro"
    archer.setup(town,who,base,base,base,base)
    archer.position = game.player.position+Vector3.RIGHT*4
    town.archers.append(archer)
    game.set_command_mode(false)
    game.interaction.target = {}
    game.interaction.active_hand = 1
    var drops: int = game.drops.get_child_count()
    var before: int = prod.amount(victim,Ids.WHEAT)
    game.interaction._try_attack_mob(game.player.position+Vector3.UP,Vector3.FORWARD)
    check(town.wanted() and victim.hp<12,"agressão real alerta a guarda")
    for guard in [knight,archer]:
        game.stats.invuln = 0
        var life: float = game.stats.health
        guard._guard(.02)
        check(guard._enemy==game.player and game.stats.health<life,"defesa por "+guard.who.job)
    victim.hurt(100,game.player.position)
    check(game.drops.get_child_count()==drops and prod.amount(victim,Ids.WHEAT)==before,"sem saque do estoque pessoal")
    game.play_time+=46
    knight._guard(.02)
    check(not town.wanted() and knight._enemy==null,"fim do alerta")
    game.set_command_mode(true)



func smith_test(game, prod, town) -> void:
    check(prod.forges.has(3) and town.people.has(3),"ferraria da vila")
    if not prod.forges.has(3) or not town.people.has(3):
        return
    var smith = town.people[3]
    var furnace: Vector3i = prod.forges[3][0]
    print("Ferraria ",smith.position," / ",smith.goal," / ",prod.forges[3])
    check(smith.who.job=="Ferreiro" and prod.at_forge(smith),"ferreiro alcançou a fornalha")
    check(prod.amount(smith,Ids.SHEARS)==1 and prod.amount(smith,Ids.IRON_INGOT)==2,"forjou uma tesoura com dois lingotes")
    game.player.teleport(smith.position+Vector3.UP*2)
    var inv = game.inventory
    var action = game.interaction
    var slot: int = action.active_slot()
    var old = inv.get_stack(slot)
    var tool := Stack.new(Ids.SHIELD,1,53,2,old.art)
    inv.slots[slot] = tool
    inv.add_item(Ids.COPPER_INGOT,6)
    prod.offer(smith)
    var dialog = game.get_child(-1)
    if dialog is ConfirmationDialog:
        dialog.canceled.emit()
    check(tool.durability==53 and inv.count_of(Ids.COPPER_INGOT)==6,"cancelar conserto não cobra")
    prod.offer(smith)
    dialog = game.get_child(-1)
    if dialog is ConfirmationDialog:
        dialog.confirmed.emit()
    check(tool.durability==160 and tool.art==old.art and tool.protection==2 and inv.count_of(Ids.COPPER_INGOT)==4,"conserto mantém brasão e proteção")
    prod.smith_service(smith,tool,false)
    check(inv.count_of(Ids.COPPER_INGOT)==4,"sem cobrança por item intacto")
    inv.slots[slot] = old
    prod.buy(smith,Ids.SHEARS)
    check(inv.count_of(Ids.SHEARS)==1 and inv.count_of(Ids.COPPER_INGOT)==0 and prod.amount(smith,Ids.SHEARS)==0,"compra de tesoura")
    inv.slots[slot] = Stack.new(Ids.IRON_INGOT,2)
    prod.smith_service(smith,inv.slots[slot],true)
    check(prod.amount(smith,Ids.IRON_INGOT)==4 and inv.count_of(Ids.COPPER_INGOT)==1 and smith.busy,"fornecer ferro reinicia a produção")
    inv.remove_item(Ids.COPPER_INGOT,1)
    inv.slots[slot] = old
    inv.changed.emit()
    smith.work_timer.stop()
    game.world.set_block(furnace.x,furnace.y,furnace.z,Ids.AIR)
    prod.finish(smith)
    check(prod.amount(smith,Ids.SHEARS)==0 and prod.amount(smith,Ids.IRON_INGOT)==4,"fornalha quebrada interrompe o trabalho sem gasto")
    game.world.set_block(furnace.x,furnace.y,furnace.z,Ids.FURNACE)


func shield_test(game, origin: Vector3i) -> String:
    var actor = game.interaction
    var inv = game.inventory
    var player = game.player
    var w = game.world
    var wall := origin+Vector3i.RIGHT*3
    w.set_block(wall.x,wall.y,wall.z,Ids.STONE)
    var target := {"pos":wall,"normal":Vector3i.LEFT,"id":Ids.STONE}
    check(actor.paintings.use(actor,target,Ids.PAINTING),"pendurar quadro para brasão")
    var frame: Dictionary = actor.paintings.frames[Vector4i(wall.x,wall.y,wall.z,-1)]
    frame.image.set_pixel(8,8,Color.RED)
    var shield := Stack.new(Ids.SHIELD)
    inv.slots[0] = shield
    inv.changed.emit()
    check(actor.paintings.use(actor,target,Ids.SHIELD) and not shield.art.is_empty(),"imprimir pintura")
    var art: String = shield.art
    frame.image.set_pixel(8,8,Color.BLUE)
    frame.rgb = ""
    var tex = player.Art.texture(art)
    check(tex!=null and tex==player.Art.texture(art) and tex.get_image().get_pixel(8,8).r>.9,"cópia independente em cache")
    check(player._held_world.has_node("Brasao") and inv.unpack_slot(inv.pack_slot(shield)).art==art,"modelo e pilha com brasão")
    actor._switch_hand()
    check(actor.shield_slot()==inv.OFF_HAND and player.left_art==art,"escudo na mão esquerda")
    game.set_command_mode(false)
    player.rotation.y = 0
    player.guard_slot = actor.shield_slot()
    var hp: float = game.stats.health
    for ranged in [false,true]:
        var mob: Node3D = game.mobs._new_hostile(player.global_position + Vector3.FORWARD * (4.0 if ranged else 1.1), ranged)
        mob.damage_amount = 2.0
        mob._physics_process(.016)
        check(game.stats.health==hp and shield.durability==(158 if ranged else 159),"bloqueia "+("flecha" if ranged else "golpe"))
        if ranged:
            w.set_block(origin.x,origin.y+1,origin.z-2,Ids.STONE)
            mob._attack_cd = 0
            mob._physics_process(.016)
            check(shield.durability==158 and mob._attack_cd==0,"parede intercepta a flecha")
            w.set_block(origin.x,origin.y+1,origin.z-2,Ids.AIR)
        game.mobs.mobs.erase(mob)
        mob.free()
    player.take_damage(2,player.position+Vector3.BACK,4)
    check(game.stats.health<hp and shield.durability==158,"costas expostas")
    actor._switch_hand()
    actor._drop_selected(false)
    var drop = game.drops.get_child(-1)
    check(drop.art==art,"brasão no descarte")
    drop._collect()
    check(inv.slots[0]!=null and inv.slots[0].art==art,"brasão recuperado")
    game.set_command_mode(true)
    return art
