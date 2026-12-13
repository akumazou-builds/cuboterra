extends SceneTree

const Forecast = preload("res://scripts/systems/regional_weather.gd")
var failures := 0


func check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)


func _initialize() -> void:
    run.call_deferred()


func run() -> void:
    var weather = load("res://scripts/systems/weather.gd").new()
    var climate := Forecast.new(121126)
    weather.climate = climate
    check(Forecast.region_at(-1024, -1024) == Forecast.region_at(1023, 1023), "128 por 128 chunks")
    check(Forecast.region_at(-1025, 1024) == Vector2i(-1, 1), "fronteiras negativas e positivas")
    var region := Vector2i(-1, 4)
    var previous := climate.forecast(region)
    var types := {}
    for i in range(-12, 12):
        types[climate.forecast(Vector2i(i, 1))] = true
    check(types.size() > 1 and previous == climate.forecast(region), "variação regional e retorno")
    check(not climate.advance(720.0, 720.0), "primeiro ciclo sem troca")
    check(not climate.advance(119.5, 120.0), "mudança de duração do dia conserva progresso")
    var saved: Dictionary = JSON.parse_string(JSON.stringify(climate.save_state()))
    climate = Forecast.new(121126, saved)
    weather.climate = climate
    check(climate.forecast(region) == previous and climate.period == 0, "retoma previsão após salvar")
    check(climate.advance(0.51, 120.0) and climate.period == 1, "segundo ciclo completo")
    check(weather.set_from_command("neve") and not weather.set_from_command("inválido"), "comando de clima")
    check(not climate.advance(1439.0, 720.0), "comando dura dois ciclos")
    climate = Forecast.new(121126, climate.save_state())
    check(climate.forecast(Vector2i.ZERO) == Forecast.Kind.SNOW and climate.forecast(region) == Forecast.Kind.SNOW, "comando global persiste")
    check(climate.advance(1.01, 720.0) and climate.override_kind == -1, "retorno ao clima natural")
    weather._instance.free()
    weather.free()
    print("WEATHER failures=", failures)
    quit(int(failures > 0))
