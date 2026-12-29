extends SceneTree
## Partida descartável em perfil isolado. Testa o catálogo e a simulação.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Items = preload("res://scripts/systems/item_database.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        printerr("FAIL ",label)


func _run() -> void:
    var saves = root.get_node("SaveManager")
    var key: String = saves.create_world("Teste do cardume",121126,Ids.MODE_CREATIVE,0,6)
    if key.is_empty() or not root.get_node("Game").start_world(key):
        quit(2)
        return
    await scene_changed
    var game = current_scene
    while not game.started:
        await physics_frame
    var aqua = game.get_node("AquaticLife")
    var p = game.player
    var inv = game.inventory
    var act = game.interaction
    var settings = root.get_node("Settings")
    var geometry = preload("res://scripts/voxel/voxel_geometry.gd")
    for weapon in [276,277,278,310,314,318,322]:
        var blade: ArrayMesh = geometry.hand_mesh(weapon)
        var arrays := blade.surface_get_arrays(0)
        check(blade == geometry.hand_mesh(weapon) and blade != geometry.item_mesh(weapon)
            and blade.get_surface_count()==1 and blade.get_aabb().size.y>.6
            and arrays[Mesh.ARRAY_TEX_UV].size() == arrays[Mesh.ARRAY_VERTEX].size(),
            "Espada 3D em cache "+str(weapon))
    p.stun(.72)
    check(p.stun_time>0.7,"Atordoamento de investida")
    p.teleport(p.global_position)
    check(p.stun_time==0.,"Teleporte remove atordoamento")
    settings.coast_animals = true
    settings.animate_animals = true
    check(Ids.ARMOR_MATERIALS[0] == Ids.LEATHER,"couro")
    for i in 4:
        var id := Ids.ARMOR_FIRST+16+i
        check(is_equal_approx(Items.enchantability(id),1.5),"encantabilidade")
        for other in [id-16,id-12,id-8,id-4,id+4,Ids.TULAMEENITE_TRANSMUTED_FIRST+i]:
            check(Items.armor_protection(id)>Items.armor_protection(other) and
                Items.max_durability(id)>Items.max_durability(other),"deborita mais forte")
        inv.slots[inv.ARMOR_START+i] = Stack.new(id,1,-1,4)
    check(is_equal_approx(inv.armor_reduction(),.98),"sem invulnerabilidade")
    var ui = game.inv_ui
    game.set_gameplay(false)
    ui.open(ui.MODE_INVENTORY)
    ui.cursor = Stack.new(Ids.GAS_BALLOON)
    ui._craft_slots[0] = Stack.new(Ids.LEATHER)
    var button := Button.new()
    ui.add_child(button)
    ui._clear_creative(button)
    check(ui.cursor != null and inv.slots[inv.ARMOR_START]!=null,"confirmar antes de limpar")
    ui._clear_creative(button)
    check(ui.cursor==null and ui._craft_slots[0]==null and inv.slots.count(null)==inv.slots.size(),"limpeza completa")
    ui.close()
    p.flying = false
    var base := Vector3(8.5,103.001,11.5)
    game.world.set_block(8,102,11,Ids.STONE)
    p.teleport(base)
    for i in 5:
        await physics_frame
    var slot: int = act.active_slot()
    inv.slots[slot] = Stack.new(Ids.GAS_BALLOON,2)
    act.creative = false
    p.creative = false
    act._use_pending = true
    act._handle_use(.016)
    check(p._balloon==null and inv.slots[slot].count==2,"sem carvão preserva o balão")
    inv.slots[10] = Stack.new(Ids.COAL,2)
    act._use_pending = true
    act._handle_use(.016)
    check(p._balloon!=null and inv.slots[slot].count==1,"inflar e consumir uma unidade")
    for i in 40:
        await physics_frame
    check(p.position.y>base.y+.6 and not p.inflate_balloon(),"subida sem acúmulo")
    check(inv.count_of(Ids.COAL)==1,"ignição com uma unidade")
    p.creative = true
    check(p.fuel_balloon() and p._balloon._reserve.visible,"carvão extra no queimador no Criativo")
    p._lift_time = 30.01
    for i in 3:
        await physics_frame
    check(p._lift_time>29. and inv.count_of(Ids.COAL)==0 and p.velocity.y>0.,"recarga sem perder altura")
    check(not p._balloon._reserve.visible and p._balloon._burning.visible,"queimador com uma carga")
    inv.slots[10] = Stack.new(Ids.COAL,1)
    p._lift_time = .01
    for i in 150:
        await physics_frame
    check(p._balloon==null and p.body.on_floor,"pouso automático")
    check(inv.count_of(Ids.COAL)==1,"carvão solto na mochila permanece após pouso")
    act.creative = true
    p.creative = true
    p.flying = true
    p.teleport(base)
    p.rotation.y = 0
    p.head.rotation.x = 0
    act.target = {}
    var pos := Vector3i((p.eye_position()-p.head.global_basis.z*2.).floor())
    check(game.world.set_block(pos.x,pos.y,pos.z,Ids.WATER),"aquário")
    for i in Ids.WATER_SPECIES.size():
        inv.slots[slot] = Stack.new(Ids.WATER_EGG_FIRST+i)
        check(act._use_vehicle_or_animal(inv.slots[slot]) and aqua._homes.size()==i+1 and
            aqua._homes.back()[0]==i and inv.slots[slot]!=null,"ovo %d" % i)
    # Colocar pelas três normais, inclusive no volume negativo. A mesma
    # célula volta a ser vertical depois de quebrar a peça horizontal.
    var anchor := Vector3i(9,76,9)
    var w = game.world
    var selected := Stack.new(Ids.LOG_OAK,4)
    inv.slots[slot] = selected
    check(w.set_block(anchor.x,anchor.y,anchor.z,Ids.LOG_OAK),"apoio de madeira")
    for normal: Vector3i in [Vector3i.UP,Vector3i.RIGHT,Vector3i.FORWARD]:
        act.target = {"pos":anchor,"id":Ids.LOG_OAK,"normal":normal}
        check(act._try_place(selected),"colocar tronco pela face "+str(normal))
    var axes: Dictionary = w.wood_axes.get(str(Vector2i.ZERO),{})
    var cell := 9+(9<<4)+(76<<8)
    check(axes.size()==2 and axes.get(str(cell+1))==1 and axes.get(str(cell-16))==2,"orientação X e Z")
    check(w.set_block(10,76,9,Ids.AIR) and not axes.has(str(cell+1)),"quebrar limpa o eixo")
    check(w.set_block(10,76,9,Ids.LOG_OAK) and not axes.has(str(cell+1)),"reposição vertical")
    check(w.set_block(10,-100,9,Ids.TIMBER,Callable(),1),"viga subterrânea")
    var options = load("res://scripts/ui/settings_panel.gd").new()
    game.add_child(options)
    var horizon = options.find_child("HorizonChunks",true,false)
    check(horizon is HSlider and horizon.min_value==32 and horizon.max_value==256,"limites do horizonte")
    horizon.value=137
    settings.horizon_chunks=32
    settings.load_settings()
    check(settings.horizon_chunks==137 and settings.horizon_end==2192 and w.render_distance==6,"distância gráfica independente da simulação")
    horizon.value=256
    check(settings.horizon_end==4096 and w.region_chunks==32, "256 chunks preservam o bioma normal")
    horizon.value=32
    options.queue_free()
    check(game.save_game() and saves.load_meta(key).get("aquatic_homes",[]).size()==5,"ovos persistem")
    var saved_axes: Dictionary = saves.load_meta(key).get("wood_axes",{}).get(str(Vector2i.ZERO),{})
    check(saved_axes.get(str(cell-16))==2 and saved_axes.get(str(10+(9<<4)+(-100*256)))==1,"eixos salvos nas duas alturas")
    game._visit_landmark(KEY_P)
    for i in 180:
        if game.world.get_block(61,56,15)==Ids.WATER:
            break
        await physics_frame
    var pier := Vector3(55.5,58,20.5)
    for dist in [0.,34.,51.,70.]:
        aqua._refresh(pier+Vector3.RIGHT*dist)
        var babies := 0
        var carps := 0
        for home in aqua._nearby:
            if home.center.distance_squared_to(pier)>16*16:
                continue
            babies += int(home.juvenile)
            carps += int(home.kind==3)
        check(babies>=6 and carps>=12,"píer a %d m, %d filhotes e %d carpas" % [dist,babies,carps])
    for kind in range(1,5):
        var candidates = aqua._nearby.filter(func(h): return h.kind==kind and h.jump)
        if candidates.is_empty():
            check(false,"sem peixe %d" % kind)
            continue
        var home = candidates.front()
        var lowest := INF
        var highest := -INF
        var continuous := true
        for k in 241:
            aqua._clock = k*.05
            aqua._count = 0
            var center: Vector3 = aqua._draw_animal(home,true)
            if aqua._count==0 or not center.is_finite():
                continuous = false
                continue
            var y: float = center.y
            highest = maxf(y,highest)
            lowest = minf(y,lowest)
        check(continuous and highest>56.94 and lowest<56.85,"nado e salto %d de %.2f a %.2f" % [kind,lowest,highest])
    check(w.set_block(55,-24,20,Ids.DEEP_LAVA) and w.set_block(55,-24,20,Ids.WATER)
        and w.get_block(55,-24,20)==Ids.COBBLE,"água esfria lava")
    check(not Ids.is_lava(Ids.SNOW_LAYER_LAST,60),"neve na superfície")
    game.queue_free()
    await process_frame
    await process_frame
    saves.delete_world(key)
    root.get_node("Sfx").stop_playback()
    print("BRISA ",checks," checks, ",failures," failures")
    quit(int(failures>0))
