extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Mesher = preload("res://scripts/voxel/chunk_mesher.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const Craft = preload("res://scripts/systems/crafting_system.gd")
const Villages = preload("res://scripts/voxel/villages.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
var failures := 0
var g: Node

func _initialize() -> void:
    run.call_deferred()

func check(ok: bool, label: String) -> void:
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)

func ticks(n: int) -> void:
    for i in range(n):
        await physics_frame

func cherry_surface() -> void:
    var chunk := Chunk.new(-1, -1)
    chunk.allocate()
    for i in range(256):
        chunk.blocks[i + (62 << 8)] = Ids.GRASS
        chunk.blocks[i + (68 << 8)] = Ids.CHERRY_LEAVES
    chunk.compute_heights()
    check(chunk.top_hard[0] == 62 and chunk.top_soft[0] == 68, "copa de cerejeira preserva altura do solo")
    check(Blocks.icon_tile(Ids.CHERRY_LOG) == 184 and Blocks.icon_tile(Ids.CHERRY_LEAVES) == 185, "casca e copa nas células do atlas")
    var b := chunk.blocks
    var h := chunk.top_hard
    var t := chunk.top_soft
    var pad := Mesher.build_padded(b, b, b, b, b)
    var hard := Mesher.build_padded_heights(h, h, h, h, h)
    var soft := Mesher.build_padded_heights(t, t, t, t, t)
    var sections := Mesher.new().mesh_chunk(pad, hard, soft, chunk.biomes, PackedInt32Array(),
        -16, -16, 0x18, chunk.ymax, false, true)
    var ground = sections[0].o
    check(ground != null and ground[0].count(Vector3(0, 15, 0)) > 0 and sections[1].o != null,
        "malha simplificada mantém chão e copa na borda de chunk negativo")


func frame_materials(frame: Dictionary) -> bool:
    var wood = frame.node.material_override
    var canvas = frame.node.get_child(0).material_override
    return wood.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and \
        canvas.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and canvas.albedo_texture == frame.texture


func check_meetings(town: Dictionary) -> void:
    var destinations := {}
    var in_square := 0
    var paired := true
    for index in range(town.population):
        var point: Vector3i = g.residents.meeting_point(town, index)
        destinations[point] = true
        if point.distance_squared_to(town.center) < 36:
            in_square += 1
        if index % 2 == 1:
            var other: Vector3i = g.residents.meeting_point(town, index - 1)
            var distance := point.distance_squared_to(other)
            paired = paired and distance >= 4 and distance <= 6
    check(destinations.size() == town.population and paired, "duplas com destinos distintos para %d moradores" % town.population)
    check(in_square <= 6, "ocupação limitada da praça")


func village_defense(center: Vector3i) -> void:
    var town = g.residents
    check(town.knights.size() == 2, "dois cavaleiros adicionais por vila")
    if town.knights.size() != 2 or town.people.is_empty():
        return
    var civilian = town.people.values()[0]
    var start := Vector3(center) + Vector3(.5,.002,.5)
    civilian.body.pos = start
    civilian.position = start
    civilian.route.clear()
    town.track(civilian)
    var player_hp: float = g.stats.health
    var zombie = load("res://scripts/systems/mob.gd").new()
    g.mobs.add_child(zombie)
    var roof := center + Vector3i(0, 5, 1)
    var previous: int = g.world.get_block(roof.x, roof.y, roof.z)
    g.world.set_block(roof.x, roof.y, roof.z, Ids.THATCH)
    zombie.position = Vector3(roof) + Vector3(.5,1.01,.5)
    for knight in town.knights:
        knight.defend(zombie)
        check(knight._enemy != zombie, "ignora invasor no telhado")
    g.world.set_block(roof.x, roof.y, roof.z, previous)
    zombie.position = start + Vector3.BACK
    zombie.setup(g.mobs, g.world, g.player, 2.0)
    zombie.died.connect(g.mobs._on_mob_died)
    g.mobs.mobs.append(zombie)
    await ticks(4)
    check(civilian.hp < 12.0 and civilian._flee > 0.0, "zumbi ataca civil e dispara fuga com jogador parado")
    check(town.knights[0]._enemy == zombie and town.knights[1]._enemy == zombie, "dupla intervém")
    await ticks(90)
    check(civilian.position.distance_squared_to(start) > 1.0, "civil se afasta do zumbi")
    await ticks(150)
    check(not is_instance_valid(zombie) or zombie.hp <= 0.0, "cavaleiros derrotam o invasor")
    check(g.player.creative and g.stats.health == player_hp, "jogador criativo permanece protegido")
    for guard in town.knights:
        check(guard.goal == guard.home and guard.visible, "retoma guarda após o combate")


func manual_petals(pos: Vector3i) -> void:
    var actor = g.interaction
    var inv = actor.inventory
    var old_hand: int = actor.active_hand
    var old_mode: bool = actor.creative
    var saved: Array = inv.serialize()
    var origin := Vector3(pos) + Vector3(0.5, 2, 0.5)
    actor.creative = false
    actor.active_hand = 1
    var slot: int = actor.active_slot()
    inv.slots[slot] = inv.unpack_slot([97, 9, 0])
    check(inv.slots[slot].id == Ids.PETAL and inv.slots[slot].count == 9, "pilha antiga conserva unidades")
    for n in range(1, 9):
        actor.target = g.world.raycast(origin, Vector3.DOWN, 4)
        actor._use_pending = true
        actor._handle_use(0.016)
        var id: int = g.world.get_block(pos.x, pos.y, pos.z)
        var count := mini(n, 7)
        check(Ids.petal_count(id) == count and inv.slots[slot].count == 9 - count
            and g.world.get_block(pos.x, pos.y + 1, pos.z) == Ids.AIR
            and Blocks.drop_for(id, 0, 0) == [Ids.PETAL, count], "clique e devolução de pétalas %d" % n)
    g.world.set_block(pos.x, pos.y, pos.z, Ids.AIR)
    actor.creative = true
    actor.active_hand = 0
    inv.slots[actor.active_slot()] = Stack.new(Ids.PETAL, 1)
    var aim: Vector3 = Vector3(pos) + Vector3(0.5, 0, 0.5) - g.player.eye_position()
    var previous_yaw: float = g.player.rotation.y
    var previous_pitch: float = g.player.head.rotation.x
    g.player.rotation.y = atan2(-aim.x, -aim.z)
    g.player.head.rotation.x = asin(aim.normalized().y)
    Input.action_press("use")
    await ticks(20)
    Input.action_release("use")
    g.player.rotation.y = previous_yaw
    g.player.head.rotation.x = previous_pitch
    check(g.world.get_block(pos.x, pos.y, pos.z) == Ids.PETAL and inv.get_stack(actor.active_slot()) != null, "segurar no criativo coloca só uma, sem consumo")
    g.world.set_block(pos.x, pos.y-1, pos.z, Ids.AIR)
    check(pos in g.world.unsupported_neighbors(pos + Vector3i.DOWN), "pétalas perdem suporte")
    g.world.set_block(pos.x, pos.y, pos.z, Ids.AIR)
    g.world.set_block(pos.x, pos.y-1, pos.z, Ids.GRASS)
    inv.deserialize(saved)
    actor.active_hand = old_hand
    actor.creative = old_mode
    actor.target = {}


func sleep_cycle() -> void:
    var town = g.residents
    var heads := {}
    var closed := 0
    for room in town._rooms:
        heads[room.head] = true
        var p: Vector3i = room.entry
        var door: int = g.world.get_block(p.x,p.y,p.z)
        if door in [Ids.DOOR_OPEN,Ids.DOOR_X_OPEN]:
            g.interaction._toggle_panel(p,door,false)
            closed += int(Blocks.is_solid_block(g.world.get_block(p.x,p.y,p.z)))
    check(heads.size() == town.info.population and closed > 0,"vagas individuais e portas fechadas")
    # Passos fixos na mesma fila de decisões e na física do jogo, sem acelerar o relógio.
    for tick in range(3100):
        town._process(1.0/60.0)
        for actor in town.people.values():
            if not actor.sleeping:
                actor._physics_process(1.0/60.0)
    var resting := 0
    for actor in town.people.values():
        if actor.sleeping and actor.visible and not actor.is_physics_processing() and actor.position.distance_to(Vector3(actor.room.head)+Vector3(.5,.42,.5)) < .6:
            resting += 1
        else:
            print("Fora da cama ",actor.who.index," ",actor.position," → ",actor.room)
    check(resting == town.info.population,"moradores deitados após atravessar as portas e escadas · %d" % resting)
    check(not town.closing.is_empty(),"portas agendadas após passagem")
    await create_timer(.85).timeout
    var shut := true
    for door_room in town._rooms:
        var cell: Vector3i = door_room.entry
        if g.world.get_block(cell.x,cell.y,cell.z) in [Ids.DOOR_OPEN,Ids.DOOR_X_OPEN]:
            shut = false
    check(shut,"moradores fecham as portas ao deitar")
    if not town.people.has(0):
        check(false,"morador de referência não carregado")
        return
    var runner = town.people[0]
    runner.flee(runner.position-Vector3.BACK)
    var start: Vector3 = runner.position
    var escaped := false
    for tick in range(1500):
        town._process(1.0/60.0)
        if not runner.sleeping:
            runner._physics_process(1.0/60.0)
            escaped = escaped or runner.position.distance_squared_to(start)>1.0
    check(escaped and runner.sleeping,"interrompe o sono, foge e volta à própria cama")
    for index in [0,1]:
        var sleeper = town.people[index]
        var part: Vector3i = sleeper.room.head + sleeper.room.dir * index
        check(sleeper.sleeping, "cama ocupada antes de quebrar")
        g.interaction._break_block(part)
        check(town.people.get(index) == sleeper and sleeper.visible and not sleeper.sleeping and sleeper.is_physics_processing() and sleeper.position.distance_to(Vector3(part)+Vector3(.5,0,.5)) < 1.6, "morador acorda junto à parte quebrada %d" % index)
    g.sky.time_of_day = .35
    town._process(.016)
    check(town.people.values().all(func(a): return a.visible and not a.sleeping and a.is_physics_processing()),"acordam e retomam a rotina")


func use_at(id: int, pos: Vector3i) -> void:
    var a = g.interaction
    a.inventory.slots[a.active_slot()] = Stack.new(id,2)
    a.target = {"pos":pos,"normal":Vector3i.UP,"id":g.world.get_block(pos.x,pos.y,pos.z),"dist":2.0}
    a._use_pending = true
    a._handle_use(.016)


func creature_items(at: Vector3i) -> void:
    var a = g.interaction
    var saved: Array = a.inventory.serialize()
    var floor_cell := at + Vector3i(3,-1,-3)
    var total: int = g.mobs.mobs.size()
    a.creative = false
    g.world.set_block(floor_cell.x,at.y-2,floor_cell.z,Ids.DIRT)
    g.world.set_block(floor_cell.x,at.y-1,floor_cell.z,Ids.THATCH)
    use_at(Ids.SKELETON_EGG,floor_cell)
    check(g.mobs.mobs.size()==total and a.inventory.slots[a.active_slot()].count==2,"ovo recusa telhado sem consumo")
    g.world.set_block(floor_cell.x,at.y-1,floor_cell.z,Ids.GRASS)
    for egg in [Ids.ZOMBIE_EGG,Ids.SKELETON_EGG]:
        use_at(egg,floor_cell)
        var ok: bool = g.mobs.mobs.size()==total+1
        check(ok and g.mobs.mobs.back().skeleton == (egg==Ids.SKELETON_EGG) and a.inventory.slots[a.active_slot()].count==1,"ovo no solo · %d"%egg)
        if ok:
            var mob = g.mobs.mobs.back()
            g.mobs.mobs.erase(mob)
            mob.free()
    a.creative = true
    use_at(Ids.NUT,floor_cell)
    check(g.world.get_block(floor_cell.x,at.y,floor_cell.z)==Ids.FALLEN_NUT and a.inventory.slots[a.active_slot()].count==2,"noz criativa vira uma única célula")
    g.world.set_block(floor_cell.x,at.y,floor_cell.z,Ids.AIR)
    a.inventory.deserialize(saved)
    a.target = {}


func watch_and_wildlife(at: Vector3i) -> void:
    var town = g.residents
    check(town.archers.is_empty(), "vila inicial sem posto")
    var generated := Chunk.new(0,0)
    generated.allocate()
    var builder := Villages.new()
    builder._blocks = generated.blocks
    builder._orient(Vector3i(8,64,8), Vector2i.DOWN)
    builder._watch_posts()
    for side in [-1,1]:
        var deck: int = (8+side*5) + (8<<4) + (67<<8)
        check(generated.blocks[deck] == Ids.PLANKS and generated.blocks[deck+256] == Ids.AIR
            and generated.blocks[deck+512] == Ids.AIR, "plataforma com altura livre")
    var old_size: int = town.info["size"]
    town.info["size"] = 3
    for side in [-1,1]:
        g.world.set_block(at.x+side*5,at.y+3,at.z,Ids.PLANKS)
    town._sync_archers(at)
    town._sync_archers(at)
    check(town.archers.size() == 2, "dois postos sem duplicação na vila grande")
    var enemy = load("res://scripts/systems/mob.gd").new()
    enemy.skeleton = true
    g.mobs.add_child(enemy)
    enemy.position = Vector3(at)+Vector3(.5,.01,-4.5)
    enemy.setup(g.mobs,g.world,g.player,2.0)
    enemy.died.connect(g.mobs._on_mob_died)
    g.mobs.mobs.append(enemy)
    if not town.archers.is_empty():
        var guard = town.archers.front()
        var hand: Node3D = guard._model.get_node("Braco1")
        var bow: Node3D = guard._model.get_node("Arco")
        check(bow.position.is_equal_approx(hand.transform*Vector3(0,-.41,-.045)) and bow.basis.y.y>.95,"arco vertical no punho do arqueiro")
        var before: float = guard.hp
        enemy._physics_process(.016)
        check(guard.hp < before or town.archers.back().hp < before,"esqueleto ataca à distância")
        var grip: Vector3 = enemy._parts.arm_r.transform * Vector3(0,-.58,0)
        check(grip.distance_to(enemy._bow.position) < .001 and enemy._bow.basis.y.normalized().y > .96,"arco vertical fixado à mão")
        var before_move: Vector3 = enemy.position
        for step in range(12):
            enemy._physics_process(1.0/60.0)
        check(enemy.position.distance_to(before_move) > .12,"esqueleto se reposiciona durante a recarga")
        var life: float = enemy.hp
        guard.defend(enemy)
        guard._guard(.016)
        guard._aim_bow(0)
        check(bow.position.is_equal_approx(hand.transform*Vector3(0,-.41,-.045)) and bow.basis.y.y>.95,"arco no punho durante o disparo")
        check(enemy.hp < life and guard.goal == guard.home,"arqueiro defende sem abandonar posto")
    var action = g.interaction
    var inv = action.inventory
    var saved: Array = inv.serialize()
    inv.clear()
    inv.slots[action.active_slot()] = Stack.new(Ids.BOW,1)
    inv.add_item(Ids.ARROW,2)
    action.creative = false
    var aim: Vector3 = enemy.position + Vector3.UP - g.player.eye_position()
    g.player.rotation.y = atan2(-aim.x,-aim.z)
    g.player.head.rotation.x = asin(aim.normalized().y)
    action._attack_ready_at[action.active_hand] = 0
    var prior: float = enemy.hp
    action._shoot()
    action._shoot()
    check(enemy.hp < prior and inv.count_of(Ids.ARROW)==1 and inv.get_stack(action.active_slot()).durability==127,"arco, intervalo e consumo")
    action.creative = true
    inv.deserialize(saved)
    if enemy.hp > 0:
        enemy.hurt(100, g.player.position)
    town.info["size"] = old_size
    var oak := at + Vector3i(-3,0,4)
    var nut := oak + Vector3i(2,0,0)
    for h in range(4):
        g.world.set_block(oak.x,oak.y+h,oak.z,Ids.LOG_OAK)
    g.world.set_block(nut.x,nut.y+3,nut.z,Ids.LEAVES)
    var grove := Chunk.new(-2,-1)
    grove.allocate()
    var base := (48<<8)+18
    for i in range(3):
        grove.blocks[base-256+i] = Ids.GRASS
    grove.blocks[base] = Ids.LOG_OAK
    grove.blocks[base+256] = Ids.LOG_OAK
    grove.blocks[base+2+768] = Ids.LEAVES
    grove.blocks[base+2] = Ids.FALLEN_NUT
    grove.build_simulation_index()
    check(grove.oak_root == base, "índice de toca reconhece uma noz salva")
    use_at(Ids.SQUIRREL_EGG,oak)
    var squirrel = g.mobs.dens.get(oak)
    check(squirrel != null,"ovo de esquilo vinculado ao carvalho")
    inv.deserialize(saved)
    action.target = {}
    if squirrel == null:
        return
    squirrel._visit()
    await ticks(52)
    check(g.world.get_block(nut.x,nut.y,nut.z)==Ids.FALLEN_NUT,"noz cai da copa")
    var store = load("res://scripts/voxel/chunk_storage.gd")
    var key := Vector2i(nut.x>>4,nut.z>>4)
    g.world.save_modified_chunks()
    var disk: PackedByteArray = store.read_chunk(g.world.world_dir,key.x,key.y)
    check(disk.size() == 32768 and disk[(nut.x&15)+((nut.z&15)<<4)+(nut.y<<8)] == Ids.FALLEN_NUT, "noz persistida no byte do bloco")
    squirrel._land()
    check(g.world.get_block(nut.x,nut.y,nut.z)==Ids.FALLEN_NUT and g.world.get_block(nut.x,nut.y+1,nut.z)==Ids.AIR,"noz única por toca")
    squirrel._visit()
    await ticks(165)
    check(squirrel.inside and not squirrel.is_physics_processing() and g.world.get_block(nut.x,nut.y,nut.z)==Ids.AIR,"esquilo recolhe noz e descansa na toca")
    squirrel._visit()
    check(not squirrel.inside and squirrel.is_physics_processing(),"esquilo sai da toca")
    squirrel.carrying = true
    squirrel._goal(squirrel.door)
    squirrel._graze(.016)
    check(squirrel.inside, "toca ocupada antes da quebra")
    action._break_block(oak)
    await ticks(2)
    check(not g.mobs.dens.has(oak),"retirada do tronco libera toca")
    check(is_instance_valid(squirrel) and g.mobs.animals.has(squirrel) and squirrel._visual.visible and squirrel.is_physics_processing() and not squirrel.inside, "esquilo sobrevive à quebra da toca")
    if is_instance_valid(squirrel):
        var state: Dictionary = g.mobs._guard_state(squirrel)
        var point: Vector3 = squirrel.position
        g.mobs.animals.erase(squirrel)
        squirrel.queue_free()
        var restored = g.mobs.spawn_animal(11, point, state)
        check(restored.homeless and restored.persistent and not g.mobs.dens.values().has(restored), "esquilo restaurado sem toca fantasma")


func compare_partial_mesh() -> void:
    var gen := Terrain.new(121126)
    for key in [Vector2i(-1,-1), Vector2i(4,2)]:
        var job = preload("res://scripts/voxel/mesh_job.gd").new()
        job.key = key
        job.results = preload("res://scripts/voxel/chunk_results.gd").new()
        for offset in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
            var chunk := Chunk.new(key.x+offset.x,key.y+offset.y)
            gen.generate_chunk(chunk)
            chunk.blocks[63 << 8] = Ids.WATER
            chunk.blocks[64 << 8] = Ids.WATER
            if key.x < 0:
                chunk.blocks[(127 << 8)+255] = Ids.STONE
            chunk.compute_heights()
            job.blocks_n.append(chunk.blocks)
            job.hard_n.append(chunk.top_hard)
            job.soft_n.append(chunk.top_soft)
            if offset == Vector2i.ZERO:
                job.ymax = chunk.ymax
                job.biomes = chunk.biomes
        job.torches = PackedInt32Array([key.x*16,65,key.y*16])
        var pad = Mesher.build_padded.callv(job.blocks_n)
        var hard = Mesher.build_padded_heights.callv(job.hard_n)
        var soft = Mesher.build_padded_heights.callv(job.soft_n)
        for surface in [true,false]:
            job.surface_only = surface
            for mask in [0x01,0x08,0x10,0x80,0x91,0xff]:
                job.mask = mask
                job.run()
                var full := Mesher.new().mesh_chunk(pad,hard,soft,job.biomes,job.torches,
                    key.x*16,key.y*16,mask,job.ymax,true,surface)
                check(job.results.take_all()[0].sections == full,
                    "malha parcial idêntica à completa em %s, máscara %d, superfície %s" % [key,mask,surface])


func run() -> void:
    cherry_surface()
    compare_partial_mesh()
    seed(121126)
    change_scene_to_file("res://scenes/main_menu.tscn")
    await scene_changed
    current_scene._on_play()
    check(current_scene._screens.worlds.visible, "Jogar abre lista sem iniciar save")
    current_scene._seed_random.button_pressed = false
    current_scene._seed_edit.text = "121126"
    # Este roteiro abre especificamente a vila CBT1 e valida bytes de 32 KiB.
    # O menu atual cria colunas de 768 blocos, cobertas por check_brisa.
    var archive = root.get_node("SaveManager")
    var legacy_id: String = archive.create_world("Vila CBT1",121126,Ids.MODE_SURVIVAL,1,6)
    var legacy: Dictionary = archive.load_meta(legacy_id)
    legacy.erase("living_layout")
    legacy.erase("spawn")
    if not archive.save_meta(legacy_id,legacy) or not root.get_node("Game").start_world(legacy_id):
        quit(2)
        return
    await scene_changed
    g = current_scene
    while not g.started:
        await physics_frame
    var plan := Villages.plan(g.world.generator, Vector2i.ZERO)
    var art = g.interaction.paintings
    var wall := Vector3i(g.player.global_position.floor()) + Vector3i(3,2,0)
    g.world.set_block(wall.x,wall.y,wall.z,Ids.STONE)
    var target := {"pos":wall,"normal":Vector3i.RIGHT,"id":Ids.STONE}
    var frame_key := Vector4i(wall.x, wall.y, wall.z, 1)
    g.set_command_mode(true)
    check(art.use(g.interaction,target,Ids.PAINTING), "pendura quadro")
    check(frame_materials(art.frames[frame_key]), "tela e moldura independem da luz da cena")
    check(art.use(g.interaction,target,Ids.BRUSH) and paused, "abre ateliê")
    var popup = art.get_child(-1)
    var canvas = popup.find_children("*","TextureRect",true,false)[0]
    var click := InputEventMouseButton.new()
    click.button_mask = MOUSE_BUTTON_MASK_LEFT
    click.position = canvas.size * 0.5
    canvas.gui_input.emit(click)
    popup.hide()
    check(not paused and g.player.input_enabled, "retoma jogo")
    var saved_art := {}
    art.save_to(saved_art)
    check(art.take(g.interaction,target), "retira quadro")
    art.restore(JSON.parse_string(JSON.stringify(saved_art)))
    check(frame_materials(art.frames[frame_key]), "quadro restaurado mantém textura e materiais")
    check(art.frames[frame_key].image.get_pixel(64,64).to_html(false) == "342622", "pigmento salvo")
    art.take(g.interaction,target)
    # As duas frases verificadas aqui descrevem a interface em português.
    var locale := TranslationServer.get_locale()
    TranslationServer.set_locale("pt_BR")
    check(g.world.tracked_bytes() > 0 and g.distant_surface.memory_label(0).contains("parcial"), "memória parcial sem contador do motor")
    check(g.debug_text().contains("meta 4096 MiB"), "F3 mantém a meta de memória")
    TranslationServer.set_locale(locale)
    var generator := Terrain.new(121126, 1.0, false)
    var spacing := true
    var trees := {}
    for x in range(-32,32):
        for z in range(-32,32):
            var value := generator._hash3(x,z,101)
            var tx := x*4 + (value & 3)
            var tz := z*4 + ((value >> 2) & 3)
            if float((value >> 4) & 1023) / 1023.0 <= generator._tree_chance(Ids.BIOME_CHERRY,65) and generator.cherry_spacing(tx,tz,value):
                var tree := Vector2i(tx,tz)
                for other: Vector2i in trees:
                    if tree.distance_squared_to(other) < 49:
                        spacing = false
                trees[tree] = true
    check(spacing and trees.size() > 0 and trees.size() < 512, "bosque esparso · %d candidatos em 256 chunks" % trees.size())
    check(g.distant_surface.ENGINE_MEMORY_TARGET == 4294967296, "orçamento acima do limite de 32 bits")
    check(not g.world.set_block(wall.x, wall.y, wall.z, Ids.BRUSH) and g.world.get_block(wall.x,wall.y,wall.z) == Ids.STONE, "item não vira bloco por truncamento")
    g.world.set_block(wall.x, wall.y, wall.z, Ids.FURNACE)
    var furnace = g.get_furnace(wall)
    g.wake_furnace(wall)
    g._tick_furnaces(0.21)
    check(not g._active_furnaces.has(wall), "fornalha vazia dorme")
    furnace.slots[0] = Stack.new(Ids.IRON_ORE, 1)
    furnace.slots[1] = Stack.new(Ids.COAL, 1)
    g.wake_furnace(wall)
    g._tick_furnaces(0.25)
    var key := Vector2i(wall.x >> 4, wall.z >> 4)
    g.drops.spawn(Vector3(wall), Ids.STICK, 1)
    var drop = g.drops.get_child(-1)
    g.world.simulation_deactivated.emit(key)
    g._tick_furnaces(0.25)
    check(not drop.is_physics_processing() and is_equal_approx(furnace.progress, 0.25), "chunk inativo suspende item e fornalha")
    g.world.simulation_activated.emit(key)
    g._tick_furnaces(0.25)
    check(drop.is_physics_processing() and is_equal_approx(furnace.progress, 0.5), "reativação por chunk")
    drop.queue_free()
    g.world.set_block(wall.x, wall.y, wall.z, Ids.STONE)
    check(not g._active_furnaces.has(wall) and not g.furnaces.has(wall), "remoção limpa índice")
    check(not plan.is_empty() and plan == Villages.plan(g.world.generator, Vector2i.ZERO), "vila determinística")
    check(Villages.plan(Terrain.new(121126, 1.0, true), Vector2i.ZERO).is_empty(), "layout antigo preservado")
    check_meetings(plan)
    var large := plan.duplicate(true)
    large.population = 80
    large.homes.clear()
    for i in range(31):
        large.homes.append(plan.center + Vector3i(14 * i, 0, -9))
    check_meetings(large)
    var center: Vector3i = plan.center
    g.set_command_mode(true)
    g.player.flying = true
    g.player.teleport(Vector3(center) + Vector3(0.5, 2, 0.5))
    for count in range(650):
        await physics_frame
        if not g.residents.people.is_empty():
            break
    check(not g.residents.people.is_empty(), "habitantes na praça")
    var sky_time: float = g.sky.time_of_day
    var weather_kind: int = g.weather.kind
    g.weather.kind = 0
    var difficulty: int = g.mobs.difficulty
    g.mobs.difficulty = 0
    g.sky.time_of_day = 18.25 / 24.0
    await ticks(45)
    for load_tick in range(600):
        if g.residents.people.size() == plan.population:
            break
        await physics_frame
    check(g.residents.people.size() == plan.population, "população carregada antes de avaliar a praça")
    var in_plaza := 0
    for person in g.residents.people.values():
        if person.goal.distance_squared_to(center) < 36:
            in_plaza += 1
    check(in_plaza > 0 and in_plaza <= 6, "turno social distribui moradores fora da praça")
    await village_defense(center)
    for group in [1,2,3]:
        g.sky.time_of_day = (18.3+.25*group) / 24.0
        await process_frame
        await process_frame
        var correct: bool = not g.residents.people.is_empty()
        for person in g.residents.people.values():
            var retiring: bool = (int(person.who.index) >> 1) % 3 < group
            correct = correct and (person.phase == 0 and person.goal == person.home if retiring else person.phase == 2)
        check(correct, "retorno em duplas até 19h, grupo %d" % group)
    await sleep_cycle()
    g.mobs.difficulty = difficulty
    g.sky.time_of_day = sky_time
    g.weather.kind = weather_kind
    var at := Vector3i(center.x, 112, center.z)
    for dx in range(-4,5):
        for dz in range(-5,6):
            g.world.set_block(at.x+dx,111,at.z+dz,Ids.GRASS)
    g.player.teleport(Vector3(at)+Vector3(0.5,0.01,0.5))
    g.player.flying = false
    g.player.rotation.y = 0
    g.player.head.rotation.x = -0.55
    await ticks(6)
    var point := Vector3(at)+Vector3(0.5,0.01,-2.5)
    var horse = g.mobs.spawn_animal(3,point)
    check(absf(horse.body.height-2.38)<0.01, "altura ajustada do cavalo")
    Input.action_press("jump")
    await ticks(3)
    Input.action_release("jump")
    check(not g.player.consume_jump_critical(), "sem crítico na subida")
    await ticks(19)
    var hp: float = horse.hp
    Input.action_press("attack")
    await ticks(2)
    Input.action_release("attack")
    check(is_equal_approx(hp-horse.hp,1.5) and not g.player.consume_jump_critical(), "um crítico na descida")
    var mesh = horse._visual.find_children("*","MeshInstance3D",true,false).front()
    check(mesh.material_overlay != null, "vermelho ao sofrer dano")
    await ticks(15)
    check(mesh.material_overlay == null, "cor restaurada")
    horse.hurt(100,point)
    var count_before: int = g.drops.get_child_count()
    horse.hurt(100,point)
    check(g.drops.get_child_count()==count_before and not g.mobs.animals.has(horse), "morte sem segundo drop")
    await ticks(10)
    check(is_instance_valid(horse) and horse.rotation.z > 0.01, "queda gradual")
    await ticks(40)
    check(not is_instance_valid(horse), "remoção após animação")
    await manual_petals(at + Vector3i(-2, 0, 2))
    var spot := Vector2i(at.x+2, at.z+2)
    g.world.set_block(spot.x,116,spot.y,Ids.CHERRY_LEAVES)
    g.petals._update_column(spot)
    check(g.petals._deadlines.has(spot), "prazo sob cerejeira")
    for layer in range(7):
        g.play_time += 120.1
        g.petals._update_column(spot)
        g.petals._update_column(spot)
        var id: int = g.world.get_block(spot.x,112,spot.y)
        var petal_mesh := Mesher.new()
        petal_mesh._petals(id, Vector3.ZERO, spot.x, spot.y, Rect2(0,0,1,1), Color.WHITE)
        check(id == Ids.PETAL_FIRST + layer and petal_mesh._ov.size() == 6 * (layer + 1)
            and is_zero_approx(g.world.collision_height(spot.x,112,spot.y)), "%d pétalas sem empilhamento" % (layer+1))
    check(not g.petals._deadlines.has(spot), "sétima remove contador")
    check(not g.petals._active(g.petals._center+Vector2i(9,0)), "fora de oito chunks")
    for kind in [0,1,2,3,5,6,7,8,9]:
        if kind == 9:
            g.world.set_block(at.x,112,at.z-3,Ids.WATER)
        var child = g.mobs.spawn_animal(kind,point,{"juvenile":true,"persistent":true,"growth":g.play_time+120})
        var height: float = child.body.height
        child._grow_up()
        check(child.body.height > height, "crescimento %d" % kind)
        var raw: int = Ids.CUT_FIRST + Ids.CUT_BY_KIND[kind]
        child.hurt(200,point)
        var roast: int = Craft.smelt_result(raw)
        check(g.drops.get_children().any(func(d): return d.item_id == raw) and roast == raw+8 and Items.food_value(roast)>Items.food_value(raw), "drop e forno %d" % kind)
    creature_items(at)
    await watch_and_wildlife(at)
    var world_id: String = g.world_id
    g.queue_free()
    await process_frame
    await process_frame
    root.get_node("SaveManager").delete_world(world_id)
    root.get_node("Sfx").stop_playback()
    await create_timer(0.25).timeout
    print("FRONTIER failures=",failures)
    quit(int(failures>0))
