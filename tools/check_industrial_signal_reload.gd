extends SceneTree
## Flancos observados pelo dispensador com controlador, terreno e rede elétrica
## reais. Simula ativação de chunk e reabre entidades em instâncias novas via JSON.
## Drops são observados pelo GameWorld de prova, não inseridos na mochila.
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Stock = preload("res://scripts/systems/industrial_stock.gd")
const Grid = preload("res://scripts/systems/energy_grid.gd")
const Energy = preload("res://scripts/systems/energy_world.gd")

const SOURCE_CHUNK := Vector2i(0, 0)
const RECEIVER_CHUNK := Vector2i(1, 0)
const SWITCH := Vector3i(14, 5, 3)
const CAB_BEFORE := Vector3i(15, 5, 3)
const CAB_AFTER := Vector3i(16, 5, 3)
const DISPENSER := Vector3i(17, 5, 3)
const BATTERY := Vector3i(17, 5, 2)
const LAUNCH := Vector3(18.5, 5.38, 3.5)
const INITIAL := 12

class Drops extends Node3D:
    var events: Array[Dictionary] = []

    func spawn(at: Vector3, id: int, count: int, _durability: int = -1, speed: Vector3 = Vector3.ZERO) -> void:
        events.append({"at": at, "id": id, "count": count, "speed": speed})


class FixtureGame extends Node:
    var drops := Drops.new()

    func industrial_actor_blocked(_cell: Vector3i) -> bool:
        return false


var world
var industry
var energy
var game: FixtureGame
var automation: Script
var checks := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> bool:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)
    return ok


func _wait_until(test: Callable, seconds: float = 2.8) -> bool:
    var end := Time.get_ticks_msec() + roundi(seconds * 1000.0)
    while not test.call() and Time.get_ticks_msec() < end:
        await process_frame
    return test.call()


func _grace(seconds: float = 0.65) -> void:
    var end := Time.get_ticks_msec() + roundi(seconds * 1000.0)
    while Time.get_ticks_msec() < end:
        await process_frame


func _put(cell: Vector3i, id: int) -> bool:
    return world.get_block(cell.x, cell.y, cell.z) == id or world.set_block(cell.x, cell.y, cell.z, id)


func _build(cell: Vector3i, kind: String) -> bool:
    return _put(cell, industry.backing(kind)) and industry.register(cell, kind, 1)


func _wire(saved_industry: Dictionary = {}, saved_energy: Dictionary = {}) -> void:
    energy = Energy.new()
    root.add_child(energy)
    energy.setup(world, saved_energy)
    industry = automation.new()
    root.add_child(industry)
    industry.setup(game, world, energy, saved_industry)


func _fixture() -> bool:
    game = FixtureGame.new()
    root.add_child(game)
    game.add_child(game.drops)
    world = load("res://scripts/voxel/voxel_world.gd").new()
    root.add_child(world)
    world.setup(1557406479, "", 2, false)
    world.set_process(false)
    for key: Vector2i in [SOURCE_CHUNK, RECEIVER_CHUNK]:
        var chunk := Chunk.new(key.x, key.y)
        chunk.allocate()
        chunk.state = 1
        chunk.simulating = true
        world.chunks[key] = chunk
    _wire()
    if not (_build(SWITCH, "switch") and _build(CAB_BEFORE, "cable") and _build(CAB_AFTER, "cable")
            and _build(DISPENSER, "dispenser") and _put(BATTERY, Ids.ENERGY_MODULE)):
        return false
    for ignored in range(Grid.BATTERY):
        energy.cycle(BATTERY)
    var input: Dictionary = industry.get_row(DISPENSER).input
    return Stock.put(input, Ids.COAL, INITIAL) and energy.add_alchemical_charge(BATTERY, INITIAL) == INITIAL


func _values() -> Vector3i:
    var stocked: Dictionary = industry.get_row(DISPENSER).get("input", {})
    return Vector3i(game.drops.events.size(), int(stocked.get(Ids.COAL, 0)), energy.charge_at(BATTERY))


func _describe() -> String:
    return " (saídas, estoque, carga) = " + str(_values())


func _line_is(on: bool) -> bool:
    return bool(industry.get_row(CAB_AFTER).get("level", false)) == on


func _observed_edge(label: String) -> bool:
    if not _check(industry.manual(SWITCH) and await _wait_until(func() -> bool: return _line_is(false)),
        "%s: queda de linha observada" % label):
        return false
    await process_frame
    var before := _values()
    if not _check(industry.manual(SWITCH) and await _wait_until(func() -> bool: return _values().x > before.x),
        "%s: nova subida disparou" % label):
        return false
    await _grace(0.3)
    return _check(_values() == before + Vector3i(1, -1, -1) and _line_is(true),
        "%s: exatamente 1 disparo, 1 item e 1 unidade de carga" % label + _describe())


func _set_chunk(key: Vector2i, enabled: bool) -> void:
    world.chunks[key].simulating = enabled
    if enabled:
        world.simulation_activated.emit(key)
    else:
        world.simulation_deactivated.emit(key)


