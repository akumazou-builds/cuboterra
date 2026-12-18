extends "res://tools/check_chain_waypoint_geometry.gd"
## Prova os apoios e a colisão reais do trecho planejado, inclusive as
## pontes do selo ao corredor e da bifurcação até a posição de invocar.
## Não roda a campanha nem injeta derrotas, bloco, save ou inventário.

const Route = preload("res://tools/phase5_ferrum_furnaces_route.gd")
const FullGate = preload("res://tools/check_phase5_full_journey.gd")


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use um perfil XDG descartável sob /tmp.")
        quit(1)
        return
    var raw := Route.corridor_to_furnace()
    var altar := Route.corridor_to_altar()
    var joined := Route.from_ferrum_reward()
    check(raw.front() == Route.START and raw.size() == 144 and raw[94] == Route.CROSSING
        and raw[126] == Route.WEST_GALLERY and raw[132] == Route.ALTAR_BRANCH,
        "tronco Ferruginosas→Fornalhas preserva os marcos e a fronteira")
    check(joined.front() == FullGate.FERRUM_RETURN.back() and joined[8] == Route.START
        and altar[altar.size() - 2] == Route.ALTAR_APPROACH and altar.back() == Route.ALTAR,
        "conectores iniciam no retorno do selo Magnetita e terminam no altar original")
    var all_cells := joined.duplicate()
    all_cells.append_array(raw.slice(Route.ALTAR_BRANCH_INDEX + 1))
    var world := _world_for(all_cells, joined.front())
    check(_settle_from(world, Route.ALTAR), "água e gravidade também assentam com o foco no altar leste")
    var good := _step_pattern(joined, world)
    check(good, "144 pés secos do selo ao altar, 32 saltos só de um bloco, uma única fronteira regional")
    check(good and _walk(world, joined, true, 0.10),
        "VoxelBody caminha do retorno do selo ao altar sem reposicionamento")
    check(_walk(world, raw, true, 0.10), "VoxelBody também alcança o salão das Fornalhas pela outra ponta")

    var a := ArdelumeArena.resolve(world, Furnaces.plan(gen, Route.REGION_EAST))
    check(a.get("pedestal") == Vector3(Route.ALTAR) + Vector3(0.5, 0.0, 0.5)
        and a.get("approach") == Vector3(Route.ALTAR_APPROACH) + Vector3(0.5, 0.0, 0.5)
        and _ray(world, Route.ALTAR_APPROACH, Route.ALTAR),
        "fim tem o pedestal de Ardelume e linha de mira real a partir do approach")
    world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("Ferruginosas→Fornalhas geometria: %d verificações, %d falhas. Sem combate ou Input." % [checks, failures])
    quit(int(failures > 0))


func _step_pattern(route: Array[Vector3i], world: Node) -> bool:
    var rises := 0
    var crosses := 0
    if route.size() != 144 or route.front() != Route.SEAL_APPROACH or route.back() != Route.ALTAR:
        return false
    for i in route.size():
        var point := route[i]
        var floor_id: int = world.get_block(point.x, point.y - 1, point.z)
        if not _spot(world, point) or floor_id in [Ids.SAND, Ids.GRAVEL]:
            print("Piso instável ou molhado no índice ", i, ": ", point)
            return false
        if i == 0:
            continue
        var prev := route[i - 1]
        var d := point - prev
        if absi(d.x) + absi(d.z) != 1 or absi(d.y) > 1:
            return false
        if d.y > 0:
            rises += 1
            if world.get_block(prev.x, prev.y + 2, prev.z) != Ids.AIR:
                return false
        elif d.y < 0 and world.get_block(point.x, point.y + 2, point.z) != Ids.AIR:
            return false
        var region := Vector2i(point.x >> 7, point.z >> 7)
        var before := Vector2i(prev.x >> 7, prev.z >> 7)
        if before != region:
            crosses += 1
            if before != Route.REGION_WEST or region != Route.REGION_EAST or point != Route.CROSSING:
                return false
    return crosses == 1 and rises == 32


func _settle_from(world: Node, witness: Vector3i) -> bool:
    # _world_for já assentou os chunks da saída oeste. Ganhe evidência
    # também no destino sem editar terreno: ativa pelo foco leste e drena.
    world._last_focus_chunk = key_of(witness.x, witness.z)
    for key: Vector2i in world.chunks:
        world._update_simulation(world.chunks[key], key)
    return drain(world).x >= 0
