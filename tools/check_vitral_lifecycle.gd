extends "res://tools/check_brocaco.gd"
## Injeta posições e dano para testar ownership síncrono; não é um playtest.
const CATHEDRAL := Vector2i(-4, 3)
const ARRIVAL := Vector3(-421.1, 10.01, 424.5)
const OUTSIDE := Vector3(-411.5, 12.01, 424.5)
const Progress = preload("res://scripts/core/vitral_progress.gd")

var encounter: Node3D
var transferred := 0
var handoff: Node3D


func waiting(check: Callable, limit: int = 1200) -> bool:
    for i in limit:
        if check.call():
            return true
        await physics_frame
    return false


func setup_inside() -> bool:
    game.player.teleport(ARRIVAL)
    return await waiting(func() -> bool: return is_instance_valid(encounter.pedestal))


func summon() -> bool:
    if not is_instance_valid(encounter.pedestal):
        return false
    await click_at(encounter.pedestal.global_position + Vector3.UP * 0.28)
    return is_instance_valid(encounter.boss) and game.mobs.encounter_actor == encounter.boss


func pause_discards_pending_click() -> bool:
    look_at_point(encounter.pedestal.global_position + Vector3.UP * 0.28)
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_RIGHT
    click.pressed = true
    root.push_input(click)
    # Ambos os eventos chegam antes do próximo tick físico. O mouse é solto
    # com a cena pausada; retomar não deve executar o clique enfileirado.
    var queued: bool = game.interaction._use_pending
    var escape := InputEventAction.new()
    escape.action = "pause"
    escape.pressed = true
    root.push_input(escape)
    click.pressed = false
    root.push_input(click)
    escape.pressed = false
    root.push_input(escape)
    await ticks(4)
    var held := paused and not is_instance_valid(encounter.boss)
    if paused:
        game._resume()
    await ticks(4)
    return queued and held and is_instance_valid(encounter.pedestal) and not is_instance_valid(encounter.boss)


func check_floor_repair() -> void:
    var broken := {}
    # O plano pode escolher outro patamar natural quando o atual fica inválido.
    for _candidate in 5:
        if encounter.arena.is_empty():
            break
        var at: Vector3 = encounter.arena.boss
        var floor_cell := Vector3i(floori(at.x), floori(at.y) - 1, floori(at.z))
        broken[floor_cell] = game.world.get_block(floor_cell.x, floor_cell.y, floor_cell.z)
        game.world.set_block(floor_cell.x, floor_cell.y, floor_cell.z, Ids.AIR)
    verify(not broken.is_empty() and clear_here(), "piso inválido retira os marcadores do desafio")
    for cell: Vector3i in broken:
        game.world.set_block(cell.x, cell.y, cell.z, broken[cell])
    verify(await waiting(func() -> bool: return is_instance_valid(encounter.pedestal), 30)
        and encounter._interior and encounter.current_region == CATHEDRAL and not is_instance_valid(encounter.boss),
        "restaurar o piso reinstala pedestal sem sair da Catedral ou invocar o chefe")


func clear_here() -> bool:
    return not is_instance_valid(encounter.boss) and not is_instance_valid(encounter.warning) \
        and not is_instance_valid(encounter.pedestal) and encounter.arena.is_empty()


func on_death(phase: StringName) -> void:
    if phase != &"dead":
        return
    transferred += 1
    game.player.teleport(OUTSIDE)
    # Substitui de forma síncrona o dono do slot, como outro encontro faria.
    handoff = Node3D.new()
    current_scene.add_child(handoff)
    game.mobs.encounter_actor = handoff


func finish() -> void:
    if current_scene != null:
        current_scene.queue_free()
    await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("vitral_lifecycle: %d falharam" % failures)
    quit(int(failures != 0))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use perfis XDG descartáveis em /tmp")
        quit(1)
        return
    var save = root.get_node("SaveManager")
    id = save.create_world("Ciclo Vitral QA", SEED, Ids.MODE_SURVIVAL, 0, 5)
    var meta: Dictionary = save.load_meta(id)
    meta["difficulty"] = 0
    meta["difficulty_v2"] = true
    meta["player"] = {"pos":[ARRIVAL.x, ARRIVAL.y, ARRIVAL.z], "flying":false}
    if not save.save_meta(id, meta) or not await open_world():
        verify(false, "mundo descartável abriu")
        await finish()
        return
    encounter = game.vitral_encounter
    if not await setup_inside():
        verify(false, "primeiro duelo encontra o pedestal")
        await finish()
        return
    verify(await pause_discards_pending_click(),
        "clique seguido de pausa antes do tick é descartado ao retomar, sem invocação")
    var approach: Vector3 = encounter.arena.approach
    await stand(approach + Vector3.UP * 0.01)
    var outside_duel: bool = not encounter.duel_bounds.has_point(game.player.global_position)
    verify(outside_duel and not await summon() and is_instance_valid(encounter.pedestal),
        "clique mirando o pedestal de fora do perímetro não invoca chefe")
    await stand(ARRIVAL)
    await check_floor_repair()
    if not await summon():
        verify(false, "primeiro duelo inicia pelo pedestal")
        await finish()
        return
    verify(true, "primeiro duelo inicia pelo pedestal")
    var original: Node3D = encounter.boss
    game.player.teleport(OUTSIDE)
    verify(clear_here() and game.mobs.encounter_actor == null and original.is_queued_for_deletion(),
        "saída da Catedral retira pedestal, aviso e dono imediatamente")
    await ticks(2)
    verify(not is_instance_valid(original), "chefe anterior liberado pelo SceneTree")
    if not await setup_inside() or not await summon():
        verify(false, "retorno pede uma nova invocação")
        await finish()
        return
    verify(true, "retorno pede uma nova invocação")
    var winner: Node3D = encounter.boss
    if not await waiting(func() -> bool: return winner.phase == &"exposed", 360):
        verify(false, "guarda abre antes do dano injetado")
        await finish()
        return
    winner.phase_changed.connect(on_death)
    winner.hurt(10000.0, game.player.global_position)
    verify(transferred == 1 and clear_here(), "morte permite trocar de Catedral durante o sinal")
    verify(game.mobs.encounter_actor == handoff, "callback tardio não limpa o novo dono")
    game.mobs.encounter_actor = null
    await process_frame
    var written: Dictionary = save.load_meta(id)
    verify(Progress.is_defeated(written, CATHEDRAL)
        and not Progress.is_defeated(written, Vector2i(-3, 3)), "salva vitória apenas na região original")
    if is_instance_valid(handoff):
        handoff.queue_free()
    game.player.teleport(ARRIVAL)
    await ticks(30)
    verify(encounter._interior and clear_here(), "Catedral vencida não reinstala pedestal nem faixas de aviso")
    await finish()
