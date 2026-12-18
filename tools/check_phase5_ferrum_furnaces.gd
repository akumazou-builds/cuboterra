extends "res://tools/check_ardelume_scene.gd"
## Uma partida descartável Sobrevivência/Pacífico em 4.7.2 headless,
## sem --fixed-fps. Só o spawn inicial da fixture é preparado por posição.
## Cada degrau usa o controle nativo. Não é um teste de gráficos em janela.

const RUST_REGION := Vector2i(-2, 4)
const Route = preload("res://tools/phase5_ferrum_furnaces_route.gd")
const WalkInput = preload("res://tools/phase5_ferrum_furnaces_input.gd")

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
    var p := feet(Route.SEAL_APPROACH)
    meta["player"] = {"pos": [p.x, p.y, p.z], "flying": false}
    return saves.save_meta(world_id, meta) and await open_scene()


func ferrum_clean() -> bool:
    var e = game.ferrum_encounter
    return (not is_instance_valid(e.boss) and not is_instance_valid(e.warning)
        and not is_instance_valid(e.pedestal) and not is_instance_valid(e.reward_pedestal) and e.arena.is_empty())


func check_link() -> bool:
    if not result(await ferrum_trail_world(), "abre um único save v3/CBT1 isolado, Sobrevivência/Pacífico"):
        return false
    game.player.teleported.connect(on_ferrum_teleport)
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
    var crossing := WalkInput.new()
    if not result(await crossing.run(self) and ferrum_clean() and teleports == 0,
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
    await finish()
