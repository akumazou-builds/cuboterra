extends "res://tools/check_dona_brota_scene.gd"
## Godot 4.7.2, Sobrevivência/Pacífico e kit de ferro de teste.
## A única posição gravada por esta fixture é o spawn inicial na galeria.
## Todo trajeto/desafio usa movimento, mira, botão direito e ataque normais.
const Rust = preload("res://tools/check_rust_gallery_scene.gd")
const FerrumProgress = preload("res://scripts/core/ferrum_progress.gd")
const FERRUM_REGION := Vector2i(-2, 4)
const TO_ALTAR_APPROACH: Array[Vector3i] = [
    Vector3i(-194,10,568), Vector3i(-193,10,568), Vector3i(-193,9,569),
    Vector3i(-193,9,570), Vector3i(-194,9,570), Vector3i(-195,9,570),
]
const FIRST_PLATE := Vector3i(-192,9,572)
const DODGE := Vector3(-191.5, 9.02, 574.20)
const INSIDE_EDGE := Vector3i(-195,9,571)
const OUTSIDE_EDGE := Vector3i(-195,9,570)

var ferrum_completed := false
var teleports := 0
var deflects := 0
var alerts: Array[Dictionary] = []
var impacts: Array[Dictionary] = []
var feedback_ok := true
var feedback_id := 0
var max_hit := 0.0
var numbered_seen := false


func on_ferrum_teleport(_p: Vector3) -> void:
    teleports += 1


func new_ferrum_world() -> bool:
    var saves = root.get_node("SaveManager")
    world_id = saves.create_world("Ferrúm QA", SEED, Ids.MODE_SURVIVAL, 0, 4)
    if world_id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(world_id)
    var spawn := feet(Rust.RUST_ROUTE.front())
    meta["player"] = {"pos": [spawn.x, spawn.y, spawn.z], "flying": false}
    return saves.save_meta(world_id, meta) and await open_scene()


func walk_ferrum(path: Array[Vector3i], start := 0) -> bool:
    if path.is_empty():
        return false
    for i in range(start, path.size()):
        if not await visit(feet(path[i]), 0.24, 210):
            return false
        if absf(game.player.global_position.y - float(path[i].y)) > 1.15:
            print("FERRUM piso inválido rumo a ", path[i], " de ", game.player.global_position)
            return false
    await ticks(12)
    var at: Vector3 = game.player.global_position
    var want := feet(path.back())
    return planar(at, want) < 0.47 and absf(at.y - want.y) < 0.22         and game.player.body.on_floor and not game.player.flying and not game.player.in_water and not game.stats.dead


func wait_ferrum() -> bool:
    encounter = game.get("ferrum_encounter")
    if not is_instance_valid(encounter):
        return false
    for i in 360:
        if game.root_grotto.theme == &"rust" and game.root_grotto.region == FERRUM_REGION                 and not game.root_grotto.views.is_empty() and is_instance_valid(encounter.pedestal)                 and encounter.duel_bounds.has_volume():
            return true
        await physics_frame
    print("FERRUM sem arena em ", game.player.global_position, " tema=", game.root_grotto.theme)
    return false


func count_ferrum() -> int:
    var total := 0
    for node: Node in encounter.get_children():
        if node.has_signal("impact_at") and not node.is_queued_for_deletion():
            total += 1
    return total


func warning_visible() -> bool:
    return is_instance_valid(encounter.warning) and encounter.warning.is_visible_in_tree()


func arena_terrain() -> PackedByteArray:
    var region := PackedByteArray()
    for z in range(570, 579):
        for x in range(-197, -188):
            for y in range(8, 13):
                region.append(game.world.get_block(x, y, z))
    return region


func has_numbered_mesh() -> bool:
    var board := encounter.warning as MeshInstance3D
    if not is_instance_valid(board) or board.mesh == null or board.mesh.get_surface_count() != 1:
        return false
    var uv: PackedVector2Array = board.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
    var digits := {}
    for tag: Vector2 in uv:
        if floori(tag.y) == 2:
            digits[floori(tag.x)] = true
    return digits.size() == 3 and digits.has(0) and digits.has(1) and digits.has(2)


func alert_ferrum(points: PackedVector3Array, radius: float, duration: float, spacing: float) -> void:
    alerts.append({"points": points.duplicate(), "radius": radius, "duration": duration, "spacing": spacing,
        "t": Time.get_ticks_msec(), "frame": Engine.get_physics_frames(), "pos": game.player.global_position, "hurt": player_hurt_events})
    feedback_ok = feedback_ok and warning_visible()
    if warning_visible():
        var id: int = encounter.warning.get_instance_id()
        feedback_ok = feedback_ok and (feedback_id == 0 or feedback_id == id)
        feedback_id = id
        numbered_seen = numbered_seen or has_numbered_mesh()


