extends "res://tools/check_ardelume_scene.gd"
## Uma partida descartável Sobrevivência/Pacífico em 4.7.2 headless,
## sem --fixed-fps. Só o spawn inicial da fixture é preparado por posição.
## Cada degrau usa o controle nativo. Não é um teste de gráficos em janela.

const RUST_REGION := Vector2i(-2, 4)
const FORNALHAS_REGION := Vector2i(-1, 4)
const Route = preload("res://tools/phase5_ferrum_furnaces_route.gd")
var trail: Array[Vector3i] = Route.from_ferrum_reward()

var traverse_events: Array[String] = []
var body_chunks := {}
var count_stream_on := 0
var count_stream_off := 0
var peak_loaded := 0
var peak_ready := 0
var route_jumps := 0
var route_landings := 0
var completed_waypoints := 0
var path_waits := 0
var max_foot_error := 0.0
var damage_events := 0


func region_of(cell: Vector3i) -> Vector2i:
    return Vector2i(cell.x >> 7, cell.z >> 7)


func slot_trophies() -> Array[int]:
    return [game.inventory.count_of(Ids.FERRUM_SEAL), game.inventory.count_of(Ids.ARDELUME_SEAL)]


func recorded_progress() -> Array:
    var result_data: Array = []
    for key: String in ["ferrum", "ardelume", "ferrum_seal", "ardelume_seal"]:
        var value: Variant = game.meta.get(key)
        result_data.append(value.duplicate(true) if value is Dictionary else value)
    return result_data


func ferrum_trail_world() -> bool:
    var saves := root.get_node("SaveManager")
    world_id = saves.create_world("Ferruginosas a Fornalhas QA", SEED, Ids.MODE_SURVIVAL, 0, 4)
    if world_id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(world_id)
    var p := feet(trail.front())
    meta["player"] = {"pos": [p.x, p.y, p.z], "flying": false}
    return saves.save_meta(world_id, meta) and await open_scene()


func snap_traverse_events() -> void:
    var ctl = game.root_grotto
    ctl.rust_exited.connect(func() -> void:
        traverse_events.append("rust_exited")
        print("LIGAÇÃO EVENTO saiu Ferruginosas posição=", game.player.global_position))
    ctl.furnace_entered.connect(func(region: Vector2i, _plan: Dictionary) -> void:
        traverse_events.append("furnace_entered")
        print("LIGAÇÃO EVENTO entrou Fornalhas região=", region, " posição=", game.player.global_position))
    game.player.teleported.connect(on_ferrum_teleport)
    game.player.jumped.connect(func() -> void: route_jumps += 1)
    game.player.landed.connect(func(_distance: float) -> void: route_landings += 1)
    game.player.hurt.connect(func() -> void: damage_events += 1)
    game.world.simulation_activated.connect(func(_key: Vector2i) -> void: count_stream_on += 1)
    game.world.simulation_deactivated.connect(func(_key: Vector2i) -> void: count_stream_off += 1)


func read_cell(p: Vector3i) -> int:
    return game.world.get_block(p.x, p.y, p.z)


func dry_floor_at(p: Vector3i) -> bool:
    var above := p + Vector3i.UP
    var floor_cell := p - Vector3i.UP
    var foot := read_cell(p)
    var headroom := read_cell(above)
    var support := read_cell(floor_cell)
    return (foot >= 0 and headroom >= 0 and support >= 0 and not Ids.is_water(foot)
        and not Ids.is_water(headroom) and not Ids.is_water(support)
        and not game.world.is_solid(p.x, p.y, p.z) and not game.world.is_solid(above.x, above.y, above.z)
        and game.world.is_solid(floor_cell.x, floor_cell.y, floor_cell.z))


func wait_route_data(p: Vector3i) -> bool:
    if read_cell(p) < 0 or not game.world.is_simulation_active(p.x, p.z):
        stop_motion()
        Input.action_release("crouch")
        path_waits += 1
        for i in 240:
            if read_cell(p) >= 0 and game.world.is_simulation_active(p.x, p.z):
                break
            await physics_frame
    return dry_floor_at(p) and game.world.is_simulation_active(p.x, p.z)


