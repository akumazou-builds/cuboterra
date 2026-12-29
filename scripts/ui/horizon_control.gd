extends HBoxContainer
## Um único controle para criação e gráficos. Ao arrastar, atualizar só o
## número até soltar, evitando regerar a fila de páginas a cada pixel.
const UI = preload("res://scripts/ui/ui_theme.gd")
signal chosen(chunks: int)
var slider := HSlider.new()
var _label := UI.label("",16,UI.AMBER) as Label
var _dragging := false


func _init(low: int, high: int, initial: int) -> void:
    slider.name = "HorizonChunks"
    slider.min_value = low
    slider.max_value = high
    slider.step = 1
    slider.custom_minimum_size = Vector2(160,22)
    slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    _label.custom_minimum_size.x = 102
    _label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    add_child(slider)
    add_child(_label)
    reset(initial)
    slider.drag_started.connect(func() -> void: _dragging=true)
    slider.drag_ended.connect(_released)
    slider.value_changed.connect(_update)


func reset(chunks: int) -> void:
    slider.set_value_no_signal(chunks)
    _label.text = tr("%d chunks") % int(slider.value)


func _released(changed: bool) -> void:
    _dragging = false
    if changed:
        chosen.emit(int(slider.value))


func _update(value: float) -> void:
    _label.text = tr("%d chunks") % int(value)
    if not _dragging:
        chosen.emit(int(value))