func impact_ferrum(index: int, center: Vector3, radius: float) -> void:
    impacts.append({"index": index, "center": center, "radius": radius, "t": Time.get_ticks_msec(),
        "frame": Engine.get_physics_frames(), "pos": game.player.global_position, "hurt": player_hurt_events, "run": alerts.size()})
    print("FERRUM impacto ", index, " em ", center, " jogador=", game.player.global_position,
        " dano=", player_hurt_events)
    # The immediate first impact can precede observer hookup on summon.
    if not alerts.is_empty():
        feedback_ok = feedback_ok and warning_visible() and encounter.warning.get_instance_id() == feedback_id \
            and int(encounter.warning.get("_current")) == index


func deflect_ferrum() -> void:
    deflects += 1


func track_ferrum(actor: Node3D) -> void:
    actor.telegraph.connect(alert_ferrum)
    actor.impact_at.connect(impact_ferrum)
    actor.deflected.connect(deflect_ferrum)


func track_ferrum_on_entry(node: Node) -> void:
    if node.has_signal("impact_at"):
        # Install after the encounter's own signal handlers, before the first
        # attack tick. Our listeners read the resulting scene node state.
        track_ferrum.call_deferred(node)


func wait_alert_after(snapshot: int, limit := 620) -> bool:
    for i in limit:
        if alerts.size() > snapshot:
            return true
        if game.stats.dead:
            return false
        await physics_frame
    return false


func wait_open_guard(actor: Node3D, limit := 220) -> bool:
    for i in limit:
        if actor.phase == &"exposed":
            return true
        if game.stats.dead:
            return false
        await physics_frame
    return false


func swing(actor: Node3D) -> bool:
    stop_motion()
    look_at_point(actor.global_position + Vector3.UP * 1.05)
    if not can_strike(actor):
        return false
    await press("attack")
    return true


func pattern_events(run: int) -> Array[Dictionary]:
    var seq: Array[Dictionary] = []
    for event: Dictionary in impacts:
        if int(event.run) == run:
            seq.append(event)
    return seq


func correct_sequence(seq: Array[Dictionary], alert: Dictionary) -> bool:
    if seq.size() != 3 or alert.points.size() != 3:
        return false
    # The core indexes positions starting at zero; the plate labels are 1–3.
    for i in 3:
        var step: Dictionary = seq[i]
        if step.index != i or not step.center.is_equal_approx(alert.points[i])                 or not is_equal_approx(step.radius, float(alert.radius)):
            return false
        var from_start := float(step.frame - alert.frame) / Engine.physics_ticks_per_second
        var scheduled := float(alert.duration) + float(i) * float(alert.spacing)
        if absf(from_start - scheduled) > 0.05:
            return false
    return seq[0].t < seq[1].t and seq[1].t < seq[2].t


func marked_distance(at: Vector3, alert: Dictionary) -> float:
    var minimum := INF
    for mark: Vector3 in alert.points:
        minimum = minf(minimum, planar(at, mark))
    return minimum


func positive_cycle(actor: Node3D) -> bool:
    var before := player_hurt_events
    if alerts.is_empty() and actor.phase == &"windup":
        if not await wait_open_guard(actor) or not await walk_ferrum([FIRST_PLATE]):
            return false
        before = player_hurt_events
    if not result(not alerts.is_empty() or await wait_alert_after(0), "a primeira sequência observada anuncia as três placas antes de atingir"):
        return false
    var current_run := alerts.size()
    var current: Dictionary = alerts.back()
    if not result(current.points.size() == 3 and planar(current.pos, current.points[0]) <= float(current.radius),
            "controle positivo: jogador está dentro da primeira placa numerada quando o alerta começa"):
        return false
    if not result(await wait_open_guard(actor), "a guarda abre após processar os impactos, sem matar o jogador equipado"):
        return false
    var seq := pattern_events(current_run)
    if not result(correct_sequence(seq, current),
            "os três impactos 1 → 2 → 3 são espaçados e coincidem com as posições anunciadas"):
        return false
    return result(player_hurt_events == before + 1 and planar(seq[0].pos, seq[0].center) <= float(seq[0].radius),
        "ficar sobre a primeira placa gera um dano efetivo, não uma área global")


