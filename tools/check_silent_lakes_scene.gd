extends "res://tools/check_root_grotto_scene.gd"
## Playtest dos Lagos do Silêncio em Sobrevivência/Pacífico. Abre um save
## temporário no corredor natural; a água vem da geração real do mundo.
## Não altera blocos, posição, HP ou estado de nado pela API do jogador.
## -- --legacy confere a mesma região em save layout 2 anterior à flag.
const LAKE_SEED := 1557406479
const LAKE_REGION := Vector2i(6, -1)
const LAKE_THEME: StringName = &"lake"
const LAYOUT_KEY := "silent_lakes_layout"
# Galeria leste e margem sul. A mesma aproximação antiga termina antes
# do primeiro bloco que o carimbo dos Lagos pode transformar em borda.
const APPROACH_LAKE: Array[Vector3i] = [
    Vector3i(835,9,-42), Vector3i(834,9,-42), Vector3i(833,8,-42),
    Vector3i(832,8,-42), Vector3i(831,8,-42), Vector3i(830,8,-42),
    Vector3i(829,7,-42), Vector3i(828,7,-42), Vector3i(827,8,-42),
    Vector3i(826,8,-42), Vector3i(825,8,-42),
]
const LAST_LEGACY_POINT := 7
const WADE_IN := Vector3i(825,6,-44)
const SWIM_TO := Vector3i(823,6,-46)
const EXIT_BANK := Vector3i(823,8,-42)
const OLD_DRY_WITNESS := Vector3i(824,7,-46)
const BASIN_MIN := Vector3i(821,5,-50)
const BASIN_MAX := Vector3i(827,9,-42)
const POOL_SOURCE_COUNT := 62

var world_id := ""
var movements_teleported := 0
var water_enterings := 0
var maximum_swim_weight := 0.0
var underwater_distance := 0.0
var air_in_lake := 10.0
var saw_crawl := false


func start_lake_scene() -> bool:
    if not root.get_node("Game").start_world(world_id):
        return false
    await scene_changed
    game = current_scene
    for i in 1800:
        if game.started:
            return true
        await physics_frame
    return false


func setup_lake_world(legacy: bool) -> bool:
    var saves = root.get_node("SaveManager")
    world_id = saves.create_world("Lagos QA antigo" if legacy else "Lagos QA novo",
        LAKE_SEED, Ids.MODE_SURVIVAL, 0, 4)
    if world_id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(world_id)
    var gate: Variant = meta.get(LAYOUT_KEY)
    if not result(typeof(gate) in [TYPE_INT, TYPE_FLOAT] and gate == 1,
            "novo mundo padrão salva flag do layout dos Lagos"):
        return false
    if legacy:
        meta.erase(LAYOUT_KEY)
    var spawn := feet(APPROACH_LAKE.front())
    meta["player"] = {"pos": [spawn.x, spawn.y, spawn.z], "flying": false}
    return saves.save_meta(world_id, meta) and await start_lake_scene()


func on_lake_teleport(_pos: Vector3) -> void:
    movements_teleported += 1


func on_water_entering(_pos: Vector3) -> void:
    water_enterings += 1


func observe_player() -> void:
    game.player.teleported.connect(on_lake_teleport)
    game.player.water_entered.connect(on_water_entering)


func release_lake_inputs() -> void:
    for a: String in ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump", "crouch"]:
        Input.action_release(a)


func walk_to_bank(legacy: bool) -> bool:
    var last := LAST_LEGACY_POINT if legacy else APPROACH_LAKE.size() - 1
    for i in range(1, last + 1):
        if not await visit(feet(APPROACH_LAKE[i]), 0.25, 210):
            print("LAGO caminhada interrompida no ponto ", i, " da aproximação")
            return false
    await ticks(16)
    var p = game.player
    var wanted := feet(APPROACH_LAKE[last])
    print("LAGO margem=", p.global_position, " alvo=", wanted, " em água=", p.in_water, " piso=", p.body.on_floor)
    return p.global_position.distance_to(wanted) < 0.48 \
        and p.body.on_floor and not p.in_water and not p.flying and not game.stats.dead


