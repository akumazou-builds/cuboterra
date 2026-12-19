extends SceneTree
## Descarrega separadamente a área do duelo, o selo e sua passagem.
const Ardelume = preload("res://scripts/systems/ardelume_encounter.gd")
const Vitral = preload("res://scripts/systems/vitral_encounter.gd")
const Progress = preload("res://scripts/core/ardelume_progress.gd")
var failures := 0


class Room extends Node3D:
    const Ids = preload("res://scripts/core/ids.gd")
    var meta := {}
    var inventory := preload("res://scripts/player/inventory.gd").new()
    var stats := {"dead": false}
    var saves := 0
    var notices: Array[String] = []
    var hud: Node:
        get:
            return self

    func add_message(text: String) -> void:
        notices.append(text)

    func save_game() -> bool:
        saves += 1
        return true

    func get_block(_x: int, y: int, _z: int) -> int:
        return Ids.STONE if y < 30 else Ids.AIR

    func is_simulation_active(_x: int, _z: int) -> bool:
        return true


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _run() -> void:
    var room := Room.new()
    root.add_child(room)
    var duel := Ardelume.new()
    room.add_child(duel)
    duel.game = room
    duel.world = room
    Progress.record_victory(room.meta, Vector2i.ZERO)
    # Selo em x = 0, acesso em x = -1. A arena termina exatamente em x = 16.
    duel.arena = {"watch": AABB(Vector3(0, 29, 0), Vector3(16, 4, 16))}
    duel._on_enter(Vector2i.ZERO, {"center": Vector3i(10, 30, 6), "radius": 12})
    var original := duel.reward_pedestal
    duel._on_chunk_off(Vector2i.RIGHT)
    _check(is_instance_valid(original) and original == duel.reward_pedestal
        and not duel.arena.is_empty(), "Limite superior exclusivo")
    duel._on_chunk_off(Vector2i.LEFT)
    _check(duel.reward_pedestal == null and not duel.arena.is_empty(),
        "Perder o acesso do selo preserva a arena")
    duel._on_chunk(Vector2i.LEFT)
    var replacement := duel.reward_pedestal
    duel._on_chunk(Vector2i.LEFT)
    _check(is_instance_valid(replacement) and replacement != original
        and duel.reward_pedestal == replacement, "O acesso volta com um único pedestal")
    var origin := replacement.global_position + Vector3(0, 0.4, 2)
    _check(not duel.use_in_view(origin, Vector3.FORWARD, 5.0, {"dist": 0.5})
        and duel.reward_pedestal == replacement, "O selo não atravessa paredes")
    _check(duel.use_in_view(origin, Vector3.FORWARD, 5.0, {})
        and room.inventory.count_of(Room.Ids.ARDELUME_SEAL) == 1
        and room.notices == ["Selo da Brasa recebido."], "Coleta real após recarregar o acesso")
    duel._on_chunk(Vector2i.LEFT)
    await process_frame
    _check(duel.reward_pedestal == null and room.saves == 1
        and not duel.use_in_view(origin, Vector3.FORWARD, 5.0, {}),
        "A vitória não concede outro selo nem agenda um segundo save")
    duel._on_chunk_off(Vector2i.ZERO)
    _check(duel.arena.is_empty() and duel.reward_pedestal == null,
        "O chunk compartilhado limpa arena e selo")
    var cathedral := Vitral.new()
    room.add_child(cathedral)
    cathedral.arena = {"approach": Vector3(-1, 30, 2)}
    cathedral.duel_bounds = AABB(Vector3(0, 29, 0), Vector3(16, 4, 16))
    cathedral._on_chunk_off(Vector2i.LEFT)
    _check(cathedral.arena.is_empty(), "Vitral inclui a passagem além dos limites do duelo")
    room.queue_free()
    await process_frame
    quit(int(failures > 0))
