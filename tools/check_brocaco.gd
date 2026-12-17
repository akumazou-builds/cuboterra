extends SceneTree
## Integration fixture: real scene, production rays/physics/input and world persistence.
## Teleport places the player near the fixture; does not prove route traversal.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Plan = preload("res://scripts/voxel/dungeon_plan.gd")
const SEED := 1557406479
const REGION := Vector2i(-2, 2)
const SEAL := 389
const MINE_ID := "-2,2"
var failures := 0
var game
var id: String

func _initialize() -> void:
    run.call_deferred()

func verify(value: bool, title: String) -> void:
    print("PASS " if value else "FAIL ", title)
    failures += int(not value)

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func ready_world() -> bool:
    game = current_scene
    for i in 3600:
        if game.started:
            return true
        await physics_frame
    verify(false, "world start deadline")
    return false

func open_world() -> bool:
    if not root.get_node("Game").start_world(id):
        verify(false, "start saved world")
        return false
    await scene_changed
    return await ready_world()

func reopen() -> bool:
    game._leave_to_menu()
    await scene_changed
    return await open_world()

func look_at_point(target: Vector3) -> void:
    var p = game.player
    var v: Vector3 = target - p.head.global_position
    p.rotation.y = atan2(-v.x, -v.z)
    p.head.rotation.x = atan2(v.y, Vector2(v.x,v.z).length())



func walk_toward(p: Vector3, distance: float = 0.38) -> bool:
    var at: Vector3 = game.player.global_position
    var flat := Vector3(p.x,at.y,p.z)
    look_at_point(flat)
    game.player.head.rotation.x = 0.0
    Input.action_press("move_forward")
    for i in 480:
        await physics_frame
        at = game.player.global_position
        if Vector2(at.x - p.x, at.z - p.z).length() <= distance:
            Input.action_release("move_forward")
            await ticks(3)
            return true
    Input.action_release("move_forward")
    print("ROUTE stuck at ",game.player.global_position," expected ",p)
    return false

func room_route(plan: Dictionary, start: int, goal: int, max_kind: int) -> Array:
    var queue := [[start]]
    var seen := {start:true}
    while not queue.is_empty():
        var path: Array = queue.pop_front()
        var a: int = path.back()
        if a == goal:
            return path
        for edge: Vector3i in plan.links:
            if edge.z > max_kind or a not in [edge.x,edge.y]:
                continue
            var b: int = edge.y if a == edge.x else edge.x
            if seen.has(b):
                continue
            seen[b] = true
            queue.append(path + [b])
    return []

func visit_rooms(plan: Dictionary, entry: Vector3i, route: Array, final_distance := 0.38) -> bool:
    for i in range(1,route.size()):
        var offset: Vector2i = plan.cells[route[i]] * Mine.PITCH
        if not await walk_toward(feet(entry + Vector3i(offset.x,0,offset.y)), final_distance if i + 1 == route.size() else 0.38):
            return false
    return route.size() > 0

func stand(p: Vector3) -> void:
    game.player.teleport(p)
    await ticks(6)

func feet(cell: Vector3i) -> Vector3:
    return Vector3(cell) + Vector3(0.5,0.02,0.5)

func click_at(target: Vector3) -> void:
    look_at_point(target)
    await click_action("use")

func approach_and_click(cell: Vector3i) -> void:
    var target: Vector3 = Vector3(cell) + Vector3.ONE * 0.5
    await stand(feet(cell + Vector3i(0,0,2)))
    await click_at(target)

func click_action(a: String) -> void:
    var action := InputEventAction.new()
    action.action = a
    action.pressed = true
    Input.parse_input_event(action)
    await ticks(2)
    action.pressed = false
    Input.parse_input_event(action)
    await ticks(2)

func fill_bag() -> void:
    game.inventory.slots[0] = Stack.new(Ids.SWORD_IRON,1)
    for i in range(1,game.inventory.SIZE):
        game.inventory.slots[i] = Stack.new(Ids.COBBLE,64)
    game.inventory.changed.emit()


func equip() -> void:
    fill_bag()
    for i in Ids.ARMOR_PIECES:
        game.inventory.slots[game.inventory.ARMOR_START + i] = Stack.new(Ids.ARMOR_FIRST + Ids.ARMOR_PIECES + i, 1)
    game.inventory.changed.emit()

func status() -> String:
    return str(game.meta.get("brocaco", {}).get(MINE_ID, ""))