func grounded_at(p: Vector3i, near: float) -> bool:
    var want := feet(p)
    var current: Vector3 = game.player.global_position
    return (game.player.body.on_floor and not game.player.in_water and not game.player.flying
        and absf(current.y - want.y) < 0.19 and planar(current, want) < near)


func walk_waypoint(from: Vector3i, to: Vector3i) -> bool:
    var goal := feet(to)
    var rise := to.y > from.y
    var lifted := false
    var takeoff_count := route_jumps
    if rise:
        Input.action_press("crouch")
    var player = game.player
    for i in 175:
        if game.stats.dead or player.flying or player.in_water or teleports > 0:
            break
        var p: Vector3 = player.global_position
        var axis := Vector2(goal.x - p.x, goal.z - p.z)
        var horizontal := axis.length()
        if grounded_at(to, 0.24):
            stop_motion()
            Input.action_release("crouch")
            await ticks(2)
            return (grounded_at(to, 0.42) and (not rise or route_jumps == takeoff_count + 1))
        if horizontal < 0.17 and not player.body.on_floor and not rise:
            Input.action_release("move_forward")
        elif horizontal > 0.05:
            player.rotation.y = atan2(-axis.x, -axis.y)
            player.head.rotation.x = 0.0
            Input.action_press("move_forward")
        if rise and not lifted and player.body.on_floor and horizontal < 1.02 and horizontal > 0.49:
            var pace: Vector3 = player.velocity
            var toward := Vector2(pace.x, pace.z).dot(axis.normalized())
            if toward > 0.80:
                Input.action_press("jump")
                lifted = true
        elif lifted:
            Input.action_release("jump")
        await physics_frame
    var current: Vector3 = player.global_position
    stop_motion()
    Input.action_release("crouch")
    print("LIGAÇÃO TRAVA ", from, " → ", to, " pés=", current, " delta=", current - goal,
        " piso=", player.body.on_floor, " v=", player.velocity, " bloqueios=",
        [player.body.blocked_x, player.body.blocked_z, player.body.blocked_y],
        " saltos=", route_jumps - takeoff_count, " dados=", [read_cell(to), read_cell(to + Vector3i.UP)])
    return false


func mark_path_sample() -> void:
    var p: Vector3i = Vector3i(game.player.global_position.floor())
    body_chunks[Vector2i(p.x >> 4, p.z >> 4)] = true
    peak_loaded = maxi(peak_loaded, game.world.chunks.size())
    peak_ready = maxi(peak_ready, int(game.world.get("_ready_count")))


func ferrum_clean() -> bool:
    var e = game.ferrum_encounter
    return (not is_instance_valid(e.boss) and not is_instance_valid(e.warning)
        and not is_instance_valid(e.pedestal) and not is_instance_valid(e.reward_pedestal) and e.arena.is_empty())


func walk_link() -> bool:
    for i in 50:
        if grounded_at(trail.front(), 0.30):
            break
        await physics_frame
    print("LIGAÇÃO SPAWN alvo=", trail.front(), " pés=", game.player.global_position,
        " piso=", game.player.body.on_floor, " v=", game.player.velocity)
    if not result(grounded_at(trail.front(), 0.30), "spawn descartável assenta no piso natural das Ferruginosas"):
        return false
    mark_path_sample()
    for i in range(1, trail.size()):
        var a := trail[i - 1]
        var b := trail[i]
        var d := b - a
        if absi(d.x) + absi(d.z) != 1 or absi(d.y) > 1 or not await wait_route_data(b):
            return result(false, "célula %d não é um passo cardinal seco no terreno ativo: %s" % [i, str(b)])
        if not await walk_waypoint(a, b):
            return result(false, "controles pararam no marco %d/%d" % [i, trail.size() - 1])
        if damage_events != 0 or is_instance_valid(game.mobs.encounter_actor):
            return result(false, "atividade de combate/dano inesperada ao caminhar no marco %d" % i)
        completed_waypoints += 1
        max_foot_error = maxf(max_foot_error, feet(b).distance_to(game.player.global_position))
        mark_path_sample()
        if i % 20 == 0 or b in [Route.CROSSING, Route.WEST_GALLERY, Route.ALTAR_BRANCH]                 or region_of(a) != region_of(b):
            print("LIGAÇÃO PASSO ", i, "/", trail.size() - 1, " célula=", b, " pés=", game.player.global_position,
                " regiões=", region_of(a), "→", region_of(b), " teletransportes=", teleports,
                " saltos=", route_jumps, " ativos += ", count_stream_on, " -= ", count_stream_off)
        if traverse_events.has("rust_exited") and not ferrum_clean():
            return result(false, "Ferrúm ainda tem arena, efeito ou pedestal após sair das Ferruginosas")
    await ticks(12)
    return result(grounded_at(trail.back(), 0.43), "último passo assenta de verdade no piso seco do altar")


