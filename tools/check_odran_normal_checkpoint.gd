extends "res://tools/check_odran_scene.gd"
## QA opt-in: retoma uma CÓPIA descartável do checkpoint da jornada em Normal.
## Não semeia progresso, não modifica dificuldade/vida/IA nem reposiciona atores.
## Uso: --script res://tools/check_odran_normal_checkpoint.gd -- <mundo> <sha256>
## SHA-256 do world.json da cópia de um checkpoint verdadeiro, pós-rito/pré-Odran.
## A rota desta fixture é a semente de referência e o patamar final de GARDEN_ROUTE.
const JourneySave = preload("res://tools/phase5_seven_journey_save.gd")
const NormalInput = preload("res://tools/phase5_odran_normal_input.gd")

var travel_events := 0
var hostile_hurts := 0
var ring_hurts := 0
var hostile_strikes := 0
var boss_strikes := 0
var threats_seen := {}
var hp_before_hit := 20.0
var velocity_before_hit := Vector3.ZERO
var victory_events := 0
var cleanly_finished := false


func report_errors(errors: Array[String]) -> bool:
    for err in errors:
        print("NORMAL DIAG ", err)
    return errors.is_empty()


func hook_checkpoint() -> void:
    connect_palace_scene()
    game.player.teleported.connect(func(_at: Vector3) -> void: travel_events += 1)
    game.stats.changed.connect(func() -> void:
        if game.stats.health < hp_before_hit:
            velocity_before_hit = game.player.velocity
        hp_before_hit = game.stats.health)
    game.player.hurt.connect(log_pressure_hit)
    hp_before_hit = game.stats.health


func log_pressure_hit() -> void:
    var at: Vector3 = game.player.global_position
    var kick: Vector3 = game.player.velocity - velocity_before_hit
    kick.y = 0.0
    var boss := palace_actor()
    var source := "indeterminado"
    for mob in game.mobs.mobs:
        if not is_instance_valid(mob) or mob.hp <= 0.0:
            continue
        var delta: Vector3 = at - mob.global_position
        delta.y = 0.0
        if delta.length() < 5.0 and delta.length() > 0.02:
            var expected := 3.2 if mob.skeleton else 5.0
            if (kick - delta.normalized() * expected).length() < 0.10:
                source = "esqueleto" if mob.skeleton else "zumbi"
                hostile_hurts += 1
                break
    if source == "indeterminado" and is_instance_valid(boss) and boss.phase == &"ring" and not warn_samples.is_empty():
        var away := radial_delta(at, warn_samples.back().origin)
        if away.length() > 0.02 and (kick - away.normalized() * 4.0).length() < 0.10:
            source = "anel"
            ring_hurts += 1
    print("NORMAL DANO origem=", source, " hp=", snappedf(game.stats.health, 0.01), " impulso=", kick,
        " pés=", at, " fase=", boss.phase if is_instance_valid(boss) else &"fora do duelo")


func approach_pressure() -> bool:
    for cell: Vector3i in TO_PALACE_ALTAR:
        var point := feet(cell)
        var budget := Time.get_ticks_msec() + 3000
        while Time.get_ticks_msec() < budget and not game.stats.dead:
            if steer_to(point, 0.27):
                break
            await physics_frame
        stop_motion()
        if planar(game.player.global_position, point) > 0.48 or game.stats.dead:
            print("NORMAL APROXIMAÇÃO parou em ", game.player.global_position, " alvo=", cell)
            return false
    await ticks(10)
    return not game.stats.dead and game.player.body.on_floor and not game.player.flying and not game.player.in_water


func fight_in_normal(actor: Node3D) -> bool:
    var pilot := NormalInput.new()
    var won := await pilot.fight(self, actor, GARDEN_REGION, feet(ENDING_STRIKE), func() -> bool: return travel_events == 0)
    hostile_strikes = pilot.hostile_strikes
    boss_strikes = pilot.boss_strikes
    threats_seen = pilot.threats_seen
    return won


func checkpoint_entry(expected_sha: String) -> Vector3:
    var entry_manifest := "user://worlds/%s/world.json" % world_id
    var snapshot := FileAccess.get_file_as_bytes(entry_manifest)
    var hash := HashingContext.new()
    if snapshot.is_empty() or hash.start(HashingContext.HASH_SHA256) != OK or hash.update(snapshot) != OK \
            or hash.finish().hex_encode() != expected_sha:
        return Vector3.INF
    var meta: Variant = JSON.parse_string(snapshot.get_string_from_utf8())
    var player: Variant = meta.get("player") if meta is Dictionary else null
    var pos: Variant = player.get("pos") if player is Dictionary else null
    if not pos is Array or pos.size() != 3:
        return Vector3.INF
    for coord: Variant in pos:
        if typeof(coord) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(coord)):
            return Vector3.INF
    var saved := Vector3(pos[0], pos[1], pos[2])
    # Só o plano seco já usado no fim da rota da semente de referência.
    # Não troca posição/rotação do jogador para aceitar outro ponto.
    var foot := feet(GARDEN_ROUTE.back())
    if planar(saved, foot) > 0.42 or absf(saved.y - foot.y) > 0.10:
        return Vector3.INF
    return saved


