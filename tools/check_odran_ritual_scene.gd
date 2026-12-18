extends "res://tools/check_dona_brota_scene.gd"
## Teste de cena do pedestal, não dos chefes. Os registros de coleta e a
## mochila são pré-semeados em manifests de QA, sem fingir jogar seis duelos.
## Por padrão prova o caminho com 6; args --zero, --five e --legacy bloqueiam.
const RitualProgress = preload("res://scripts/core/odran_ritual_progress.gd")
const RitualBag = preload("res://scripts/player/inventory.gd")
const GARDEN_REGION := Vector2i(0, 1)
const GARDEN_THEME := &"garden"
const GARDEN_TITLE := "Jardim Petrificado"
const GARDEN_ROUTE: Array[Vector3i] = [
    Vector3i(30,19,202), Vector3i(31,18,202), Vector3i(32,18,202),
    Vector3i(33,17,202), Vector3i(34,17,202), Vector3i(35,17,202),
    Vector3i(36,16,202), Vector3i(37,16,202), Vector3i(38,16,202),
    Vector3i(39,15,202), Vector3i(40,15,202), Vector3i(41,15,202),
]
const SEALS: Array[int] = [Ids.BROCACO_SEAL, Ids.BROTA_SEAL, Ids.VITRAL_SEAL,
    Ids.BARAO_SEAL, Ids.FERRUM_SEAL, Ids.ARDELUME_SEAL]
const FLAGS: Array[String] = ["", "dona_brota_seal", "vitral_seal", "barao_seal", "ferrum_seal", "ardelume_seal"]
const WINS: Array[String] = ["", "dona_brota", "vitral", "barao", "ferrum", "ardelume"]
const BOSS_REGIONS: Array[String] = ["-2,2", "-2,3", "-4,3", "6,-1", "-2,4", "-1,4"]

var ritual: Node3D
var fixture_mode := "six"
var expected_mask := 63
var teleported_count := 0
var completed_ritual := false
var terrain_box := AABB()
var altered_cells: Array[Vector3i] = []
var opening_events: Array[Vector2i] = []


func on_gate_tp(_p: Vector3) -> void:
    teleported_count += 1


func on_gate_opening(region: Vector2i) -> void:
    opening_events.append(region)


func on_gate_block(pos: Vector3i, previous: int, next: int) -> void:
    if previous != next and terrain_box.has_point(Vector3(pos) + Vector3.ONE * 0.5):
        altered_cells.append(pos)


func select_mode() -> void:
    var args := OS.get_cmdline_user_args()
    if "--zero" in args:
        fixture_mode = "zero"
        expected_mask = 0
    elif "--five" in args:
        fixture_mode = "five"
        expected_mask = 31  # Ardelume venceu, mas a Brasa não foi coletada.
    elif "--legacy" in args:
        fixture_mode = "legacy"
        expected_mask = 55  # Sem Maré no formato pré-Lagos.


func write_trophy_fixture(meta: Dictionary) -> void:
    if fixture_mode == "legacy":
        meta.erase("silent_lakes_layout")
    # Até na fixture zero, simulamos vitória não coletada do Brocaço.
    meta["brocaco"] = {BOSS_REGIONS[0]: "claimed" if (expected_mask & 1) else "pending"}
    for i in range(1, SEALS.size()):
        if fixture_mode == "zero" or (fixture_mode == "legacy" and i == 3):
            continue
        meta[WINS[i]] = {BOSS_REGIONS[i]: true}
        if (expected_mask & (1 << i)) != 0:
            meta[FLAGS[i]] = true


func new_ritual_world() -> bool:
    var saves := root.get_node("SaveManager")
    world_id = saves.create_world("Odran acesso QA " + fixture_mode, SEED, Ids.MODE_SURVIVAL, 0, 4)
    if world_id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(world_id)
    var spawn := feet(GARDEN_ROUTE.front())
    var inventory := RitualBag.new()
    for i in SEALS.size():
        if fixture_mode != "legacy" or i != 3:
            # Zero/cinco têm as seis peças físicas: inventário sozinho
            # não pode fingir uma coleta oficial que não aconteceu.
            if inventory.add_item(SEALS[i], 1) != 0:
                return false
    if inventory.add_item(Ids.COBBLE, 17) != 0:
        return false
    meta["player"] = {"pos": [spawn.x, spawn.y, spawn.z], "flying": false, "inventory": inventory.serialize()}
    write_trophy_fixture(meta)
    return saves.save_meta(world_id, meta) and await open_scene()


