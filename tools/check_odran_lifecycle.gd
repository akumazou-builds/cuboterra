extends "res://tools/check_brocaco.gd"
## Injeta movimentação e dano para testar ordem de sinais. O percurso a pé
## e o dano normal ficam no teste de cena, sem depender deste estresse.
const GARDEN_REGION := Vector2i(0, 1)
const ARRIVAL := Vector3(51.5, 15.02, 201.5)
const OUTSIDE := Vector3(51.5, 79.0, 201.5)
const Progress = preload("res://scripts/core/odran_progress.gd")
const Ritual = preload("res://scripts/core/odran_ritual_progress.gd")

var encounter: Node3D
var moved_on_sweep := 0
var moved_on_death := 0
var handoff: Node3D


func _await_state(check: Callable, limit: int = 1200) -> bool:
    for i in limit:
        if check.call():
            return true
        await physics_frame
    return false


func _inside_and_summon() -> bool:
    game.player.teleport(ARRIVAL)
    if not await _await_state(func() -> bool: return is_instance_valid(encounter.pedestal)):
        return false
    var approach: Vector3 = encounter.arena.approach
    var altar: Vector3 = encounter.pedestal.global_position
    var inside := (altar - approach) * Vector3(1.0, 0.0, 1.0)
    game.player.teleport(altar + inside.normalized() * 0.65 + Vector3.UP * 0.02)
    await click_at(encounter.pedestal.global_position + Vector3.UP * 0.25)
    return is_instance_valid(encounter.boss) and game.mobs.encounter_actor == encounter.boss


func _switch_during_sweep(_origin: Vector3, _axis: Vector3, _inner: float,
        _outer: float, _half_angle: float, _progress: float) -> void:
    moved_on_sweep += 1
    game.player.teleport(OUTSIDE)


func _on_death(phase: StringName) -> void:
    if phase != &"dead":
        return
    moved_on_death += 1
    game.player.teleport(OUTSIDE)
    handoff = Node3D.new()
    current_scene.add_child(handoff)
    game.mobs.encounter_actor = handoff


func _encounter_empty() -> bool:
    return not is_instance_valid(encounter.boss) and not is_instance_valid(encounter.pedestal) \
        and not is_instance_valid(encounter.warning)


func _finish() -> void:
    if current_scene != null:
        current_scene.queue_free()
    await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    print("Odran ciclo: %d falhas" % failures)
    quit(int(failures != 0))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        verify(false, "use diretórios XDG descartáveis em /tmp")
        quit(1)
        return
    var save = root.get_node("SaveManager")
    id = save.create_world("Ciclo Odran QA", SEED, Ids.MODE_SURVIVAL, 0, 5)
    var meta: Dictionary = save.load_meta(id)
    # Registros de QA, nenhum item físico é colocado na mochila.
    meta["brocaco"] = {"-2,2":"claimed"}
    for key: String in ["dona_brota_seal", "vitral_seal", "barao_seal", "ferrum_seal", "ardelume_seal"]:
        meta[key] = true
    if not Ritual.arm(meta, GARDEN_REGION):
        verify(false, "os seis registros da fixture não abrem o rito")
        quit(1)
        return
    meta["player"] = {"pos":[ARRIVAL.x, ARRIVAL.y, ARRIVAL.z], "flying":false}
    if not save.save_meta(id, meta) or not await open_world():
        verify(false, "mundo descartável abriu")
        await _finish()
        return
    encounter = game.odran_encounter
    if not is_instance_valid(encounter) or not await _inside_and_summon():
        verify(false, "primeira invocação pelo altar real")
        await _finish()
        return
    verify(true, "primeira invocação pelo altar real")
    var health: float = game.stats.health
    var previous: Node3D = encounter.boss
    previous.ring_advanced.connect(_switch_during_sweep, CONNECT_ONE_SHOT)
    if not await _await_state(func() -> bool: return moved_on_sweep == 1, 480):
        verify(false, "emite a frente da coroa")
        await _finish()
        return
    await ticks(20)
    verify(_encounter_empty() and not is_instance_valid(previous) and game.mobs.encounter_actor == null,
        "sair no sinal do arco remove efeitos e libera o ator")
    verify(game.stats.health >= health and not Progress.is_defeated(game.meta, GARDEN_REGION),
        "um avanço cancelado não acerta fora do Jardim nem inventa vitória")
    if not await _inside_and_summon():
        verify(false, "nova invocação depois de abandonar o duelo")
        await _finish()
        return
    verify(true, "nova invocação depois de abandonar o duelo")
    var winner: Node3D = encounter.boss
    if not await _await_state(func() -> bool: return winner.phase == &"exposed", 480):
        verify(false, "a guarda abre na recuperação")
        await _finish()
        return
    winner.phase_changed.connect(_on_death)
    winner.hurt(9999.0, game.player.global_position)
    verify(moved_on_death == 1 and _encounter_empty(), "saída no sinal de derrota libera o encontro original")
    verify(game.mobs.encounter_actor == handoff and handoff != null, "derrota tardia não limpa novo dono do slot")
    game.mobs.encounter_actor = null
    if is_instance_valid(handoff):
        handoff.queue_free()
    await process_frame
    var written: Dictionary = save.load_meta(id)
    verify(Progress.is_defeated(written, GARDEN_REGION) and not Progress.is_defeated(written, Vector2i(1, 1)),
        "salva vitória apenas na região original")
    game.player.teleport(ARRIVAL)
    await ticks(45)
    verify(encounter._interior and _encounter_empty() and is_instance_valid(encounter.restoration)
        and game.started and game.player.input_enabled,
        "Jardim vencido restaura o pórtico e o jogador continua no mundo")
    if is_instance_valid(encounter.restoration):
        var palace: Node3D = encounter.restoration
        var cell := Vector3i(52, 14, 201)
        var prior: int = game.world.get_block(cell.x, cell.y, cell.z)
        var removed: bool = prior == Ids.STONE and game.world.set_block(cell.x, cell.y, cell.z, Ids.AIR)
        await ticks(3)
        verify(removed and encounter.restoration == palace,
            "editar piso distante não remove nem duplica o pórtico restaurado")
        if removed:
            game.world.set_block(cell.x, cell.y, cell.z, prior)
    await _finish()