func block_at_lake(cell: Vector3i) -> int:
    return game.world.get_block(cell.x, cell.y, cell.z)


func basin_sample() -> PackedByteArray:
    var data := PackedByteArray()
    for y in range(BASIN_MIN.y, BASIN_MAX.y + 1):
        for z in range(BASIN_MIN.z, BASIN_MAX.z + 1):
            for x in range(BASIN_MIN.x, BASIN_MAX.x + 1):
                var id := block_at_lake(Vector3i(x, y, z))
                if id < 0:
                    print("LAGO região do snapshot ainda ausente em ", Vector3i(x, y, z))
                    return PackedByteArray()
                data.append(id)
    return data


func active_gravel_above_basin() -> bool:
    for p: Vector3i in game.world._falling_blocks:
        if p.y >= BASIN_MIN.y and p.x >= BASIN_MIN.x and p.x <= BASIN_MAX.x \
                and p.z >= BASIN_MIN.z and p.z <= BASIN_MAX.z:
            return true
    return false


func stable_basin_sample() -> PackedByteArray:
    var previous := basin_sample()
    var quiet := 0
    # A gravidade natural da caverna continua ativa. Espere oito amostras
    # estáveis (0,8 s) e nenhuma célula em queda acima do volume da bacia,
    # sem pausar a simulação, para não comparar areia/cascalho em movimento.
    for i in 55:
        await ticks(6)
        var actual := basin_sample()
        quiet = quiet + 1 if not actual.is_empty() and actual == previous and not active_gravel_above_basin() else 0
        if quiet >= 8:
            return actual
        previous = actual
    return PackedByteArray()


func count_pool_sources(data: PackedByteArray) -> int:
    return data.count(Ids.WATER)


func planar_lake(a: Vector3, b: Vector3) -> float:
    return Vector2(a.x - b.x, a.z - b.z).length()


func face_lake(goal: Vector3) -> void:
    var p = game.player
    var at: Vector3 = p.global_position
    var v := Vector2(goal.x - at.x, goal.z - at.z)
    if v.length_squared() > 0.00001:
        p.rotation.y = atan2(-v.x, -v.y)
    p.head.rotation.x = 0.0


func wade() -> bool:
    var p = game.player
    var goal := feet(WADE_IN)
    Input.action_press("move_forward")
    for i in 200:
        face_lake(goal)
        if planar_lake(p.global_position, goal) <= 0.22:
            break
        if p.flying or game.stats.dead:
            break
        await physics_frame
    Input.action_release("move_forward")
    for i in 180:
        if p.in_water and p.head_in_water:
            print("LAGO entrou=", p.global_position, " água=", water_enterings, " ar=", game.stats.air)
            return water_enterings > 0 and planar_lake(p.global_position, goal) < 0.55
        if p.flying or game.stats.dead:
            break
        await physics_frame
    print("LAGO não submergiu: posição=", p.global_position, " alvo=", goal,
        " pés=", p.in_water, " cabeça=", p.head_in_water, " fase do nado=", p._swim_phase)
    return false


func swim_the_lake() -> bool:
    var p = game.player
    var goal := feet(SWIM_TO)
    var start: Vector3 = p.global_position
    var start_air: float = game.stats.air
    Input.action_press("move_forward")
    Input.action_press("sprint")
    var achieved := false
    for i in 240:
        face_lake(goal)
        if p.in_water and p.head_in_water:
            underwater_distance = maxf(underwater_distance, planar_lake(start, p.global_position))
            air_in_lake = minf(air_in_lake, game.stats.air)
            maximum_swim_weight = maxf(maximum_swim_weight, p._swim_weight)
            saw_crawl = saw_crawl or p._swim_stroke
        if planar_lake(p.global_position, goal) <= 0.24:
            achieved = true
            break
        if not p.in_water or p.flying or game.stats.dead:
            break
        await physics_frame
    release_lake_inputs()
    print("LAGO nado=", p.global_position, " alvo=", goal, " metros submersos=", snappedf(underwater_distance, .01),
        " blend=", snappedf(maximum_swim_weight, .01), " ar=", snappedf(air_in_lake, .01))
    return achieved and p.in_water and p.head_in_water and saw_crawl and maximum_swim_weight > 0.75 \
        and underwater_distance > 1.05 and air_in_lake < start_air and not p.flying


