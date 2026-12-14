extends SceneTree
## Teste de integração em um mundo temporário e de semente conhecida.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Craft = preload("res://scripts/systems/crafting_system.gd")

var failures := 0
var g: Node
var origin: Vector3i

func _initialize() -> void:
    run.call_deferred()

func check(ok: bool, description: String) -> void:
    print("PASS " if ok else "FAIL ", description)
    failures += int(not ok)

func ticks(amount: int) -> void:
    for i in range(amount):
        await physics_frame

func bee_flight() -> void:
    var start := Vector3(origin) + Vector3(0.5, 0.07, 0.5)
    var bee = g.mobs.spawn_animal(8, start)
    var horizontal := 0.0
    var rise := 0.0
    for i in range(190):
        await physics_frame
        var offset: Vector3 = bee.position - start
        rise = maxf(rise, offset.y)
        horizontal = maxf(horizontal, Vector2(offset.x,offset.z).length())
    check(horizontal > 1.0 and rise > 0.40, "abelha voa nas direções horizontal e vertical")
    var attack_position: Vector3 = bee.position - Vector3.RIGHT
    var original_x: float = bee.position.x
    bee.hurt(1.0, attack_position)
    var reaction := false
    for emitter in root.get_node("Sfx")._animal_emitters:
        if emitter.playing and emitter.global_position.distance_to(bee.position)<0.15 and emitter.volume_db >= -2.1:
            reaction = true
    check(reaction,"dano aciona a voz de reação na posição da abelha")
    var retreat := 0.0
    for i in range(65):
        await physics_frame
        retreat=maxf(retreat,bee.position.x-original_x)
    check(retreat>1.0,"abelha atingida ganha distância na direção oposta ao ataque")

func guardian_duel() -> void:
    var center := Vector3(origin) + Vector3(0.5,0.01,3.5)
    g.set_command_mode(true)
    g.player.teleport(center + Vector3.LEFT*0.55)
    g.sky.time_of_day = 0.0
    g.sky.running = false
    var guardian = g.mobs.spawn_animal(4, center + Vector3.RIGHT * 1.2)
    var zombie = load("res://scripts/systems/mob.gd").new()
    g.mobs.add_child(zombie)
    zombie.position = center
    zombie.setup(g.mobs,g.world,g.player,2.0)
    g.mobs.mobs.append(zombie)
    var guardian_hp: float = guardian.hp
    var player_hp: float = g.stats.health
    await ticks(135)
    check(zombie.hp < 10.0,"guardião revida com bolas de neve")
    check(guardian.hp < guardian_hp, "zumbi ataca guardião próximo")
    check(is_equal_approx(g.stats.health,player_hp), "jogador no criativo fica fora do combate")
    g.mobs.mobs.erase(zombie)
    zombie.queue_free()
    g.set_command_mode(false)

func press_escape() -> void:
    var event := InputEventKey.new()
    event.keycode = KEY_ESCAPE
    event.physical_keycode = KEY_ESCAPE
    event.pressed = true
    root.push_input(event,true)
    event.pressed = false
    root.push_input(event,true)

func menus() -> void:
    press_escape()
    await process_frame
    check(paused and g.pause_menu.visible,"Esc abre o menu e pausa o mundo")
    press_escape()
    await process_frame
    check(not paused and not g.pause_menu.visible,"Esc volta ao jogo")
    if paused:
        g._resume()
    g.set_command_mode(true)
    press_escape()
    await process_frame
    var before: float = g.play_time
    await ticks(5)
    check(g.pause_menu.visible and paused and g.play_time == before, "Esc pausa o tempo no Criativo")
    var options: Button
    var shortcut := false
    for button in g.pause_menu._menu.find_children("*","Button",true,false):
        if button.text == "Gráficos":
            shortcut = true
        if button.text == "Configurações":
            options = button
    check(not shortcut and options != null, "menu de pausa sem atalho de Gráficos")
    if options != null:
        options.pressed.emit()
        var settings = g.pause_menu._settings
        check(settings.visible and settings.tabs.get_tab_title(0) == "Gráficos", "Gráficos fica em Configurações")
        press_escape()
        await process_frame
    press_escape()
    await ticks(3)
    check(not paused and g.play_time > before, "Esc retoma o Criativo")
    if paused:
        g._resume()
    g.set_command_mode(false)
    g.inventory.add_item(Ids.LOG_OAK,1)
    g._on_open_ui(0,Vector3i.ZERO)
    g.inv_ui._shelf_button.set_pressed(true)
    await process_frame
    var recipes: Array = Craft.available_recipes(g.inventory.slots)
    var has_planks := false
    for recipe: Dictionary in recipes:
        if recipe.id == Ids.PLANKS and recipe.need.has(Ids.LOG_OAK):
            has_planks = true
    check(has_planks,"livro encontra tábuas a partir da madeira disponível")
    var sample: Array = [Stack.new(Ids.PLANKS,6),Stack.new(Ids.HONEYCOMB,2)]
    check(Craft.available_recipes(sample).all(func(r): return r.id != Ids.HIVE),"quantidade insuficiente de favos oculta a receita")
    sample[1].count = 3
    check(Craft.available_recipes(sample).any(func(r): return r.id == Ids.HIVE),"quantidades completas habilitam a receita da colmeia")
    check(g.inv_ui._book_list.is_visible_in_tree() and g.inv_ui._book_list.get_child_count()>0,"estante exibe a lista na tela do inventário")
    g.inv_ui.close()

