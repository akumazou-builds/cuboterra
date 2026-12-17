extends "res://tools/check_brocaco.gd"
## A/B do save com input para chave, batalha, mochila cheia, Q, selo e atalho.
## Nasce na entrada real da Mina (não prova o trajeto desde a superfície).
## XDG novo em /tmp/p5-brocacocue-save.XXXXXX/{data,config}, sem saves reais.
const CueSaves = preload("res://scripts/core/save_manager.gd")
const Bag = preload("res://scripts/player/inventory.gd")
const Borer = preload("res://scripts/entities/brocaco.gd")
const FREE_SLOT := 1

var save_manager: Node
var moves_teleported := 0


func _assert(ok: bool, title: String) -> bool:
    verify(ok, title)
    return ok


func _keys(d: Dictionary) -> Array:
    var out := d.keys()
    out.sort()
    return out


func _saved() -> Dictionary:
    return save_manager.load_meta(id)


func _seal_count(meta: Dictionary) -> int:
    var inv := Bag.new()
    inv.deserialize(meta.get("player", {}).get("inventory", []))
    return inv.count_of(SEAL)


func _state(meta: Dictionary) -> Dictionary:
    return {"version": int(meta.get("version", 0)), "format": CueSaves.chunk_format(meta),
        "layout": int(meta.get("cave_layout", 0)), "mine": int(meta.get("brocaco_layout", 0)),
        "lake": int(meta.get("silent_lakes_layout", 0)), "trial": meta.has("cbt2_trial") or meta.has("chunk_format"),
        "meta_keys": _keys(meta), "player_keys": _keys(meta.get("player", {})),
        "keys": meta.get("brocaco_keys", {}), "wins": meta.get("brocaco", {}),
        "seals": _seal_count(meta), "wins_stat": int(meta.get("statistics", {}).get("Chefes derrotados", 0))}


func _terrain(layout: Dictionary) -> Dictionary:
    var cells: Array[Vector3i] = []
    for name: String in ["entry", "key", "arena", "treasure"]:
        var center: Vector3i = layout[name]
        for dz in range(-3, 4):
            for dx in range(-3, 4):
                for y in range(-1, 5):
                    cells.append(center + Vector3i(dx, y, dz))
    for name: String in ["gate", "seal", "shortcut"]:
        cells.append_array(layout[name])
    var bytes := PackedByteArray()
    for at: Vector3i in cells:
        var chunk = game.world.chunks.get(Vector2i(at.x >> 4, at.z >> 4))
        if chunk == null or chunk.state != 1:
            return {}
        # Ler bytes reais. A visão de colisão substitui barreiras virtuais por bedrock.
        bytes.append(chunk.blocks[(at.x & 15) + ((at.z & 15) << 4) + (at.y << 8)])
    var h := HashingContext.new()
    h.start(HashingContext.HASH_SHA256)
    h.update(bytes)
    return {"size": bytes.size(), "sha": h.finish().hex_encode()}


func _listen_player() -> void:
    game.player.teleported.connect(func(_at: Vector3) -> void: moves_teleported += 1)


func _all_open(layout: Dictionary) -> bool:
    return not game.world.mine_barriers.has(layout.gate[3]) and not game.world.mine_barriers.has(layout.seal[3]) \
        and not game.world.mine_barriers.has(layout.shortcut[3])


func _hud_has(message: String) -> bool:
    for child: Node in game.hud._msg_box.get_children():
        if child is Label and not child.is_queued_for_deletion() and message in child.text:
            return true
    return false