func _sleep_with_high(key: Vector2i, label: String) -> void:
    var before := _values()
    _set_chunk(key, false)
    await _grace(0.28)
    _check(_values() == before, "%s saiu: não houve ação enquanto um lado dormia" % label + _describe())
    _set_chunk(key, true)
    var live := await _wait_until(func() -> bool: return _line_is(true))
    await _grace()
    _check(live and _values() == before,
        "%s voltou com nível alto mantido: sem replay" % label + _describe())


func _load_baseline(legacy: bool) -> void:
    var saved: Dictionary = industry.save_state()
    if legacy:
        # Formato original: versão 1, somente as linhas de dez campos.
        # Exclui tanto possíveis metadados gerais como extensões por linha.
        var lines: Array = []
        for row: Array in saved.get("cells", []):
            lines.append(row.slice(0, 10))
        saved = {"v": 1, "cells": lines}
    var restored: Variant = JSON.parse_string(JSON.stringify(saved))
    var banks: Variant = JSON.parse_string(JSON.stringify(energy.save_state()))
    var before := _values()
    industry.queue_free()
    energy.queue_free()
    await process_frame
    await process_frame
    _wire(restored, banks)
    var live := await _wait_until(func() -> bool: return _line_is(true))
    await _grace()
    _check(live and industry.get_row(SWITCH).get("level") == true and _values() == before,
        ("save v1 sem bit" if legacy else "save atual") + ": linha alta inicial não dispara nem altera inventário/carga" + _describe())


func _receiver_misses_signal_changes() -> void:
    var before := _values()
    _set_chunk(RECEIVER_CHUNK, false)
    var fell: bool = industry.manual(SWITCH)
    await _grace(0.28)
    _check(fell and industry.get_row(CAB_BEFORE).get("level") == false,
        "fonte muda para baixo enquanto dispensador está offline")
    var rose: bool = industry.manual(SWITCH)
    await _grace(0.28)
    _check(rose and industry.get_row(CAB_BEFORE).get("level") == true and _values() == before,
        "subida não observada enquanto offline não produz ação" + _describe())
    _set_chunk(RECEIVER_CHUNK, true)
    var high := await _wait_until(func() -> bool: return _line_is(true))
    await _grace()
    _check(high and _values() == before, "receptor voltou com nível alto após ciclo offline: sem replay" + _describe())

    before = _values()
    _set_chunk(RECEIVER_CHUNK, false)
    fell = industry.manual(SWITCH)
    await _grace(0.28)
    _set_chunk(RECEIVER_CHUNK, true)
    var low := await _wait_until(func() -> bool: return _line_is(false))
    await _grace()
    _check(fell and low and _values() == before, "receptor voltou em nível baixo: sincroniza sem disparar" + _describe())
    var queued: bool = industry.manual(SWITCH)
    var rose_live := await _wait_until(func() -> bool: return _values().x > before.x)
    await _grace(0.3)
    _check(queued and rose_live and _values() == before + Vector3i(1, -1, -1),
        "apenas a primeira subida depois de voltar em nível baixo dispara, e só uma vez" + _describe())


func _run() -> void:
    root.get_node("Sfx").stop_playback()
    automation = load("res://scripts/systems/industrial_world.gd")
    if not _check(automation != null and automation.can_instantiate() and _fixture(),
        "circuito real usa alavanca/cabo no primeiro chunk e cabo/dispensador/bateria no segundo"):
        quit(1)
        return
    await _grace(0.28)
    _check(_values() == Vector3i(0, INITIAL, INITIAL) and _line_is(false),
        "sem sinal não sai nada nem cai a carga" + _describe())
    var queued: bool = industry.manual(SWITCH)
    var fired := await _wait_until(func() -> bool: return _values().x > 0)
    await _grace(0.3)
    _check(queued and fired and _values() == Vector3i(1, INITIAL - 1, INITIAL - 1) and _line_is(true),
        "primeiro flanco real dispara uma vez" + _describe())
    await _load_baseline(false)
    await _observed_edge("após save atual")
    await _load_baseline(true)
    await _observed_edge("após legado v1")
    await _sleep_with_high(SOURCE_CHUNK, "chunk da fonte")
    await _sleep_with_high(RECEIVER_CHUNK, "chunk do receptor")
    await _receiver_misses_signal_changes()
    var exact := true
    for event: Dictionary in game.drops.events:
        exact = exact and event.id == Ids.COAL and event.count == 1 \
            and Vector3(event.at).is_equal_approx(LAUNCH) and Vector3(event.speed).is_equal_approx(Vector3.RIGHT * 2.0)
    _check(exact and _values().x + _values().y == INITIAL and _values().x + _values().z == INITIAL,
        "ações observadas lançam um carvão na frente e conservam estoques" + _describe())
    root.get_node("Sfx").stop_playback()
    for object in [industry, energy, world, game]:
        object.queue_free()
    await _grace(0.3)
    print("Flancos industriais ao recarregar: %d/%d verificações, %d falhas" % [checks - failures, checks, failures])
    quit(int(failures > 0))
