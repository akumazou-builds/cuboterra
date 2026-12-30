extends RefCounted
## Piloto QA compartilhado. Usa somente controles, física e streaming do jogo.
const Rest = preload("res://tools/phase5_full_journey_rest.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Route = preload("res://tools/phase5_ferrum_furnaces_route.gd")

var driver
var game
var trail: Array[Vector3i] = Route.from_ferrum_reward()
var teleports := 0
var require_undamaged := true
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


func run(scene_driver, no_damage := true) -> bool:
    driver = scene_driver
    game = scene_driver.game
    require_undamaged = no_damage
    var before_auto: bool = driver.settings.auto_jump
    driver.settings.auto_jump = false
    release_controls()
    hook_route()
    var walked := await walk_link()
    unhook_route()
    release_controls()
    driver.settings.auto_jump = before_auto
    var passed := walked and traverse_events == ["rust_exited", "furnace_entered"] and ferrum_clean() \
        and completed_waypoints == trail.size() - 1 and route_jumps == 32 and teleports == 0 \
        and count_stream_on > 0 and count_stream_off > 0
    print("LIGAÇÃO FINAL ", completed_waypoints, "/", trail.size() - 1, " saltos=", route_jumps,
        " pousos=", route_landings, " erro máx pés=", max_foot_error, " chunks percorridos=", body_chunks.size(),
        " pico chunks=", peak_loaded, " pico prontos=", peak_ready, " sinais streaming+/-=", [count_stream_on, count_stream_off],
        " esperas de dados=", path_waits, " TP=", teleports, " dano=", damage_events, " passou=", passed)
    # Não retenha mundo, dependências ou handlers depois deste trecho.
    driver = null
    game = null
    return passed


func release_controls() -> void:
    driver.stop_motion()
    for action: String in ["attack", "use", "sprint", "crouch", "jump"]:
        Input.action_release(action)


func route_signals() -> Array:
    return [[game.root_grotto.rust_exited, on_rust_exit], [game.root_grotto.furnace_entered, on_furnace_entry],
        [game.player.teleported, on_teleport], [game.player.jumped, on_jump], [game.player.landed, on_land],
        [game.player.hurt, on_hurt], [game.world.simulation_activated, on_stream_in],
        [game.world.simulation_deactivated, on_stream_out]]


func hook_route() -> void:
    for pair: Array in route_signals():
        pair[0].connect(pair[1])


func unhook_route() -> void:
    for pair: Array in route_signals():
        pair[0].disconnect(pair[1])


func on_rust_exit() -> void:
    traverse_events.append("rust_exited")
    print("LIGAÇÃO EVENTO saiu Ferruginosas posição=", game.player.global_position)


func on_furnace_entry(region: Vector2i, _plan: Dictionary) -> void:
    traverse_events.append("furnace_entered" if region == Route.REGION_EAST else "furnace_inesperada")
    print("LIGAÇÃO EVENTO entrou Fornalhas região=", region, " posição=", game.player.global_position)


func on_teleport(_p: Vector3) -> void:
    teleports += 1


func on_jump() -> void:
    route_jumps += 1


func on_land(_distance: float) -> void:
    route_landings += 1


func on_hurt() -> void:
    damage_events += 1


func on_stream_in(_key: Vector2i) -> void:
    count_stream_on += 1


func on_stream_out(_key: Vector2i) -> void:
    count_stream_off += 1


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
        driver.stop_motion()
        Input.action_release("crouch")
        path_waits += 1
        for i in 240:
            if read_cell(p) >= 0 and game.world.is_simulation_active(p.x, p.z):
                break
            await driver.physics_frame
    return dry_floor_at(p) and game.world.is_simulation_active(p.x, p.z)


func grounded_at(p: Vector3i, near: float) -> bool:
    var want: Vector3 = driver.feet(p)
    var current: Vector3 = game.player.global_position
    return (game.player.body.on_floor and not game.player.in_water and not game.player.flying
        and absf(current.y - want.y) < 0.19 and driver.planar(current, want) < near)


func walk_waypoint(from: Vector3i, to: Vector3i) -> bool:
    var goal: Vector3 = driver.feet(to)
    var rise := to.y > from.y
    var lifted := false
    var takeoff_count := route_jumps
    if rise:
        Input.action_press("crouch")
    var player = game.player
    for i in 175:
        if game.stats.dead or player.flying or player.in_water or teleports > 0:
            break
        # Em Normal, um golpe desloca o corpo mesmo em corredores livres.
        # Preserve o destino e a contagem de saltos durante o revide.
        if not require_undamaged and not lifted and player.body.on_floor and i%24==0:
            var hostile := Rest.visible_hostile(game)
            if is_instance_valid(hostile):
                Input.action_release("move_forward")
                await Rest.repel(driver,hostile,true)
                if game.stats.dead:
                    break
        var p: Vector3 = player.global_position
        var axis := Vector2(goal.x - p.x, goal.z - p.z)
        var horizontal := axis.length()
        if grounded_at(to, 0.24):
            driver.stop_motion()
            Input.action_release("crouch")
            await driver.ticks(2)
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
        await driver.physics_frame
    var current: Vector3 = player.global_position
    driver.stop_motion()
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
        await driver.physics_frame
    print("LIGAÇÃO INÍCIO alvo=", trail.front(), " pés=", game.player.global_position,
        " piso=", game.player.body.on_floor, " v=", game.player.velocity)
    if not driver.result(grounded_at(trail.front(), 0.30), "início no piso natural do retorno do Selo da Magnetita"):
        return false
    mark_path_sample()
    for i in range(1, trail.size()):
        var a := trail[i - 1]
        var b := trail[i]
        var d := b - a
        if absi(d.x) + absi(d.z) != 1 or absi(d.y) > 1 or not await wait_route_data(b):
            return driver.result(false, "célula %d não é um passo cardinal seco no terreno ativo: %s" % [i, str(b)])
        if not await walk_waypoint(a, b):
            return driver.result(false, "controles pararam no marco %d/%d" % [i, trail.size() - 1])
        if (require_undamaged and damage_events != 0) or is_instance_valid(game.mobs.encounter_actor):
            return driver.result(false, "atividade de combate/dano inesperada ao caminhar no marco %d" % i)
        completed_waypoints += 1
        max_foot_error = maxf(max_foot_error, driver.feet(b).distance_to(game.player.global_position))
        mark_path_sample()
        if i % 20 == 0 or b in [Route.CROSSING, Route.WEST_GALLERY, Route.ALTAR_BRANCH]                 or region_of(a) != region_of(b):
            print("LIGAÇÃO PASSO ", i, "/", trail.size() - 1, " célula=", b, " pés=", game.player.global_position,
                " regiões=", region_of(a), "→", region_of(b), " teletransportes=", teleports,
                " saltos=", route_jumps, " ativos += ", count_stream_on, " -= ", count_stream_off)
        if traverse_events.has("rust_exited") and not ferrum_clean():
            return driver.result(false, "Ferrúm ainda tem arena, efeito ou pedestal após sair das Ferruginosas")
    await driver.ticks(12)
    return driver.result(grounded_at(trail.back(), 0.43), "último passo assenta de verdade no piso seco do altar")