func attach_ritual() -> void:
    ritual = game.get("odran_ritual")
    if is_instance_valid(ritual):
        ritual.ritual_opened.connect(on_gate_opening)
    game.player.teleported.connect(on_gate_tp)
    game.world.block_changed.connect(on_gate_block)


func walk_garden(reverse := false) -> bool:
    var size := GARDEN_ROUTE.size()
    for s in range(1, size):
        var i := size - 1 - s if reverse else s
        var cell := GARDEN_ROUTE[i]
        if not await visit(feet(cell), 0.25, 210):
            print("ODRAN trajeto travado passo ", i, " alvo=", cell, " pés=", game.player.global_position)
            return false
        if absf(game.player.global_position.y - float(cell.y)) > 1.21:
            print("ODRAN piso inesperado alvo=", cell, " pés=", game.player.global_position)
            return false
    await ticks(13)
    var p: Vector3 = game.player.global_position
    return p.distance_to(feet(GARDEN_ROUTE.front() if reverse else GARDEN_ROUTE.back())) < 0.49 \
        and game.player.body.on_floor and not game.player.in_water and not game.player.flying and not game.stats.dead


func marker_node() -> Node3D:
    if not is_instance_valid(ritual):
        return null
    var node = ritual.get("pedestal")
    return node if is_instance_valid(node) and not node.is_queued_for_deletion() else null


func garden_reached() -> bool:
    return game.root_grotto.theme == GARDEN_THEME and game.root_grotto.region == GARDEN_REGION \
        and game.root_grotto.local_name() == GARDEN_TITLE and not game.root_grotto.views.is_empty()


func wait_garden_state(want_marker: bool) -> bool:
    for i in 340:
        if garden_reached() and (not want_marker or marker_node() != null):
            return true
        await physics_frame
    print("ODRAN sem estado esperado, want_marker=", want_marker, " tema=", game.root_grotto.theme,
        " região=", game.root_grotto.region, " pos=", game.player.global_position)
    return false


func no_actors() -> bool:
    if is_instance_valid(game.mobs.encounter_actor):
        return false
    # Mundos pré-Lagos nem instanciam o sistema do Barão.
    for key in ["mine_encounter", "dona_brota_encounter", "vitral_encounter", "barao_encounter",
            "ferrum_encounter", "ardelume_encounter"]:
        var slot: Variant = game.get(key)
        if is_instance_valid(slot) and is_instance_valid(slot.boss):
            return false
    return true

func current_lights() -> Array[int]:
    var all: Array[int] = []
    for n: Node in game.find_children("*", "Light3D", true, false):
        if not n.is_queued_for_deletion():
            all.append(n.get_instance_id())
    all.sort()
    return all


func sample_terrain_and_light() -> Dictionary:
    var voxels := PackedByteArray()
    var ambient := PackedByteArray()
    var first := Vector3i(terrain_box.position.floor())
    var last := Vector3i(terrain_box.end.ceil())
    for x in range(first.x, last.x):
        for z in range(first.z, last.z):
            for y in range(first.y, last.y):
                var at := Vector3i(x,y,z)
                voxels.append(game.world.get_block(x,y,z))
                ambient.append(game.world.local_light(at))
                ambient.append(game.world.emitter_light(at))
    return {"voxels": voxels, "light": ambient}


func hud_contains_gate(text: String) -> bool:
    for child: Node in game.hud._msg_box.get_children():
        if child is Label and not child.is_queued_for_deletion() and text in child.text:
            return true
    return false


func inscription_has(text: String) -> bool:
    for node: Node in marker_node().find_children("*", "Label3D", true, false):
        if text in node.text and not node.is_queued_for_deletion():
            return true
    return false


func gate_messages() -> Array[String]:
    var lines: Array[String] = []
    for child: Node in game.hud._msg_box.get_children():
        if child is Label and not child.is_queued_for_deletion():
            lines.append(child.text)
    return lines


func disk_bytes() -> String:
    var folder: String = root.get_node("SaveManager").world_path(world_id)
    return FileAccess.get_file_as_string(folder.path_join("world.json"))


func disk_meta() -> Dictionary:
    return root.get_node("SaveManager").load_meta(world_id)


func bag_on_disk(meta: Dictionary) -> Array:
    var raw: Variant = meta.get("player")
    if not raw is Dictionary or not raw.get("inventory") is Array:
        return []
    var reloaded := RitualBag.new()
    reloaded.deserialize(raw.inventory)
    return reloaded.serialize()


