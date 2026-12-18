extends RefCounted
## Acessórios do mago, incorporados às malhas já existentes de cada pivô.

const MIDNIGHT := Color("#30365e")
const INDIGO := Color("#4d4c87")
const ASTRAL := Color("#6e65b2")
const SHADOW := Color("#292742")
const SILVER := Color("#aec6e6")
const ICE := Color("#8bd5e6")
const PALE := Color("#e2f7fb")
const HEAD_PIVOT := 1.064
const BRIM_TOP := 0.575
const VISUAL_HEIGHT_LIMIT := 2.075


static func decorate(box: Callable, part: String, who: Dictionary, side: int = 0) -> void:
    match part:
        "tronco":
            _mantle(box, clampf(float(who.get("width", 0.46)), 0.36, 0.56))
        "cabeca":
            var model_scale := maxf(0.1, float(who.get("height", 1.68)) / 1.68)
            _hat(box, model_scale)
        "braco":
            _sleeve(box, side)


static func _mantle(box: Callable, width: float) -> void:
    box.call(Vector3(width * .87, .46, .048), Vector3(0.0, .778, .197), MIDNIGHT)
    box.call(Vector3(width * .46, .37, .047), Vector3(0.0, .79, -.190), INDIGO)
    box.call(Vector3(width * .40, .076, .31), Vector3(-width * .30, .985, -.050), ASTRAL)
    box.call(Vector3(width * .37, .067, .30), Vector3(width * .30, .974, -.048), INDIGO)
    box.call(Vector3(.095, .063, .028), Vector3(.005, .936, -.224), SILVER)
    box.call(Vector3(.021, .238, .018), Vector3(-.051, .785, -.220), SILVER.darkened(.16))
    # Constelação simples em relevo, legível no peito mesmo com o chapéu fora do quadro.
    box.call(Vector3(.036, .036, .021), Vector3(.011, .864, -.222), PALE)
    box.call(Vector3(.029, .029, .021), Vector3(.061, .821, -.222), ICE)
    box.call(Vector3(.023, .023, .021), Vector3(.025, .764, -.222), SILVER)


static func _hat(box: Callable, model_scale: float) -> void:
    box.call(Vector3(.628, .048, .55), Vector3(-.019, BRIM_TOP - .024, .011), MIDNIGHT)
    box.call(Vector3(.376, .046, .045), Vector3(-.005, BRIM_TOP + .004, -.252), SILVER)
    # Quatro degraus deslocados. O tamanho do chapéu cede espaço nos adultos mais altos.
    var crown := clampf(VISUAL_HEIGHT_LIMIT / model_scale - HEAD_PIVOT - BRIM_TOP, 0.0, .335)
    if crown <= .001:
        return
    _step(box, crown, 0.00, .35, .434, .438, -.025, .016, INDIGO)
    _step(box, crown, 0.34, .28, .319, .350, .017, .039, ASTRAL)
    _step(box, crown, 0.61, .24, .213, .248, .064, .061, INDIGO.lightened(.19))
    _step(box, crown, 0.84, .16, .120, .153, .108, .078, ASTRAL.lightened(.23))


static func _step(box: Callable, crown: float, start: float, rise: float, width: float,
        depth: float, x: float, z: float, tint: Color) -> void:
    box.call(Vector3(width, crown * rise, depth),
        Vector3(x, BRIM_TOP + crown * (start + rise * .5), z), tint)


static func _sleeve(box: Callable, side: int) -> void:
    if side != -1 and side != 1:
        return
    box.call(Vector3(.183, .064, .230), Vector3(0.0, -.237, -.003), SILVER)
    if side != 1:
        return
    # Cajado preso ao pivô da mão; pedra fria sem luz, física ou material adicional.
    box.call(Vector3(.042, .922, .046), Vector3(.044, -.402, -.120), SHADOW)
    box.call(Vector3(.061, .119, .062), Vector3(.044, -.386, -.120), INDIGO)
    box.call(Vector3(.089, .057, .089), Vector3(.044, .054, -.120), SILVER)
    box.call(Vector3(.104, .154, .095), Vector3(.044, .146, -.120), ICE)
    box.call(Vector3(.067, .048, .060), Vector3(.050, .235, -.124), PALE)
    box.call(Vector3(.065, .048, .062), Vector3(.044, .070, -.120), ASTRAL)
