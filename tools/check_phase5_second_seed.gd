extends "res://tools/check_chain_waypoint_geometry.gd"
## Sonda local da segunda semente. Gera e assenta voxels reais; não abre
## um save, não invoca chefes, não injeta registros nem conecta regiões.
const SECOND_SEED := 121126
const SECOND_MINE := Vector2i(-3, -3)
const SECOND_REGIONS := {
    "roots": Vector2i(0, -1),
    "crystal": Vector2i(1, -3),
    "lake": Vector2i(3, 2),
    "rust": Vector2i(-1, -1),
    "furnace": Vector2i(8, -3),
    "garden": Vector2i(4, -3),
}
const SECOND_NON_ARENA_FURNACE := Vector2i(-3, -2)
const SCARP_STEP := Vector3i(-335, 38, -304)


func run() -> void:
    var xdg := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not xdg.begins_with("/tmp/") or not user.begins_with(xdg.trim_suffix("/") + "/"):
        push_error("Use um XDG_DATA_HOME descartável sob /tmp.")
        quit(1)
        return
    gen = Terrain.new(SECOND_SEED, 1.0, false, 2, 1)
    _second_mine()
    for name: String in SECOND_REGIONS:
        _second_room(name, SECOND_REGIONS[name])
    _decor_only()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("SEGUNDA SEMENTE ", SECOND_SEED, ": ", checks, " verificações, ", failures,
        " falhas; geometria local, sem campanha ou entrada do jogador.")
    quit(int(failures > 0))


func world_for_stream(lake_layout: int = 1) -> Node3D:
    var world = load("res://scripts/voxel/voxel_world.gd").new()
    world.setup(SECOND_SEED, "user://segunda_semente_fixture", 5, false, 1.0, false, 2, 1, lake_layout)
    root.add_child(world)
    world.set_process(false)
    world._last_focus_chunk = key_of(center.x, center.z)
    return world


func _second_themes(region: Vector2i) -> Dictionary:
    var themes := {}
    if Mine.has_mine(region.x, region.y, SECOND_SEED):
        themes["mine"] = Mine.encounter_layout(SECOND_SEED, region)
    var plans := {"roots": Roots.plan(gen, region), "rust": Rust.plan(gen, region),
        "crystal": Crystal.plan(gen, region), "lake": Plan.plan(gen, region),
        "furnace": Furnaces.plan(gen, region), "garden": Garden.plan(gen, region)}
    for name: String in plans:
        if not plans[name].is_empty():
            themes[name] = plans[name]
    return themes


func _surface_route(access: Dictionary) -> Array[Vector3i]:
    var points: Array[Vector3i] = [access.outside]
    var slope: Array[Vector3i] = access.path
    for i in range(slope.size() - 1, -1, -1):
        points.append(slope[i])
    var at: Vector3i = points.back()
    var delta: Vector3i = access.entry - at
    if delta.y != 0 or (delta.x != 0 and delta.z != 0):
        return []
    for _step in (absi(delta.x) + absi(delta.z)):
        at += delta.sign()
        points.append(at)
    return points


func _second_mine() -> void:
    var themes := _second_themes(SECOND_MINE)
    if not check(themes.keys() == ["mine"], "121126 Mina (-3,-3): geração exclusiva do tema"):
        return
    var mine: Dictionary = themes.mine
    var access: Dictionary = gen.surface_access(SECOND_MINE)
    if not check(not access.is_empty() and access.get("entry") == mine.entry
            and mine.has_all(["key", "arena", "treasure"]), "121126 Mina: acesso original liga ao layout de chave/arena/selo"):
        return
    var route := _surface_route(access)
    if not check(route.size() >= 2 and route.back() == mine.entry,
            "121126 Mina: rampa gerada termina na entrada original"):
        return
    var world := _world_for(route, route.front())
    var open := true
    for foot: Vector3i in access.path:
        for dy in range(3):
            open = open and world.get_block(foot.x, foot.y + dy, foot.z) == Ids.AIR
    check(open, "121126 Mina: três blocos de folga continuam livres após gravidade/água")
    check(world.get_block(SCARP_STEP.x, SCARP_STEP.y + 3, SCARP_STEP.z) == Ids.SANDSTONE,
        "121126 Mina: arenito firma o teto do antigo degrau bloqueado")
    check(_walk(world, route, false, 0.56), "121126 Mina: VoxelBody desce a rampa sem teleporte nem salto")
    var back := route.duplicate()
    back.reverse()
    check(_walk(world, back, false, 0.56), "121126 Mina: VoxelBody sobe a mesma rampa sem teleporte nem salto")
    print("121126 Mina patamar=", route.front(), " entrada=", route.back(), " passos=", route.size() - 1)
    world.free()


func _second_room(name: String, region: Vector2i) -> void:
    var themes := _second_themes(region)
    var label := "121126 %s %s" % [name, region]
    if not check(themes.keys() == [name], label + ": geração exclusiva do tema"):
        return
    var plan: Dictionary = themes[name]
    var at: Vector3i = plan.center
    var world := _world_for([at], at)
    var arena := _arena(name, world, plan)
    if check(not arena.is_empty() and arena.has("pedestal"), label + ": arena em terreno assentado"):
        var altar := Vector3i(Vector3(arena.pedestal).floor())
        var preferred := Vector3i(Vector3(arena.get("approach", arena.get("start", altar))).floor())
        check(_dry_aim_for(world, altar, preferred), label + ": altar alcançável por mira de piso seco a menos de 5 m")
    var site := Rite.resolve(plan, world.get_block, world.is_simulation_active) if name == "garden" else _site(name, world, plan)
    if check(site.has_all(["cell", "approach"]), label + ": ponto local de " + ("rito" if name == "garden" else "coleta")):
        var foot: Vector3i = site.approach
        var target: Vector3i = site.cell
        check(_spot(world, foot) and _spot(world, target) and _ray(world, foot, target),
            label + ": apoio seco e mira real da aproximação ao foco")
        check(_walk(world, [foot, target]), label + ": VoxelBody alcança o apoio sem reposicionamento")
        if name == "garden" and not arena.is_empty():
            check(Vector3i(Vector3(arena.pedestal).floor()) != target,
                label + ": altar do duelo é distinto do rito")
    if name == "lake":
        var water_y := int(plan.water_y)
        var basin: Vector3i = plan.lake_center
        check(Ids.is_water(world.get_block(basin.x, water_y, basin.z)),
            label + ": água prevista pelo layout novo existe no voxel da bacia")
    print(label, " salão=", at, " duelo=", arena.get("pedestal"), " foco=", site.get("cell"))
    world.free()


func _dry_aim_for(world: Node, altar: Vector3i, preferred: Vector3i) -> bool:
    if preferred != altar and _spot(world, preferred) and _ray(world, preferred, altar):
        return true
    for offset: Vector3i in DIRS:
        for height: int in [0, -1, 1]:
            var nearby := altar + offset + Vector3i.UP * height
            if _spot(world, nearby) and _ray(world, nearby, altar):
                return true
    return false


func _decor_only() -> void:
    var decorated := Furnaces.plan(gen, SECOND_NON_ARENA_FURNACE)
    if not check(not decorated.is_empty(), "121126 Fornalha (-3,-2): salão decorativo saudável"):
        return
    var at: Vector3i = decorated.center
    var world := _world_for([at], at)
    check(ArdelumeArena.resolve(world, decorated).is_empty(),
        "121126 Fornalha (-3,-2): mantém o encontro opcional sem inventar arena em piso inadequado")
    world.free()