func _quest(layout: Dictionary, plan: Dictionary, before: Dictionary) -> void:
    var entry: Vector3i = layout.entry
    var key_room: int = plan.roles.find(Plan.KEY)
    var arena_room: int = plan.roles.find(Plan.ARENA)
    if not _assert(await visit_rooms(plan, entry, room_route(plan, 0, key_room, Plan.OPEN), 2.0),
            "alcança o pedestal da chave pelos corredores naturais"):
        return
    if not _assert(game.world.mine_barriers.has(layout.gate[3]) and _saved().get("brocaco_keys", {}).is_empty(),
            "portão real inicialmente fechado e nenhuma chave inserida"):
        return
    await click_at(Vector3(layout.key) + Vector3(0.5, 0.27, 0.5))
    if not _assert(_saved().get("brocaco_keys", {}) == {MINE_ID: true}
            and game.meta.get("brocaco_keys", {}) == {MINE_ID: true}
            and not game.world.mine_barriers.has(layout.gate[3]),
            "clique mirando recolhe e grava a única chave -2,2, abrindo o portão imediatamente"):
        return
    equip()
    game.inventory.slots[FREE_SLOT] = Stack.new(Ids.COBBLE, 1)
    game.inventory.changed.emit()
    if not _assert(not game.inventory.can_add(SEAL, 1), "kit de QA equipado, as 36 pilhas ocupam a mochila"):
        return
    if not _assert(await visit_rooms(plan, entry, room_route(plan, key_room, arena_room, Plan.GATE), 4.0),
            "atravessa o portão aberto e se aproxima da arena a pé"):
        return
    await ticks(6)
    if not _assert(is_instance_valid(game.mine_encounter.boss) and game.mobs.encounter_actor == game.mine_encounter.boss,
            "entrada real invoca Brocaço, sem outro ator no slot"):
        return
    if not _assert(await fight(), "carga e atordoamento culminam em vitória pelos controles"):
        return
    if not _assert(_all_open(layout) and _saved().get("brocaco", {}) == {MINE_ID: "pending"}
            and _seal_count(_saved()) == 0 and _terrain(layout) == before,
            "vitória regional grava prêmio pendente, abre selo e atalho sem editar os voxels-base"):
        return
    if not _assert(await walk_toward(feet(layout.arena)) and await walk_toward(feet(layout.treasure), 2.0),
            "anda da arena ao tesouro pelo selo aberto"):
        return
    var prize := Vector3(layout.treasure) + Vector3(0.5, 0.38, 0.5)
    await click_at(prize)
    if not _assert(status() == "pending" and game.inventory.count_of(SEAL) == 0 and _hud_has("Mochila cheia")
            and _saved().get("brocaco", {}) == {MINE_ID: "pending"},
            "mochila cheia notifica sem gastar o direito nem criar selo"):
        return
    if not _assert(await reopen(), "primeira reabertura do mesmo mundo, prêmio pendente"):
        return
    _listen_player()
    if not _assert(status() == "pending" and not game.inventory.can_add(SEAL, 1)
            and game.inventory.count_of(SEAL) == 0 and _all_open(layout),
            "reabertura conserva mochila cheia, chave e as três passagens abertas"):
        return
    await click_action("slot_2")
    var eye: Vector3 = game.player.eye_position()
    var look := eye - prize
    look.y = 0.0
    look_at_point(eye + look.normalized() * 5.0)
    await click_action("drop_item")
    var free_slots := 0
    for i in game.inventory.SIZE:
        free_slots += int(game.inventory.slots[i] == null)
    if not _assert(game.interaction.selected == FREE_SLOT and game.inventory.slots[FREE_SLOT] == null
            and free_slots == 1 and game.inventory.can_add(SEAL, 1),
            "tecla 2 e Q soltam a pedra unitária e abrem exatamente um espaço"):
        return
    await click_action("use")
    if not _assert(status() == "pending" and game.inventory.count_of(SEAL) == 0,
            "botão direito longe da mira não gasta o selo mesmo com espaço"):
        return
    await click_at(prize)
    if not _assert(status() == "claimed" and game.inventory.count_of(SEAL) == 1
            and _saved().get("brocaco", {}) == {MINE_ID: "claimed"} and _seal_count(_saved()) == 1,
            "mira correta recebe e grava exatamente um Selo do Sino Partido 389"):
        return
    await click_at(prize)
    if not _assert(game.inventory.count_of(SEAL) == 1 and await reopen(),
            "clique repetido não duplica, e o mundo reabre depois da coleta"):
        return
    _listen_player()
    await click_at(prize)
    if not _assert(await walk_toward(feet(layout.treasure)) and await walk_toward(feet(entry))
            and await walk_toward(feet(layout.treasure)) and await walk_toward(feet(layout.arena)),
            "caminha pelo atalho nos dois sentidos e retorna à arena"):
        return
    await ticks(8)
    var end := _state(_saved())
    var soil := _terrain(layout)
    _assert(_all_open(layout) and not is_instance_valid(game.mine_encounter.boss)
        and game.inventory.count_of(SEAL) == 1 and end.seals == 1 and end.wins_stat == 1
        and end.wins == {MINE_ID: "claimed"} and end.keys == {MINE_ID: true}
        and end.version == 3 and end.format == 1 and end.layout == 2 and end.mine == 1 and end.lake == 1
        and not end.trial and soil == before and moves_teleported == 0 and not game.player.flying,
        "sem teleporte/quebra de bloco, duas reaberturas mantêm selo único, terreno, progresso e CBT1")
    end["terrain"] = soil
    end["charge"] = {"windup": Borer.WINDUP_TIME, "charge": Borer.CHARGE_TIME, "recover": Borer.RECOVER_TIME,
        "stun": Borer.STUN_TIME, "damage": Borer.CHARGE_DAMAGE, "drill_reach": Borer.DRILL_REACH,
        "speed": Borer.CHARGE_SPEED, "body_half_width": Borer.BODY_RADIUS}
    print("BROCACO_CUE_SAVE ", JSON.stringify(end, "", true))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/p5-brocacocue-save.") or not data.ends_with("/data") \
            or config != data.trim_suffix("/data") + "/config" or not user.begins_with(data + "/"):
        printerr("Use o perfil XDG descartável indicado na fixture.")
        quit(1)
        return
    save_manager = root.get_node("SaveManager")
    id = save_manager.create_world("QA visor do Brocaço", SEED, Ids.MODE_SURVIVAL, 0, 4)
    var layout := Mine.encounter_layout(SEED, REGION)
    var plan := Plan.generate(SEED, REGION)
    var meta := _saved()
    var spawn := feet(layout.entry)
    meta["player"] = {"pos": [spawn.x, spawn.y, spawn.z], "flying": false}
    if not _assert(not id.is_empty() and save_manager.save_meta(id, meta) and await open_world(),
            "mundo descartável Sob./Pacífico abriu na entrada da Mina"):
        await finish()
        return
    _listen_player()
    var terrain := _terrain(layout)
    for _frame in 120:
        if not terrain.is_empty():
            break
        await physics_frame
        terrain = _terrain(layout)
    if _assert(not terrain.is_empty(), "fotografa bytes-base das quatro salas e das três barreiras virtuais"):
        await _quest(layout, plan, terrain)
    await finish()
