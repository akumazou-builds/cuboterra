extends MeshInstance3D
## O aviso e a crista usam o mesmo material local e um único Tween por ataque.
## A geometria e as cores são definidas por cada chefe.

var _ink: ShaderMaterial
var _animation: Tween
var _is_crest := false
var _leaving := false


func _init() -> void:
    hide()
    top_level = true
    cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _enter_tree() -> void:
    _leaving = false


func _exit_tree() -> void:
    _leaving = true
    clear()


func _show_warning(duration: float) -> void:
    if is_finite(duration) and duration > 0.0:
        _animation = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_BOUND).set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
        _animation.tween_method(_set_travel, 0.0, 1.0, duration)
        _animation.finished.connect(_finish_warning, CONNECT_ONE_SHOT)
    # visibility_changed pode cancelar o encontro de forma síncrona.
    show()


func clear() -> void:
    _cancel_tween()
    _set_travel(0.0)
    _set_crest(false)
    hide()


func _cancel_tween() -> void:
    if _animation != null:
        _animation.kill()
        _animation = null


func _finish_warning() -> void:
    _animation = null


func _set_travel(value: float) -> void:
    _ink.set_shader_parameter("travel", value)


func _set_crest(value: bool) -> void:
    if _is_crest != value:
        _is_crest = value
        _ink.set_shader_parameter("crest", value)
