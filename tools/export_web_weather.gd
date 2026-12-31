extends SceneTree
## Previsão da seed de demonstração. Use o mesmo calendário do Godot no site.
const Forecast = preload("res://scripts/systems/regional_weather.gd")
const SPAN := 17
const PERIODS := 64


func _initialize() -> void:
    var forecast := Forecast.new(121126)
    var samples := PackedStringArray()
    var winds := PackedStringArray()
    for period in PERIODS:
        forecast.period = period
        var values := ""
        var wind := ""
        for z in SPAN:
            for x in SPAN:
                var region := Vector2i(x-SPAN/2,z-SPAN/2)
                var kind := forecast.forecast(region)
                values += str(kind)
                wind += str(forecast.wind_for(region,kind))
        winds.append(wind)
        samples.append(values)
    var file := FileAccess.open("res://web/src/forecast.json",FileAccess.WRITE)
    if file == null:
        quit(1)
        return
    file.store_line(JSON.stringify({"width": Forecast.REGION_WIDTH, "span": SPAN,
        "days": Forecast.PERIOD_DAYS, "periods": samples, "wind": winds}, "  "))
    file.close()
    quit()