func in_reach(point: Vector3) -> bool:
    var eye: Vector3 = game.player.eye_position()
    var distance := eye.distance_to(point)
    var hit: Dictionary = game.world.raycast(eye, eye.direction_to(point), game.interaction.REACH)
    return distance < game.interaction.REACH and float(hit.get("dist", INF)) >= distance - 0.12


func valid_layout(meta: Dictionary) -> bool:
    return int(meta.get("version", 0)) == 3 and int(meta.get("cave_layout", 0)) == 2 \
        and int(meta.get("chunk_format", 1)) == 1 and game.world._chunk_format == 1 \
        and (not meta.has("silent_lakes_layout") if fixture_mode == "legacy" else int(meta.get("silent_lakes_layout", 0)) == 1) \
        and game.world.generator.silent_lakes_layout == (0 if fixture_mode == "legacy" else 1)


func repeat_gate_locked(point: Vector3, baseline: Dictionary, base_lights: Array[int]) -> void:
    var pre_disk := disk_bytes()
    var pre_bag: Array = game.inventory.serialize()
    var identity := marker_node().get_instance_id()
    var progress_display := "0/6" if fixture_mode == "zero" else "5/6"
    await use_at(point)
    await ticks(7)
    print("ODRAN bloqueado hud=", gate_messages())
    var expected_hint := "Selos ainda não registrados: " if fixture_mode == "zero" else "Selos ainda não registrados: Brasa."
    if fixture_mode == "legacy":
        expected_hint = "Falta o Selo da Maré"
    if not result(inscription_has(progress_display) and hud_contains_gate(expected_hint)
            and RitualProgress.mask(game.meta) == expected_mask and not RitualProgress.is_ready(game.meta)
            and RitualProgress.armed_region(game.meta).is_empty() and opening_events.is_empty(),
            "inscrição mostra %s e clique explica o bloqueio sem armar" % progress_display):
        return
    if fixture_mode == "legacy":
        result(hud_contains_gate("Lagos") and hud_contains_gate("mundo novo") and not game.meta.has("silent_lakes_layout") \
        and not disk_meta().has("silent_lakes_layout") and int(game.world.generator.silent_lakes_layout) == 0,
            "save pré-Lagos recebe orientação sobre a Maré, sem ativar a geração dos Lagos ou dar selo falso")
    await use_at(point)
    result(not pre_disk.is_empty() and disk_bytes() == pre_disk and RitualProgress.armed_region(disk_meta()).is_empty(),
        "tentativas bloqueadas não regravaram nem registraram o ritual no arquivo")
    result(game.inventory.serialize() == pre_bag and is_instance_valid(marker_node()) \
        and marker_node().get_instance_id() == identity and valid_layout(disk_meta()),
        "bloqueio preserva itens, pedestal e layout CBT1/v3")
    result(sample_terrain_and_light() == baseline and current_lights() == base_lights \
        and altered_cells.is_empty() and no_actors() and game.drops.get_child_count() == 0,
        "sem ator, item solto, fonte de luz, mutação ou iluminação nova")
    completed_ritual = true