func climb_back_to_dry_bank() -> bool:
    var p = game.player
    var goal := feet(EXIT_BANK)
    Input.action_press("move_forward")
    Input.action_press("jump")
    for i in 210:
        face_lake(goal)
        if not p.in_water and planar_lake(p.global_position, goal) <= 0.27 \
                and absf(p.global_position.y - goal.y) <= 1.40:
            break
        if p.flying or game.stats.dead:
            break
        await physics_frame
    release_lake_inputs()
    await ticks(28)
    var served: bool = not p.in_water and not p.head_in_water and p.body.on_floor and not p.flying \
        and p.global_position.distance_to(goal) < 0.52 and is_zero_approx(p._swim_weight) and not game.stats.dead
    print("LAGO saída=", p.global_position, " alvo=", goal, " piso=", p.body.on_floor,
        " água=", p.in_water, " blend final=", p._swim_weight)
    return served


func no_active_boss(controller) -> bool:
    var mine = game.mine_encounter
    var brota = game.dona_brota_encounter
    var vitral = game.vitral_encounter
    return not mine.layouts.has(controller.region) and not is_instance_valid(mine.boss) \
        and brota.arena.is_empty() and not is_instance_valid(brota.boss) and not is_instance_valid(brota.marker) \
        and not is_instance_valid(brota.reward_pedestal) and not is_instance_valid(vitral.boss) \
        and not is_instance_valid(vitral.pedestal) and not is_instance_valid(vitral.reward_pedestal) \
        and not is_instance_valid(game.mobs.encounter_actor)


func wait_lake_views(controller, timeout := 260) -> bool:
    for i in timeout:
        if controller.theme == LAKE_THEME and controller.region == LAKE_REGION \
                and controller.local_name() == "Lagos do Silêncio" and not controller.views.is_empty():
            return true
        await physics_frame
    print("LAGO sem vista: pos=", game.player.global_position, " flag=", game.meta.get(LAYOUT_KEY),
        " gen=", game.world.generator.silent_lakes_layout, " tema=", controller.theme,
        " região=", controller.region, " nome=", controller.local_name(), " near=", controller._near,
        " candidatos=", controller.plan.get("candidates", []), " views=", controller.views.size(),
        " água amostra=", block_at_lake(OLD_DRY_WITNESS))
    return false


func local_lake_views(controller) -> bool:
    var found := {}
    for node: Node in controller.get_children():
        if node.is_queued_for_deletion():
            continue
        var view := node as MeshInstance3D
        if view == null or not view.is_visible_in_tree():
            return false
        var key := chunk_of(Vector3i(view.position))
        if found.has(key) or controller.views.get(key) != view \
                or not game.world.is_simulation_active(key.x << 4, key.y << 4):
            return false
        found[key] = true
    return not found.is_empty() and found.size() == controller.views.size()


func finish_lake() -> void:
    release_lake_inputs()
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("Lagos do Silêncio na cena: ", failures, " falhas")
    quit(int(failures != 0))


