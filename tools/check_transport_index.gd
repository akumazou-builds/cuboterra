extends SceneTree
var failures := 0
var checks := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(value: bool, label: String) -> void:
    print("PASS " if value else "FAIL ", label)
    failures += int(not value)
    checks += 1


func _run() -> void:
    var manager: Node3D = load("res://scripts/systems/mob_manager.gd").new()
    # Testa só o índice local com nós descartáveis; nenhum mundo é aberto.
    root.add_child(manager)
    manager.set_process(false)
    var first := Node3D.new()
    manager.add_child(first)
    first.global_position = Vector3(-2.5, 10.0, -2.5)
    manager.transport_displaced(first, Vector3.ZERO)
    _check(manager._transport_index.is_empty() and manager._transport_cells.is_empty(),
        "mover ator não registrado não cria entrada sem limpeza")
    first.free()

    var regular := Node3D.new()
    manager.add_child(regular)
    manager._track_transport(regular, false)
    regular.global_position = Vector3(-2.5, 10.0, -2.5)
    manager.transport_displaced(regular, Vector3.ZERO)
    _check(manager._transport_index.get(regular) == Vector2i(-1, -1)
        and not manager._transport_cells.has(Vector2i.ZERO), "ator registrado migra entre setores")
    regular.free()
    _check(manager._transport_index.is_empty() and manager._transport_cells.is_empty(),
        "tree_exiting remove entradas normais do índice")

    var stale := Node3D.new()
    manager.add_child(stale)
    stale.global_position = Vector3(-2.5, 10.0, -2.5)
    # Injeção da condição antiga: índice sem o sinal de limpeza.
    manager._index_transport(stale)
    stale.free()
    manager._active_chunk_removed(Vector2i(-1, -1))
    _check(manager._transport_index.is_empty() and manager._transport_cells.is_empty(),
        "descarregar chunk negativo limpa chave antiga liberada, sem erro")
    manager._spawn_timer.free()
    manager.apiary.free()
    manager.free()
    print("ÍNDICE: %d/%d" % [checks - failures, checks])
    quit(int(failures > 0))
