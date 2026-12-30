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


func buildings() -> void:
    var world = load("res://scripts/voxel/voxel_world.gd").new()
    world._solid_tbl = Blocks.SOLID
    var chunk := Chunk.new()
    chunk.allocate()
    chunk.state = 1
    world.chunks[Vector2i.ZERO] = chunk
    var base := Vector3i(8,64,8)
    var col := 8 + (8 << 4)
    chunk.blocks[col + (62 << 8)] = Ids.DIRT
    for surface in [Ids.GRASS, Ids.DIRT, Ids.STONE, Ids.SAND, Ids.THATCH, Ids.ROOF_TILE, Ids.LOG_PINE, Ids.MUSHROOM_CAP, Ids.PLANKS, Ids.LEAVES, Ids.GLASS]:
        chunk.blocks[col + (63 << 8)] = surface
        chunk.compute_heights()
        var valid: bool = surface in [Ids.GRASS, Ids.DIRT, Ids.STONE, Ids.SAND]
        check(world.hostile_spawn_y(8, 8) == (64 if valid else -1), "solo de monstros %d" % surface)
    chunk.blocks[col + (63 << 8)] = Ids.GRASS
    chunk.blocks[col + (64 << 8)] = Ids.WATER
    chunk.compute_heights()
    check(world.hostile_spawn_y(8, 8) == -1, "monstro não nasce na água")
    var roles := Village.ROLES.duplicate()
    roles.append("Cais")
    for role in roles:
        var accessible := true
        var furnished := true
        for front in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
            for style in [0,1]:
                chunk.blocks.fill(Ids.AIR)
                for i in range(256):
                    chunk.blocks[i+(63<<8)] = Ids.GRASS
                var builder := Village.new()
                builder._blocks = chunk.blocks
                builder._orient(base, front)
                builder._build(role, Ids.BIOME_CHERRY, style)
                if role in ["Casa","Sobrado","Taverna","Torre","Moinho","Prefeitura"]:
                    var feet := 0
                    for direction in range(4):
                        feet += chunk.blocks.count(Ids.BED_END+direction)
                    furnished = furnished and chunk.blocks.count(Ids.BED) == 3 and feet == 3
                    if role in ["Sobrado","Torre","Moinho","Prefeitura"]:
                        furnished = furnished and chunk.blocks.count(Ids.TABLE) == 2 and chunk.blocks.count(Ids.LANTERN) >= 2
                chunk.compute_heights()
                for i in range(256):
                    if chunk.blocks[i + (chunk.top_hard[i] << 8)] in [Ids.ROOF_TILE, Ids.THATCH]:
                        if world.hostile_spawn_y(i & 15, i >> 4) != -1:
                            accessible = false
                var direction := Vector3(front.x,0,front.y)
                var body := Body.new()
                body.pos = Vector3(base) + Vector3(.5,.001,.5) + direction * 5.0
                for i in range(72):
                    body.move(world, Vector3.DOWN * .01 - direction * .05)
                if body.pos.distance_to(Vector3(base) + Vector3(.5,0,.5)) > 1.55:
                    accessible = false
                if role in ["Torre","Moinho","Prefeitura","Sobrado"]:
                    var first := chunk.blocks.find(Ids.STAIRS)
                    if first < 0:
                        accessible = false
                        continue
                    body.pos = Vector3((first & 15) + 0.5,64.001,((first >> 4) & 15) + 1.5)
                    var nav = preload("res://scripts/systems/mob_navigation.gd")
                    for bed in Village.beds_for(role,Village._width(role,style)):
                        if bed.y != 4:
                            continue
                        var entry := base+Vector3i(direction)*3
                        var aisle: Vector3i = base+Vector3i(direction)*bed.z+Vector3i(front.y,0,-front.x)*(bed.x-2)+Vector3i.UP*4
                        var approach := Vector3i(first & 15,64,((first >> 4) & 15)+1)
                        var route = nav.route(world,entry,approach,body,Vector3.ZERO,true)
                        route.append_array(nav.route(world,approach,aisle,body,Vector3.ZERO,true))
                        if route.is_empty() or route.back()!=aisle:
                            accessible = false
                            print("MISS ",role,front,style,entry,aisle,route)
                    if body.overlaps(world, body.pos):
                        accessible = false
                    for i in range(82):
                        body.move(world, Vector3(0,-.01,-.05))
                    if body.pos.y < 67.99 or body.overlaps(world, body.pos):
                        accessible = false
        if role in ["Casa","Sobrado","Taverna","Torre","Moinho","Prefeitura"]:
            check(furnished, "camas nas oito combinações · " + role)
        check(accessible, "acesso em quatro fachadas e dois estilos · " + role)
    world.free()