func fight(only_hit := false) -> bool:
    var seen := {}
    var last_hp := -1.0
    var last_attack := -1000
    var dodge_until := -1
    var previous := ""
    var side := "move_right"
    var center := feet(Mine.encounter_layout(SEED,REGION).arena)
    for i in 2400:
        var boss = game.mine_encounter.boss
        if status() == "pending":
            break
        if not is_instance_valid(boss) or game.stats.dead:
            print("COMBAT stopped dead=",game.stats.dead," boss=",is_instance_valid(boss))
            break
        if only_hit and boss.hp < boss.MAX_HP:
            Input.action_release("move_right")
            Input.action_release("move_left")
            Input.action_release("move_forward")
            return true
        var bp: Vector3 = boss.global_position
        var pp: Vector3 = game.player.global_position
        var distance := Vector2(bp.x - pp.x, bp.z - pp.z).length()
        var phase := String(boss.phase)
        if not seen.has(phase):
            print("COMBAT phase=",phase," boss_health=",boss.hp," player_health=",game.stats.health)
        seen[phase] = true
        look_at_point(bp + Vector3.UP)
        if phase == "windup" and previous != phase:
            dodge_until = i + 32
            var right: Vector3 = game.player.global_transform.basis.x
            side = "move_right" if (center - pp).dot(right) > 0.0 else "move_left"
        previous = phase
        if phase == "windup" and i < dodge_until:
            Input.action_press(side)
        else:
            Input.action_release("move_left")
            Input.action_release("move_right")
        if phase == "stunned" and distance >= 2.2 and i >= dodge_until:
            Input.action_press("move_forward")
        else:
            Input.action_release("move_forward")
        if distance < 3.1 and i - last_attack >= 64:
            last_attack = i
            await click_action("attack")
        if not is_equal_approx(boss.hp,last_hp):
            print("COMBAT boss_health=",boss.hp," player_health=",game.stats.health)
            last_hp = boss.hp
        await physics_frame
    Input.action_release("move_right")
    Input.action_release("move_left")
    Input.action_release("move_forward")
    if only_hit:
        return false
    verify(seen.has("windup") and seen.has("charge"), "boss windup and charge observed")
    verify(seen.has("stunned"), "boss stun observed")
    return status() == "pending"

func stream_mine_away_and_back(layout: Dictionary, before_victory: bool, return_pos: Vector3) -> void:
    var encounter = game.mine_encounter
    var center: Vector3i = layout.arena
    var arena_chunk := Vector2i(center.x >> 4, center.z >> 4)
    var boss_id: int = encounter.boss.get_instance_id() if is_instance_valid(encounter.boss) else 0
    # Jump the player focus far beyond unload radius; the production streamer, not the
    # test, evicts chunks and activates them on return. No display/render assumption.
    var previous_frozen: bool = game.player.frozen
    game.player.frozen = true
    game.player.teleport(Vector3(1024.5, 124.0, 1024.5))
    for i in 300:
        if not game.world.chunks.has(arena_chunk) and not encounter.active_chunks.has(REGION):
            break
        await physics_frame
    var expected := "live boss" if before_victory else "after victory"
    verify(not game.world.chunks.has(arena_chunk) and not encounter.active_chunks.has(REGION), expected + ": arena chunk and simulation actually unloaded")
    verify(not encounter.layouts.has(REGION) and not encounter.layout_chunks.has(REGION) and not encounter.views.has(REGION), expected + ": mine removed from layout/view caches")
    var stale_barriers := false
    for name: String in ["gate", "seal", "shortcut"]:
        for cell: Vector3i in layout[name]:
            stale_barriers = stale_barriers or game.world.mine_barriers.has(cell)
    verify(not stale_barriers and not encounter.barriers.has(REGION), expected + ": no stale gate collisions after unload")
    verify(not is_instance_valid(encounter.boss) and not is_instance_valid(game.mobs.encounter_actor), expected + ": no encounter actor after unload")

    game.player.teleport(return_pos)
    for i in 1800:
        if game.world.is_simulation_active(center.x, center.z) and encounter.layouts.has(REGION) and (
            not before_victory or (game.world.mine_barriers.has(layout.seal[3]) and game.world.mine_barriers.has(layout.shortcut[3]) and is_instance_valid(encounter.boss))
        ):
            break
        await physics_frame
    game.player.frozen = previous_frozen
    verify(game.world.is_simulation_active(center.x, center.z) and encounter.layouts.has(REGION) and encounter.layout_chunks.has(REGION), expected + ": arena simulates and rebuilds layout cache on return")
    verify(not game.world.mine_barriers.has(layout.gate[3]), expected + ": key gate remains open on return")
    if before_victory:
        var boss = encounter.boss
        verify(is_instance_valid(boss) and boss.get_instance_id() != boss_id and is_equal_approx(boss.hp, boss.MAX_HP), "retreat resets an unbeaten fight with a fresh full-health actor")
        verify(game.world.mine_barriers.has(layout.seal[3]) and game.world.mine_barriers.has(layout.shortcut[3]), "before victory, returning restores the two closed barriers")
    else:
        await ticks(12)
        verify(not is_instance_valid(encounter.boss) and not is_instance_valid(game.mobs.encounter_actor), "victorious return after real unload does not respawn boss")
        verify(not game.world.mine_barriers.has(layout.seal[3]) and not game.world.mine_barriers.has(layout.shortcut[3]), "after victory, returning keeps both barriers open")
        verify(status() == "claimed" and game.inventory.count_of(SEAL) == 1, "after streaming return the claimed reward is still unique")