func check_legacy(controller) -> void:
    var a := basin_sample()
    var before := block_at_lake(OLD_DRY_WITNESS)
    result(not game.meta.has(LAYOUT_KEY) and int(game.meta.get("cave_layout", 0)) == 2
        and game.world.generator.silent_lakes_layout == 0,
        "manifesto anterior mantém layout 2 e não recebe opt-in implicitamente")
    result(not a.is_empty() and not Ids.is_water(before) and controller.theme != LAKE_THEME,
        "sem flag, o ponto novo da piscina continua com terreno original e sem tema Lagos")
    if not result(game.save_game(), "save antigo permanece gravável pelo fluxo padrão"):
        return
    result(not root.get_node("SaveManager").load_meta(world_id).has(LAYOUT_KEY),
        "salvar o mundo antigo não injeta a flag dos Lagos")


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    var legacy := "--legacy" in OS.get_cmdline_user_args()
    if not result(await setup_lake_world(legacy), "abriu Sobrevivência descartável na galeria seca"):
        await finish_lake()
        return
    settings.auto_jump = true
    observe_player()
    var controller = game.root_grotto
    await ticks(12)
    result(int(game.meta.get("version", 0)) == 3 and int(game.meta.get("cave_layout", 0)) == 2
        and game.world._chunk_format == 1, "Lagos usam jogo padrão v3/CBT1 e rede de cavernas layout 2")
    result(controller.views.is_empty() and controller.local_name().is_empty()
        and game.world.is_simulation_active(OLD_DRY_WITNESS.x, OLD_DRY_WITNESS.z),
        "zero lotes fora do alcance da margem apesar do acesso carregar o terreno")
    if not result(await walk_to_bank(legacy), "anda da galeria até a margem seca sem voo ou teleporte"):
        await finish_lake()
        return
    if legacy:
        await check_legacy(controller)
        await finish_lake()
        return
    if not result(game.world.generator.silent_lakes_layout == 1 and await wait_lake_views(controller),
            "Lagos do Silêncio aparecem por proximidade na margem real com o layout novo ativo"):
        await finish_lake()
        return
    var starting := await stable_basin_sample()
    print("LAGO fontes=", count_pool_sources(starting), " bytes=", starting.size(),
        " margem de ida/volta=", APPROACH_LAKE.back(), "/", EXIT_BANK)
    var patches := mesh_payloads(controller)
    if not result(not starting.is_empty() and count_pool_sources(starting) == POOL_SOURCE_COUNT
            and Ids.is_water(block_at_lake(OLD_DRY_WITNESS)),
            "bacia natural contém exatamente 62 fontes em duas camadas, sem alterar blocos no teste"):
        await finish_lake()
        return
    result(local_lake_views(controller) and no_active_boss(controller),
        "um lote local por chunk decorado, sem encontro ou chefe de outro tema")
    var wet_walk := await wade()
    if not result(wet_walk, "entrar a pé na piscina ativa água real nos pés e na cabeça"):
        await finish_lake()
        return
    if not result(await swim_the_lake(), "W+Ctrl desloca embaixo d'água, ativa crawl e consome ar"):
        await finish_lake()
        return
    if not result(await climb_back_to_dry_bank(), "W+espaço sobe a margem e volta à postura em terra seca"):
        await finish_lake()
        return
    result(movements_teleported == 0 and not game.player.flying, "caminhada, nado e saída foram somente por input")
    result(basin_sample() == starting, "movimento e nado não mudam nenhum voxel da água, piso ou margem amostrados")
    var before: Vector3 = game.player.global_position
    if not result(game.save_game(), "grava mundo padrão na margem do mesmo lago"):
        await finish_lake()
        return
    game._leave_to_menu()
    await scene_changed
    if not result(await start_lake_scene(), "reabre o mesmo save de jogo normal"):
        await finish_lake()
        return
    controller = game.root_grotto
    result(game.world_id == world_id and game.player.global_position.distance_to(before) < 0.50
        and int(game.meta.get(LAYOUT_KEY, 0)) == 1, "reabertura mantém jogador na margem e flag no mesmo mundo")
    if not result(await wait_lake_views(controller), "tema e decoração voltam ao reabrir na margem"):
        await finish_lake()
        return
    result(local_lake_views(controller) and not patches.is_empty() and mesh_payloads(controller) == patches,
        "reabertura recria as mesmas malhas locais uma única vez, sem lotes duplicados")
    result(await stable_basin_sample() == starting and no_active_boss(controller),
        "bytes da piscina idênticos após salvar/reabrir e sem chefe residual no lago")
    await finish_lake()
