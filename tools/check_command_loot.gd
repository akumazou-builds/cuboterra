extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Loot = preload("res://scripts/systems/command_loot.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
var failures := 0
var changes := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _submit(game: Node, text: String) -> String:
    game.chat.open(text)
    game.chat.input.text_submitted.emit(game.chat.input.text)
    var result: String = game.chat._entries.back()
    print("CHAT ", result)
    return result


func _packed(slots: Array) -> Array:
    return slots.map(func(stack): return Inventory.pack_slot(stack))


func _native_reference(rng: RandomNumberGenerator, goods: Array, chest: bool) -> Array:
    var arr: Array = []
    arr.resize(27)
    for i in range(goods.size()):
        arr[i * 9 + rng.randi_range(0,8)] = Stack.new(goods[i], rng.randi_range(1,3))
    if chest:
        arr[rng.randi_range(18,26)] = Stack.new(Ids.TORCH, rng.randi_range(2,5))
    return arr


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var id: String = saves.create_world("QA loot", 1557406479, Ids.MODE_SURVIVAL, 0, 3)
    if id.is_empty() or not root.get_node("Game").start_world(id):
        quit(2)
        return
    var end := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < end and (not is_instance_valid(current_scene) or current_scene.get("started") != true):
        await process_frame
    if not is_instance_valid(current_scene) or current_scene.get("started") != true:
        quit(2)
        return
    var game := current_scene
    var inv: Inventory = game.inventory
    inv.changed.connect(func(): changes += 1)

    var before_gen := RandomNumberGenerator.new()
    var after_gen := RandomNumberGenerator.new()
    var identical := true
    for block in [Ids.CHEST, Ids.BARREL]:
        for pos in [Vector3i(1,65,11), Vector3i(-3,55,-20), Vector3i(150,65,-65)]:
            for goods in [[Ids.COAL, Ids.IRON_INGOT], [Ids.APPLE, Ids.THREAD], [Ids.TORCH, Ids.COAL]]:
                var seed_value := hash([game.world.seed_value, pos, block])
                before_gen.seed = seed_value
                after_gen.seed = seed_value
                identical = identical and _packed(_native_reference(before_gen, goods, block == Ids.CHEST)) == _packed(Loot.village_slots(after_gen, goods, block == Ids.CHEST))
                identical = identical and before_gen.state == after_gen.state
    _check(identical, "18 casos de armazenamento retêm RNG, IDs, contagens e células do código original")

    for i in range(Inventory.SIZE):
        inv.slots[i] = Stack.new(Ids.STONE, 64)
    inv.slots[0] = Stack.new(Ids.APPLE, 60)
    inv.slots[1] = null
    inv.slots[Inventory.OFF_HAND] = Stack.new(Ids.THREAD, 4)
    var before := _packed(inv.slots)
    var chest_count: int = game.chests.size()
    var unsuccessful := _submit(game, Loot.USAGE)
    _check(unsuccessful == TranslationServer.translate("Sem espaço para todo o saque; nada foi entregue.")
        and _packed(inv.slots) == before and changes == 0, "capacidade parcial não altera nenhuma pilha nem emite sinal")
    _submit(game, "/loot give @a loot cuboterra:village_chest")
    _submit(game, "/loot give @s loot minecraft:chests/village/village_weaponsmith")
    _submit(game, "/loot give @s loot cuboterra:quest_seal")
    _check(_packed(inv.slots) == before and changes == 0, "seletores alheios, tabelas externas e selos não entregam saque")
    inv.slots[2] = null
    var accepted := _submit(game, Loot.USAGE)
    var apples := inv.count_of(Ids.APPLE) - 60
    var thread := inv.count_of(Ids.THREAD)
    var torches := inv.count_of(Ids.TORCH)
    _check(apples >= 1 and apples <= 3 and thread >= 1 and thread <= 3 and torches >= 2 and torches <= 5
        and accepted == TranslationServer.translate("Você recebeu %d itens da tabela de saque da vila.") % (apples + thread + torches),
        "linha real de chat recebe a tabela nativa e confirma a contagem")
    _check(changes == 1 and inv.slots[Inventory.OFF_HAND].count == 4 and game.chests.size() == chest_count,
        "uma única atualização, sem alterar mão secundária nem baús físicos")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.25).timeout
    quit(int(failures > 0))