func finish() -> void:
    if current_scene != null:
        current_scene.queue_free()
    await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    quit(int(failures != 0))

func run() -> void:
    if OS.get_environment("XDG_DATA_HOME").is_empty():
        verify(false, "requires isolated XDG_DATA_HOME")
        quit(1)
        return
    var save = root.get_node("SaveManager")
    id = save.create_world("Brocaço QA", SEED, 0, 2, 8)
    var layout := Mine.encounter_layout(SEED,REGION)
    var plan := Plan.generate(SEED,REGION)
    var entry: Vector3i = layout.entry
    var meta: Dictionary = save.load_meta(id)
    var initial := feet(entry)
    meta["player"] = {"pos":[initial.x,initial.y,initial.z]}
    save.save_meta(id,meta)
    if not await open_world():
        await finish()
        return
    verify(int(game.meta.get("cave_layout",0)) in [1,2], "cave generation enabled on new world")

    print("ROUTE at ",game.player.global_position," layout=",layout)
    var key_room: int = plan.roles.find(Plan.KEY)
    var arena_room: int = plan.roles.find(Plan.ARENA)
    var path := room_route(plan,0,key_room,Plan.OPEN)
    verify(await visit_rooms(plan,entry,path,2.0), "walk to key gallery using actual terrain and movement")
    var key_cell: Vector3i = layout.key - Vector3i.UP
    verify(game.mine_encounter.marks.has(key_cell), "key pedestal registered in active chunk")
    var key_model: Vector3 = Vector3(layout.key) + Vector3(0.5,0.27,0.5)
    var block_at := Vector3i(Vector3(game.player.eye_position()).lerp(key_model, 0.45).floor())
    var previous_block: int = game.world.get_block(block_at.x, block_at.y, block_at.z)
    game.world.set_block(block_at.x, block_at.y, block_at.z, Ids.STONE)
    await click_at(key_model)
    verify(not game.meta.get("brocaco_keys", {}).get(MINE_ID, false), "wall occludes click on key artifact")
    game.world.set_block(block_at.x, block_at.y, block_at.z, previous_block)
    await click_at(key_model)
    verify(game.meta.get("brocaco_keys", {}).get(MINE_ID, false), "key taken by aimed use on the artifact above the floor")
    if not game.meta.get("brocaco_keys", {}).get(MINE_ID, false):
        await finish()
        return
    verify(not game.world.mine_barriers.has(layout.gate[3]), "key opens arena gate")
    equip()
    path = room_route(plan,key_room,arena_room,Plan.GATE)
    verify(await visit_rooms(plan,entry,path,4.0), "walk to arena through the opened gate")
    await ticks(6)
    verify(is_instance_valid(game.mine_encounter.boss), "boss activated by room entry")
    var arena_approach: Vector3 = game.player.global_position
    verify(await fight(true), "first attack injures the living boss through regular input")
    await stream_mine_away_and_back(layout, true, arena_approach)
    verify(await fight(), "win via regular attack input, reward pending")
    if status() != "pending":
        await finish()
        return
    verify(not game.world.mine_barriers.has(layout.seal[3]) and not game.world.mine_barriers.has(layout.shortcut[3]), "victory opens seal and shortcut")
    var treasure_cell: Vector3i = layout.treasure - Vector3i.UP
    verify(await walk_toward(feet(layout.arena)), "reach center of defeated arena")
    verify(await walk_toward(feet(layout.treasure),2.0), "walk through opened seal to treasure")
    var treasure_point := Vector3(treasure_cell) + Vector3(0.5,1.38,0.5)
    await click_at(treasure_point)
    verify(game.inventory.count_of(SEAL) == 0 and status() == "pending", "full bag keeps reward pending")
    if not await reopen():
        await finish()
        return
    verify(game.inventory.count_of(SEAL) == 0 and status() == "pending", "unclaimed reward persists across reopen")
    game.inventory.slots[game.inventory.SIZE - 1] = null
    game.inventory.changed.emit()
    await click_at(treasure_point)
    verify(game.inventory.count_of(SEAL) == 1 and status() == "claimed", "freed slot receives one seal")
    await click_at(treasure_point)
    verify(game.inventory.count_of(SEAL) == 1, "repeat use doesn't duplicate")
    if not await reopen():
        await finish()
        return
    await click_at(treasure_point)
    verify(game.inventory.count_of(SEAL) == 1 and status() == "claimed", "claimed reward survives reopen without duplication")
    verify(await walk_toward(feet(layout.treasure)), "move onto treasure pedestal center")
    verify(await walk_toward(feet(layout.entry)), "return to entrance through open shortcut")
    verify(await walk_toward(feet(layout.treasure)), "walk back through opened shortcut")
    verify(await walk_toward(feet(layout.arena)), "walk back into arena")
    await ticks(12)
    verify(not is_instance_valid(game.mine_encounter.boss), "defeated boss doesn't respawn on arena reentry")
    await stream_mine_away_and_back(layout, false, game.player.global_position)
    await finish()
