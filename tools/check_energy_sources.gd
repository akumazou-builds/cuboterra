extends SceneTree
## Verificação local dos eventos de cobertura, vento regional e água vizinha.
## A grade é real; o relógio meteorológico e os dois chunks são controlados.
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Grid = preload("res://scripts/systems/energy_grid.gd")
const WorldEnergy = preload("res://scripts/systems/energy_world.gd")
const Ids = preload("res://scripts/core/ids.gd")

class ClimateProbe extends Node:
    signal energy_wind_changed
    var output := 3
    func wind_output_at(_x: int, _z: int) -> int:
        return output
    func change_wind(next: int) -> void:
        output = next
        energy_wind_changed.emit()

var checks := 0
var faults := 0

func _initialize() -> void:
    run.call_deferred()

func check(ok: bool, label: String) -> void:
    checks += 1
    faults += int(not ok)
    print("PASS " if ok else "FAIL ", label)

func run() -> void:
    var w: Node3D = load("res://scripts/voxel/voxel_world.gd").new()
    root.add_child(w)
    w.setup(121126, "", 2, false)
    w.set_process(false)
    for x in range(2):
        var ch := Chunk.new(x, 0)
        ch.allocate()
        ch.state = 1
        ch.simulating = true
        w.chunks[Vector2i(x, 0)] = ch
    var weather := ClimateProbe.new()
    root.add_child(weather)
    var system := WorldEnergy.new()
    root.add_child(system)
    system.setup(w, {}, weather)
    var wind := Vector3i(3, 64, 4)
    var wind_lamp := wind + Vector3i.RIGHT
    var hydro := Vector3i(15, 64, 8)
    var hydro_lamp := hydro + Vector3i.LEFT
    for p: Vector3i in [wind, wind_lamp, hydro, hydro_lamp]:
        check(w.set_block(p.x, p.y, p.z, Ids.ENERGY_MODULE), "módulo instalado %s" % p)
    for pair: Array in [[wind, Grid.GENERATOR], [hydro, Grid.HYDRO],
            [wind_lamp, Grid.LAMP], [hydro_lamp, Grid.LAMP]]:
        var p: Vector3i = pair[0]
        var dest: int = pair[1]
        for i in range(dest):
            system.cycle(p)
        check(system.role_at(p) == dest, "modo aplicado %s" % p)
    await process_frame
    check(w.get_block(wind_lamp.x, wind_lamp.y, wind_lamp.z) == Ids.ENERGY_LIT, "vento exposto alimenta a lâmpada")
    check(w.get_block(hydro_lamp.x, hydro_lamp.y, hydro_lamp.z) == Ids.ENERGY_MODULE, "hidroeletricidade sem água fica em repouso")
    check(w.set_block(wind.x, wind.y + 2, wind.z, Ids.STONE), "cobertura altera a coluna real")
    await process_frame
    check(w.get_block(wind_lamp.x, wind_lamp.y, wind_lamp.z) == Ids.ENERGY_MODULE, "cobrir coluna corta o vento")
    check(w.set_block(wind.x, wind.y + 2, wind.z, Ids.AIR), "cobertura removida")
    await process_frame
    weather.change_wind(0)
    await process_frame
    check(w.get_block(wind_lamp.x, wind_lamp.y, wind_lamp.z) == Ids.ENERGY_MODULE, "calmaria por evento corta geração")
    weather.change_wind(5)
    await process_frame
    check(w.get_block(wind_lamp.x, wind_lamp.y, wind_lamp.z) == Ids.ENERGY_LIT, "vento regional retorna por evento")
    var intake := hydro + Vector3i.RIGHT
    check(w.set_block(intake.x, intake.y, intake.z, Ids.WATER), "fonte parada junto à turbina")
    await process_frame
    check(w.get_block(hydro_lamp.x, hydro_lamp.y, hydro_lamp.z) == Ids.ENERGY_MODULE, "fonte parada não gera")
    check(w.set_block(intake.x, intake.y, intake.z, Ids.FLOW_FIRST), "água corrente na face do chunk vizinho")
    await process_frame
    check(w.get_block(hydro_lamp.x, hydro_lamp.y, hydro_lamp.z) == Ids.ENERGY_LIT, "corrente liga turbina")
    w.chunks[Vector2i(1, 0)].simulating = false
    w.simulation_deactivated.emit(Vector2i(1, 0))
    await process_frame
    check(w.get_block(hydro_lamp.x, hydro_lamp.y, hydro_lamp.z) == Ids.ENERGY_MODULE, "desativar chunk da água corta o circuito")
    w.chunks[Vector2i(1, 0)].simulating = true
    w.simulation_activated.emit(Vector2i(1, 0))
    await process_frame
    check(w.get_block(hydro_lamp.x, hydro_lamp.y, hydro_lamp.z) == Ids.ENERGY_LIT, "reativar chunk restaura a corrente")
    check(not system.is_ticking(), "circuitos sem armazenamento pendente não mantêm timer")
    system.queue_free()
    weather.queue_free()
    w.queue_free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.30, true, false, true).timeout
    print("Fontes elétricas: %d verificações, %d falhas" % [checks, faults])
    quit(int(faults > 0))
