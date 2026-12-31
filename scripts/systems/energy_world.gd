extends Node
## A rede usa apenas módulos conhecidos nos chunks simulados. Sem varrer terreno
## ou processar por quadro: os sinais remontam a topologia e um timer paga a energia.

## Notifica depois de estabilizar a rede. O consumidor pode agendar seu trabalho
## sem testar baterias continuamente; um débito nunca emite o sinal na mesma pilha.
signal industrial_supply_changed

const Ids = preload("res://scripts/core/ids.gd")
const Grid = preload("res://scripts/systems/energy_grid.gd")
const Volume = preload("res://scripts/living/volume.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Look = preload("res://scripts/systems/industrial_look.gd")
const Models = preload("res://scripts/systems/energy_models.gd")
var _models := Models.new()
const MAX_NODES := 128
const TICK_SECONDS := 1.0
const _SAVE_VERSION := 1
const _MAX_COORD := 1048576
const _MODE_LABELS := ["Condutor", "Gerador eólico", "Bateria", "Lâmpada", "Gerador hidrelétrico"]
const _INTAKES := [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.DOWN, Vector3i.UP, Vector3i.BACK, Vector3i.FORWARD]
const _HORIZONTAL := [Vector3i.BACK, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.LEFT]
const _WIND_BLADE_LIMIT := 3
const _NO_HYDRO_CONTACT := Vector3i(0, -9999, 0)

var _world: Node3D
var _weather: Node
var _wake: Timer
var _nodes: Dictionary[Vector3i, Dictionary] = {}
var _by_chunk: Dictionary[Vector2i, Dictionary] = {}
var _active: Dictionary[Vector3i, Dictionary] = {}
var _groups: Dictionary[Vector3i, Array] = {}
var _group_for: Dictionary[Vector3i, Vector3i] = {}
var _open_contacts := {}
var _mounted_wires := {}
var _working: Dictionary[Vector3i, bool] = {}
var _dirty_modes: Dictionary[Vector3i, bool] = {}
var _dirty_charges: Dictionary[Vector3i, bool] = {}
var _dirty_sources: Dictionary[Vector3i, bool] = {}
var _wind: Dictionary[Vector3i, bool] = {}
var _wind_columns: Dictionary = {}
var _water_faces: Dictionary = {}
var _water_chunks: Dictionary = {}
var _darken: Dictionary[Vector3i, bool] = {}
var _visual_write: Dictionary[Vector3i, bool] = {}
var _wire_views: Dictionary[Vector3i, MeshInstance3D] = {}
var _wire_levels: Dictionary[Vector3i, bool] = {}
var _topology_dirty := false
var _settle_pending := false
var _processing_supply := false
var _supply_changed := false


func setup(voxel_world: Node3D, restored: Dictionary, weather_system: Node = null) -> void:
    if _world != null or voxel_world == null:
        return
    add_child(_models)
    _world = voxel_world
    _weather = weather_system
    if _weather != null:
        _weather.energy_wind_changed.connect(_on_wind_changed)
    _wake = Timer.new()
    _wake.one_shot = true
    _wake.timeout.connect(_on_tick)
    add_child(_wake)
    _restore(restored)
    _world.block_changed.connect(_on_block_changed)
    _world.simulation_activated.connect(_on_activate)
    _world.simulation_deactivated.connect(_on_deactivate)
    # Também permite setup após os chunks iniciais, sem percorrer chunks vazios.
    for key: Vector2i in _by_chunk.keys():
        if _world.is_simulation_active(key.x * 16, key.y * 16):
            _on_activate(key)


# A planta só configura módulos físicos existentes, nunca substitui as
# funções ou cargas que um jogador já gravou.
func register_layout(rows: Array) -> void:
    for row: Array in rows:
        var p := Vector3i(row[0],row[1],row[2])
        if row[3]==Grid.WIRE:
            _mounted_wires[p] = true
        if _nodes.has(p) or not _world.is_simulation_active(p.x,p.z):
            continue
        if _is_module(_world.get_block(p.x,p.y,p.z)) and _remember(p,int(row[3])):
            _enable(p)


func open_contact(cell: Vector3i, opened: bool) -> void:
    if opened:
        _open_contacts[cell] = true
        _models.remove(cell)
        _remove_wire_view(cell)
    else:
        _open_contacts.erase(cell)
    _topology_dirty = true
    _queue_settle()


func toggle_wire(cell: Vector3i) -> String:
    if not _active.has(cell) or _mounted_wires.has(cell) or role_at(cell)!=Grid.WIRE:
        return ""
    var workshop := get_parent().get_node_or_null("IndustrialWorkshop")
    if workshop != null and workshop.kit_at(cell)>0:
        return ""
    var opened := not _open_contacts.has(cell)
    open_contact(cell, opened)
    return tr("Condutor · circuito aberto") if opened else tr("Condutor · circuito fechado")


func cycle(cell: Vector3i) -> String:
    if not _valid_cell(cell) or _world == null or not _world.is_simulation_active(cell.x, cell.z):
        return tr("Módulo fora da área ativa.")
    if not _is_module(_world.get_block(cell.x, cell.y, cell.z)):
        return ""
    if not _nodes.has(cell):
        if not _remember(cell):
            return tr("Limite de %d módulos no mundo. Este condutor está inativo.") % MAX_NODES
        _enable(cell)
    if _open_contacts.has(cell):
        return toggle_wire(cell)
    var row: Dictionary = _nodes[cell]
    var previous := int(row.role)
    var next := (previous + 1) % _MODE_LABELS.size()
    if row.has("assembly_face"):
        if previous not in [Grid.WIRE, Grid.BATTERY]:
            return describe(cell)
        next = Grid.BATTERY if previous == Grid.WIRE else Grid.WIRE
    _unwatch_source(cell, previous)
    row.role = next
    if previous == Grid.WIRE or next == Grid.WIRE or previous == Grid.BATTERY or next == Grid.BATTERY:
        _supply_changed = true
    row.charge = 0
    row.erase("output")
    row.erase("hydro_intake")
    row.erase("hydro_contact")
    row.erase("hydro_flow")
    row.erase("hydro_run")
    _watch_source(cell, next)
    _dirty_modes[cell] = true
    if next != Grid.LAMP:
        _darken[cell] = true
    _queue_settle()
    if next == Grid.GENERATOR or next == Grid.HYDRO:
        return tr("Módulo elétrico: %s · produção %d/s") % [tr(_MODE_LABELS[next]), _read_output(cell, next)]
    return tr("Módulo elétrico: %s") % tr(_MODE_LABELS[next])


## New parts have explicit roles. Old saves and generated layouts lack the
## assembly metadata, and retain their original complete generators.
func configure_device(cell: Vector3i, role: int, face: int) -> bool:
    if _world == null or not _valid_cell(cell) or not _world.is_simulation_active(cell.x, cell.z):
        return false
    if role not in [Grid.WIRE, Grid.BATTERY, Grid.GENERATOR, Grid.HYDRO, Grid.LAMP] or face < 0 or face >= 4:
        return false
    if not _world.build_height(cell.y) or not _is_module(_world.get_block(cell.x,cell.y,cell.z)) or _mounted_wires.has(cell):
        return false
    if not _nodes.has(cell) and not _remember(cell):
        return false
    var row: Dictionary = _nodes[cell]
    # This operation is for newly placed conductors only. It cannot refill a
    # previously configured rotor, replace its role, or discard saved blades.
    if row.has("assembly_face") or row.role != Grid.WIRE or row.charge != 0:
        return false
    if _active.has(cell):
        _unwatch_source(cell, int(row.role))
    row.role = role
    row.assembly_face = face
    row.blades = 0
    row.paid_blades = 0
    row.erase("output")
    row.erase("hydro_intake")
    row.erase("hydro_contact")
    row.erase("hydro_flow")
    row.erase("hydro_run")
    if not _active.has(cell):
        _enable(cell)
    else:
        _watch_source(cell, role)
    _dirty_modes[cell] = true
    _supply_changed = true
    _queue_settle()
    return true


func assembly_face(cell: Vector3i) -> int:
    return int(_nodes.get(cell, {}).get("assembly_face", -1))


func blade_count(cell: Vector3i) -> int:
    if role_at(cell) != Grid.GENERATOR:
        return 0
    return int(_nodes[cell].get("blades", _WIND_BLADE_LIMIT))


func paid_blades(cell: Vector3i) -> int:
    if role_at(cell) != Grid.GENERATOR:
        return 0
    return int(_nodes[cell].get("paid_blades", 0))


func device_item(cell: Vector3i) -> int:
    if assembly_face(cell) < 0:
        return 0
    match role_at(cell):
        Grid.GENERATOR: return Ids.WIND_GENERATOR
        Grid.HYDRO: return Ids.HYDRO_GENERATOR
        Grid.LAMP: return Ids.ELECTRIC_LAMP
    return 0


func install_blade(cell: Vector3i, creative := false) -> bool:
    if not _active.has(cell) or assembly_face(cell) < 0 or role_at(cell) != Grid.GENERATOR:
        return false
    if blade_count(cell) >= _WIND_BLADE_LIMIT:
        return false
    var row: Dictionary = _nodes[cell]
    row.blades += 1
    if not creative:
        row.paid_blades += 1
    _dirty_modes[cell] = true
    _source_dirty(cell)
    return true


func detach_blade(cell: Vector3i) -> int:
    if not _active.has(cell) or assembly_face(cell) < 0 or role_at(cell) != Grid.GENERATOR or blade_count(cell) <= 0:
        return -1
    var row: Dictionary = _nodes[cell]
    var paid := int(row.paid_blades == row.blades)
    row.blades -= 1
    row.paid_blades -= paid
    _dirty_modes[cell] = true
    _source_dirty(cell)
    return paid


func role_at(cell: Vector3i) -> int:
    return int(_nodes[cell].role) if _nodes.has(cell) else -1


func output_at(cell: Vector3i) -> int:
    return int(_active[cell].get("output",0)) if _active.has(cell) else 0


func charge_at(cell: Vector3i) -> int:
    return int(_nodes[cell].charge) if _nodes.has(cell) else 0


func alchemical_charge_available(cell: Vector3i) -> int:
    if not _active.has(cell) or role_at(cell) != Grid.BATTERY:
        return 0
    if not _world.is_simulation_active(cell.x, cell.z) or not _is_module(_world.get_block(cell.x, cell.y, cell.z)):
        return 0
    return Grid.BATTERY_CAPACITY - charge_at(cell)


## O chamador verifica e desconta o ingrediente; o timer normal paga o uso.
func add_alchemical_charge(cell: Vector3i, amount: int) -> int:
    var accepted := mini(maxi(amount, 0), alchemical_charge_available(cell))
    if accepted > 0:
        _nodes[cell].charge += accepted
        _dirty_charges[cell] = true
        _supply_changed = true
        _queue_settle()
    return accepted


## Paga apenas com energia já acumulada. Uma transição de chunks/remontagem
## pendente adia a operação; o cliente escuta industrial_supply_changed.
## A ordem é a do componente (x, y, z) e não há débito se faltar uma unidade.
func spend_at(cell: Vector3i, amount: int) -> bool:
    if amount < 1 or amount > MAX_NODES * Grid.BATTERY_CAPACITY:
        return false
    if not is_inside_tree() or _world == null or get_tree().paused or _processing_supply or _topology_dirty:
        return false
    if not _group_for.has(cell) or role_at(cell) != Grid.WIRE:
        return false
    if not _world.is_simulation_active(cell.x, cell.z) or _world.get_block(cell.x, cell.y, cell.z) != Ids.ENERGY_MODULE:
        return false
    var need := amount
    var debits: Dictionary[Vector3i, int] = {}
    for battery: Vector3i in _groups[_group_for[cell]]:
        var row: Dictionary = _active[battery]
        if row.role != Grid.BATTERY or row.charge <= 0:
            continue
        var take := mini(int(row.charge), need)
        debits[battery] = take
        need -= take
        if need == 0:
            break
    if need != 0:
        return false
    for battery: Vector3i in debits:
        _active[battery].charge -= debits[battery]
        _dirty_charges[battery] = true
    _supply_changed = true
    _queue_settle()
    return true


## Saldo para o painel, sem acordar timer, gerar energia, ou debitar carga.
func available_at(cell: Vector3i) -> int:
    if _topology_dirty or not _group_for.has(cell) or role_at(cell) != Grid.WIRE:
        return 0
    var amount := 0
    for node: Vector3i in _groups.get(_group_for[cell], []):
        var row: Dictionary = _active.get(node,{})
        if row.get("role",-1) == Grid.BATTERY:
            amount += int(row.charge)
    return amount


func describe(cell: Vector3i) -> String:
    if not _active.has(cell):
        return ""
    if _open_contacts.has(cell):
        return tr("Circuito aberto · Usar para ligar")
    var workshop := get_parent().get_node_or_null("IndustrialWorkshop")
    if workshop != null and workshop.kit_at(cell)>0:
        return ""
    var role := role_at(cell)
    var assembled := assembly_face(cell) >= 0
    var label := tr("Lâmpada elétrica") if assembled and role == Grid.LAMP else tr(_MODE_LABELS[role])
    var reserve := 0
    var count := 0
    var production := 0
    var demand := 0
    for current: Vector3i in _groups.get(_group_for.get(cell,cell),[]):
        production += output_at(current)
        demand += int(role_at(current)==Grid.LAMP)
        count += int(role_at(current)==Grid.BATTERY)
        reserve += charge_at(current)
    if role == Grid.BATTERY:
        label += " %d/12" % charge_at(cell)
    if role in [Grid.GENERATOR,Grid.HYDRO]:
        label += " %d/s" % output_at(cell)
    var tip := tr("Mão vazia + Usar troca a função")
    if _mounted_wires.has(cell):
        tip = tr("Rede do farol")
    elif role == Grid.WIRE:
        tip = tr("Mão vazia alterna condutor e bateria · Lingote de cobre abre o circuito") if assembled else tr("Mão vazia troca a função · Lingote de cobre abre o circuito")
    elif role == Grid.GENERATOR and assembled:
        var blades := blade_count(cell)
        tip = tr("Pás no eixo · %d/3") % blades
        if blades < _WIND_BLADE_LIMIT:
            tip += " · " + tr("Use a pá de moinho para montar")
        if blades == _WIND_BLADE_LIMIT:
            if not _nodes[cell].get("rotor_clear", false):
                tip += " · " + tr("Libere a área de giro 7×7")
            elif not output_at(cell):
                tip += " · " + (tr("Sem vento") if _wind_sky_exposed(cell) else tr("Libere o céu acima"))
            else:
                tip += " · " + tr("Mão vazia + Agachar remove uma pá")
    elif role == Grid.HYDRO and assembled:
        tip = tr("Instale na margem · Correnteza lateral atravessa as pás inferiores da roda de 3×3")
    elif role == Grid.LAMP and assembled:
        tip = tr("Conecte uma fonte de energia")
    elif role == Grid.HYDRO and not output_at(cell):
        tip = tr("Conduza água corrente até uma face")
    elif role == Grid.GENERATOR and not output_at(cell):
        tip = tr("Sem vento") if _world.sky_exposed(cell.x,cell.y+1,cell.z) else tr("Libere o céu acima")
    elif role == Grid.BATTERY and charge_at(cell):
        tip = tr("Trocar a função descarta a carga")
    return "%s   ·   +%d/s   −%d/s   ·   %s %d/%d\n%s" % [label,production,demand,tr("Reserva"),reserve,count*Grid.BATTERY_CAPACITY,tip]


func tracked_count() -> int:
    return _nodes.size()


func is_ticking() -> bool:
    return _wake != null and not _wake.is_stopped()


func save_state() -> Dictionary:
    var rows := []
    var opened := []
    var cells := _nodes.keys()
    cells.sort_custom(_before)
    for cell: Vector3i in cells:
        var data: Dictionary = _nodes[cell]
        rows.append([cell.x, cell.y, cell.z, data.role, data.charge])
        if _open_contacts.has(cell) and not _mounted_wires.has(cell):
            opened.append(rows.size()-1)
    var assemblies := []
    for cell: Vector3i in cells:
        var data: Dictionary = _nodes[cell]
        if data.has("assembly_face"):
            assemblies.append([cell.x, cell.y, cell.z, data.assembly_face, data.blades, data.paid_blades])
    return {"version": _SAVE_VERSION, "nodes": rows, "open": opened, "assemblies": assemblies}


func _restore(restored: Dictionary) -> void:
    var rows: Variant = restored.get("nodes")
    if _exact_int(restored.get("version"), _SAVE_VERSION, _SAVE_VERSION) == null or not rows is Array:
        return
    var opened: Variant = restored.get("open",[])
    if not opened is Array or opened.size()>MAX_NODES:
        opened = []
    for i in range(mini(rows.size(), MAX_NODES)):
        var row: Variant = rows[i]
        if not row is Array or row.size() != 5:
            continue
        var x: Variant = _exact_int(row[0], -_MAX_COORD, _MAX_COORD)
        var y: Variant = _exact_int(row[1], _min_y(), _max_y())
        var z: Variant = _exact_int(row[2], -_MAX_COORD, _MAX_COORD)
        var role: Variant = _exact_int(row[3], Grid.WIRE, Grid.HYDRO)
        var charge: Variant = _exact_int(row[4], 0, Grid.BATTERY_CAPACITY)
        if x == null or y == null or z == null or role == null or charge == null:
            continue
        if role != Grid.BATTERY and charge != 0:
            continue
        var cell := Vector3i(x, y, z)
        if not _nodes.has(cell):
            _remember(cell, role, charge)
            if role==Grid.WIRE and (i in opened or float(i) in opened):
                _open_contacts[cell] = true

    # Optional independent rows leave older five-field node records intact.
    var assemblies: Variant = restored.get("assemblies", [])
    if not assemblies is Array or assemblies.size() > MAX_NODES:
        return
    for row: Variant in assemblies:
        if not row is Array or row.size() != 6:
            continue
        var x: Variant = _exact_int(row[0], -_MAX_COORD, _MAX_COORD)
        var y: Variant = _exact_int(row[1], _min_y(), _max_y())
        var z: Variant = _exact_int(row[2], -_MAX_COORD, _MAX_COORD)
        var face: Variant = _exact_int(row[3], 0, 3)
        var blades: Variant = _exact_int(row[4], 0, _WIND_BLADE_LIMIT)
        var paid: Variant = _exact_int(row[5], 0, _WIND_BLADE_LIMIT)
        if x == null or y == null or z == null or face == null or blades == null or paid == null or paid > blades:
            continue
        var cell := Vector3i(x, y, z)
        if not _nodes.has(cell) or _nodes[cell].has("assembly_face"):
            continue
        if role_at(cell) != Grid.GENERATOR and blades != 0:
            continue
        _nodes[cell].assembly_face = face
        _nodes[cell].blades = blades
        _nodes[cell].paid_blades = paid


static func _exact_int(value: Variant, lo: int, hi: int) -> Variant:
    if not (value is int or value is float) or not is_finite(value) or value < lo or value > hi:
        return null
    return int(value) if value == int(value) else null


func _min_y() -> int:
    return Volume.LOW if _world != null and _world.living else 0


func _max_y() -> int:
    return Volume.HIGH if _world != null and _world.living else 127


func _valid_cell(cell: Vector3i) -> bool:
    return cell.y >= _min_y() and cell.y <= _max_y() and absi(cell.x) <= _MAX_COORD and absi(cell.z) <= _MAX_COORD


static func _key(cell: Vector3i) -> Vector2i:
    return Vector2i(cell.x >> 4, cell.z >> 4)


static func _before(a: Vector3i, b: Vector3i) -> bool:
    return a.x < b.x if a.x != b.x else (a.y < b.y if a.y != b.y else a.z < b.z)


static func _is_module(id: int) -> bool:
    return id == Ids.ENERGY_MODULE or id == Ids.ENERGY_LIT


func _remember(cell: Vector3i, role: int = Grid.WIRE, charge: int = 0) -> bool:
    if not _valid_cell(cell) or _nodes.size() >= MAX_NODES:
        return false
    var key := _key(cell)
    _nodes[cell] = {"role": role, "charge": charge}
    if not _by_chunk.has(key):
        _by_chunk[key] = {}
    _by_chunk[key][cell] = true
    return true


func _forget(cell: Vector3i) -> void:
    _models.remove(cell)
    if not _mounted_wires.has(cell):
        _open_contacts.erase(cell)
    _remove_wire_view(cell)
    if _active.has(cell):
        _unwatch_source(cell, role_at(cell))
    if not _nodes.erase(cell):
        return
    var key := _key(cell)
    _by_chunk[key].erase(cell)
    if _by_chunk[key].is_empty():
        _by_chunk.erase(key)
    if _active.erase(cell):
        _topology_dirty = true
        _queue_settle()


func _enable(cell: Vector3i) -> void:
    if _active.has(cell):
        return
    _active[cell] = _nodes[cell]
    _watch_source(cell, role_at(cell))
    _topology_dirty = true
    _dirty_modes[cell] = true
    _queue_settle()


func _on_activate(key: Vector2i) -> void:
    var indexed: Dictionary = _by_chunk.get(key, {})
    for cell: Vector3i in indexed.keys():
        var id: int = _world.get_block(cell.x, cell.y, cell.z)
        if _is_module(id):
            _enable(cell)
            if id == Ids.ENERGY_LIT and role_at(cell) != Grid.LAMP:
                _darken[cell] = true
        elif id >= 0:
            _forget(cell)
    # Recupera cópias incompletas de entidades que deixaram luz gravada no
    # terreno. Reutiliza somente o índice de emissores já montado na carga.
    var chunk: Variant = _world.chunks.get(key)
    if chunk != null:
        for cell: Vector3i in chunk.torches.duplicate():
            if not _nodes.has(cell) and _world.get_block(cell.x, cell.y, cell.z) == Ids.ENERGY_LIT:
                _set_lamp(cell, false)
    _sources_for_chunk(key)


func _on_deactivate(key: Vector2i) -> void:
    var indexed: Dictionary = _by_chunk.get(key, {})
    for cell: Vector3i in indexed:
        if _active.has(cell):
            _remove_wire_view(cell)
            _models.remove(cell)
            _unwatch_source(cell, role_at(cell))
            _active.erase(cell)
            _darken[cell] = true
            _topology_dirty = true
    _sources_for_chunk(key)
    if _topology_dirty:
        _queue_settle()


func _on_block_changed(cell: Vector3i, old_id: int, new_id: int) -> void:
    if _visual_write.has(cell):
        return
    var wind: Dictionary = _wind_columns.get(Vector2i(cell.x, cell.z), {})
    for generator: Vector3i in wind:
        if cell.y > generator.y:
            _source_dirty(generator)
    for generator: Vector3i in _water_faces.get(cell, {}):
        # A barragem pode ficar um voxel além da roda ou mudar o apoio do
        # fluxo sem substituir a água na própria face do gerador.
        _source_dirty(generator)
        if cell.y == generator.y and (cell - generator) in _HORIZONTAL:
            _dirty_modes[generator] = true
    var below := cell + Vector3i.DOWN
    if _wind.has(below) and (old_id==Ids.AIR or new_id==Ids.AIR):
        _dirty_modes[below] = true
        _queue_settle()
    if not _is_module(old_id) and not _is_module(new_id):
        return
    if not _is_module(new_id):
        _forget(cell)
        return
    if not _nodes.has(cell):
        if not _remember(cell):
            if new_id == Ids.ENERGY_LIT:
                _set_lamp(cell, false)
            return
    if _world.is_simulation_active(cell.x, cell.z):
        _enable(cell)
        _dirty_modes[cell] = true
        _queue_settle()
    if new_id == Ids.ENERGY_LIT and (not _active.has(cell) or role_at(cell) != Grid.LAMP):
        _set_lamp(cell, false)


func _queue_settle() -> void:
    if _settle_pending:
        return
    _settle_pending = true
    _settle.call_deferred()


func _settle() -> void:
    if not _settle_pending or not is_inside_tree() or _processing_supply:
        return
    _processing_supply = true
    _settle_pending = false
    for cell: Vector3i in _dirty_sources:
        if not _active.has(cell):
            continue
        var row: Dictionary = _active[cell]
        var amount := 0
        if row.role == Grid.HYDRO:
            var contact := _read_hydro_contact(cell)
            var intake := int(contact.get("face", -1))
            var water: Vector3i = contact.get("cell", _NO_HYDRO_CONTACT)
            var flow: Vector3 = contact.get("flow", Vector3.ZERO)
            var run: Array = contact.get("run", [])
            if row.get("hydro_intake", -1) != intake or row.get("hydro_contact", _NO_HYDRO_CONTACT) != water                     or row.get("hydro_flow", Vector3.ZERO) != flow or row.get("hydro_run", []) != run:
                row.hydro_intake = intake
                row.hydro_contact = water
                row.hydro_flow = flow
                row.hydro_run = run
                _dirty_modes[cell] = true
            amount = Grid.MAX_HYDRO_OUTPUT if intake >= 0 else 0
        else:
            amount = _read_output(cell, int(row.role))
        if row.get("output") != amount:
            row.output = amount
            _dirty_modes[cell] = true
    _dirty_sources.clear()
    for cell: Vector3i in _darken:
        if not _active.has(cell) or role_at(cell) != Grid.LAMP:
            _set_lamp(cell, false)
    _darken.clear()
    var previous := _groups
    if _topology_dirty:
        _topology_dirty = false
        var previous_index := _group_for
        _group_for = {}
        _groups = {}
        var connected := _active
        if not _open_contacts.is_empty():
            connected = _active.duplicate()
            for contact: Vector3i in _open_contacts:
                connected.erase(contact)
                if _active.has(contact) and not _mounted_wires.has(contact):
                    _models.update(contact,Grid.WIRE,2,_connections(contact),0)
        for group: Array in Grid.components(connected):
            _groups[group[0]] = group
            for cell: Vector3i in group:
                _group_for[cell] = group[0]
        if previous_index != _group_for:
            _supply_changed = true
        for anchor: Vector3i in _wire_levels.keys():
            if not _groups.has(anchor):
                _wire_levels.erase(anchor)
    for anchor: Vector3i in _working.keys():
        if not _groups.has(anchor):
            _working.erase(anchor)
    for anchor: Vector3i in _groups:
        var group: Array = _groups[anchor]
        var changed: bool = previous.get(anchor) != group
        if not changed:
            for cell: Vector3i in group:
                if _dirty_modes.has(cell) or (_dirty_charges.has(cell) and not _working.has(anchor)):
                    changed = true
                    break
        if changed:
            _apply(anchor, Grid.preview_group(group, _active))
        elif not _dirty_charges.is_empty():
            # Débitos no grupo dormindo/rodando devem mudar o visor logo,
            # sem trazer efeito de jogo a esta atualização visual.
            _draw_wires(anchor, group, false)
    _dirty_modes.clear()
    _dirty_charges.clear()
    _schedule_tick()
    _finish_supply_batch()


func _on_tick() -> void:
    if not is_inside_tree() or _processing_supply:
        return
    if get_tree().paused:
        _schedule_tick()
        return
    if _settle_pending:
        # Um evento simultâneo não paga energia usando a topologia velha.
        _settle()
        return
    _processing_supply = true
    for anchor: Vector3i in _working.keys():
        _apply(anchor, Grid.step_group(_groups[anchor], _active), false)
    _schedule_tick()
    _finish_supply_batch()


func _apply(anchor: Vector3i, snapshot: Dictionary, force_visual := true) -> void:
    for cell: Vector3i in snapshot.charge:
        var charge: int = snapshot.charge[cell]
        if _active[cell].charge != charge:
            _active[cell].charge = charge
            _supply_changed = true
    for cell: Vector3i in snapshot.lamps:
        _set_lamp(cell, snapshot.lamps[cell])
    if snapshot.needs_tick:
        _working[anchor] = true
    else:
        _working.erase(anchor)
    _draw_wires(anchor, _groups[anchor], force_visual)


func _connections(cell: Vector3i) -> int:
    var mask := 0
    for index in Look.WIRE_FACES.size():
        if _active.has(cell + Look.WIRE_FACES[index]):
            mask |= 1 << index
    return mask


func _draw_wires(anchor: Vector3i, group: Array, force: bool) -> void:
    var available := false
    for cell: Vector3i in group:
        var row: Dictionary = _active[cell]
        if (row.role == Grid.BATTERY and row.charge > 0) or int(row.get("output", 0)) > 0:
            available = true
            break
    var refresh: bool = force or _wire_levels.get(anchor) != available
    _wire_levels[anchor] = available
    var workshop := get_parent().get_node_or_null("IndustrialWorkshop")
    for cell: Vector3i in group:
        var role := role_at(cell)
        if not refresh and role not in [Grid.LAMP,Grid.BATTERY]:
            continue
        if _mounted_wires.has(cell) or (workshop != null and workshop.kit_at(cell) > 0):
            _remove_wire_view(cell)
            _models.remove(cell)
            continue
        var mask := _connections(cell)
        var value := 0
        if role == Grid.BATTERY:
            value = ceili(charge_at(cell)*.5)
        elif role == Grid.LAMP:
            value = int(_world.get_block(cell.x, cell.y, cell.z)==Ids.ENERGY_LIT)
        elif role == Grid.WIRE:
            value = int(available)
        elif role == Grid.GENERATOR and _world.get_block(cell.x,cell.y+1,cell.z)!=Ids.AIR:
            mask |= 16
        elif role == Grid.HYDRO:
            for i in 4:
                var p: Vector3i = cell + Look.WIRE_FACES[i]
                var block: int = _world.get_block(p.x,p.y,p.z)
                if block!=Ids.AIR and not Ids.is_water(block):
                    mask |= 1 << i
        var face := assembly_face(cell)
        var blades := blade_count(cell) if role == Grid.GENERATOR and face >= 0 else -1
        var row: Dictionary = _active[cell]
        _models.update(cell,role,value,mask,output_at(cell),int(row.get("hydro_intake",-1)),blades,face,
            row.get("hydro_contact", _NO_HYDRO_CONTACT), row.get("hydro_flow", Vector3.ZERO), row.get("hydro_run", []))
        if role != Grid.WIRE:
            _remove_wire_view(cell)
            continue
        var mesh := Look.conductor_mesh(mask, available, _world.sky_exposed(cell.x, cell.y + 1, cell.z))
        var view: MeshInstance3D = _wire_views.get(cell)
        if view == null:
            view = MeshInstance3D.new()
            view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            view.material_override = _world.mat_opaque
            add_child(view)
            view.position = Vector3(cell) + Vector3(.5, 0, .5)
            _wire_views[cell] = view
        if view.mesh != mesh:
            view.mesh = mesh


func _remove_wire_view(cell: Vector3i) -> void:
    var view: MeshInstance3D = _wire_views.get(cell)
    if view != null:
        view.hide()
        view.queue_free()
        _wire_views.erase(cell)


func _finish_supply_batch() -> void:
    _processing_supply = false
    if _supply_changed:
        _supply_changed = false
        industrial_supply_changed.emit()


func _schedule_tick() -> void:
    if _working.is_empty():
        _wake.stop()
    elif _wake.is_stopped():
        _wake.start(TICK_SECONDS)


func _set_lamp(cell: Vector3i, on: bool) -> void:
    var id: int = _world.get_block(cell.x, cell.y, cell.z)
    var wanted := Ids.ENERGY_LIT if on else Ids.ENERGY_MODULE
    if id == wanted or not _is_module(id):
        return
    _visual_write[cell] = true
    _world.set_block(cell.x, cell.y, cell.z, wanted)
    _visual_write.erase(cell)


## Os índices são dos geradores ativos, não dos voxels. Cada turbina escuta
## apenas suas faces e o pequeno entorno necessário para medir a corrente;
## vento escuta sua coluna e a transição regional do clima.
func _watch_source(cell: Vector3i, role: int) -> void:
    if role == Grid.GENERATOR:
        _wind[cell] = true
        _index_source(_wind_columns, Vector2i(cell.x, cell.z), cell)
    elif role != Grid.HYDRO:
        return
    for p: Vector3i in _source_dependencies(cell, role):
        _index_source(_water_faces, p, cell)
        _index_source(_water_chunks, _key(p), cell)
    _source_dirty(cell)


func _unwatch_source(cell: Vector3i, role: int) -> void:
    if role == Grid.GENERATOR:
        _wind.erase(cell)
        _unindex_source(_wind_columns, Vector2i(cell.x, cell.z), cell)
    for p: Vector3i in _source_dependencies(cell, role):
        _unindex_source(_water_faces, p, cell)
        _unindex_source(_water_chunks, _key(p), cell)
    _dirty_sources.erase(cell)


static func _index_source(index: Dictionary, key: Variant, cell: Vector3i) -> void:
    if not index.has(key):
        index[key] = {}
    index[key][cell] = true


static func _unindex_source(index: Dictionary, key: Variant, cell: Vector3i) -> void:
    if index.has(key):
        index[key].erase(cell)
        if index[key].is_empty():
            index.erase(key)


func _source_dirty(cell: Vector3i) -> void:
    _dirty_sources[cell] = true
    _queue_settle()


func _on_wind_changed() -> void:
    for cell: Vector3i in _wind:
        _source_dirty(cell)


func _sources_for_chunk(key: Vector2i) -> void:
    for cell: Vector3i in _water_chunks.get(key, {}):
        _source_dirty(cell)


func _wind_sky_exposed(cell: Vector3i) -> bool:
    if assembly_face(cell) >= 0 and _world.living:
        # Living maintains a full-height column-top index. The classic
        # top_hard cache only describes heights 0..127.
        var chunk: Variant = _world.chunks.get(_key(cell))
        if chunk == null or chunk.living == null:
            return false
        return cell.y >= int(chunk.living.top[(cell.x & 15) + ((cell.z & 15) << 4)])
    return _world.sky_exposed(cell.x, cell.y + 1, cell.z)


func _read_output(cell: Vector3i, role: int) -> int:
    if role == Grid.GENERATOR:
        if assembly_face(cell) >= 0:
            if blade_count(cell) != _WIND_BLADE_LIMIT:
                return 0
            # Only evaluated from the dirty source queue. HUD descriptions
            # reuse the cached result instead of reading 49 terrain cells.
            var clear := _rotor_clear(cell, 3, false)
            _nodes[cell].rotor_clear = clear
            if not clear:
                return 0
        if not _wind_sky_exposed(cell):
            return 0
        return Grid.GENERATION if _weather == null else _weather.wind_output_at(cell.x, cell.z)
    if role == Grid.HYDRO:
        return Grid.MAX_HYDRO_OUTPUT if _read_hydro_face(cell) >= 0 else 0
    return 0


## The wheel plane is one voxel in front of the body, perpendicular to its
## horizontal mount. Do not reserve these cells: placing a block stops it.
static func _rotor_cells(cell: Vector3i, face: int, radius: int) -> Array[Vector3i]:
    var normal: Vector3i = _HORIZONTAL[face]
    var sideways := Vector3i(normal.z, 0, -normal.x)
    var positions: Array[Vector3i] = []
    for h in range(-radius, radius + 1):
        for w in range(-radius, radius + 1):
            positions.append(cell + normal + Vector3i.UP * h + sideways * w)
    return positions


func _rotor_clear(cell: Vector3i, radius: int, allow_water: bool) -> bool:
    for p: Vector3i in _rotor_cells(cell, assembly_face(cell), radius):
        if not _valid_cell(p):
            return false
        var id := _hydro_block(p)
        if id != Ids.AIR and not (allow_water and Ids.is_water(id)):
            return false
    return true


func _source_dependencies(cell: Vector3i, role: int) -> Dictionary:
    var face := assembly_face(cell)
    if role == Grid.GENERATOR:
        var affected := {}
        if face >= 0:
            for p: Vector3i in _rotor_cells(cell, face, 3):
                affected[p] = true
        return affected
    if role != Grid.HYDRO:
        return {}
    if face < 0:
        return _hydro_dependencies(cell)
    var affected := {}
    for intake: Vector3i in _rotor_cells(cell, face, 1):
        _include_intake_dependencies(affected, intake)
    # Two outer reach cells support the surface presentation only. Their
    # water depth is cached; changes above them can change liquid surface.
    var normal: Vector3i = _HORIZONTAL[face]
    var tangent := Vector3i(normal.z,0,-normal.x)
    for edge: int in [-2,2]:
        var reach := cell + normal + Vector3i.DOWN + tangent * edge
        affected[reach] = true
        affected[reach + Vector3i.UP] = true
    # Provenance follows a descending horizontal water-distance path to a
    # source (at most seven steps). Watch its entire small possible diamond
    # around the lower contact, including its support and direct top feed.
    # This catches an upstream source removed while residual FLOW IDs linger.
    var bottom := cell + normal + Vector3i.DOWN
    for dx in range(-8,9):
        for dz in range(-8+absi(dx),9-absi(dx)):
            var p := bottom + Vector3i(dx,0,dz)
            affected[p] = true
            affected[p + Vector3i.DOWN] = true
            affected[p + Vector3i.UP] = true
    return affected


static func _include_intake_dependencies(affected: Dictionary, intake: Vector3i) -> void:
    affected[intake] = true
    affected[intake + Vector3i.UP] = true
    affected[intake + Vector3i.DOWN] = true
    for d: Vector3i in _HORIZONTAL:
        affected[intake + d] = true
        affected[intake + d + Vector3i.DOWN] = true


## Exatamente a vizinhança da corrente local, sem varredura de chunks.
## Inclui o voxel abaixo de cada vizinho lateral (queda na borda).
static func _hydro_dependencies(cell: Vector3i) -> Dictionary:
    var affected := {}
    for step: Vector3i in _INTAKES:
        var intake := cell + step
        _include_intake_dependencies(affected, intake)
    return affected


func _hydro_block(cell: Vector3i) -> int:
    if not _world.is_simulation_active(cell.x, cell.z):
        return -1
    return _world.get_block(cell.x, cell.y, cell.z)


## Um ID de corrente residual não basta: é preciso alimentação e movimento.
## A corrente de uma fonte que realmente escoa também pode mover a roda.
func _hydro_flow(cell: Vector3i) -> Vector3:
    var id := _hydro_block(cell)
    if not Ids.is_water(id):
        return Vector3.ZERO
    if id == Ids.FLOW_FALLING:
        return Vector3.DOWN if Ids.is_water(_hydro_block(cell + Vector3i.UP)) else Vector3.ZERO
    if id == Ids.WATER and _hydro_block(cell + Vector3i.DOWN) == Ids.FLOW_FALLING:
        return Vector3.DOWN
    var level := Ids.water_distance(id)
    var fed := id == Ids.WATER or Ids.is_water(_hydro_block(cell + Vector3i.UP))
    var flow := Vector3.ZERO
    for d: Vector3i in _HORIZONTAL:
        var neighbor := cell + d
        var adjacent := _hydro_block(neighbor)
        if Ids.is_water(adjacent):
            var diff := Ids.water_distance(adjacent) - level
            if diff < 0:
                fed = true
            flow += Vector3(d) * float(diff)
        elif adjacent == Ids.AIR and Ids.is_water(_hydro_block(neighbor + Vector3i.DOWN)):
            flow += Vector3(d) * 2.0
    return flow if fed and flow.length_squared() > 0.01 else Vector3.ZERO


func _hydro_intake(cell: Vector3i) -> bool:
    return _hydro_flow(cell) != Vector3.ZERO


## Single bounded water-contact query for power and presentation. The
## renderer receives only the actual loaded, moving voxel and direction.
func _read_hydro_contact(cell: Vector3i) -> Dictionary:
    var face := assembly_face(cell)
    if face >= 0:
        if not _rotor_clear(cell, 1, true):
            return {}
        return _undershot_contact(cell, face)
    # Preferência horizontal para a roda antiga.
    for index in Look.WIRE_FACES.size():
        var p: Vector3i = cell + Look.WIRE_FACES[index]
        var flow := _hydro_flow(p)
        if flow != Vector3.ZERO:
            return {"face":index, "cell":p, "flow":flow}
    return {}


func _read_hydro_face(cell: Vector3i) -> int:
    return int(_read_hydro_contact(cell).get("face",-1))


## In an undershot (stream) wheel, only the lower paddles are in the
## current. A bucket dripping from the crest, an axial current, or water
## terminating at the paddle cannot transfer the intended shaft torque.
func _undershot_strength(cell: Vector3i, tangent: Vector3i) -> int:
    var before := _hydro_block(cell - tangent)
    var middle := _hydro_block(cell)
    var after := _hydro_block(cell + tangent)
    if not Ids.is_water(before) or not Ids.is_water(middle) or not Ids.is_water(after):
        return 0
    if Ids.FLOW_FALLING in [before,middle,after]:
        return 0
    var a := Ids.water_distance(before)
    var b := Ids.water_distance(middle)
    var c := Ids.water_distance(after)
    # Discrete water-level path must enter from an actual feeding neighbor
    # and continue to a weaker level in the same horizontal row. Verify the
    # contact has support like the real simulator and trace the feed back to
    # a true source instead of treating residual monotonic FLOW IDs as water.
    if not Chunk.water_support(_hydro_block(cell + Vector3i.DOWN)):
        return 0
    if a < b and b < c and _undershot_has_feed(cell - tangent):
        return c - a
    if a > b and b > c and _undershot_has_feed(cell + tangent):
        return c - a
    return 0


func _undershot_has_feed(start: Vector3i) -> bool:
    var pending: Array[Vector3i] = [start]
    var seen := {start: true}
    while not pending.is_empty():
        var cell: Vector3i = pending.pop_back()
        var id := _hydro_block(cell)
        if not Ids.is_water(id) or not Chunk.water_support(_hydro_block(cell + Vector3i.DOWN)):
            continue
        if id == Ids.WATER:
            return true
        # A descending water column directly fed by source can discharge
        # into a horizontal channel on its supported lower level.
        if id == Ids.FLOW_FALLING:
            if _hydro_block(cell + Vector3i.UP) == Ids.WATER:
                return true
            continue
        var distance := Ids.water_distance(id)
        # Every graph edge lowers distance, therefore the maximum depth of
        # a trace is seven horizontal cells and no cyclic/global walk exists.
        for direction: Vector3i in _HORIZONTAL:
            var previous := cell + direction
            if seen.has(previous):
                continue
            var candidate := _hydro_block(previous)
            if Ids.is_water(candidate) and Ids.water_distance(candidate) < distance:
                seen[previous] = true
                pending.append(previous)
    return false


func _undershot_contact(cell: Vector3i, face: int) -> Dictionary:
    var normal: Vector3i = _HORIZONTAL[face]
    var tangent := Vector3i(normal.z,0,-normal.x)
    var bottom := cell + normal + Vector3i.DOWN
    var strongest_forward := 0
    var strongest_reverse := 0
    var forward := bottom
    var reverse := bottom
    var net := 0
    for offset in range(-1,2):
        var p := bottom + tangent * offset
        var strength := _undershot_strength(p, tangent)
        net += strength
        if strength > strongest_forward:
            strongest_forward = strength
            forward = p
        if strength < strongest_reverse:
            strongest_reverse = strength
            reverse = p
    # Equal opposing currents do not provide a directional torque.
    if net == 0:
        return {}
    var contact := forward if net > 0 else reverse
    var step := tangent if net > 0 else -tangent
    return {"face":face, "cell":contact, "flow":Vector3(tangent)*float(net),
        "run":_undershot_run(bottom, contact, step)}


## Bounded wet reach for visual flow, ordered upstream to downstream. No
## new water is spawned. Heights are the simulated liquid surface levels.
func _undershot_run(center: Vector3i, contact: Vector3i, downstream: Vector3i) -> Array:
    var run := [_wet_surface(contact)]
    for direction: int in [-1,1]:
        var previous_level := Ids.water_distance(_hydro_block(contact))
        for distance in range(1,5):
            var p := contact + downstream * direction * distance
            var offset := p - center
            if absi(offset.x) > 2 or absi(offset.z) > 2:
                break
            var id := _hydro_block(p)
            if not Ids.is_water(id) or id == Ids.FLOW_FALLING:
                break
            var level := Ids.water_distance(id)
            # Don't carry stream streaks into a still pool beyond the
            # witnessed path, or show them going against a reverse current.
            if (level - previous_level) * direction <= 0:
                break
            previous_level = level
            var wet := _wet_surface(p)
            if direction < 0:
                run.push_front(wet)
            else:
                run.append(wet)
    return run


func _wet_surface(cell: Vector3i) -> Array:
    var height := Ids.water_height(_hydro_block(cell))
    if Ids.is_water(_hydro_block(cell + Vector3i.UP)):
        height = 1.0
    return [cell, height]