func arm_gate(point: Vector3, baseline: Dictionary, base_lights: Array[int]) -> void:
    var pre_bag: Array = game.inventory.serialize()
    var pre_disk := disk_bytes()
    var away: Vector3 = game.player.eye_position() + Vector3.UP * 2
    await use_at(away)
    if not result(RitualProgress.is_ready(game.meta) and RitualProgress.armed_region(game.meta).is_empty()
            and disk_bytes() == pre_disk,
            "seis coletas já registradas ainda exigem mira no pedestal e clique voluntário"):
        return
    await use_at(point)
    await process_frame
    print("ODRAN acesso hud=", gate_messages(), " meta armada=", RitualProgress.armed_region(game.meta))
    if not result(RitualProgress.is_armed(game.meta, GARDEN_REGION) and RitualProgress.is_armed(disk_meta(), GARDEN_REGION) \
        and RitualProgress.mask(disk_meta()) == expected_mask and disk_bytes() != pre_disk
            and inscription_has("Ritual de Odran aberto") and hud_contains_gate("sem consumir troféus")
            and opening_events == [GARDEN_REGION],
            "RMB mirado arma uma vez e grava o Jardim correspondente no mundo de teste"):
        return
    if not result(game.inventory.serialize() == pre_bag and bag_on_disk(disk_meta()) == pre_bag \
        and game.drops.get_child_count() == 0 and no_actors(),
            "armar não consome nenhum dos seis itens ou sentinela, nem cria Odran, loot ou outro ator"):
        return
    result(sample_terrain_and_light() == baseline and current_lights() == base_lights and altered_cells.is_empty(),
        "armar não modifica os voxels, iluminação física ou a luz inteira de jogo ao lado do pedestal")
    var armed_disk := disk_bytes()
    await use_at(point)
    result(armed_disk == disk_bytes() and RitualProgress.is_armed(game.meta, GARDEN_REGION) \
        and game.inventory.serialize() == pre_bag and no_actors() and opening_events == [GARDEN_REGION]
        and hud_contains_gate("O ritual já foi aberto"),
        "novo clique no mesmo lugar não reativa/regrava nem gasta nenhum selo")
    var saved: Vector3 = game.player.global_position
    if not result(await reopen_scene(), "reabre o mesmo mundo descartável pelo menu"):
        return
    attach_ritual()
    if not result(game.player.global_position.distance_to(saved) < 0.50 and await wait_garden_state(true),
            "posição e jardim corretos reaparecem sem teleporte"):
        return
    if not result(RitualProgress.is_armed(game.meta, GARDEN_REGION) and RitualProgress.mask(game.meta) == expected_mask \
        and valid_layout(game.meta) and game.inventory.serialize() == pre_bag and no_actors()
            and sample_terrain_and_light() == baseline and altered_cells.is_empty()
            and inscription_has("Ritual de Odran aberto") and opening_events == [GARDEN_REGION],
            "armado após recarregar, inventário e terreno iguais, sem novo chefe nem item"):
        return
    var still_armed := disk_bytes()
    await use_at(point)
    result(disk_bytes() == still_armed and RitualProgress.is_armed(game.meta, GARDEN_REGION) \
        and game.inventory.serialize() == pre_bag and game.drops.get_child_count() == 0 and no_actors()
        and opening_events == [GARDEN_REGION] and hud_contains_gate("O ritual já foi aberto"),
        "clique no altar ritual após reload não repete o rito nem inicia combate")
    completed_ritual = true


func ritual_main() -> void:
    select_mode()
    if not result(GARDEN_ROUTE.size() > 3 and await new_ritual_world(), "mundo v3 descartável abre na galeria natural"):
        return
    attach_ritual()
    settings.auto_jump = true
    await ticks(16)
    var base_lights := current_lights()
    if not result(is_instance_valid(ritual) and not is_instance_valid(marker_node()) \
        and game.root_grotto.views.is_empty() and no_actors() and valid_layout(game.meta),
            "fora do salão em alcance não há pedestal, malha ativa ou chefe"):
        return
    if not result(await walk_garden() and await wait_garden_state(true),
            "entra no Jardim Petrificado e chega ao pedestal usando os controles"):
        return
    var target := marker_node()
    var focus := target.global_position + Vector3.UP * 0.25
    if not result(in_reach(focus) and not game.player.flying and no_actors() and current_lights() == base_lights,
            "linha de mira livre desde piso seco; nenhum chefe ou luz adicional só por entrar"):
        return
    var c := Vector3i(target.global_position.floor())
    terrain_box = AABB(Vector3(c - Vector3i(3, 1, 3)), Vector3(7, 6, 7))
    var baseline := sample_terrain_and_light()
    var physical := 0
    for id in SEALS:
        physical += game.inventory.count_of(id)
    if not result(RitualProgress.mask(game.meta) == expected_mask and physical == (5 if fixture_mode == "legacy" else 6) \
        and game.inventory.count_of(Ids.COBBLE) == 17 and not baseline.voxels.is_empty(),
            "a fixture pré-semeou as coletas esperadas e a mochila, sem jogar ou simular os chefes anteriores"):
        return
    if fixture_mode == "six":
        await arm_gate(focus, baseline, base_lights)
    else:
        await repeat_gate_locked(focus, baseline, base_lights)
    result(teleported_count == 0 and not game.player.flying, "trajeto, interação e eventual reabertura sem voo ou teleporte")


func run() -> void:
    # Este ensaio de mecânica compara trechos históricos de texto em português.
    TranslationServer.set_locale("pt_BR")
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    await ritual_main()
    stop_motion()
    result(completed_ritual, "fixture completou a interação e a persistência exigidas no cenário")
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("Acesso de Odran na cena: ", failures, " falhas; modo=", fixture_mode)
    quit(int(failures != 0))
