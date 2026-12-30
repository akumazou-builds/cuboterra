extends SceneTree
## Previsão da seed de demonstração. Use o mesmo calendário do Godot no site.
const Forecast = preload("res://scripts/systems/regional_weather.gd")
const SPAN := 17
const PERIODS := 64


func _initialize() -> void:
    var forecast := Forecast.new(121126)
    var samples := PackedStringArray()
    for period in PERIODS:
        forecast.period = period
        var values := ""
        for z in SPAN:
            for x in SPAN:
                values += str(forecast.forecast(Vector2i(x-SPAN/2,z-SPAN/2)))
        samples.append(values)
    var file := FileAccess.open("res://web/src/forecast.json",FileAccess.WRITE)
    if file == null:
        quit(1)
        return
    file.store_line(JSON.stringify({"width": Forecast.REGION_WIDTH, "span": SPAN,
        "days": Forecast.PERIOD_DAYS, "periods": samples}, "  "))
    file.close()
    quit()
