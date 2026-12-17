extends "res://tools/check_silent_lake_water.gd"
## Controlador de ambientação real, chunks com água/gravidade assentadas,
## sem jogador real, runtime de save ou efeitos de combate.
const Lumelia = preload("res://scripts/voxel/lumelia_plan.gd")
const Controller = preload("res://scripts/systems/root_grotto.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const GARDEN := Vector3(49.5, 21.0, 201.5)
const LUMELIA_REGION := Vector2i(-4, 2)
const CHAMBER := Vector3(-466.5, 11.0, 319.5)

class PlayerSignals extends Node3D:
    signal teleported(at: Vector3)
    signal moved_cell(at: Vector3)


class HudFixture extends Node:
    var messages: Array[String] = []

    func add_message(title: String) -> void:
        messages.append(title)


class OwnerFixture extends Node3D:
    var world: Node3D
    var player := PlayerSignals.new()
    var hud := HudFixture.new()
    var started := true


func _owner(world: Node3D) -> OwnerFixture:
    var owner := OwnerFixture.new()
    owner.world = world
    owner.add_child(owner.player)
    owner.add_child(owner.hud)
    root.add_child(owner)
    return owner


func _hash(world: Node3D) -> PackedByteArray:
    var context := HashingContext.new()
    context.start(HashingContext.HASH_SHA256)
    for ch: RefCounted in world.chunks.values():
        context.update(ch.blocks)
        context.update(ch.top_hard)
        context.update(ch.top_soft)
        context.update(ch.top_occupied)
    return context.finish()


func _capture(ambience: Node3D) -> Dictionary:
    var views := {}
    for key: Vector2i in ambience.views:
        var draw: MeshInstance3D = ambience.views[key]
        views[key] = [draw.get_instance_id(), draw.mesh.get_rid()]
    return views


func _expected_records(ambience: Node3D) -> bool:
    var kinds := {}
    var count := 0
    for key: Vector2i in ambience.sites_by_chunk:
        var base := Vector3i(key.x << 4, 0, key.y << 4)
        for site: Dictionary in ambience.sites_by_chunk[key]:
            var cell: Vector3i = site.cell + base
            var support: Vector3i = cell + Vector3i.DOWN
            if site.support != Vector3i.DOWN or site.support_cell != support or site.dependencies != [
                support, cell, cell + Vector3i.UP, cell + Vector3i.UP * 2]:
                return false
            kinds[site.kind] = true
            count += 1
    return count == Lumelia.MAX_SITES and kinds.size() == Lumelia.KIND_COUNT


func _has_support(ambience: Node3D, key: Vector2i, support: Vector3i) -> bool:
    for site: Dictionary in ambience.sites_by_chunk.get(key, []):
        if site.support_cell == support:
            return true
    return false


func _put(world: Node3D, pos: Vector3i, id: int) -> bool:
    return world.set_block(pos.x, pos.y, pos.z, id)


func _wait_frames(frames: int) -> void:
    for _step in frames:
        await physics_frame


func verify_controller(ambience: Node3D, owner: OwnerFixture) -> void:
    var world := owner.world
    var signals: Array[StringName] = []
    ambience.interior_entered.connect(func(_r: Vector2i, _p: Dictionary) -> void: signals.append(&"roots"))
    ambience.rust_entered.connect(func(_r: Vector2i, _p: Dictionary) -> void: signals.append(&"rust"))
    ambience.cathedral_entered.connect(func(_r: Vector2i, _p: Dictionary) -> void: signals.append(&"crystal"))
    ambience.lake_entered.connect(func(_r: Vector2i, _p: Dictionary) -> void: signals.append(&"lake"))
    ambience.furnace_entered.connect(func(_r: Vector2i, _p: Dictionary) -> void: signals.append(&"furnace"))
    ambience.garden_entered.connect(func(_r: Vector2i, _p: Dictionary) -> void: signals.append(&"garden"))

    var before := _hash(world)
    ambience.start_at(CHAMBER + Vector3.UP * 35.0)
    check(ambience.theme == &"lumelia" and ambience.region == LUMELIA_REGION
        and ambience.views.is_empty() and ambience.local_name().is_empty(),
        "seleciona o plano por região sem criar malhas acima do salão")
    owner.player.moved_cell.emit(CHAMBER)
    if not check(ambience.local_name() == "Jardins de Lumélia" and _expected_records(ambience),
            "salão assentado apresenta sete marcas naturais com três tipos"):
        print("LUMÉLIA observação: ", ambience.plan, " marcas ", ambience.sites_by_chunk)
        return
    var start := _capture(ambience)
    var batched := true
    for key: Vector2i in ambience.views:
        var view: MeshInstance3D = ambience.views[key]
        batched = batched and view.mesh.get_surface_count() == 1 and view.visible \
            and view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    check(batched and start.size() == Lumelia.MAX_CHUNKS and start.size() == ambience.get_child_count()
        and ambience.find_children("*", "Light3D", true, false).is_empty()
        and ambience.find_children("*", "CollisionObject3D", true, false).is_empty()
        and ambience.find_children("*", "Area3D", true, false).is_empty(),
        "um lote estático por chunk, uma superfície, sem sombra, luz, colisão ou gatilho")
    check(signals.is_empty() and owner.hud.messages == ["Jardins de Lumélia"] and _hash(world) == before,
        "anuncia o nome uma vez sem evento de outro chefe e sem alterar os bytes dos chunks")
    await _wait_frames(55)
    owner.player.moved_cell.emit(CHAMBER + Vector3.LEFT)
    await _wait_frames(13)
    check(_capture(ambience) == start and ambience.get_child_count() == start.size()
        and not ambience.is_processing() and not ambience.is_physics_processing(),
        "68 ticks e um passo interno não criam nós, novas malhas ou processamento")

    var key: Vector2i = ambience.sites_by_chunk.keys().front()
    var support: Vector3i = ambience.sites_by_chunk[key].front().support_cell
    var support_id: int = world.get_block(support.x, support.y, support.z)
    var unrelated := support + Vector3i.UP * 7
    var unrelated_before: int = world.get_block(unrelated.x, unrelated.y, unrelated.z)
    check(_put(world, unrelated, Ids.AIR if unrelated_before != Ids.AIR else Ids.STONE)
        and _capture(ambience) == start and _put(world, unrelated, unrelated_before),
        "editar fora das quatro dependências não recria o lote")
    check(_put(world, support, Ids.AIR) and not _has_support(ambience, key, support),
        "minerar o apoio observado remove a instância imediatamente, sem buscar outro piso")
    var kept := true
    for other: Vector2i in start:
        if other != key:
            kept = kept and _capture(ambience).get(other) == start[other]
    check(kept, "a reconstrução não substitui malhas de outros chunks")
    check(_put(world, support, support_id) and _has_support(ambience, key, support),
        "restaurar o bloco exato revalida a marca")
    var crown := support + Vector3i.UP * 3
    check(_put(world, crown, Ids.FLOW_FALLING) and not _has_support(ambience, key, support)
        and _put(world, crown, Ids.AIR) and _has_support(ambience, key, support),
        "fluxo no alto da coluna invalida o prop e o ar limpo restaura")
    await process_frame
    var old_center: Vector2i = world._last_focus_chunk
    world._last_focus_chunk = key + Vector2i(64, 0)
    world._update_simulation(world.chunks[key], key)
    check(not ambience.views.has(key) and not ambience.sites_by_chunk.has(key),
        "evento de desativação remove lote e registros do chunk")
    world._last_focus_chunk = old_center
    world._update_simulation(world.chunks[key], key)
    check(_expected_records(ambience) and ambience.views.has(key), "reativar o chunk recria as mesmas marcas")
    owner.player.teleported.emit(CHAMBER + Vector3.UP * 35.0)
    await process_frame
    check(ambience.views.is_empty() and ambience.get_child_count() == 0 and ambience.local_name().is_empty()
        and signals.is_empty() and _hash(world) == before,
        "sair do salão retira todos os nós sem sinal de combate nem alteração de bytes")
    owner.player.moved_cell.emit(GARDEN)
    check(ambience.theme == &"garden" and signals == [&"garden"],
        "o Jardim Petrificado mantém prioridade e seu sinal existente")


func verify_trial() -> void:
    var trial = load("res://scripts/voxel/voxel_world.gd").new()
    trial.setup(SEED, "user://qa_lumelia_cbt2", 5, false, 1.0, false, 2, Storage.FORMAT_CBT2, 1)
    root.add_child(trial)
    trial.set_process(false)
    var owner := _owner(trial)
    var ambience := Controller.new()
    owner.add_child(ambience)
    ambience.setup(owner)
    ambience.start_at(CHAMBER)
    check(trial._chunk_format == Storage.FORMAT_CBT2 and ambience.theme.is_empty()
        and ambience.plan.is_empty() and ambience.views.is_empty(), "CBT2 não seleciona o novo tema")
    owner.player.moved_cell.emit(GARDEN)
    check(ambience.theme == &"garden" and not ambience.plan.is_empty(), "CBT2 conserva os temas anteriores")
    owner.free()
    trial.free()


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use perfis XDG descartáveis em /tmp.")
        quit(1)
        return
    var generator := Terrain.new(SEED, 1.0, false, 2, 1)
    var garden := Lumelia.plan(generator, LUMELIA_REGION)
    if check(garden.get("center") == Vector3i(-467, 14, 319) and garden.candidates.size() == Lumelia.MAX_SITES,
            "seed de referência encontra o plano original de Lumélia"):
        center = garden.center
        var middle := key_of(center.x, center.z)
        for z in range(middle.y - 1, middle.y + 2):
            for x in range(middle.x - 1, middle.x + 2):
                var key := Vector2i(x, z)
                var generated := Chunk.new(x, z)
                generator.generate_chunk(generated)
                enabled_chunks[key] = generated
                all_keys.append(key)
        var world := world_for_stream()
        for key in all_keys:
            install(world, key, false)
        check(drain(world).x >= 0, "simulação natural termina antes da ambientação")
        var owner := _owner(world)
        var ambience := Controller.new()
        owner.add_child(ambience)
        ambience.setup(owner)
        await verify_controller(ambience, owner)
        owner.free()
        world.free()
    verify_trial()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("lumelia_controller: %d/%d checks" % [checks - failures, checks])
    quit(int(failures > 0))
