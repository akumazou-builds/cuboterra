extends Node3D
## A praça reflete os registros dos pedestais. Tocar o sino nunca concede itens.
const Book = preload("res://scripts/living/descent.gd")
static var DATA: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/vigil.json"))
var _chain: MultiMeshInstance3D
var _bell: MultiMeshInstance3D
var _lamps: Dictionary = {}
var _sparks: MultiMeshInstance3D
var _time := 0.0
var _last := 0.0
var _make: Callable


func setup(model: Callable) -> void:
    _make = model
    position = Vector3(DATA.at[0],DATA.at[1],DATA.at[2])
    hide()
    set_process(false)


func _piece(parts: Array) -> MultiMeshInstance3D:
    var piece: MultiMeshInstance3D = _make.call(parts,true)
    piece.reparent(self,false)
    piece.show()
    return piece


func refresh(meta: Dictionary, nearby: bool) -> void:
    if not nearby:
        if visible:
            hide()
            _stop()
        return
    var mask := Book.Rite.mask(meta)
    if not mask:
        hide()
        return
    if _chain == null:
        _chain = _piece(DATA.chain)
    show()
    for i in 6:
        if mask & (1<<i) and not _lamps.has(i):
            var lamp := _piece(DATA.lamps[i][1])
            var at: Array = DATA.lamps[i][0]
            lamp.position = Vector3(at[0],at[1],at[2])
            _lamps[i] = lamp
        if _lamps.has(i):
            _lamps[i].visible = bool(mask & (1<<i))
    if _bell == null and mask==63 and Book.read(meta)[6]==3:
        _bell = _piece(DATA.bell)


func ring() -> bool:
    if not visible or _bell == null or is_processing():
        return false
    if Settings.sky_lanterns and _sparks == null:
        var parts := []
        for s: Array in DATA.sparks:
            parts.append([0,0,0,1,1,1,0,s[6]])
        _sparks = _piece(parts)
        _sparks.custom_aabb = AABB(Vector3(-14,-2,-5),Vector3(28,18,10))
        _sparks.hide()
    _time = 0.
    _last = 0.
    Sfx.play("vigil",-3.)
    set_process(true)
    return true


func _stop() -> void:
    if _bell:
        _bell.rotation.z = 0.
    if _sparks:
        _sparks.hide()
    set_process(false)


func _process(delta: float) -> void:
    _time += delta
    if _time >= DATA.duration:
        _stop()
        return
    if _time - _last < 1./30.:
        return
    _last = _time
    _bell.rotation.z = .53*sin(_time*7.8)*exp(-1.05*_time)
    if _sparks == null:
        return
    _sparks.visible = Settings.sky_lanterns
    if not _sparks.visible:
        return
    for i in DATA.sparks.size():
        var s: Array = DATA.sparks[i]
        var t: float = _time-s[0]
        var u := maxf(0.,t-.65)
        var flight := clampf(t/.65,0.,1.)
        var p := Vector3(s[1]*flight+s[3]*u,s[2]*flight+s[4]*u-3.8*u*u,s[5]*u)
        var size := .14*clampf(1.-u/1.7,0.,1.) if t>0. else 0.
        _sparks.multimesh.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*size),p))