func run() -> void:
    seed(8235)
    change_scene_to_file("res://scenes/main_menu.tscn")
    await scene_changed
    current_scene._name_edit.text="Teste de ecologia"
    current_scene._seed_random.button_pressed=false
    current_scene._seed_edit.text="8235"
    current_scene._on_create_confirm()
    await scene_changed
    g = current_scene
    while not g.started:
        await physics_frame
    origin=Vector3i(floori(g.player.position.x),112,floori(g.player.position.z))
    for x in range(-11,12):
        for z in range(-9,10):
            g.world.set_block(origin.x+x,origin.y-1,origin.z+z,Ids.STONE)
    g.player.teleport(Vector3(origin)+Vector3(1.5,0.02,0.5))
    await bee_flight()
    await guardian_duel()
    await menus()
    await natural_visit()
    await hive_cycle()
    print("ECOLOGY failures=",failures)
    var test_world_id: String = g.world_id
    g.queue_free()
    await process_frame
    await process_frame
    root.get_node("SaveManager").delete_world(test_world_id)
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    quit(int(failures>0))

func fill_hive(pos: Vector3i) -> bool:
    var apiary = g.mobs.apiary
    for visit in range(5):
        var bee = g.mobs.spawn_animal(8,Vector3(pos)+Vector3(0.5,0.0,1.05))
        bee.nectar=true
        apiary.enter(bee,pos)
        if not apiary.rows.has(pos) or apiary.rows[pos].guests.is_empty():
            check(false, "abelha com néctar entra na colmeia")
            return false
        apiary.rows[pos].guests[0].ready = g.play_time
        apiary.finish_visit(pos)
        await process_frame
    return true

func hive_cycle() -> void:
    var pos := origin + Vector3i(3,1,0)
    var apiary = g.mobs.apiary
    for block: int in [Ids.HIVE,Ids.NATURAL_HIVE]:
        g.world.set_block(pos.x,pos.y,pos.z,block)
        check(apiary.level(pos)==0, "colmeia começa vazia")
        if not await fill_hive(pos):
            return
        check(apiary.level(pos)==5 and g.world.get_block(pos.x,pos.y,pos.z)==Ids.FULL_HIVE,
            "cinco visitas transformam o bloco em colmeia cheia")
        var selected: int = g.interaction.active_slot()
        var tool: int = Ids.GLASS_BOTTLE if block==Ids.HIVE else Ids.SHEARS
        var product: int = Ids.HONEY_BOTTLE if block==Ids.HIVE else Ids.HONEYCOMB
        var previous: int = g.inventory.count_of(product)
        g.inventory.slots[selected] = Stack.new(tool,1)
        g.interaction.target = {"pos":pos,"id":Ids.FULL_HIVE,"normal":Vector3i.BACK}
        g.interaction._harvest_hive(g.inventory.slots[selected])
        check(g.inventory.count_of(product)>previous,"colheita entrega o produto esperado")
        check(apiary.level(pos)==0 and g.world.get_block(pos.x,pos.y,pos.z)==block,
            "colheita esvazia o mel e restaura o tipo original")
        for i in range(3 - apiary.rows[pos].guests.size()):
            var visitor = g.mobs.spawn_animal(8, apiary.entrance(pos))
            visitor.nectar = true
            check(apiary.enter(visitor,pos), "visitante entra antes da quebra")
        var before: int = g.mobs.animals.size()
        g.interaction._break_block(pos)
        check(not apiary.rows.has(pos) and not apiary._timers.has(pos) and g.mobs.animals.size() == before + 3, "quebra libera as três abelhas uma única vez")
        for bee in g.mobs.animals.slice(before):
            check(bee.kind == 8 and bee.visible and bee.nectar and bee.persistent, "abelha liberada mantém néctar")
        pos.x+=2

func natural_visit() -> void:
    var hive:=origin+Vector3i(6,1,-4)
    var flower:=hive+Vector3i(-4,-1,0)
    g.world.set_block(hive.x,hive.y,hive.z,Ids.HIVE)
    g.world.set_block(flower.x,flower.y,flower.z,Ids.FLOWER_RED)
    var bee=g.mobs.spawn_animal(8,Vector3(flower)+Vector3(.5,1.35,1.5))
    var pollen:=false
    for i in range(540):
        await physics_frame
        if not is_instance_valid(bee): break
        pollen=pollen or bee.nectar
    var api=g.mobs.apiary
    var entered: bool=not api.rows[hive].guests.is_empty()
    check(pollen and entered,"abelha encontra flor e entra sozinha na colmeia")
    if not entered: return
    var world_id: String=g.world_id
    g.save_game()
    root.get_node("Game").start_world(world_id)
    await scene_changed
    g=current_scene
    while not g.started: await physics_frame
    api=g.mobs.apiary
    check(api.rows.has(hive) and not api.rows[hive].guests.is_empty(),"visita sobrevive à reabertura do mundo")
    for i in range(850):
        await physics_frame
        if api.level(hive)>0: break
    check(api.level(hive)>0,"visita concluída pelo temporizador fornece mel")
    g.world.set_block(hive.x,hive.y,hive.z,Ids.AIR)
    g.world.set_block(flower.x,flower.y,flower.z,Ids.AIR)