func panel_click(action, pos: Vector3i, id: int, opening: bool) -> void:
    var sound = root.get_node("Sfx")
    var index: int = sound._next
    var bounds := Blocks.selection_box(id)
    var center := Vector3(pos) + bounds.get_center()
    var dir := Vector3.FORWARD
    if bounds.size.x < 0.5:
        dir = Vector3.RIGHT
    elif bounds.size.y < 0.5:
        dir = Vector3.DOWN
    action.target = action.world.raycast(center - dir * 0.8, dir, 2.0)
    check(action.target.get("id") == id, "mira no painel %d" % id)
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_RIGHT
    click.pressed = true
    root.push_input(click, true)
    click.pressed = false
    root.push_input(click, true)
    action._handle_use(0.016)
    var clip = sound._streams["panel_open" if opening else "panel_close"]
    check(sound._players[index].stream == clip and clip.data.size() > 0, "clique aciona efeito %d" % id)


func run() -> void:
    buildings()
    # Este teste depende das plantas e móveis das vilas humanas do gerador clássico.
    # O mapa padrão da janela de criação agora é a Vila das Flores.
    var saves := root.get_node("SaveManager")
    var fixture: String = saves.create_world("Teste da vila",121126,Ids.MODE_SURVIVAL,1,6)
    var data: Dictionary = saves.load_meta(fixture)
    for field in ["living_layout","living_regions","spawn"]:
        data.erase(field)
    if not saves.save_meta(fixture,data) or not root.get_node("Game").start_world(fixture):
        quit(2)
        return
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
    var pool := origin + Vector3i(0,0,-1)
    w.set_block(pool.x,111,pool.z,Ids.STONE)
    w.set_block(pool.x,112,pool.z,Ids.WATER)
    game.player.rotation.y = 0
    game.player.head.rotation.x = -1.0
    var bucket := Stack.new(Ids.BUCKET)
    game.inventory.slots[action.active_slot()] = bucket
    check(action._use_bucket(bucket) and bucket.id == Ids.WATER_BUCKET and w.get_block(pool.x,112,pool.z) == Ids.AIR,"balde recolhe a fonte")
    check(action._use_bucket(bucket) and bucket.id == Ids.BUCKET and w.get_block(pool.x,112,pool.z) == Ids.WATER,"balde devolve a fonte")
    w.set_block(pool.x,112,pool.z,Ids.FLOW_FIRST)
    check(not action._use_bucket(bucket) and bucket.id == Ids.BUCKET,"corrente não cria fonte")
    game.player.head.rotation.x = 0
    w.set_block(pool.x,112,pool.z,Ids.SLAB)
    action.target = {"pos":pool,"normal":Vector3i.UP,"id":Ids.SLAB}
    check(action._try_place(Stack.new(Ids.SLAB)) and w.get_block(pool.x,112,pool.z) == Ids.STONE,"lajes unidas")
    action._break_block(pool)
    for id in range(Ids.PLASTER, Ids.BENCH + 1):
        var i := id - Ids.PLASTER
        var p := origin + Vector3i(i % 6 - 3, 0, -2 - i / 6)
        w.set_block(p.x,111,p.z,Ids.STONE)
        if id == Ids.BED:
            p = origin + Vector3i(2,0,1)
            game.player.rotation.y = 0.0
            w.set_block(p.x,111,p.z,Ids.STONE)
            w.set_block(p.x,111,p.z-1,Ids.STONE)
        action.target = {"pos":p + Vector3i.DOWN,"normal":Vector3i.UP,"id":Ids.STONE}
        var item = Stack.new(id,1)
        game.inventory.slots[action.active_slot()] = item
        game.inventory.changed.emit()
        if id == Ids.BED:
            w.set_block(p.x,112,p.z-1,Ids.STONE)
            check(not action._try_place(item) and w.get_block(p.x,112,p.z)==Ids.AIR,"sem meia cama ao bloquear a cabeceira")
            w.set_block(p.x,112,p.z-1,Ids.AIR)
            check(action._try_place(item) and w.get_block(p.x,112,p.z)==Ids.BED_END+2 and w.get_block(p.x,112,p.z-1)==Ids.BED,"cama completa")
            for cell: Vector3i in [p,p+Vector3i.FORWARD]:
                game.sky.time_of_day = .9
                action.target = {"pos":cell,"id":w.get_block(cell.x,112,cell.z)}
                action._use_pending = true
                action._handle_use(.016)
                check(game.player.frozen and action.resting_head==p+Vector3i.FORWARD,"deita pelo clique nas duas pontas")
                await create_timer(1.8).timeout
                check(game.sky.time_of_day >= .29 and game.sky.time_of_day < .31 and not game.player.frozen,"acorda de manhã")
            action._break_block(p)
            check(w.get_block(p.x,112,p.z-1)==Ids.AIR,"remove a outra metade")
            continue
        check(action._try_place(item) and w.get_block(p.x,112,p.z) == id, Blocks.block_name(id))
        if Blocks.TOGGLE.has(id):
            var hit: Vector3i = p + Vector3i.UP if id == Ids.DOOR else p
            panel_click(action,hit,w.get_block(hit.x,hit.y,hit.z),true)
            check(w.get_block(p.x,112,p.z) == Blocks.TOGGLE[id] and w.collision_height(p.x,112,p.z) == 0.0, "abre sem colisão")
            if id == Ids.DOOR:
                check(w.get_block(p.x,113,p.z) == Ids.DOOR_TOP_OPEN, "abre a folha superior")
            panel_click(action,p,Blocks.TOGGLE[id],false)
            check(w.get_block(p.x,112,p.z) == id and w.collision_height(p.x,112,p.z) > 0.0, "fecha com colisão")
        if id in [Ids.BARREL, Ids.CRATE]:
            check(Blocks.interaction_of(id) == Blocks.ACT_CHEST and game.get_chest_slots(p).size() == 27, "armazenamento")
        if id == Ids.LANTERN:
            check(p in w.chunks[Vector2i(p.x>>4,p.z>>4)].torches,"lanterna indexada")
    var door := origin + Vector3i(2, 0, 1)
    w.set_block(door.x,door.y-1,door.z,Ids.STONE)
    game.player.rotation.y = PI * 0.5
    action.target = {"pos": door + Vector3i.DOWN, "normal": Vector3i.UP, "id": Ids.STONE}
    check(action._try_place(Stack.new(Ids.DOOR,1)) and w.get_block(door.x,door.y,door.z) == Ids.DOOR_X, "porta lateral")
    panel_click(action, door + Vector3i.UP, Ids.DOOR_X_TOP, true)
    check(w.get_block(door.x,door.y,door.z) == Ids.DOOR_X_OPEN, "folha superior lateral controla a porta")
    panel_click(action, door, Ids.DOOR_X_OPEN, false)
    action._break_block(door + Vector3i.UP)
    check(w.get_block(door.x,door.y,door.z) == Ids.AIR, "retirada pela metade superior")
    for frame in range(12):
        await physics_frame
    var foot := origin + Vector3i(2,0,3)
    w.set_block(foot.x,111,foot.z,Ids.STONE)
    w.set_block(foot.x,111,foot.z+1,Ids.STONE)
    w.set_block(foot.x,112,foot.z,Ids.STAIRS)
    var body = Body.new()
    body.pos = Vector3(foot) + Vector3(0.5,0.001,1.6)
    for frame in range(21):
        body.move(w, Vector3(0,-0.01,-0.05))
    check(body.pos.y > 112.99, "sobe os dois degraus sem salto")
    var town := Village.plan(w.generator, Vector2i.ZERO)
    var mill: Array = town.plots.values().filter(func(plot): return town.roles[plot[2]]=="Moinho")[0]
    var face := Vector3i(mill[1].x,0,mill[1].y)
    var hub: Vector3i = mill[0]+face*5+Vector3i.UP*6
    var workshop: Vector3i = mill[0]-face*2
    game.player.teleport(Vector3(mill[0]) + Vector3.UP*12.)
    game.player.flying = true
    for i in 800:
        if w.get_block(hub.x,hub.y,hub.z)==Ids.TIMBER and game.windmills.town_rotor and game.windmills.town_rotor.visible:
            break
        await physics_frame
    check(game.windmills.town_hub == hub and game.windmills.town_rotor and game.windmills.town_rotor.visible,"moinho gerado com eixo no lado da fachada")
    check(w.get_block(workshop.x,workshop.y,workshop.z)==Ids.WORKBENCH,"bancada acessível ao moleiro")
    var house: Array = town.plots.values().filter(func(plot): return plot[2] == 0)[0]
    var side := Vector3i(house[1].y,0,-house[1].x)
    var front := Vector3i(house[1].x,0,house[1].y)
    var chest: Vector3i = house[0] - side * (2 + house[3] % 2) - front * 2
    game.player.teleport(Vector3(house[0]) + Vector3.UP * 12.0)
    game.player.flying = true
    for i in range(600):
        if w.get_block(chest.x,chest.y,chest.z) >= 0:
            break
        await physics_frame
    check(w.get_block(chest.x,chest.y,chest.z) == Ids.CHEST, "baú gerado na casa")
    var pixels := PackedByteArray()
    pixels.resize(128*128*3)
    pixels.fill(117)
    var art := Marshalls.raw_to_base64(pixels.compress(FileAccess.COMPRESSION_DEFLATE))
    var cabinet := chest + Vector3i.UP
    var shelf: Vector3i = house[0] + side * (2 + house[3] % 2) + front * 2 + Vector3i.UP
    for cell: Vector3i in [cabinet,shelf]:
        var expected := Ids.CABINET if cell == cabinet else Ids.BOOKCASE
        check(w.get_block(cell.x,cell.y,cell.z) == expected, "móvel na casa " + Blocks.block_name(expected))
        check(Blocks.interaction_of(expected) == Blocks.ACT_CHEST, "interação de armazenamento")
        game._on_open_ui(Blocks.interaction_of(expected),cell)
        check(game.inv_ui._chest_slots.size() == 27 and game.inv_ui._title.text == Blocks.block_name(expected),"27 espaços e título")
        if cell == shelf:
            check(game.inv_ui._book.visible,"estante abre receitas")
            game.inv_ui._shelf_button.button_pressed = false
            check(game.inv_ui._right.visible,"estante alterna para conteúdo")
        game.inv_ui.close()
        game.get_chest_slots(cell)[26] = Stack.new(Ids.SHIELD,1,71,0,art)
    var slots: Array = game.get_chest_slots(chest)
    check(slots.count(null) == 24, "três pilhas na casa")
    slots.fill(null)
    var ui = game.inv_ui
    var inv = game.inventory
    for i in inv.SIZE:
        inv.slots[i] = Stack.new(Ids.STONE,64)
    var before: int = game.drops.get_child_count()
    game.get_chest_slots(cabinet)[25] = Stack.new(Ids.WHEAT,9)
    game._on_open_ui(Blocks.ACT_CHEST,cabinet)
    ui._on_slot_pressed(ui._extra_views[25],MOUSE_BUTTON_RIGHT)
    check(ui.cursor.count==5 and ui._chest_slots[25].count==4,"divide a pilha no armário")
    ui.close()
    check(game.get_chest_slots(cabinet)[25].count==9 and game.drops.get_child_count()==before,"mochila cheia devolve a metade ao armário")
    inv.slots[3] = null
    game._on_open_ui(Blocks.ACT_CHEST,cabinet)
    ui._on_slot_pressed(ui._extra_views[25],MOUSE_BUTTON_LEFT)
    ui.close()
    check(inv.count_of(Ids.WHEAT)==9 and game.get_chest_slots(cabinet)[25]==null,"havendo espaço, a pilha do cursor volta à mochila")
    var barrel := shelf + Vector3i.DOWN
    var contents: Array = game.get_chest_slots(barrel)
    contents.fill(null)
    contents[0] = Stack.new(Ids.APPLE,3)
    game._on_open_ui(Blocks.ACT_CHEST,barrel)
    ui._on_slot_pressed(ui._extra_views[0],MOUSE_BUTTON_LEFT)
    var production = load("res://scripts/systems/village_work.gd").new()
    production.index(game,town)
    production.store_goods(barrel,Ids.WHEAT,Vector3(barrel))
    ui.close()
    check(contents[0]!=null and contents[0].id==Ids.WHEAT and contents[1]!=null and contents[1].id==Ids.APPLE and contents[1].count==3,
        "reposição do barril durante o arraste preserva ambas as pilhas")
    game._on_open_ui(Blocks.ACT_CHEST,shelf)
    ui._shelf_button.button_pressed = false
    ui._on_slot_pressed(ui._extra_views[26],MOUSE_BUTTON_LEFT)
    ui._shelf_button.button_pressed = true
    game.save_game()
    check(ui.cursor.art==art and ui._chest_slots[26]==null and ui._book.visible,"salvar preserva o arraste e a receita aberta")
    check(game.meta.player.craft_recovery.is_empty(),"uma única cópia do escudo salvo na estante")
    var world_id: String = game.world_id
    root.get_node("Game").start_world(world_id)
    await scene_changed
    game = current_scene
    while not game.started:
        await physics_frame
    check(game.get_chest_slots(chest).count(null) == 27, "saque não reaparece após salvar e reabrir")
    game._on_open_ui(Blocks.ACT_CHEST,shelf)
    for cell: Vector3i in [cabinet,shelf]:
        var stored = game.get_chest_slots(cell)[26]
        check(stored != null and stored.id == Ids.SHIELD and stored.durability == 71 and stored.art == art, "persistência do móvel")
        var count: int = game.drops.get_child_count()
        game.interaction._break_block(cell)
        check(game.drops.get_child_count() == count + 1, "queda única do conteúdo")
        check(game.inv_ui.visible == (cell != shelf),"somente a quebra do móvel aberto fecha sua grade")
        if game.drops.get_child_count() > count:
            var drop = game.drops.get_child(count)
            check(drop.item_id == Ids.SHIELD and drop.art == art and drop.durability == 71,"queda do escudo conserva brasão e durabilidade")
        var furniture := Ids.CABINET if cell == cabinet else Ids.BOOKCASE
        game.interaction.target = {"pos":cell+Vector3i.DOWN,"id":Ids.STONE,"normal":Vector3i.UP}
        check(game.interaction._try_place(Stack.new(furniture)) and game.get_chest_slots(cell).count(null)==27,"móvel recolocado vazio")
    game.interaction._break_block(chest)
    game.world.set_block(chest.x,chest.y,chest.z,Ids.CHEST)
    check(game.get_chest_slots(chest).count(null) == 27, "reposição manual mantém baú vazio")
    game.queue_free()
    await process_frame
    await process_frame
    root.get_node("SaveManager").delete_world(world_id)
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    print("VILLAGE_BLOCKS failures=", failures)
    quit(int(failures > 0))
