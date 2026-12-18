extends Node
## Bancadas usam a malha do caldeirão para preservar o esquema de um byte do CBT1.
## Só os caldeirões colocados com o item da bancada entram neste registro.

signal menu_closed

const Ids = preload("res://scripts/core/ids.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const Formulas = preload("res://scripts/systems/brewing_system.gd")
const UI = preload("res://scripts/ui/ui_theme.gd")

const MAX_STATIONS := 128
const WORLD_LIMIT := 1_048_576
const SAVE_VERSION := 1

var _world: Node3D
var _stations: Dictionary[Vector3i, bool] = {}
var _by_chunk: Dictionary[Vector2i, Dictionary] = {}
var _popup: AcceptDialog
var _notice: Label
var _buttons: Dictionary[int, Button] = {}
var _opened := Vector3i.ZERO
var _inventory
var _creative := false


func setup(world: Node3D, state: Dictionary) -> void:
    _world = world
    var rows: Variant = state.get("cells")
    if state.get("version") == SAVE_VERSION and rows is Array:
        for i in range(mini(rows.size(), MAX_STATIONS)):
            var cell: Variant = _decode_cell(rows[i])
            if cell != null and not _stations.has(cell):
                _remember(cell)
    world.block_changed.connect(_on_block_changed)
    world.simulation_activated.connect(_on_chunk_active)


func save_state() -> Dictionary:
    var cells := _stations.keys()
    cells.sort_custom(_before)
    var rows := []
    for cell: Vector3i in cells:
        rows.append([cell.x, cell.y, cell.z])
    return {"version": SAVE_VERSION, "cells": rows}


func has_station(cell: Vector3i) -> bool:
    return (_world != null and _stations.has(cell)
        and _world.get_block(cell.x, cell.y, cell.z) == Ids.POT)


func can_register(cell: Vector3i) -> bool:
    return _stations.size() < MAX_STATIONS and not _stations.has(cell) and _valid_cell(cell)


func register(cell: Vector3i) -> bool:
    if not can_register(cell) or _world.get_block(cell.x, cell.y, cell.z) != Ids.POT:
        return false
    _remember(cell)
    return true


func _remember(cell: Vector3i) -> void:
    _stations[cell] = true
    var key := _chunk_key(cell)
    if not _by_chunk.has(key):
        _by_chunk[key] = {}
    _by_chunk[key][cell] = true


func _forget(cell: Vector3i) -> void:
    if not _stations.erase(cell):
        return
    var key := _chunk_key(cell)
    _by_chunk[key].erase(cell)
    if _by_chunk[key].is_empty():
        _by_chunk.erase(key)


func _on_block_changed(cell: Vector3i, _before: int, id: int) -> void:
    if id != Ids.POT:
        _forget(cell)


func _on_chunk_active(key: Vector2i) -> void:
    if not _by_chunk.has(key):
        return
    # Valide só as bancadas conhecidas no chunk que acaba de carregar.
    for cell: Vector3i in _by_chunk[key].keys():
        var id: int = _world.get_block(cell.x, cell.y, cell.z)
        if id >= 0 and id != Ids.POT:
            _forget(cell)


static func _before(a: Vector3i, b: Vector3i) -> bool:
    return a.x < b.x if a.x != b.x else (a.y < b.y if a.y != b.y else a.z < b.z)


static func _chunk_key(cell: Vector3i) -> Vector2i:
    return Vector2i(cell.x >> 4, cell.z >> 4)


static func _valid_cell(cell: Vector3i) -> bool:
    return cell.y >= 1 and cell.y <= 126 and absi(cell.x) <= WORLD_LIMIT and absi(cell.z) <= WORLD_LIMIT


static func _decode_cell(raw: Variant) -> Variant:
    if not raw is Array or raw.size() != 3:
        return null
    for v: Variant in raw:
        if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(v)) or float(v) != floorf(float(v)) \
                or absf(float(v)) > WORLD_LIMIT:
            return null
    var cell := Vector3i(int(raw[0]), int(raw[1]), int(raw[2]))
    return cell if _valid_cell(cell) else null


func brew_at(cell: Vector3i, inventory, potion_id: int, creative: bool = false) -> bool:
    return has_station(cell) and Formulas.brew(inventory, potion_id, creative)


func open_menu(cell: Vector3i, inventory, creative: bool = false) -> bool:
    if is_instance_valid(_popup) or not has_station(cell):
        return false
    _opened = cell
    _inventory = inventory
    _creative = creative
    _popup = AcceptDialog.new()
    _popup.name = "BrewingMenu"
    _popup.title = "Bancada de poções"
    _popup.ok_button_text = "Fechar"
    _popup.theme = UI.get_theme()
    _popup.process_mode = Node.PROCESS_MODE_ALWAYS
    _popup.confirmed.connect(_close_menu)
    _popup.canceled.connect(_close_menu)
    _popup.close_requested.connect(_close_menu)
    add_child(_popup)

    var body := VBoxContainer.new()
    body.add_theme_constant_override("separation", 10)
    _popup.add_child(body)
    for row: Dictionary in Formulas.formulas():
        var potion_id: int = row["result"]
        var details := VBoxContainer.new()
        body.add_child(details)
        var make: Button = UI.button(String(row["name"]), 0.0, 36.0)
        make.name = "Brew_%d" % potion_id
        make.pressed.connect(_brew_pressed.bind(potion_id))
        details.add_child(make)
        _buttons[potion_id] = make
        var note := UI.label("%s\n%s" % [String(row["description"]), _ingredients_text(row["ingredients"])], 15, UI.TEXT_DIM)
        note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        details.add_child(note)
    _notice = UI.label("Escolha uma poção.", 15, UI.TEXT)
    _notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    body.add_child(_notice)
    _refresh_buttons()
    _popup.popup_centered(Vector2i(550, 360))
    return true


static func _ingredients_text(ingredients: Dictionary) -> String:
    var labels := PackedStringArray()
    for id: int in ingredients:
        labels.append("%d × %s" % [ingredients[id], Items.item_name(id)])
    return "Requer: " + ", ".join(labels)


func _refresh_buttons() -> void:
    var present := has_station(_opened)
    for id: int in _buttons:
        _buttons[id].disabled = not present or not Formulas.can_brew(_inventory, id, _creative)
        _buttons[id].tooltip_text = "Faltam ingredientes ou espaço na mochila." if _buttons[id].disabled else ""


func _brew_pressed(potion_id: int) -> void:
    if brew_at(_opened, _inventory, potion_id, _creative):
        _notice.text = "%s preparada." % Items.item_name(potion_id)
    else:
        _notice.text = "Não foi possível preparar a poção."
    _refresh_buttons()


func _close_menu() -> void:
    if not is_instance_valid(_popup):
        return
    var old := _popup
    _popup = null
    _notice = null
    _inventory = null
    _buttons.clear()
    old.hide()
    old.queue_free()
    menu_closed.emit()