func dodge_and_strike(actor: Node3D) -> bool:
    if not result(await walk_ferrum([FIRST_PLATE]), "volta com os controles à primeira placa para o ensaio de esquiva"):
        return false
    var prev_alert := alerts.size()
    if not result(await wait_alert_after(prev_alert), "um novo ciclo de alerta inicia com o jogador na zona de risco"):
        return false
    var run := alerts.size()
    var alert: Dictionary = alerts.back()
    var hurt := player_hurt_events
    var guard_before: float = actor.hp
    var deflect_before := deflects
    if not result(await swing(actor) and is_equal_approx(actor.hp, guard_before) and deflects == deflect_before + 1,
            "ataque real mirado durante o aviso acerta a guarda e é rebatido"):
        return false
    var move := await visit(DODGE, 0.16, 90)
    if not result(move and not game.player.flying and not game.player.in_water             and marked_distance(alert.pos, alert) <= float(alert.radius)             and marked_distance(game.player.global_position, alert) > float(alert.radius) + 0.15             and pattern_events(run).is_empty(),
            "esquiva a pé alcança o piso seguro antes do impacto 1, fora dos três círculos"):
        return false
    if not result(await wait_open_guard(actor), "guarda exposta novamente depois da esquiva"):
        return false
    var seq := pattern_events(run)
    if not result(correct_sequence(seq, alert) and player_hurt_events == hurt and not warning_visible(),
            "esquivar mantém zero dano dos três impactos; o aviso é retirado durante a janela de ataque"):
        return false
    for event: Dictionary in seq:
        if not result(marked_distance(event.pos, alert) > float(alert.radius), "pé fora da placa no impacto %s" % (event.index + 1)):
            return false
    if not result(await swing(actor) and actor.hp < guard_before and actor.hp > 0,
            "o mesmo ataque normal agora tira vida do chefe exposto"):
        return false
    max_hit = maxf(max_hit, guard_before - actor.hp)
    return true


func pause_reenter(actor: Node3D) -> bool:
    var id := actor.get_instance_id()
    var hp: float = actor.hp
    if not result(await walk_ferrum([INSIDE_EDGE]), "alcança a soleira interna do duelo antes de sair"):
        return false
    var before_alert := alerts.size()
    if not result(await wait_alert_after(before_alert), "prepara a saída no começo de um aviso verdadeiro"):
        return false
    var before_impact := impacts.size()
    if not result(await walk_ferrum([OUTSIDE_EDGE]), "sai a pé do duelo sem deixar a Galeria Ferruginosa"):
        return false
    await ticks(115)
    if not result(game.root_grotto.theme == &"rust" and not encounter.duel_bounds.has_point(game.player.global_position)             and active_boss() == actor and not actor.is_physics_processing()             and actor.get_instance_id() == id and is_equal_approx(actor.hp, hp)             and impacts.size() == before_impact and not warning_visible(),
            "sair interrompe a sequência e não cria impactos atrasados nem perde o ator ou seu HP"):
        return false
    if not result(await walk_ferrum([INSIDE_EDGE]) and active_boss() == actor             and actor.is_physics_processing() and count_ferrum() == 1 and not is_instance_valid(encounter.pedestal)             and is_equal_approx(actor.hp, hp),
            "voltar à arena reativa a mesma instância, vida preservada e sem duplicar o altar ou chefe"):
        return false
    return true


func finish_ferrum_fight(actor: Node3D) -> bool:
    if not await visit(DODGE, 0.16, 90):
        return false
    await ticks(5)
    var last := -2000
    for i in 4900:
        if FerrumProgress.is_defeated(game.meta, FERRUM_REGION):
            return not game.stats.dead
        if not is_instance_valid(actor) or game.stats.dead:
            break
        if actor.phase == &"exposed" and Time.get_ticks_msec() >= last + 655:
            var before: float = actor.hp
            last = Time.get_ticks_msec()
            if await swing(actor) and is_instance_valid(actor):
                max_hit = maxf(max_hit, before - actor.hp)
        await physics_frame
    print("FERRUM deadline hp=", actor.hp if is_instance_valid(actor) else -1, " jogador=", game.stats.health)
    return false


func ferrum_scene_exit() -> void:
    stop_motion()
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    result(ferrum_completed, "fixture passou por vitória, gravação e reabertura; nenhuma saída antecipada silenciosa")
    print("Ferrúm na cena: ", failures, " falhas; ", alerts.size(), " avisos; ", impacts.size(), " impactos observados")
    quit(int(failures != 0))


