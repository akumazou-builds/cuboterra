extends SceneTree
## Native input, physics, equipment, pickup and storage in one disposable
## world. Only the initial floor/starting inventories are QA fixtures.

const Ids = preload("res://scripts/core/ids.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Craft = preload("res://scripts/systems/crafting_system.gd")
const DROP := Vector3(35.5, 106.0, 16.5)
const BOOTS := Ids.ARMOR_FIRST + Ids.ARMOR_PIECES + 3
const CHEST := Vector3i(38, 96, 19)

var checks := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _open_world(id: String) -> Node:
    if not root.get_node("Game").start_world(id):
        return null
    var deadline := Time.get_ticks_msec() + 35000
    while Time.get_ticks_msec() < deadline:
        if (is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn"
                and current_scene.get("started") and current_scene.get("world_id") == id):
            return current_scene
        await process_frame
    return null


func _key(code: Key, codepoint := 0) -> void:
    var press := InputEventKey.new()
    press.keycode = code
    press.physical_keycode = code
    press.unicode = codepoint
    press.pressed = true
    Input.parse_input_event(press)
    await process_frame
    var released := press.duplicate() as InputEventKey
    released.pressed = false
    Input.parse_input_event(released)
    await process_frame


func _submit(game: Node, text: String) -> bool:
    await _key(KEY_SLASH, 47)
    if not game.chat.visible or not game.chat.input.has_focus():
        return false
    game.chat.input.text = text
    await _key(KEY_ENTER)
    return not game.chat.visible


func _fall(game: Node, boots, height := DROP.y) -> Dictionary:
    var player = game.player
    game.stats.reset()
    game.stats.hunger = 10.0
    game.inventory.slots[game.inventory.EQUIPPED_SIZE - 1] = boots
    var trace := {"dist": -1.0, "hits": 0, "damage": 0.0}
    var land := func(distance: float): trace.dist = distance
    var hurt := func():
        trace.hits += 1
        trace.damage = 20.0 - game.stats.health
    player.landed.connect(land)
    player.hurt.connect(hurt)
    player.teleport(Vector3(DROP.x, height, DROP.z))
    var steps := 0
    for i in 150:
        await physics_frame
        steps += 1
        if trace.dist > 0.0 and player.body.on_floor:
            break
    player.landed.disconnect(land)
    player.hurt.disconnect(hurt)
    trace.landed = player.body.on_floor and steps < 150 and trace.dist > 0.0
    print("FEATHER FALL dist=", trace.dist, " damage=", trace.damage, " frames=", steps,
        " rank=", boots.feather_falling if boots != null else -1)
    return trace


func _generic(game: Node, pair: Stack) -> Vector2:
    game.stats.reset()
    var boots: Stack = pair.clone()
    game.inventory.slots[game.inventory.EQUIPPED_SIZE - 1] = boots
    var before: int = boots.durability
    game.player.take_damage(8.0)
    return Vector2(20.0 - game.stats.health, float(before - boots.durability))


func _find_boot_drop(game: Node) -> Node3D:
    for child in game.drops.get_children():
        if child.get("item_id") == BOOTS and not child.is_queued_for_deletion():
            return child
    return null


func _pick_native(game: Node, drop: Node3D, rank: int) -> int:
    if not is_instance_valid(drop):
        return -1
    # Let the real thrown stack age on the platform. Reposition the QA
    # player nearby, then let the ordinary attraction and pickup run.
    for i in 90:
        if not is_instance_valid(drop) or drop.age >= .8:
            break
        await physics_frame
    if is_instance_valid(drop):
        var p := drop.global_position
        game.player.teleport(Vector3(p.x, 96.02, p.z))
    for i in 150:
        for slot in range(game.inventory.SIZE):
            var item = game.inventory.get_stack(slot)
            if item != null and item.id == BOOTS and item.feather_falling == rank:
                return slot
        await physics_frame
    return -1


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var id: String = saves.create_world("Feather falling QA", 121126, Ids.MODE_SURVIVAL, 0, 3)
    var meta: Dictionary = saves.load_meta(id)
    meta["player"] = {"pos": [DROP.x, DROP.y, DROP.z], "flying": false}
    saves.save_meta(id, meta)
    var game := await _open_world(id)
    if game == null:
        quit(2)
        return
    for x in range(29, 42):
        for z in range(10, 23):
            game.world.set_block(x, 95, z, Ids.STONE)
    var inv = game.inventory
    inv.clear()
    game.interaction.set_active_hand(0)
    var hand: int = game.interaction.active_slot()
    var boot_slot: int = inv.EQUIPPED_SIZE - 1
    var plain := Stack.new(BOOTS, 1, 40, 2)
    var selected := Stack.new(BOOTS, 1, 40, 2)
    var wrong := Stack.new(BOOTS - 3, 1, 40)
    var broken := Stack.new(BOOTS, 1, 0)
    inv.slots[hand] = wrong
    _check(game.chat._command("enchant @s feather_falling 4").contains("usable boots") and wrong.feather_falling == 0,
        "Feather Falling rejects a helmet")
    inv.slots[hand] = broken
    _check(game.chat._command("enchant @s feather_falling 4").contains("usable boots") and broken.feather_falling == 0,
        "Feather Falling rejects broken boots")
    inv.slots[hand] = selected
    _check(game.chat._command("enchant @s feather_falling 5").contains("between 1 and 4")
        and game.chat._command("enchant @a feather_falling 4").contains("Only @s") and selected.feather_falling == 0,
        "invalid level and selector preserve the unmodified stack")
    _check(await _submit(game, "/enchant @s minecraft:feather_falling 1")
        and game.chat._entries.back().begins_with("Applied Feather Falling I")
        and selected.feather_falling == 1 and selected.durability == 40 and selected.protection == 2,
        "slash/Enter applies rank I on held boots without repairing or changing Protection")
    var rank_one: Stack = selected.clone()
    _check(await _submit(game, "/enchant @s feather_falling 4") and selected.feather_falling == 4
        and game.chat._command("enchant @s feather_falling 3").contains("same or a higher"),
        "rank IV upgrades, but a lower command cannot downgrade")
    await _key(KEY_E)
    var tooltip := ""
    for view in game.inv_ui._views:
        if view.index == hand:
            tooltip = view.tooltip_text
            break
    _check(game.inv_ui.visible and tooltip.contains("Feather Falling IV") and tooltip.contains("Protection II"),
        "visible inventory slot shows both enchants in its tooltip")
    game.inv_ui.close()
    _check(game.chat._command("item replace entity @s inventory.4 from entity @s weapon.mainhand").contains("inventory.4")
        and inv.slots[inv.HOTBAR + 4] != selected and inv.pack_slot(inv.slots[inv.HOTBAR + 4]) == inv.pack_slot(selected),
        "native /item copies the field into an independent stack")
    inv.slots[inv.HOTBAR + 4] = null
    inv.slots[inv.OFF_HAND] = Stack.new(BOOTS, 1, 40)
    game.interaction.set_active_hand(1)
    _check(game.chat._command("enchant @s feather_falling 2").begins_with("Applied Feather Falling II")
        and inv.slots[inv.OFF_HAND].feather_falling == 2 and selected.feather_falling == 4,
        "uses the active offhand only")
    game.interaction.set_active_hand(0)
    inv.slots[inv.OFF_HAND] = null
    inv.slots[hand] = null
    var named := await _fall(game, plain)
    var first := await _fall(game, rank_one)
    var full := await _fall(game, selected)
    _check(named.landed and first.landed and full.landed and named.hits == 1 and first.hits == 1 and full.hits == 1
        and is_equal_approx(named.dist, first.dist) and is_equal_approx(first.dist, full.dist)
        and is_equal_approx(named.damage, 7.0) and is_equal_approx(first.damage, 6.16) and is_equal_approx(full.damage, 3.64),
        "same physical fall: ordinary 7.00, rank I 6.16, rank IV 3.64")
    _check(plain.durability == 40 and rank_one.durability == 40 and selected.durability == 40,
        "native fall path does not start wearing armor")
    var short := await _fall(game, selected, 98.0)
    _check(short.landed and short.damage == 0.0 and short.hits == 0 and short.dist < 3.0,
        "preexisting safe-fall threshold is unchanged")
    inv.slots[hand] = selected
    var not_worn := await _fall(game, null)
    _check(not_worn.landed and is_equal_approx(not_worn.damage, named.damage),
        "holding the boots without wearing them gives no fall reduction")
    var old_hit := _generic(game, plain)
    var enchanted_hit := _generic(game, selected)
    _check(old_hit.x > 0.0 and is_equal_approx(old_hit.x, enchanted_hit.x) and old_hit.y == 2.0 and enchanted_hit.y == 2.0,
        "actual generic damage and armor wear are identical on the same base boots")
    inv.slots[boot_slot] = null

    var wire: Array = inv.pack_slot(selected)
    var legacy: Array = [BOOTS, 1, 31, 2]
    _check(wire == [BOOTS, 1, 40, 2, "", 0, 4] and inv.pack_slot(inv.unpack_slot(legacy)) == legacy
        and inv.unpack_slot([BOOTS, 1, 40, 2, "", 0, 4.0]).feather_falling == 4,
        "legacy stack shape stays exact, optional field rereads JSON integer float")
    _check(inv.unpack_slot([BOOTS - 3, 1, 40, 2, "", 0, 4]).feather_falling == 0
        and inv.unpack_slot([BOOTS, 1, 40, 2, "", 0, 1.5]).feather_falling == 0
        and inv.unpack_slot([BOOTS, 1, 40, 2, "", 0, 99]).feather_falling == 0,
        "malformed ranks and non-boots cannot carry Feather Falling")
    var guard: Array = [selected.clone(), null, Stack.new(Ids.ENCHANT_PROTECTION_BOOK), null]
    var defended = Craft.take_grid(guard, 2, null)
    var repairs: Array = [selected.clone(), null, Stack.new(Ids.ENCHANT_RENEWAL_BOOK), null]
    var renewed = Craft.take_grid(repairs, 2, null)
    _check(defended != null and defended.protection == 3 and defended.feather_falling == 4
        and renewed != null and renewed.feather_falling == 4 and renewed.protection == 2 and renewed.durability > 40,
        "real protection and renewal recipes preserve the separate Feather Falling field")
    var tulameenite := Stack.new(Ids.TULAMEENITE_ARMOR_FIRST + 3, 1, 40, 2, "", 0, 4)
    var cell: Array = [tulameenite, Stack.new(Ids.COAL), Stack.new(Ids.PHILOSOPHER_STONE), null, null, null, null, null, null]
    var transmuted = Craft.take_grid(cell, 3, null)
    _check(transmuted != null and transmuted.id == Ids.TULAMEENITE_TRANSMUTED_FIRST + 3
        and transmuted.feather_falling == 4 and transmuted.protection == 2 and cell[2] != null,
        "boot transmutation preserves both stats without consuming the catalyst")

    game.player.rotation.y = 0.0
    game.player.head.rotation.x = 0.0
    await _key(KEY_Q)
    var drop := _find_boot_drop(game)
    _check(is_instance_valid(drop) and inv.slots[hand] == null and drop.feather_falling == 4 and drop.protection == 2,
        "real Q drop moves the optional field out of the hand and into the physical item")
    var recovered := await _pick_native(game, drop, 4)
    _check(recovered >= 0 and inv.slots[recovered].durability == 40 and inv.slots[recovered].protection == 2,
        "attraction and native pickup without direct _collect restore exact boots")
    if recovered < 0:
        quit(1)
        return
    game.world.set_block(CHEST.x, CHEST.y, CHEST.z, Ids.CHEST)
    game.inv_ui.open(game.inv_ui.MODE_CHEST, CHEST)
    var chest: Array = game.get_chest_slots(CHEST)
    game.inv_ui._click(inv.slots, recovered, MOUSE_BUTTON_LEFT)
    game.inv_ui._click(chest, 0, MOUSE_BUTTON_RIGHT)
    _check(inv.slots[recovered] == null and chest[0] != null and inv.pack_slot(chest[0]) == wire,
        "inventory and chest right-click copy preserve the exact enchanted stack")
    game.inv_ui.close()
    inv.slots[boot_slot] = rank_one
    var horse = game.mobs.spawn_animal(game.mobs.Animal.Kind.HORSE, Vector3(40.5, 96.02, 17.5),
        {"saddle": true, "cargo": [wire]})
    _check(is_instance_valid(horse) and horse.cargo[0] != null and inv.pack_slot(horse.cargo[0]) == wire,
        "native saddle cargo loads the same optional field")
    _check(game.save_game(), "save publishes equipped, stored and saddle cargo boots through native persistence")
    root.get_node("Game").return_to_menu()
    await scene_changed
    game = await _open_world(id)
    if game == null:
        quit(2)
        return
    inv = game.inventory
    chest = game.get_chest_slots(CHEST)
    _check(inv.slots[boot_slot] != null and inv.slots[boot_slot].feather_falling == 1 and chest[0] != null
        and inv.pack_slot(chest[0]) == wire,
        "reopening same world restores equipped rank I and exact rank IV chest record")
    var saw_cargo := false
    for tick in 180:
        for candidate in game.mobs.animals:
            if is_instance_valid(candidate) and candidate.saddle and not candidate.cargo.is_empty() \
                    and candidate.cargo[0] != null and inv.pack_slot(candidate.cargo[0]) == wire:
                saw_cargo = true
                break
        if saw_cargo:
            break
        await physics_frame
    _check(saw_cargo, "the reloaded, live saddled horse still has the full rank IV stack")
    game.world.set_block(CHEST.x, CHEST.y, CHEST.z, Ids.AIR)
    game.spill_chest(CHEST, Ids.CHEST)
    drop = _find_boot_drop(game)
    _check(is_instance_valid(drop) and drop.feather_falling == 4 and drop.durability == 40,
        "broken-chest spill retains level, protection and durability")
    recovered = await _pick_native(game, drop, 4)
    _check(recovered >= 0 and inv.pack_slot(inv.slots[recovered]) == wire, "collecting after the chest spill preserves the same serialized record")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.25).timeout
    print("FEATHER CHECKS ", checks - failures, "/", checks)
    quit(int(failures > 0))