func check_link() -> bool:
    var before_auto: bool = settings.auto_jump
    settings.auto_jump = false
    if not result(await ferrum_trail_world(), "abre um único save v3/CBT1 isolado, Sobrevivência/Pacífico"):
        return false
    snap_traverse_events()
    var ctl = game.root_grotto
    for i in 305:
        if ctl.theme == &"rust" and ctl.region == RUST_REGION and not ctl.views.is_empty()                 and is_instance_valid(game.ferrum_encounter.pedestal):
            break
        await physics_frame
    var before_progress := recorded_progress()
    if not result(ctl.theme == &"rust" and ctl.region == RUST_REGION and not ctl.views.is_empty()
            and is_instance_valid(game.ferrum_encounter.pedestal) and not is_instance_valid(game.mobs.encounter_actor)
            and before_progress == [null, null, null, null] and slot_trophies() == [0, 0],
            "Ferruginosas no início: altar opcional e nenhuma vitória, selo ou chefe armado"):
        return false
    if not await walk_link():
        return false
    settings.auto_jump = before_auto
    if not result(traverse_events == ["rust_exited", "furnace_entered"] and ferrum_clean()
            and completed_waypoints == trail.size() - 1 and teleports == 0 and count_stream_on > 0 and count_stream_off > 0,
            "transição única entre regiões: Ferrúm limpo, streaming efetivo e nenhum teleporte após o spawn"):
        return false
    if not result(await wait_ardelume(true) and not is_instance_valid(game.mobs.encounter_actor)
            and ardelume_count() == 0 and encounter.duel_bounds.has_point(game.player.global_position),
            "Fornalhas carregam naturalmente um altar de Ardelume ainda não invocado"):
        return false
    if not result(slot_trophies() == [0, 0] and recorded_progress() == before_progress
            and game.save_game() and game.world._chunk_format == 1 and int(game.meta.version) == 3,
            "grava o pé alcançado a pé no mesmo manifesto; não inventa vitória nem selo"):
        return false
    var disk: Dictionary = root.get_node("SaveManager").load_meta(world_id)
    var p: Vector3 = game.player.global_position
    var point: Array = disk.get("player", {}).get("pos", [])
    if not result(point.size() == 3 and Vector3(point[0], point[1], point[2]).distance_to(p) < 0.04,
            "checkpoint em disco coincide com a posição seca junto ao altar"):
        return false
    print("LIGAÇÃO SAVE posição=", p, " world=", world_id)
    await use_at(encounter.pedestal.global_position + Vector3.UP * 0.22)
    return result(ardelume_count() == 1 and active_boss() == game.mobs.encounter_actor
        and not is_instance_valid(encounter.pedestal) and ferrum_clean()
        and recorded_progress() == before_progress and slot_trophies() == [0, 0] and teleports == 0,
        "RMB no altar alcançado invoca somente Ardelume; nenhum combate/vitória foi injetado")


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use um XDG_DATA_HOME novo sob /tmp; nunca use saves reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    result(await check_link(), "ensaio completo de Ferruginosas a Fornalhas, do spawn ao altar por Input")
    print("LIGAÇÃO FINAL ", completed_waypoints, "/", trail.size() - 1, " saltos=", route_jumps,
        " pousos=", route_landings, " erro máx pés=", max_foot_error, " chunks percorridos=", body_chunks.size(),
        " pico chunks=", peak_loaded, " pico prontos=", peak_ready, " sinais streaming+/-=", [count_stream_on, count_stream_off],
        " esperas de dados=", path_waits, " TP=", teleports, " dano=", damage_events, " falhas=", failures)
    await finish()