func ferrum_trial() -> void:
    if not result(await new_ferrum_world(), "mundo descartável Sobrevivência/Pacífico inicializa no corredor seco"):
        return
    game.player.teleported.connect(on_ferrum_teleport)
    game.player.hurt.connect(on_player_hurt)
    await ticks(10)
    encounter = game.get("ferrum_encounter")
    if not result(is_instance_valid(encounter) and game.root_grotto.views.is_empty() and not is_instance_valid(encounter.pedestal)             and count_ferrum() == 0, "não há chefe, altar ou lote visual fora da Galeria"):
        return
    if not result(await walk_ferrum(Rust.RUST_ROUTE, 1), "entra pela rota natural conhecida, sem teleporte ou edição"):
        return
    if not result(await wait_ferrum(), "tema Galerias Ferruginosas e altar único de desafio disponíveis na região (-2,4)"):
        return
    equip_kit()
    var focus: Vector3 = encounter.pedestal.global_position + Vector3.UP * 0.26
    if not result(count_ferrum() == 0 and not is_instance_valid(game.mobs.encounter_actor)             and not is_instance_valid(game.dona_brota_encounter.boss) and not FerrumProgress.is_defeated(game.meta, FERRUM_REGION),
            "entrar carrega o altar opcional, nunca invoca chefe automaticamente ou chefes de outro tema"):
        return
    if not result(await walk_ferrum(TO_ALTAR_APPROACH) and not encounter.duel_bounds.has_point(game.player.global_position),
            "chega por piso natural ao lado de fora do limiar do altar"):
        return
    await use_at(focus)
    if not result(count_ferrum() == 0 and is_instance_valid(encounter.pedestal),
            "mirar o altar de fora da arena não invoca chefe"):
        return
    if not result(await walk_ferrum([INSIDE_EDGE, FIRST_PLATE]), "entra na arena e pisa na primeira placa a partir do altar"):
        return
    await use_at(game.player.eye_position() + Vector3.UP * 3.0)
    if not result(count_ferrum() == 0 and is_instance_valid(encounter.pedestal),
            "botão direito no ar não ativa o altar"):
        return
    await ticks(28)
    var before_terrain := arena_terrain()
    encounter.child_entered_tree.connect(track_ferrum_on_entry)
    await use_at(focus)
    var actor := active_boss()
    if not result(is_instance_valid(actor) and count_ferrum() == 1 and game.mobs.encounter_actor == actor             and not is_instance_valid(encounter.pedestal) and actor.is_physics_processing(),
            "botão direito mirado invoca exatamente Ferrúm e consome só o altar temporário"):
        return
    if not await positive_cycle(actor):
        return
    if not await dodge_and_strike(actor):
        return
    if not await pause_reenter(actor):
        return
    if not result(await finish_ferrum_fight(actor) and max_hit > 0.0, "vencido pelos controles na janela exposta; jogador sobrevive"):
        return
    await process_frame
    var saves: Node = root.get_node("SaveManager")
    var disk: Dictionary = saves.load_meta(world_id)
    result(FerrumProgress.is_defeated(disk, FERRUM_REGION) and int(disk.get("version", 0)) == 3         and int(disk.get("chunk_format", 1)) == 1 and not is_instance_valid(game.mobs.encounter_actor),
        "vitória gravada na região, no save normal CBT1/v3; vaga de chefes liberada")
    await ticks(165)
    result(count_ferrum() == 0 and not is_instance_valid(encounter.pedestal) and not warning_visible(),
        "queda remove chefe e placas, sem gerar um altar novo")
    result(feedback_ok and feedback_id != 0 and numbered_seen,
        "uma malha traz as três marcações de número; o mesmo nó muda destaque em vez de duplicar efeitos")
    result(arena_terrain() == before_terrain, "duelo não modificou nenhum dos 405 voxels amostrados da arena")
    if not result(await reopen_scene(), "sai pelo menu e reabre o mesmo mundo descartável"):
        return
    encounter = game.get("ferrum_encounter")
    for i in 360:
        if game.root_grotto.theme == &"rust" and not game.root_grotto.views.is_empty():
            break
        await physics_frame
    if not result(game.root_grotto.theme == &"rust" and game.root_grotto.region == FERRUM_REGION             and count_ferrum() == 0 and not is_instance_valid(encounter.pedestal) and not warning_visible()             and FerrumProgress.is_defeated(game.meta, FERRUM_REGION),
            "galeria original reaparece depois de reabrir, vitória mantida sem altar, placas ou respawn"):
        return
    result(arena_terrain() == before_terrain, "os mesmos 405 voxels da arena após reabrir")
    await use_at(focus)
    result(count_ferrum() == 0 and not is_instance_valid(game.mobs.encounter_actor) and teleports == 0,
        "clique no antigo altar não reativa; não houve teleporte na jornada")
    ferrum_completed = true


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    await ferrum_trial()
    await ferrum_scene_exit()