func entry_is_dry(at: Vector3) -> bool:
    var cell := Vector3i(at.floor())
    var world = game.world
    return world.is_simulation_active(cell.x, cell.z) and world.is_solid(cell.x, cell.y - 1, cell.z) \
        and world.get_block(cell.x, cell.y, cell.z) == Ids.AIR \
        and world.get_block(cell.x, cell.y + 1, cell.z) == Ids.AIR


func run_checkpoint() -> void:
    var arguments := OS.get_cmdline_user_args()
    var expected_sha := arguments[1].strip_edges().to_lower() if arguments.size() == 2 else ""
    var valid_sha := expected_sha.length() == 64
    for digit: String in expected_sha:
        valid_sha = valid_sha and digit in "0123456789abcdef"
    if not result(arguments.size() == 2 and valid_sha and not arguments[0].is_empty() \
            and not arguments[0].contains("/") and not arguments[0].contains("\\") \
            and not arguments[0].begins_with("."),
            "recebe <mundo> <sha256>; não cria nem prepara outro"):
        return
    world_id = arguments[0]
    var saved_entry := checkpoint_entry(expected_sha)
    if not result(saved_entry.is_finite(),
            "manifesto corresponde ao SHA do checkpoint e o pé salvo está no patamar do rito"):
        return
    if not result(await open_scene(), "abre checkpoint em seu pé original, sem teleporte pelo teste"):
        return
    hook_checkpoint()
    if not result(game.difficulty == 2 and game.stats.enabled and not game.creative and not game.stats.dead
            and game.world_id == world_id and game.world._chunk_format == 1
            and game.player.global_position.distance_to(saved_entry) < 0.30 and entry_is_dry(saved_entry)
            and report_errors(JourneySave.live_errors(game, world_id, 6, GARDEN_REGION, true, 0, 2))
            and report_errors(JourneySave.disk_errors(root.get_node("SaveManager"), world_id, 6, GARDEN_REGION, true, Vector3.INF, 0, 2)),
            "Normal/CBT1/v3 com jogador vivo, seis chefes e selos legítimos, rito armado e sem Odran vencido"):
        return
    fixed_trophy_counts = palace_trophy_counts(game.inventory)
    var before := JourneySave.snapshot(game)
    if not result(await approach_pressure() and await wait_palace_pedestal()
            and palace_empty() and not palace_restored(),
            "atravessa o Jardim a pé até o altar original; Odran só aparece ao invocar"):
        return
    var focus := palace_marker().global_position + Vector3.UP * 0.24
    odran.child_entered_tree.connect(on_boss_node_entered)
    if not result(in_reach(focus), "mira nativa tem alcance e linha de visão do altar"):
        return
    await use_at(focus)
    var actor := palace_actor()
    if not result(is_instance_valid(actor) and game.mobs.encounter_actor == actor and count_palace_actors() == 1,
            "clique direito voluntário invoca apenas um Odran"):
        return
    actor.defeated.connect(func() -> void: victory_events += 1)
    if not result(await fight_in_normal(actor) and await wait_palace_restored() and victory_events == 1
            and boss_strikes > 0 and warn_samples.size() > 0 and ring_valid,
            "vitória única pelos controles em Normal; o pórtico reaparece e a coroa é retirada"):
        return
    var at: Vector3 = game.player.global_position
    var pattern := marker_mesh_parts()
    if not result(not game.stats.dead and not game.player.flying and travel_events == 0
            and palace_trophy_counts(game.inventory) == fixed_trophy_counts
            and report_errors(JourneySave.transition_errors(before, JourneySave.snapshot(game)))
            and report_errors(JourneySave.disk_errors(root.get_node("SaveManager"), world_id, 7, GARDEN_REGION, true, Vector3.INF, 0, 2)),
            "sem mortes, voo ou teleporte, a vitória persiste sem consumir selos nem alterar a dificuldade"):
        return
    if not result(await reopen_scene(), "fecha pelo menu e reabre o mesmo save descartável"):
        return
    hook_checkpoint()
    if not result(await wait_palace_restored() and game.player.global_position.distance_to(at) < 0.55
            and palace_copies() == 1 and not pattern.is_empty() and marker_mesh_parts() == pattern
            and palace_empty() and not palace_warning_visible()
            and palace_trophy_counts(game.inventory) == fixed_trophy_counts and travel_events == 0
            and report_errors(JourneySave.live_errors(game, world_id, 7, GARDEN_REGION, true, 0, 2))
            and report_errors(JourneySave.disk_errors(root.get_node("SaveManager"), world_id, 7, GARDEN_REGION, true, at, 0, 2)),
            "mesmo ponto reabre no Normal, pórtico idêntico, sem novo chefe e com seis selos e sete vitórias"):
        return
    cleanly_finished = true


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use uma cópia e um XDG_DATA_HOME descartável sob /tmp.")
        quit(1)
        return
    settings = root.get_node("Settings")
    await run_checkpoint()
    stop_motion()
    result(cleanly_finished, "ensaio final Normal termina com vitória, pórtico e reabertura")
    print("NORMAL FIM passou=", cleanly_finished, " hostis_vistos=", threats_seen.size(),
        " dano_hostil=", hostile_hurts, " dano_anel=", ring_hurts, " golpes_hostil=", hostile_strikes,
        " golpes_odran=", boss_strikes, " avisos=", warn_samples.size(), " vitorias=", victory_events,
        " teletransportes=", travel_events, " falhas=", failures)
    await finish()
