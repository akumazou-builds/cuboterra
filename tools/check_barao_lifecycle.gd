extends "res://tools/check_brocaco.gd"
## Injeta movimentação e dano para testar ordem de sinais. O percurso a pé
## e o dano normal ficam no teste de cena, sem depender deste estresse.
const LAKE_REGION := Vector2i(6, -1)
const ARRIVAL := Vector3(825.5, 8.02, -41.5)
const OUTSIDE := Vector3(835.5, 9.02, -41.5)
const Progress = preload("res://scripts/core/barao_progress.gd")

var encounter: Node3D
var moved_on_wave := 0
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
    await click_at(encounter.pedestal.global_position + Vector3.UP * 0.25)
    return is_instance_valid(encounter.boss) and game.mobs.encounter_actor == encounter.boss


func _switch_during_crest(_center: Vector3, _axis: Vector3, _width: float,
        _depth: float, _progress: float) -> void:
    moved_on_wave += 1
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
    print("Barão ciclo: %d falhas" % failures)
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
    id = save.create_world("Ciclo Barão QA", SEED, Ids.MODE_SURVIVAL, 0, 5)
    var meta: Dictionary = save.load_meta(id)
    meta["player"] = {"pos":[ARRIVAL.x, ARRIVAL.y, ARRIVAL.z], "flying":false}
    if not save.save_meta(id, meta) or not await open_world():
        verify(false, "mundo descartável abriu")
        await _finish()
        return
    encounter = game.barao_encounter
    if not is_instance_valid(encounter) or not await _inside_and_summon():
        verify(false, "primeira invocação pelo altar real")
        await _finish()
        return
    verify(true, "primeira invocação pelo altar real")
    var health: float = game.stats.health
    var previous: Node3D = encounter.boss
    previous.crest_advanced.connect(_switch_during_crest, CONNECT_ONE_SHOT)
    if not await _await_state(func() -> bool: return moved_on_wave == 1, 480):
        verify(false, "emite crista durante a onda")
        await _finish()
        return
    await ticks(20)
    verify(_encounter_empty() and not is_instance_valid(previous) and game.mobs.encounter_actor == null,
        "sair no sinal da crista remove efeitos e libera o ator")
    verify(game.stats.health >= health and not Progress.is_defeated(game.meta, LAKE_REGION),
        "uma onda cancelada não acerta fora do lago nem inventa vitória")
    if not await _inside_and_summon():
        verify(false, "nova invocação depois de abandonar o duelo")
        await _finish()
        return
    verify(true, "nova invocação depois de abandonar o duelo")
    var winner: Node3D = encounter.boss
    if not await _await_state(func() -> bool: return winner.phase == &"exposed", 480):
        verify(false, "comporta abre na recuperação")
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
    verify(Progress.is_defeated(written, LAKE_REGION) and not Progress.is_defeated(written, Vector2i(7, -1)),
        "salva vitória apenas na região original")
    game.player.teleport(ARRIVAL)
    await ticks(45)
    verify(encounter._interior and _encounter_empty() and is_instance_valid(encounter.reward_pedestal),
        "lago vencido monta só o pedestal de recompensa, sem altar, ator ou onda")
    await _finish()
