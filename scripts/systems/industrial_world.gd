extends Node
## Oficina: cadastros por chunk, sinais por evento e trabalho em timer único.
signal menu_closed
const UI = preload("res://scripts/ui/ui_theme.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Stock = preload("res://scripts/systems/industrial_stock.gd")
const Recipes = preload("res://scripts/systems/industrial_recipes.gd")
const Wires = preload("res://scripts/systems/industrial_signal.gd")
const Hoist = preload("res://scripts/systems/industrial_hoist.gd")
const Piston = preload("res://scripts/systems/industrial_piston.gd")
const Look = preload("res://scripts/systems/industrial_look.gd")
const FACES := [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.UP, Vector3i.DOWN, Vector3i.BACK, Vector3i.FORWARD]
const SOURCES := ["switch", "button", "plate", "inverter", "repeater", "cable"]
const LIMIT := 64
const CRANK_TURNS := 3
const STORAGE := [Ids.CHEST, Ids.BARREL, Ids.CRATE, Ids.CABINET, Ids.BOOKCASE]
const NOWHERE := Vector3i(0, -1, 0)

var _game: Node
var _world: Node3D
var _energy: Node
var _rows: Dictionary = {}
var _active: Dictionary = {}
var _chunks: Dictionary = {}
var _views: Dictionary = {}
var _due: Dictionary = {}
var _timer: Timer
var _signal_queued := false
var _signal_live := false
var _signal_quiet := false
var _motion_devices := 0
var _active_hoists := 0
var _active_cables := 0
var _plate := NOWHERE
var _contact_cell := NOWHERE
var _panel: AcceptDialog
var _panel_body: VBoxContainer
var _panel_cell := NOWHERE

static func backing(kind: String) -> int:
    return Ids.SLAB if kind in ["plate", "cable"] else Ids.ENERGY_MODULE

static func label(kind: String) -> String:
    for id in range(408, 422):
        if Ids.industrial_kind(id) == kind:
            return Items.item_name(id)
    return TranslationServer.translate("Oficina")

static func kit_id(kind: String) -> int:
    for id in range(408, 422):
        if Ids.industrial_kind(id) == kind:
            return id
    return 0

func setup(game: Node, world: Node3D, energy: Node, restored: Dictionary = {}) -> void:
    _game = game
    _world = world
    _energy = energy
    _timer = Timer.new()
    _timer.one_shot = true
    _timer.timeout.connect(_pump)
    add_child(_timer)
    _world.simulation_activated.connect(_activate_chunk)
    _world.simulation_deactivated.connect(_deactivate_chunk)
    _world.block_changed.connect(_block_changed)
    _energy.industrial_supply_changed.connect(_power_changed)
    var cells: Variant = restored.get("cells", [])
    var saved_turns: Variant = restored.get("cranks",{})
    var saved_hoists: Variant = restored.get("pending_hoists", {})
    var saved_dispensers: Variant = restored.get("dispensers", {})
    if restored.get("v",0) == 1 and cells is Array:
        for raw: Variant in cells.slice(0, LIMIT):
            if raw is Array and raw.size() == 10:
                var point := Vector3i(_integer(raw[0], -1048576, 1048576), _integer(raw[1], 0, 127),
                    _integer(raw[2], -1048576, 1048576))
                if point.y <= 0 or point.y >= 127 or absi(point.x) > 1048576 or absi(point.z) > 1048576:
                    continue
                var kind: String = raw[3] if raw[3] is String else ""
                if kit_id(kind) == 0 or _rows.has(point):
                    continue
                _remember(point, kind, clampi(_integer(raw[4], 0, 3), 0, 3))
                var row: Dictionary = _rows[point]
                var recipes := Recipes.recipes(kind)
                row.recipe = clampi(_integer(raw[5], 0, 32), 0, 2 if kind == "repeater" else maxi(0, recipes.size()-1))
                row.input = Stock.sanitize(raw[6])
                row.output = Stock.sanitize(raw[7])
                if kind == "dispenser" and saved_dispensers is Dictionary:
                    var packed: Variant = saved_dispensers.get(_cell_key(point))
                    if packed is Array:
                        var inventory := Inventory.new()
                        for i in mini(9, packed.size()):
                            row.slots[i] = inventory.unpack_slot(packed[i])
                row.extended = raw[8] == true and kind in ["piston", "sticky", "hoist"]
                row.demand = row.extended
                if saved_hoists is Dictionary and kind == "hoist":
                    var pending: Variant = saved_hoists.get(_cell_key(point))
                    if pending is bool:
                        row.demand = pending
                if saved_turns is Dictionary and kind == "hoist":
                    row.crank_turns = maxi(0,_integer(saved_turns.get(_cell_key(point),0),0,CRANK_TURNS-1))
                row.level = raw[9] == true and kind in ["switch","repeater","inverter"]
                if kind == "repeater":
                    row.last_input = row.level
    for key: Vector2i in _chunks.keys():
        if _world.is_simulation_active(key.x * 16, key.y * 16):
            _activate_chunk(key)

static func _integer(value: Variant, low: int, high: int) -> int:
    if (value is int or value is float) and is_finite(value) and value >= low and value <= high and value == int(value):
        return int(value)
    return low-1

static func _chunk(cell: Vector3i) -> Vector2i:
    return Vector2i(cell.x >> 4, cell.z >> 4)

func can_register(cell: Vector3i) -> bool:
    return _rows.size() < LIMIT and not _rows.has(cell) and cell.y > 0 and cell.y < 127 \
        and _world.is_simulation_active(cell.x, cell.z)

func register(cell: Vector3i, kind: String, dir: int) -> bool:
    if kit_id(kind) == 0 or not can_register(cell) or _block(cell) != backing(kind):
        return false
    _remember(cell, kind, clampi(dir, 0, 3))
    _enable(cell)
    return true

func _remember(cell: Vector3i, kind: String, dir: int) -> void:
    _rows[cell] = {"kind":kind, "dir":dir, "input":{}, "output":{}, "recipe":0, "extended":false, "crank_turns":0,
        "level":false, "demand":false, "controlled":false, "last_input":false, "pulse":false,
        "signal_due":0, "signal_live":false, "signal_events":[], "release_due":0, "cooldown_until":0, "message":""}
    if kind == "dispenser":
        _rows[cell].slots = [null, null, null, null, null, null, null, null, null]
    var key := _chunk(cell)
    if not _chunks.has(key):
        _chunks[key] = {}
    _chunks[key][cell] = true

func get_row(cell: Vector3i) -> Dictionary:
    return _rows.get(cell, {})

func kit_at(cell: Vector3i) -> int:
    return kit_id(String(get_row(cell).get("kind", "")))

static func _cell_key(cell: Vector3i) -> String:
    return "%d,%d,%d" % [cell.x,cell.y,cell.z]

func save_state() -> Dictionary:
    var cells: Array = []
    var turns := {}
    var pending_hoists := {}
    var dispensers := {}
    var keys := _rows.keys()
    keys.sort_custom(_before)
    for cell: Vector3i in keys:
        var row: Dictionary = _rows[cell]
        cells.append([cell.x,cell.y,cell.z,row.kind,row.dir,row.recipe,row.input.duplicate(),row.output.duplicate(),
            row.extended,row.level])
        if row.kind == "dispenser":
            dispensers[_cell_key(cell)] = row.slots.map(Inventory.pack_slot)
        if row.kind == "hoist":
            if row.crank_turns > 0:
                turns[_cell_key(cell)] = row.crank_turns
            if row.demand != row.extended:
                pending_hoists[_cell_key(cell)] = row.demand
    var state := {"v":1, "cells":cells}
    if not turns.is_empty():
        state["cranks"] = turns
    if not pending_hoists.is_empty():
        state["pending_hoists"] = pending_hoists
    if not dispensers.is_empty():
        state["dispensers"] = dispensers
    return state

static func _before(a: Vector3i, b: Vector3i) -> bool:
    return a.x < b.x if a.x != b.x else (a.y < b.y if a.y != b.y else a.z < b.z)

func _block(cell: Vector3i) -> int:
    return _world.get_block(cell.x, cell.y, cell.z)

func _activate_chunk(key: Vector2i) -> void:
    for cell: Vector3i in _chunks.get(key, {}).keys():
        if _block(cell) == backing(_rows[cell].kind):
            _enable(cell)
        else:
            _erase(cell, false)
    _queue_signals()

func _deactivate_chunk(key: Vector2i) -> void:
    for cell: Vector3i in _chunks.get(key, {}):
        _disable(cell)
    # Vizinhos de borda já existentes precisam dormir com a outra ponta descarregada.
    _queue_signals()

func _enable(cell: Vector3i) -> void:
    if _active.has(cell):
        return
    var row: Dictionary = _rows[cell]
    _active[cell] = row
    if row.kind in ["piston","sticky","hoist","plate"]:
        _motion_devices += 1
    if row.kind == "hoist":
        _active_hoists += 1
    if row.kind == "cable":
        _active_cables += 1
    _show(cell)
    _wake(cell)
    _queue_signals()

func _disable(cell: Vector3i) -> void:
    var row := get_row(cell)
    if not row.is_empty():
        row.pulse = false
        row.last_input = false
        row.signal_due = 0
        row.signal_events.clear()
        row.release_due = 0
        if row.kind != "switch":
            row.level = false
    if _active.erase(cell):
        if row.get("kind","") in ["piston","sticky","hoist","plate"]:
            _motion_devices -= 1
        if row.get("kind","") == "hoist":
            _active_hoists -= 1
        if row.get("kind","") == "cable":
            _active_cables -= 1
    _due.erase(cell)
    if _views.has(cell):
        _views[cell].queue_free()
        _views.erase(cell)

func _erase(cell: Vector3i, spill: bool) -> void:
    var row := get_row(cell)
    if row.is_empty():
        return
    if row.kind == "dispenser":
        var ui = _game.get("inv_ui")
        if ui != null:
            ui.storage_removed(row.slots)
        if spill:
            for stack: Variant in row.slots:
                if stack != null:
                    _game.drops.spawn(Vector3(cell) + Vector3.ONE * .5, stack.id, stack.count,
                        stack.durability, Vector3.ZERO, stack.protection, stack.art, stack.sharpness, stack.feather_falling, stack.runes)
    if spill:
        for buffer: Dictionary in [row.input, row.output]:
            for id: int in buffer:
                _game.drops.spawn(Vector3(cell)+Vector3.ONE*.5, id, int(buffer[id]))
    _disable(cell)
    var key := _chunk(cell)
    _chunks[key].erase(cell)
    if _chunks[key].is_empty():
        _chunks.erase(key)
    _rows.erase(cell)
    _queue_signals()

func _signal_solid(cell: Vector3i) -> bool:
    return _world.collision_height(cell.x, cell.y, cell.z) >= .99


func _signal_near(cell: Vector3i) -> bool:
    if _active_cables == 0:
        return false
    # Um bloco movido pode ser o piso da subida ou o teto que a corta.
    # Só consulta as células que poderiam ter uma ligação na borda afetada.
    for offset: Vector3i in [Vector3i.ZERO, Vector3i.BACK, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.LEFT]:
        for y: int in [-1, 0, 1]:
            var nearby := cell + offset + Vector3i(0, y, 0)
            if _active.has(nearby) and _active[nearby].kind == "cable":
                return true
    return false


func _block_changed(cell: Vector3i, _old: int, next: int) -> void:
    if _signal_near(cell):
        _queue_signals(true)
    if _rows.has(cell) and next != backing(_rows[cell].kind):
        _erase(cell,true)
    wake_near(cell)
    _wake_above_passage(cell)
    for face: Vector3i in FACES:
        _wake(cell + face*2) # aderente alcança o segundo bloco

func _show(cell: Vector3i) -> void:
    if not _active.has(cell):
        return
    var row: Dictionary = _active[cell]
    var view: MeshInstance3D = _views.get(cell)
    if view == null:
        view = MeshInstance3D.new()
        view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        view.material_override = _world.mat_opaque
        add_child(view)
        view.position = Vector3(cell)+Vector3(.5,0,.5)
        _views[cell] = view
    var sky: bool = _world.sky_exposed(cell.x, cell.y+1, cell.z)
    if row.kind == "cable":
        view.rotation.y = 0.0
        var cable := Look.signal_cable_mesh(_visible_wire_connections(cell), row.level, sky)
        if view.mesh != cable:
            view.mesh = cable
    else:
        view.rotation.y = float(row.dir)*PI*.5
        view.mesh = Look.world_mesh(row.kind, row.extended or row.level, sky, int(row.crank_turns))


## Somente portas do circuito de sinal real, não portas de energia.
func _visible_wire_connections(cell: Vector3i) -> int:
    var mask := 0
    for neighbor: Vector3i in Wires.cable_links(_active, cell, Callable(self, "_signal_solid")):
        var delta := neighbor - cell
        var face := Vector3i(delta.x, 0, delta.z)
        var bit: int
        if face == Vector3i.ZERO:
            bit = 4 if delta.y > 0 else 5
        else:
            var horizontal: int = Look.WIRE_FACES.find(face)
            if horizontal < 0:
                continue
            bit = horizontal + (6 if delta.y > 0 else (10 if delta.y < 0 else 0))
        mask |= 1 << bit
    return mask


func _queue_signals(live := false) -> void:
    # Remontar após save, chunk ou fiação estabelece o nível, não um disparo.
    _signal_live = _signal_live or live
    _signal_quiet = _signal_quiet or not live
    if not _signal_queued:
        _signal_queued = true
        _settle_signals.call_deferred()

func _settle_signals() -> void:
    if not _signal_queued:
        return
    _signal_queued = false
    var live := _signal_live and not _signal_quiet
    _signal_live = false
    _signal_quiet = false
    Wires.recompute_cables(_active, Callable(self, "_signal_solid"))
    for cell: Vector3i in _active:
        var row: Dictionary = _active[cell]
        if row.kind == "cable":
            # A máscara pode mudar sem alterar o nível. A mesma malha fica
            # guardada enquanto vizinhos e potência não mudarem.
            _show(cell)
        elif row.kind == "repeater":
            var incoming := Wires.input_on(_active,cell)
            if incoming != row.last_input:
                row.last_input = incoming
                var edges: Array = row.signal_events
                var deadline := Time.get_ticks_msec() + roundi(Wires.delay_seconds(row.recipe)*1000)
                if edges.size() < 32:
                    edges.append([deadline,incoming,live])
                else:
                    edges[-1][1] = incoming
                    edges[-1][2] = live
                _schedule(cell,int(edges[0][0]))
        elif row.kind == "inverter":
            if Wires.needs_change(_active, cell):
                if row.signal_due == 0:
                    row.signal_due = Time.get_ticks_msec()+150
                row.signal_live = live
                _schedule(cell, row.signal_due)
            else:
                row.signal_due = 0
        elif row.kind in ["piston","sticky","dispenser","hoist"]:
            var signal_input := Wires.connection_input(_active, cell, Wires.direction(row.dir))
            var connected := signal_input > 0
            var high := signal_input == 2
            if row.kind == "dispenser":
                if live and high and not row.last_input:
                    row.pulse = true
                    _wake(cell)
            elif row.kind == "hoist":
                # Reconstruir o circuito não equivale a acionar a porta.
                # O nível mostrado acompanha a rede; só uma borda ao vivo
                # substitui uma decisão manual ou um pedido já gravado.
                if live and high != row.last_input:
                    row.demand = high
                    row.crank_turns = 0
                    _show(cell)
                    if row.demand != row.extended:
                        _wake(cell)
            elif connected or row.controlled:
                row.controlled = connected
                row.demand = high
                if row.demand != row.extended:
                    _wake(cell)
            row.last_input = high

func actor_moved(at: Vector3, grounded: bool) -> void:
    if _motion_devices == 0:
        return
    var near := Vector3i(at.floor())
    if near != _contact_cell:
        var previous := _contact_cell
        _contact_cell = near
        if previous != NOWHERE:
            _wake_above_passage(previous)
            _wake_above_passage(previous+Vector3i.UP)
            # Só os pistões que poderiam ter sido bloqueados por quem saiu de uma célula.
            for y: int in [-1,0,1]:
                for slot: Vector3i in FACES:
                    if slot.y == 0:
                        var width := Vector3i(-slot.z,0,slot.x)
                        for step in range(1,6):
                            for margin in range(-1,2):
                                var machine := previous+Vector3i.UP*y+slot*step+width*margin
                                if get_row(machine).get("kind","") in ["piston","sticky"]:
                                    _wake(machine)
    var cell := Vector3i(floori(at.x), floori(at.y-.06), floori(at.z))
    if not grounded or get_row(cell).get("kind","") != "plate" or absf(at.y-(cell.y+.5)) > .12:
        cell = NOWHERE
    if cell == _plate:
        return
    if _active.has(_plate):
        _level(_plate,false)
    _plate = cell
    if _active.has(cell):
        _level(cell,true)

func _wake_above_passage(cell: Vector3i) -> void:
    if _active_hoists == 0:
        return
    # Altura fixa da guia; pesquisa só vizinhos que podem comandar esta célula.
    for rise in range(1,7):
        for dx in range(-1,2):
            for dz in range(-1,2):
                var point := cell+Vector3i(dx,rise,dz)
                if get_row(point).get("kind","") == "hoist":
                    _wake(point)


func _level(cell: Vector3i, active: bool, live := true) -> void:
    var row: Dictionary = _active[cell]
    if row.level != active:
        # Fecha a leitura inicial da rede antes de um comando real no
        # mesmo frame, sem confundir montagem com o clique do jogador.
        if live and _signal_quiet:
            _settle_signals()
        row.level = active
        _show(cell)
        _queue_signals(live)
        if live and row.kind in ["switch","plate","button"]:
            _sound(cell,"industrial_switch",-17.0,1.04 if active else .88,10.0)

func wake_near(cell: Vector3i) -> void:
    _wake(cell)
    for face: Vector3i in FACES:
        _wake(cell+face)

func _power_changed() -> void:
    for cell: Vector3i in _active:
        _wake(cell)

func _wake(cell: Vector3i) -> void:
    if not _active.has(cell):
        return
    var row: Dictionary = _active[cell]
    var kind: String = row.kind
    if kind in ["bench","press","crusher","hopper"] or (kind in ["sticky","piston","hoist"] and row.extended != row.demand) \
        or (kind == "dispenser" and row.pulse):
        _schedule(cell, maxi(Time.get_ticks_msec()+160,int(row.cooldown_until)))

func _schedule(cell: Vector3i, at: int) -> void:
    if not _due.has(cell) or at < int(_due[cell]):
        _due[cell] = at
    var left := maxf(.015, (int(_due[cell])-Time.get_ticks_msec())*.001)
    if _timer.is_stopped() or _timer.time_left > left:
        _timer.start(left)

func _pump() -> void:
    var now := Time.get_ticks_msec()
    var keys := _due.keys()
    keys.sort_custom(_before)
    for cell: Vector3i in keys:
        if int(_due.get(cell, now+1)) > now or not _active.has(cell):
            continue
        _due.erase(cell)
        var row: Dictionary = _active[cell]
        var kind: String = row.kind
        if kind == "repeater" and not row.signal_events.is_empty():
            while not row.signal_events.is_empty() and int(row.signal_events[0][0]) <= now:
                var edge: Array = row.signal_events.pop_front()
                _level(cell,bool(edge[1]),bool(edge[2]))
            if not row.signal_events.is_empty():
                _schedule(cell,int(row.signal_events[0][0]))
        if row.signal_due > 0:
            if row.signal_due <= now:
                row.signal_due = 0
                if Wires.step(_active, cell):
                    _show(cell)
                    _queue_signals(bool(row.signal_live))
            else:
                _schedule(cell,row.signal_due)
        if row.release_due > 0:
            if row.release_due <= now:
                row.release_due = 0
                _level(cell, false)
            else:
                _schedule(cell,row.release_due)
        if kind in ["bench","press","crusher","hopper"] and now < int(row.cooldown_until):
            _schedule(cell, int(row.cooldown_until))
        elif (kind in ["bench","press","crusher"] and _produce(cell,row)) or (kind == "hopper" and _funnel(cell,row)):
            row.cooldown_until = now+1000
            _due.erase(cell)
            _schedule(cell, row.cooldown_until)
        elif kind == "dispenser" and row.pulse:
            _dispense(cell,row)
        elif kind in ["piston", "sticky"] and row.extended != row.demand:
            _move_piston(cell,row)
        elif kind == "hoist" and row.extended != row.demand:
            _move_hoist(cell,row)
    for at: int in _due.values():
        var left := maxf(.015,(at-Time.get_ticks_msec())*.001)
        if _timer.is_stopped() or left < _timer.time_left:
            _timer.start(left)
    _refresh_panel()

func _produce(cell: Vector3i, row: Dictionary) -> bool:
    var all := Recipes.recipes(row.kind)
    var recipe: Dictionary = all[row.recipe]
    if not Stock.can_make(row.input,row.output,recipe):
        row.message = "Esperando insumos ou espaço na saída."
        return false
    if not _energy.spend_at(cell,int(recipe.cost)):
        row.message = "Sem carga na bateria da rede."
        return false
    Stock.make(row.input,row.output,recipe)
    row.message = tr("Produziu %s.") % tr(String(recipe.name))
    _sound(cell,"machine_work",-18.0,1.0,12.0)
    for face: Vector3i in FACES:
        _wake(cell+face)
    return true

func _solid_actor(cell: Vector3i) -> bool:
    return _game.industrial_actor_blocked(cell)

func _move_piston(cell: Vector3i,row:Dictionary) -> void:
    var direction := Wires.direction(row.dir)
    var extending: bool = row.demand
    if not Piston.apply(_world, cell, direction, extending, row.kind == "sticky", _solid_actor, true):
        row.message = "Curso obstruído."
        return
    if not _energy.spend_at(cell,2):
        row.message = "Sem duas unidades de carga."
        return
    if Piston.apply(_world,cell,direction,extending,row.kind=="sticky",_solid_actor):
        row.extended = extending
        row.message = "Estendido." if extending else "Recolhido."
        _show(cell)
        _sound(cell,"piston_stroke",-13.0,1.0 if extending else .86,16.0)

func _move_hoist(cell: Vector3i, row: Dictionary) -> void:
    var direction: Vector3i = Wires.direction(row.dir)
    var opening: bool = row.demand
    if not Hoist.apply(_world,cell,direction,opening,_solid_actor,true):
        row.message = "Painel incompleto ou passagem obstruída."
        return
    if not _energy.spend_at(cell,6):
        row.message = "O guincho precisa de seis unidades de carga."
        return
    if Hoist.apply(_world,cell,direction,opening,_solid_actor):
        _finish_hoist(cell,row,opening)


## Três ações do jogador armam a catraca; só a última desloca o painel,
## pelo mesmo caminho validado do motor, sem consultar nem gastar bateria.
func crank(cell: Vector3i) -> bool:
    var row: Dictionary = _active.get(cell,{})
    if row.get("kind","") != "hoist":
        return false
    if row.last_input:
        row.message = "Desligue o sinal antes de girar a manivela."
        return false
    row.demand = row.extended
    if row.crank_turns < CRANK_TURNS-1:
        row.crank_turns += 1
        row.message = tr("Manivela armada: %d/%d.") % [row.crank_turns,CRANK_TURNS]
        _show(cell)
        _sound(cell,"crank_click",-12.0,.84+float(row.crank_turns)*.08,13.0)
        return true
    var opening: bool = not row.extended
    var direction: Vector3i = Wires.direction(row.dir)
    if not Hoist.apply(_world,cell,direction,opening,_solid_actor):
        row.message = "Passagem obstruída ou painel incompleto. As voltas foram mantidas."
        return false
    _finish_hoist(cell,row,opening)
    return true


func _finish_hoist(cell: Vector3i, row: Dictionary, opening: bool) -> void:
    row.extended = opening
    row.demand = opening
    row.crank_turns = 0
    row.message = "Painel recolhido." if opening else "Painel baixado."
    _show(cell)
    _sound(cell,"hoist_move",-11.0,.96 if opening else .83,18.0)


func _sound(cell: Vector3i, clip: String, db: float, pitch: float, radius: float) -> void:
    var sfx := get_node_or_null("/root/Sfx")
    if sfx != null:
        sfx.play_effect_at(clip,Vector3(cell)+Vector3.ONE*.5,hash(cell),db,pitch,radius)


func dispenser_slots(cell: Vector3i) -> Array:
    var row := get_row(cell)
    if row.get("kind") != "dispenser":
        return []
    # Versões antigas guardavam até quatro tipos sem ordem ou metadados.
    # A primeira abertura move essas pilhas para espaços livres reais.
    for id: int in row.input.keys():
        while int(row.input.get(id, 0)) > 0 and _put_dispenser(row.slots, id):
            Stock.take(row.input, id)
    return row.slots


static func _put_dispenser(slots: Array, id: int) -> bool:
    var empty := -1
    for i in slots.size():
        var stack: Variant = slots[i]
        if stack == null:
            if empty < 0:
                empty = i
        elif stack.id == id and Stock.accepts_stack(stack) and stack.count < Items.max_stack(id):
            stack.count += 1
            return true
    if empty < 0:
        return false
    slots[empty] = Stack.new(id)
    return true


func _dispenser_fail(row: Dictionary, note: String) -> void:
    row.pulse = false
    row.message = note


func _dispense(cell: Vector3i, row: Dictionary) -> void:
    var slot := -1
    var stack: Variant = null
    for i in row.slots.size():
        if row.slots[i] != null:
            slot = i
            stack = row.slots[i]
            break
    var id: int = stack.id if stack != null else Stock.first(row.input)
    if id == Ids.AIR:
        _dispenser_fail(row, "Sem itens para dispensar.")
        return
    var facing := Wires.direction(row.dir)
    var front := cell + facing
    var old := _block(front)
    if not _world.is_simulation_active(front.x, front.z):
        _dispenser_fail(row, "Saída fora da área ativa.")
        return
    if id in [Ids.BUCKET, Ids.WATER_BUCKET]:
        var fill := id == Ids.BUCKET
        if (fill and old != Ids.WATER) or (not fill and old != Ids.AIR and not Ids.is_flowing_water(old)):
            _dispenser_fail(row, "O balde precisa de uma fonte de água ou de espaço livre.")
            return
        var next: Dictionary = row.input.duplicate()
        var result := Ids.WATER_BUCKET if fill else Ids.BUCKET
        if stack == null and (not Stock.take(next, id) or not Stock.put(next, result)):
            _dispenser_fail(row, "Não há espaço para devolver o balde.")
            return
        # Sem cobrança se o terreno rejeitar a edição, e sem consumar a troca
        # se a rede não tiver energia. O estoque fica consistente em ambos.
        var attempted := [false]
        var payment := func() -> bool:
            attempted[0] = true
            return _energy.spend_at(cell, 1)
        if not _world.set_block(front.x, front.y, front.z, Ids.AIR if fill else Ids.WATER, payment):
            if attempted[0]:
                row.message = "Sem carga na bateria da rede."
            else:
                _dispenser_fail(row, "Saída obstruída.")
            return
        if slot >= 0:
            row.slots[slot] = Stack.new(result)
        else:
            row.input = next
        row.message = "Recolheu a água." if fill else "Colocou uma fonte de água."
    else:
        if (old != Ids.AIR and not (id == Ids.ARROW and Ids.is_water(old))) or (id == Ids.ARROW and _game.mobs == null):
            _dispenser_fail(row, "Saída obstruída.")
            return
        if not _energy.spend_at(cell, 1):
            row.message = "Sem carga na bateria da rede."
            return
        if stack != null:
            stack.count -= 1
            if stack.count <= 0:
                row.slots[slot] = null
        else:
            Stock.take(row.input, id, 1)
        var origin := Vector3(cell) + Vector3.ONE * .5 + Vector3(facing) * .501
        if id == Ids.ARROW:
            _dispenser_arrow(origin, Vector3(facing))
            row.message = "Disparou uma flecha."
        else:
            var outlet := Vector3(front) + Vector3(.5, .38, .5)
            if stack != null:
                _game.drops.spawn(outlet, id, 1, stack.durability, Vector3(facing) * 2.0, stack.protection, stack.art, stack.sharpness, stack.feather_falling, stack.runes)
            else:
                _game.drops.spawn(outlet, id, 1, -1, Vector3(facing) * 2.0)
            row.message = "Soltou um item."
    row.pulse = false
    _sound(cell, "dispenser_click", -15.0, 1.0, 12.0)
    _notify_dispenser(row.slots)


func _notify_dispenser(slots: Array) -> void:
    var ui = _game.get("inv_ui")
    if ui != null:
        ui.storage_changed(slots)


func _dispenser_arrow(origin: Vector3, direction: Vector3) -> void:
    const REACH := 24.0
    const DAMAGE := 5.0
    var obstruction: Dictionary = _world.raycast(origin, direction, REACH, true)
    var distance := float(obstruction.get("dist", REACH))
    var mobs = _game.mobs
    var hit: Dictionary = mobs.raycast_mob(origin, direction, distance)
    var player = _game.player
    if is_instance_valid(player) and not player.spectator and not player.creative and not player.stats.dead:
        var half := float(player.body.half_w)
        var bounds := AABB(player.global_position - Vector3(half, 0, half), Vector3(half * 2.0, player.body.height, half * 2.0))
        var contact: Variant = bounds.intersects_segment(origin, origin + direction * distance)
        if contact != null and (hit.is_empty() or origin.distance_to(contact) < float(hit.dist)):
            player.take_damage(DAMAGE, origin, 2.0)
            mobs.trace_shot(origin, contact)
            return
    if not hit.is_empty():
        distance = float(hit.dist)
        if mobs.animals.has(hit.mob):
            hit.mob.hurt(DAMAGE, origin, true)
        else:
            hit.mob.hurt(DAMAGE, origin)
    mobs.trace_shot(origin, origin + direction * distance)


func _slots(cell:Vector3i)->Array:
    if _world.is_simulation_active(cell.x,cell.z) and _block(cell) in STORAGE:
        return _game.get_chest_slots(cell)
    return []

func _funnel(cell: Vector3i,row:Dictionary)->bool:
    var below := cell + Wires.direction(row.dir)
    var destination: Dictionary = _active.get(below,{})
    var sent := false
    if destination.get("kind") == "dispenser":
        var ids: Array = row.input.keys()
        ids.sort()
        for id: int in ids:
            if _put_dispenser(destination.slots, id):
                Stock.take(row.input, id)
                sent = true
                _wake(below)
                _notify_dispenser(destination.slots)
                break
    elif not destination.is_empty() and not Recipes.recipes(destination.kind).is_empty():
        sent = Stock.move_one(row.input,destination.input)
        if sent:
            _wake(below)
    else:
        sent = _send_to_chest(row.input, _slots(below))
    if sent:
        row.message = "Moveu um item."
        wake_near(below)
        return true
    var above := cell + Vector3i.UP
    var source: Dictionary = _active.get(above,{})
    if not source.is_empty() and Stock.move_one(source.output,row.input):
        _wake(above)
        return true
    var slots := _slots(above)
    for i in slots.size():
        var stack: Variant = slots[i]
        if Stock.accepts_stack(stack) and Stock.put(row.input,stack.id,1):
            stack.count -= 1
            if stack.count == 0:
                slots[i] = null
            return true
    row.message = "Esperando um item acima ou uma saída livre."
    return false

# Tentamos os tipos que realmente cabem; um tipo bloqueado não paralisa o funil.
func _send_to_chest(buffer: Dictionary, slots: Array) -> bool:
    if slots.is_empty():
        return false
    var ids := buffer.keys()
    ids.sort()
    for id: int in ids:
        var empty := -1
        for i in slots.size():
            var stack: Variant = slots[i]
            if stack == null:
                if empty == -1:
                    empty = i
            elif stack.id == id and Stock.accepts_stack(stack) and stack.count < Items.max_stack(id):
                if not Stock.take(buffer,id,1):
                    return false
                stack.count += 1
                return true
        if empty != -1 and Stock.take(buffer,id,1):
            slots[empty] = Stack.new(id,1)
            return true
    return false

func manual(cell: Vector3i) -> bool:
    if not _active.has(cell):
        return false
    var row: Dictionary = _active[cell]
    match row.kind:
        "switch":
            _level(cell,not row.level)
        "button":
            _level(cell,true)
            row.release_due = Time.get_ticks_msec()+750
            _schedule(cell,row.release_due)
        "sticky","piston","hoist":
            if row.kind == "hoist" and row.last_input:
                return false
            row.demand = not row.demand
            _wake(cell)
        "dispenser":
            row.pulse = true
            _wake(cell)
        _:
            return false
    return true

func available_charge(cell: Vector3i) -> int:
    return _energy.available_at(cell) if _active.has(cell) else 0


func open_menu(cell: Vector3i) -> bool:
    if _panel != null or not _active.has(cell):
        return false
    _panel = AcceptDialog.new()
    _panel.theme = UI.get_theme()
    _panel.process_mode = Node.PROCESS_MODE_ALWAYS
    _panel.confirmed.connect(_close)
    _panel.canceled.connect(_close)
    _panel.close_requested.connect(_close)
    _panel_body = VBoxContainer.new()
    _panel.add_child(_panel_body)
    _panel_cell = cell
    add_child(_panel)
    _refresh_panel()
    _panel.popup_centered(Vector2i(483,330))
    return true

func _close() -> void:
    if _panel == null:
        return
    _panel.queue_free()
    _panel = null
    _panel_cell = NOWHERE
    menu_closed.emit()

func _button(line: Control, title: String, execute: Callable) -> Button:
    var button := Button.new()
    button.text = tr(title)
    button.pressed.connect(execute)
    line.add_child(button)
    return button

func _refresh_panel() -> void:
    if _panel == null:
        return
    var row: Dictionary = _active.get(_panel_cell, {})
    if row.is_empty():
        _close()
        return
    var ui: Dictionary = _panel_body.get_meta(&"workshop_panel", {})
    var initial := ui.is_empty()
    if initial:
        ui = _build_workshop_panel(row)
        _panel_body.set_meta(&"workshop_panel", ui)
    var previous: Control = _panel.gui_get_focus_owner()
    _panel.title = label(row.kind)

    var heading := _axis_label(int(row.dir))
    var behind := _axis_label((int(row.dir) + 2) % 4)
    match row.kind:
        "cable":
            _panel_text(ui.facing, tr("Fio de comando · Recebe e transmite pelas seis faces."))
        "repeater", "inverter", "piston", "sticky", "dispenser", "hoist":
            _panel_text(ui.facing, tr("Frente: %s · Entrada de sinal: %s (atrás)") % [heading, behind])
        "switch", "button", "plate":
            _panel_text(ui.facing, tr("Frente: %s · Saída de sinal pela frente") % heading)
        "hopper":
            _panel_text(ui.facing, tr("Entrada acima · Saída de itens: %s (frente)") % heading)
        _:
            _panel_text(ui.facing, tr("Frente: %s · Entrada e saída no estoque interno") % heading)
    _panel_text(ui.message, tr(String(row.message)))
    if ui.has("rotate"):
        ui.rotate.disabled = row.extended
        ui.rotate.tooltip_text = tr("Recolha o mecanismo antes de mudar a frente.") if row.extended else tr("Muda a frente do dispositivo em 90°.")

    if row.kind in SOURCES:
        var status := "%s: %s." % [tr("Sinal na rede") if row.kind == "cable" else tr("Saída de sinal"), _signal_label(row.level)]
        if row.kind in ["repeater", "inverter"]:
            status = tr("Entrada: %s · Saída: %s.") % [_signal_label(Wires.input_on(_active, _panel_cell)), _signal_label(row.level)]
            if row.kind == "repeater":
                ui.delay.text = tr("Atraso do sinal: %d s") % int(Wires.delay_seconds(row.recipe))
                if not row.signal_events.is_empty():
                    status += (" " + tr("Mudança em espera."))
        _panel_text(ui.state, status)
    elif row.kind == "hoist":
        var state := tr("Porta aberta (painel suspenso).") if row.extended else tr("Porta fechada (painel baixado).")
        if row.demand != row.extended:
            state += (" " + tr("Comando pendente: %s.")) % (tr("abrir") if row.demand else tr("fechar"))
        _panel_text(ui.state, state)
        ui.crank.disabled = row.last_input
        ui.manual.disabled = row.last_input
        ui.crank.tooltip_text = tr("O sinal alto tem prioridade.") if row.last_input else tr("Três voltas para mover a porta sem bateria.")
        ui.manual.tooltip_text = tr("O sinal alto tem prioridade.") if row.last_input else tr("Usa seis unidades de carga para mover a porta. Feche o painel para retomar a simulação.")
        var signal_note := tr("Entrada de sinal: %s. Manivela: %d/%d voltas, sem bateria.") % [_signal_label(row.last_input), row.crank_turns, CRANK_TURNS]
        if row.last_input:
            signal_note += (" " + tr("Desligue o sinal para liberar a manivela e o acionamento manual do motor."))
        _panel_text(ui.detail, signal_note)
        _panel_text(ui.charge, _panel_charge_text(6, "por movimento do motor"))
    elif row.kind in ["piston", "sticky"]:
        var stroke := tr("Pistão estendido.") if row.extended else tr("Pistão recolhido.")
        if row.demand != row.extended:
            stroke += (" " + tr("Comando pendente: %s.")) % (tr("estender") if row.demand else tr("recolher"))
        _panel_text(ui.state, tr("%s Entrada de sinal: %s.") % [stroke, _signal_label(row.last_input)])
        _panel_text(ui.charge, _panel_charge_text(2))
    else:
        if row.kind == "dispenser":
            _panel_text(ui.state, tr("Entrada de sinal: %s.%s") % [_signal_label(row.last_input), (" " + tr("Acionamento pendente.")) if row.pulse else ""])
            _panel_text(ui.charge, _panel_charge_text(1))
            return
        if ui.has("recipe"):
            var recipes: Array = ui.recipes
            var selected_recipe := clampi(int(row.recipe), 0, recipes.size() - 1)
            if ui.recipe.selected != selected_recipe:
                ui.recipe.select(selected_recipe)
            var recipe: Dictionary = recipes[selected_recipe]
            _panel_text(ui.detail, tr("Insumos por lote: %s\nResultado: %d × %s.") % [
                _buffer_label(recipe.need), recipe.count, Items.item_name(recipe.out)])
            _panel_text(ui.charge, _panel_charge_text(int(recipe.cost), "por lote"))
        _panel_text(ui.stock, tr("Estoque de entrada: %s\nEstoque de saída: %s") % [
            _buffer_label(row.input), _buffer_label(row.output)])
        var selected: int = _game.interaction.active_slot()
        var held: Variant = _game.inventory.get_stack(selected)
        var may_deposit := Stock.accepts_stack(held) and Stock.can_put(row.input, held.id, 1)
        ui.deposit_one.disabled = not may_deposit
        ui.deposit_many.disabled = not may_deposit
        _set_take_state(ui.take_output, row.output)
        _set_take_state(ui.take_input, row.input)

    if initial or (previous is BaseButton and previous.disabled):
        _focus_panel_later.call_deferred(_panel, _panel_preferred_focus(ui))


func _build_workshop_panel(row: Dictionary) -> Dictionary:
    var scroll := ScrollContainer.new()
    scroll.name = "WorkshopScroll"
    scroll.custom_minimum_size = Vector2(266, 191)
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    scroll.follow_focus = true
    _panel.add_child(scroll)
    _panel_body.reparent(scroll, false)
    _panel_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _panel_body.add_theme_constant_override("separation", 7)
    _panel.get_ok_button().text = tr("Fechar")
    var ui := {
        "facing": _panel_label("Orientation", "", Color("#ebe7d9")),
        "state": _panel_label("DeviceState", "", Color("#c8e6db"), true),
        "message": _panel_label("LastAction", "", Color("#ffd899"), true),
    }
    var settings := HBoxContainer.new()
    settings.add_theme_constant_override("separation", 8)
    _panel_body.add_child(settings)
    if row.kind != "cable":
        ui.rotate = _panel_button(settings, "RotateDevice", "Girar frente (90°)", _rotate)

    if row.kind == "hoist":
        ui.crank = _panel_button(settings, "Crank", "Girar manivela", _use_panel_crank)
        ui.manual = _panel_button(settings, "Manual", "Acionar motor", _use_panel_manual)
        ui.detail = _panel_label("CrankState", "", Color("#f4e5ca"), true)
        ui.charge = _panel_label("BatteryStatus")
        _panel_label("HoistGuide", "Monte o painel 3×3 de 4 a 6 blocos abaixo da viga. Deixe livres os 3 níveis logo abaixo.")
    elif row.kind in ["switch", "button", "piston", "sticky", "dispenser"]:
        var actions := {"switch": "Alternar sinal", "button": "Enviar pulso", "piston": "Mover pistão",
            "sticky": "Mover pistão", "dispenser": "Acionar dispensador"}
        ui.manual = _panel_button(settings, "Manual", actions[row.kind], _use_panel_manual)
        if row.kind in ["piston", "sticky", "dispenser"]:
            ui.charge = _panel_label("BatteryStatus")
        if row.kind == "dispenser":
            _panel_label("DispenserGuide", "Flechas são disparadas; baldes usam a água da frente. Outros itens são ejetados.", Color("#ebe7d9"), true)
    elif row.kind == "repeater":
        ui.delay = _panel_button(settings, "SignalDelay", "Atraso do sinal", _delay)

    if row.kind in SOURCES or row.kind in ["piston", "sticky", "hoist", "dispenser"]:
        return ui

    var recipes := Recipes.recipes(row.kind)
    if not recipes.is_empty():
        _panel_label("RecipeHeading", "Receita ativa", Color("#ebe7d9"))
        var selector := OptionButton.new()
        selector.name = "Recipe"
        selector.accessibility_name = tr("Receita ativa")
        selector.fit_to_longest_item = false
        selector.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
        selector.custom_minimum_size.y = 35
        for recipe: Dictionary in recipes:
            selector.add_item(tr(String(recipe.name)))
        selector.item_selected.connect(_pick_recipe)
        _panel_body.add_child(selector)
        ui.recipe = selector
        ui.recipes = recipes
        ui.detail = _panel_label("RecipeDetails")
        ui.charge = _panel_label("BatteryStatus")
    ui.stock = _panel_label("Stock")
    var moves := GridContainer.new()
    moves.columns = 2
    moves.add_theme_constant_override("h_separation", 8)
    moves.add_theme_constant_override("v_separation", 6)
    _panel_body.add_child(moves)
    ui.deposit_one = _panel_button(moves, "DepositOne", "Depositar 1", _deposit.bind(1))
    ui.deposit_many = _panel_button(moves, "DepositMany", "Depositar até 16", _deposit.bind(16))
    ui.take_output = _panel_button(moves, "TakeOutput", "Pegar saída", _take.bind(false))
    ui.take_input = _panel_button(moves, "TakeInput", "Devolver entrada", _take.bind(true))
    if row.kind == "hopper":
        _panel_label("HopperGuide", "Puxa itens de cima e envia pela frente. Não consome carga.")
    return ui


func _panel_label(key: String, text: String = "", tint: Color = Color("#ebebe5"), live: bool = false) -> Label:
    var node := Label.new()
    node.name = key
    node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    node.add_theme_color_override("font_color", tint)
    if live:
        node.accessibility_live = 1
    _panel_text(node, tr(text))
    _panel_body.add_child(node)
    return node


static func _panel_text(node: Label, text: String) -> void:
    if node.text != text:
        node.text = text
    node.visible = not text.is_empty()


func _panel_button(container: Control, key: String, text: String, action: Callable) -> Button:
    var node := _button(container, text, action)
    node.name = key
    node.custom_minimum_size.y = 35
    node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    return node


static func _axis_label(dir: int) -> String:
    return ["+Z", "+X", "−Z", "−X"][dir]


static func _signal_label(on: bool) -> String:
    return TranslationServer.translate("alto" if on else "baixo")


func _panel_charge_text(cost: int, usage: String = "por acionamento") -> String:
    var text := tr("Consumo: %d %s de carga %s.") % [cost, tr("unidade" if cost == 1 else "unidades"), tr(usage)]
    if has_method("available_charge"):
        var charge := int(call("available_charge", _panel_cell))
        text += " " + tr("Disponível na rede: %d.") % charge
    return text


func _panel_preferred_focus(ui: Dictionary) -> Control:
    for key in ["crank", "recipe", "manual", "delay", "rotate", "take_output", "take_input"]:
        var button: BaseButton = ui.get(key)
        if button != null and not button.disabled:
            return button
    return _panel.get_ok_button()


func _focus_panel_later(dialog: AcceptDialog, control: Control) -> void:
    if (is_instance_valid(dialog) and dialog == _panel and dialog.visible and is_instance_valid(control)
            and control.is_visible_in_tree() and (not control is BaseButton or not control.disabled)):
        control.grab_focus()


func _use_panel_manual() -> void:
    manual(_panel_cell)
    _refresh_panel()

func _use_panel_crank() -> void:
    crank(_panel_cell)
    _refresh_panel()


func _delay() -> void:
    var row: Dictionary = _active[_panel_cell]
    row.recipe = (int(row.recipe)+1)%3
    row.signal_events.clear()
    row.last_input = row.level
    _queue_signals()
    _refresh_panel()

func _rotate() -> void:
    var row: Dictionary = _active[_panel_cell]
    if row.extended:
        return
    row.dir = (int(row.dir)+1)%4
    row.crank_turns = 0
    _show(_panel_cell)
    _queue_signals()
    wake_near(_panel_cell)
    _refresh_panel()

func _pick_recipe(index: int) -> void:
    _active[_panel_cell].recipe = index
    _wake(_panel_cell)
    _refresh_panel()

func _deposit(limit: int) -> void:
    var selected: int = _game.interaction.active_slot()
    var held: Variant = _game.inventory.get_stack(selected)
    var row: Dictionary = _active[_panel_cell]
    if Stock.accepts_stack(held):
        var count := mini(int(held.count),limit)
        while count > 0 and not Stock.can_put(row.input,held.id,count):
            count -= 1
        if count > 0:
            Stock.put(row.input,held.id,count)
            _game.inventory.consume_from_slot(selected,count)
            wake_near(_panel_cell)
    _refresh_panel()

func _first_retrievable(buffer: Dictionary) -> Vector2i:
    var ids := buffer.keys()
    ids.sort()
    for id: int in ids:
        var count := mini(int(buffer[id]), _game.inventory.room_for(id))
        if count > 0:
            return Vector2i(id, count)
    return Vector2i.ZERO

func _set_take_state(button: Button, buffer: Dictionary) -> void:
    var pick := _first_retrievable(buffer)
    button.disabled = pick.y == 0
    if buffer.is_empty():
        button.tooltip_text = tr("Este estoque está vazio.")
    elif button.disabled:
        button.tooltip_text = tr("Sem espaço na mochila para estes itens.")
    else:
        button.tooltip_text = tr("Retirar %d× %s.") % [pick.y, Items.item_name(pick.x)]

func _take(from_input: bool) -> void:
    var row: Dictionary = _active[_panel_cell]
    var buffer: Dictionary = row.input if from_input else row.output
    var pick := _first_retrievable(buffer)
    if pick.y > 0 and Stock.take(buffer, pick.x, pick.y):
        _game.inventory.add_item(pick.x, pick.y)
        row.message = tr("Retirou %d× %s.") % [pick.y, Items.item_name(pick.x)]
        wake_near(_panel_cell)
    _refresh_panel()

func _buffer_label(buffer: Dictionary) -> String:
    var values := PackedStringArray()
    var ids := buffer.keys()
    ids.sort()
    for id: int in ids:
        values.append("%d× %s" % [buffer[id], Items.item_name(id)])
    return ", ".join(values) if not values.is_empty() else tr("vazia")
