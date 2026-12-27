extends Node3D
const Feedback = preload("res://scripts/systems/mob_feedback.gd")
## Fauna voxel. Animais pastam e fogem; o guardião de neve só reage a inimigos.

signal died(animal)
signal actor_displaced(actor: Node3D, previous: Vector3)

const Ids = preload("res://scripts/core/ids.gd")
const Navigation = preload("res://scripts/systems/mob_navigation.gd")
const VoxelBody = preload("res://scripts/voxel/voxel_body.gd")

enum Kind { SHEEP, COW, OX, HORSE, SNOW_GUARDIAN, PONY, RABBIT, DEER, BEE, NESS, BOAT, SQUIRREL }

var body = VoxelBody.new()
var _population_cell := Vector2i(1000000,1000000)
var kind: Kind
var hp: float
var world: Node3D
var manager: Node3D
var _velocity := Vector3.ZERO
var _direction := Vector3.ZERO
var _wander_time: float = 1.0
var _trail: Array[Vector3i] = []
var _land_goal := Vector3i.ZERO
var _reroute := false
const FLEE_SPEED := [3.25,3.55,3.4,6.3,0.0,4.7,3.6,5.8,3.4,0.0,0.0,4.2]
var nectar := false
var pasture := Vector3.INF
var milk_ready := 0.0
var boat_item := Ids.BOAT
var _oars: Array[Node3D] = []
var _stroke := 0.0
var _yaw_speed := 0.0
const BOAT_PASSENGER_OWNER := &"boat_passenger_owner"
const BOAT_PASSENGER_SEAT := Vector3(0.0, 0.34, 0.54)
var boat_passenger: Node3D
var _passenger_processing := false
var _passenger_tracked := false
var _forage_cell := Vector3i(0,-999,0)
var _flight_target := Vector3.ZERO
var _flight_planned := false
var _flight_blocked := false
var _flee_time: float = 0.0
var _escape_heading := Vector3.ZERO
var _phase: float = 0.0
var _guard_dirty := true
var _attack_time: float = 0.0
const VOICES := ["sheep", "cow", "ox", "horse", "", "horse", "rabbit", "deer", "bee", "ness", "", "rabbit"]
var _voice_time: float = 0.0
var _hop_time: float = 0.0
var _wings: Array[Node3D] = []
var _tail: Node3D
var _head: Node3D
var _idle_phase: float = 0.0
var _legs: Array[Node3D] = []
var juvenile: bool = false
var dwarf: bool = false
const Appearance = preload("res://scripts/systems/fauna_appearance.gd")
# Índice por Kind. IDs de pelagem de cavalos 0 a 3 continuam os da fase 3.
const COATS := [5,6,6,8,1,8,5,3,3,3,1,4]
const HORSE_TILES := [195,223,224,225,219,192,197,194]
const MANE_TILES := [219,222,194,225]
const CATTLE_TILES := [193,224,195,219,197,225]
var coat_variant := 0
var mane_variant := 0
var markings := 0
var _composition: Appearance
var _ears: Node3D
var _detail_elapsed := 0.0
var _detail_active := false
@onready var _settings: Node = self.get_node("/root/Settings")
var _seat_local_y := 0.0
const CARGO_SIZE := 9
var saddle: bool = false
var cargo: Array = []
var persistent: bool = false
var run_speed: float = 7.0
var jump_height: float = 1.6
var growth_at: float = 0.0
var fed_until: float = 0.0
var breed_again: float = 0.0
var rider: Node3D
var _contact: MeshInstance3D
var _visual: Node3D
var _original_height: float = 1.35
var _original_width: float = 0.36
var _ride_jump: bool = false


func _sync_position() -> void:
    var before := global_position
    global_position = body.pos
    var cell := Vector2i(floori(body.pos.x)>>4,floori(body.pos.z)>>4)
    if cell != _population_cell:
        _population_cell = cell
        if saddle and manager.saddled_chunk_crossed(self):
            return
        manager.request_population()
    if (Vector2(before.x, before.z) - Vector2(body.pos.x, body.pos.z)).length_squared() > 0.000001:
        actor_displaced.emit(self, before)


func setup(owner_node: Node3D, animal_kind: Kind, data: Dictionary = {}) -> void:
    manager = owner_node
    world = manager.world
    _voice_time = randf_range(1.1, 4.0)
    kind = animal_kind
    # Evita que toda a fauna ativada junto escolha a primeira rota no
    # mesmo quadro, sem mudar a sequência aleatória de outras mecânicas.
    _wander_time = 0.65 + float(hash(Vector3i(global_position.floor())) & 31) * 0.025
    if kind == Kind.COW and data.has("pasture"):
        var cell: Array = data.pasture
        pasture = Vector3(cell[0],cell[1],cell[2])
    milk_ready = float(data.get("milk_ready",0.0))
    if kind == Kind.BOAT:
        var saved: int = int(data.get("boat_item",Ids.BOAT))
        boat_item = saved if Ids.boat_item(saved) else Ids.BOAT
        rotation.y = float(data.get("heading",0.0))
    nectar = bool(data.get("nectar",false))
    world.block_changed.connect(_terrain_changed)
    if kind == Kind.NESS:
        _wander_time = 0.0
    hp = float(data.get("hp", [8,12,18,16,38,16,5,14,6,90,12,4][kind]))
    body.pos = global_position
    _population_cell = Vector2i(floori(body.pos.x)>>4,floori(body.pos.z)>>4)
    juvenile = bool(data.get("juvenile", false))
    dwarf = bool(data.get("dwarf", false))
    saddle = bool(data.get("saddle", false))
    persistent = bool(data.get("persistent", false))
    growth_at = float(data.get("growth",0.0))
    breed_again = float(data.get("breed_again",0.0))
    # A aparência não consome a sequência aleatória de IA e reprodução.
    var pattern := hash([world.seed_value, kind, body.pos.snapped(Vector3.ONE * 0.01)])
    _idle_phase = float(pattern % 628) * .01
    var limit: int = COATS[kind]
    coat_variant = clampi(int(data.get("coat", pattern % limit)), 0, limit - 1)
    if kind == Kind.HORSE or kind == Kind.PONY:
        mane_variant = clampi(int(data.get("mane", 0 if data.has("coat") else (pattern >> 8) % 4)), 0, 3)
        markings = clampi(int(data.get("markings", 0 if data.has("coat") else (pattern >> 12) % 4)), 0, 3)
        run_speed = _ride_attribute(data, "speed", 7.0, 15.0)
        jump_height = _ride_attribute(data, "jump", 1.6, 6.0)
    if saddle and kind in [Kind.HORSE, Kind.PONY]:
        persistent = true
        cargo.resize(CARGO_SIZE)
        var packed = data.get("cargo", [])
        if packed is Array:
            for i in range(mini(packed.size(), CARGO_SIZE)):
                cargo[i] = manager.player.inventory.unpack_slot(packed[i])
    rebuild_model()
    if juvenile and not dwarf:
        var growth := Timer.new()
        growth.one_shot = true
        add_child(growth)
        growth.timeout.connect(_grow_up)
        growth.start(maxf(0.05, growth_at - float(manager.get_parent().play_time)))


func rebuild_model() -> void:
    if _visual != null:
        remove_child(_visual)
        _visual.queue_free()
    _legs.clear()
    _wings.clear()
    _contact = null
    _tail = null
    _head = null
    _seat_local_y = 0.0
    _ears = null
    _detail_elapsed = 0.0
    _detail_active = false
    if kind not in [Kind.BOAT, Kind.SNOW_GUARDIAN]:
        _composition = Appearance.new()
    _visual = Node3D.new()
    add_child(_visual)
    var ratio: float = [1.0,1.18,1.30,1.40,1.0,0.84,0.37,1.2,0.40,2.8,1.0,.38][kind]
    if juvenile and kind != Kind.PONY:
        ratio *= 0.52
    _visual.scale = Vector3.ONE * ratio
    _original_height = (1.70 if kind in [Kind.HORSE,Kind.PONY,Kind.DEER,Kind.SNOW_GUARDIAN] else 1.2) * ratio
    _original_width = (0.44 if kind == Kind.OX else 0.36) * ratio
    body.height = _original_height
    body.half_w = _original_width
    if kind == Kind.SNOW_GUARDIAN:
        _snow_model()
    elif kind == Kind.NESS:
        body.height = 0.58 if juvenile else 1.12
        body.half_w = 0.35 if juvenile else 0.67
        _animal_model()
    elif kind == Kind.BOAT:
        _boat_model()
        body.height = 0.55
        body.half_w = 0.63
    else:
        _animal_model()

    if _composition:
        var absolute_head := kind in [Kind.SHEEP, Kind.COW, Kind.OX, Kind.DEER]
        _composition.assemble(world.mat_opaque, _head if absolute_head else null)
        _composition = null
    if kind in [Kind.COW,Kind.OX,Kind.HORSE,Kind.PONY,Kind.SHEEP,Kind.DEER]:
        _make_contact()

static var _contact_plane: PlaneMesh
func _make_contact() -> void:
    if _contact_plane == null:
        var shade := Shader.new()
        shade.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void fragment() {
    float d = length((UV - 0.5)*2.0);
    ALBEDO = vec3(0.10,0.075,0.055);
    ALPHA = 0.21*(1.0-smoothstep(0.24,1.0,d));
}
"""
        var mat := ShaderMaterial.new()
        mat.shader = shade
        _contact_plane = PlaneMesh.new()
        _contact_plane.material = mat
        _contact_plane.size = Vector2(1.03,1.58)
    _contact = MeshInstance3D.new()
    _contact.mesh = _contact_plane
    _contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _contact.position.y = 0.012
    _visual.add_child(_contact)


func _grow_up() -> void:
    if not juvenile or dwarf:
        return
    if kind == Kind.PONY:
        kind = Kind.HORSE
    juvenile = false
    _trail.clear()
    _wander_time = 0.0
    rebuild_model()


## Limites das mesmas características usadas nos nascimentos. Saves
## inconsistentes não deixam a montaria parada nem provocam raiz inválida.
static func _ride_attribute(data: Dictionary, key: String, minimum: float, maximum: float) -> float:
    if not data.has(key):
        return randf_range(minimum, maximum)
    var value: Variant = data[key]
    if (value is float or value is int) and is_finite(float(value)):
        return clampf(float(value), minimum, maximum)
    return minimum


func can_ride() -> bool:
    return kind == Kind.BOAT or (not has_meta(BOAT_PASSENGER_OWNER) and saddle and ((kind == Kind.HORSE and not juvenile) or (kind == Kind.PONY and dwarf)))


func equip_saddle() -> void:
    if saddle or kind not in [Kind.HORSE, Kind.PONY]:
        return
    saddle = true
    persistent = true
    cargo.resize(CARGO_SIZE)
    rebuild_model()


func start_ride(player: Node3D) -> bool:
    if not can_ride() or is_instance_valid(rider):
        return false
    var seat: float = 0.32 if kind == Kind.BOAT else body.height * 0.71
    if player.body.overlaps(world, body.pos + Vector3.UP * seat):
        return false
    if kind != Kind.BOAT:
        if _land_mount_water_depth() > 1:
            return false
        _trail.clear()
        _reroute = false
        _flee_time = 0.0
        _wander_time = 1.0
        _direction = Vector3.ZERO
    rider = player
    player.mount = self
    return true


func end_ride() -> void:
    rider = null
    _ride_jump = false
    _yaw_speed = 0
    for oar in _oars:
        oar.rotation.x = 0
        oar.rotation.y = 0
    if kind != Kind.BOAT:
        _velocity.x = 0.0
        _velocity.z = 0.0
        if saddle:
            manager.saddled_chunk_crossed(self)


func _step_up(motion: Vector3) -> void:
    # Só após colisão em solo. O corpo já inclui a altura do cavaleiro.
    var across := Vector3(motion.x if body.blocked_x else 0.0, 0.0, motion.z if body.blocked_z else 0.0)
    if across.is_zero_approx():
        return
    # Da laje para um bloco inteiro, o desnível é de apenas meia unidade.
    # O menor passo também preserva espaço sob tetos baixos.
    for rise: float in [0.5, 1.0]:
        var lifted: Vector3 = body.pos + Vector3.UP * rise
        if body.overlaps(world, lifted) or body.overlaps(world, lifted + across):
            continue
        if not body.overlaps(world, lifted + across - Vector3.UP * 0.05):
            continue
        body.pos = lifted + across
        body.blocked_x = false
        body.blocked_z = false
        return


## Distância até a superfície da coluna no centro do casco. Não depende de
## um único ponto dentro d'água, que oscila entre empuxo e gravidade.
func _boat_surface() -> float:
    var cell := Vector3i(body.pos.floor())
    for dy in [0, -1, 1]:
        var y: int = cell.y + dy
        var id: int = world.get_block(cell.x, y, cell.z)
        if not Ids.is_water(id):
            continue
        # O avanço vertical deste passo é curto, inclusive se um barco
        # de save antigo estiver enterrado em uma coluna profunda.
        for offset in range(1, 9):
            var upper: int = world.get_block(cell.x, y + 1, cell.z)
            if not Ids.is_water(upper):
                break
            id = upper
            y += 1
        return float(y) + Ids.water_height(id)
    return -INF


func _boat_vertical(delta: float, surface: float) -> void:
    if not is_finite(surface):
        _velocity.y = maxf(-12.0, _velocity.y - 18.0 * delta)
        return
    var waterline := surface - 0.12
    var correction := clampf((waterline - body.pos.y) * 8.0, -2.4, 4.8)
    _velocity.y = move_toward(_velocity.y, correction, 24.0 * delta)


## Só chamadas em contato local; require_contact=false é reservado a restauração validada.
func try_board_passenger(actor: Node3D, require_contact: bool = true) -> bool:
    # Reserva a vaga do passageiro salvo enquanto o teto bloqueia seu retorno.
    if require_contact and has_meta(&"pending_boat_passenger"):
        return false
    if kind != Kind.BOAT or hp <= 0.0 or world == null or not is_instance_valid(actor) or actor == self \
            or actor.is_queued_for_deletion() or not actor.is_inside_tree() or not actor.visible \
            or is_instance_valid(boat_passenger) or actor.has_meta(BOAT_PASSENGER_OWNER):
        return false
    var hostile: bool = manager.mobs.has(actor)
    if not hostile:
        if not manager.animals.has(actor) or actor.kind not in [Kind.SHEEP, Kind.COW, Kind.OX, Kind.HORSE, Kind.PONY, Kind.RABBIT, Kind.DEER] \
                or is_instance_valid(actor.rider):
            return false
    if actor.hp <= 0.0:
        return false
    if require_contact:
        var local: Vector3 = to_local(actor.body.pos)
        var radius: float = actor.body.half_w
        if absf(local.x) > .65 + radius or absf(local.z) > .98 + radius or local.y < -.62 or local.y > .76:
            return false
        # Canto da caixa orientada: não puxe um ator que ainda não tocou o casco.
        var outside := Vector2(maxf(0.0, absf(local.x) - .65), maxf(0.0, absf(local.z) - .98))
        if outside.length_squared() > radius * radius:
            return false
    var seat := _boat_passenger_point()
    if not _boat_passenger_clear(actor, seat):
        return false
    boat_passenger = actor
    _passenger_processing = actor.is_physics_processing()
    _passenger_tracked = hostile
    actor.set_meta(BOAT_PASSENGER_OWNER, get_instance_id())
    actor.set_physics_process(false)
    actor.died.connect(_boat_passenger_died)
    actor.tree_exiting.connect(_boat_passenger_exiting)
    if _passenger_tracked:
        world.contacts.remove(actor.body)
    _place_boat_passenger(actor, seat)
    return true


func _boat_passenger_point() -> Vector3:
    return body.pos + global_basis * BOAT_PASSENGER_SEAT


func _boat_passenger_clear(actor: Node3D, point: Vector3) -> bool:
    return world.is_simulation_active(floori(point.x), floori(point.z)) and not actor.body.overlaps(world, point)


func _place_boat_passenger(actor: Node3D, seat: Vector3) -> void:
    actor.global_position = seat
    actor.body.pos = seat
    actor.global_rotation.y = global_rotation.y


func _boat_passenger_died(_actor: Node3D) -> void:
    _forget_boat_passenger()


func _boat_passenger_exiting() -> void:
    _forget_boat_passenger()


func _forget_boat_passenger() -> void:
    var actor := boat_passenger
    boat_passenger = null
    if not is_instance_valid(actor):
        return
    if actor.died.is_connected(_boat_passenger_died):
        actor.died.disconnect(_boat_passenger_died)
    if actor.tree_exiting.is_connected(_boat_passenger_exiting):
        actor.tree_exiting.disconnect(_boat_passenger_exiting)
    actor.remove_meta(BOAT_PASSENGER_OWNER)


## Tenta desembarcar primeiro em chão firme e depois em água livre.
func release_boat_passenger(force: bool = false) -> bool:
    var actor := boat_passenger
    if not is_instance_valid(actor):
        boat_passenger = null
        return false
    if actor.is_queued_for_deletion() or actor.hp <= 0.0 or not actor.is_inside_tree():
        _forget_boat_passenger()
        return true
    if not is_instance_valid(world) or not world.is_inside_tree():
        actor.set_physics_process(_passenger_processing)
        _forget_boat_passenger()
        return true
    var point := Vector3.INF
    var afloat := Vector3.INF
    var clearance: float = actor.body.half_w
    for side: Vector3 in [global_basis.x, -global_basis.x, global_basis.z, -global_basis.z]:
        var step := side * (1.18 + clearance)
        for up: float in [.45, .98, -.06]:
            var p: Vector3 = body.pos + step + Vector3.UP * up
            if not _boat_passenger_clear(actor, p) or world.contacts.contact(actor.body, p) != null:
                continue
            if Navigation.stance(world, actor.body, p):
                point = p
                break
            if not afloat.is_finite() and world.water_contains(p - Vector3.UP * .38):
                afloat = p
        if point.is_finite():
            break
    if not point.is_finite():
        point = afloat
    if not point.is_finite() and not force:
        return false
    if point.is_finite():
        _place_boat_passenger(actor, point)
    # Na destruição do casco, o último lugar livre do assento vira o ponto de saída.
    if _passenger_tracked:
        actor.vel = Vector3.ZERO
        actor._dirty_route = true
        actor.yaw = float(actor.global_rotation.y)
        world.contacts.track(actor.body)
    else:
        actor._velocity = Vector3.ZERO
        actor._direction = Vector3.ZERO
        actor._trail.clear()
        actor._reroute = false
    actor.set_physics_process(_passenger_processing)
    _forget_boat_passenger()
    return true


func _follow_boat_passenger(previous: Vector3, previous_yaw: float) -> void:
    if not is_instance_valid(boat_passenger):
        return
    var seat := _boat_passenger_point()
    if _boat_passenger_clear(boat_passenger, seat):
        _place_boat_passenger(boat_passenger, seat)
    elif not release_boat_passenger():
        # Nem o casco nem o passageiro são empurrados através de um teto baixo.
        body.pos = previous
        rotation.y = previous_yaw
        _velocity = Vector3.ZERO
        _yaw_speed = 0.0


func _exit_tree() -> void:
    if kind == Kind.BOAT and is_instance_valid(boat_passenger):
        release_boat_passenger(true)


## 0: seco; 1: uma camada (vadear); 2: coluna funda. O segundo ponto
## reconhece o cavalo sem cavaleiro boiando logo acima da superfície.
func _land_mount_water_depth() -> int:
    var wet: Vector3 = body.pos + Vector3.UP * .08
    if not world.water_contains(wet):
        wet = body.pos - Vector3.UP * .18
        if not world.water_contains(wet):
            return 0
    var cell := Vector3i(wet.floor())
    if Ids.is_water(world.get_block(cell.x, cell.y - 1, cell.z)) or Ids.is_water(world.get_block(cell.x, cell.y + 1, cell.z)):
        return 2
    return 1


func ride_step(player: Node3D, delta: float) -> void:
    var enabled: bool = player.input_enabled
    var boat := kind == Kind.BOAT
    var previous_yaw := rotation.y
    var steering := Vector2.ZERO
    var direction: Vector3
    var surface := -INF
    var speed: float = 16.5 if dwarf else run_speed
    if boat:
        surface = _boat_surface()
        speed = 7.3 if is_finite(surface) else 0.9
        var left := enabled and Input.is_action_pressed("move_left")
        var right := enabled and Input.is_action_pressed("move_right")
        var turn := float(left) - float(right)
        var yaw_brake := 18.0 if left and right else (10.0 if not left and not right else 6.0)
        _yaw_speed = move_toward(_yaw_speed, turn * 1.95, delta * yaw_brake)
        rotation.y += _yaw_speed * delta
        var thrust := 1.0 if left and right else absf(turn) * .28
        if thrust > 0.0:
            _stroke = fposmod(_stroke + delta * 6.0, TAU)
        for i in range(2):
            var rowing := left if i == 0 else right
            var side := -1.0 if i == 0 else 1.0
            var oar: Node3D = _oars[i]
            oar.rotation.y = lerp_angle(oar.rotation.y, side * sin(_stroke) * .65 if rowing else 0.0, minf(1, delta * 18))
            oar.rotation.z = -side * (.36 + (.24 * cos(_stroke) if rowing else 0.0))
        direction = -global_basis.z * thrust * speed
    else:
        steering = Input.get_vector("move_left", "move_right", "move_forward", "move_back") if enabled else Vector2.ZERO
        rotation.y = lerp_angle(rotation.y, player.rotation.y, minf(1.0, delta * 13.0))
        if _land_mount_water_depth() > 0:
            speed *= .55
        direction = player.global_basis * Vector3(steering.x, 0.0, steering.y) * speed
    var acceleration := (18.0 if direction.is_zero_approx() else 12.0) if boat else speed * 5.0
    _velocity.x = move_toward(_velocity.x, direction.x, delta * acceleration)
    _velocity.z = move_toward(_velocity.z, direction.z, delta * acceleration)
    var pressed: bool = enabled and Input.is_action_pressed("jump")
    if not boat and pressed and not _ride_jump and body.on_floor:
        _velocity.y = sqrt(36.0 * (2.2 if dwarf else jump_height))
    _ride_jump = pressed
    if boat:
        _boat_vertical(delta, surface)
    else:
        # Só o casco tem empuxo enquanto montado. A montaria terrestre
        # pisa no fundo quando a água é rasa.
        _velocity.y = maxf(-12.0, _velocity.y - 18.0 * delta)
    var seat: float = 0.32 if boat else body.height * 0.71
    var height: float = body.height
    if not boat:
        body.height = maxf(height, seat + 1.8)
    var motion := _velocity * delta
    var before: Vector3 = body.pos
    body.move(world, motion)
    if not boat and enabled and body.on_floor and (body.blocked_x or body.blocked_z) and not steering.is_zero_approx():
        _step_up(motion - (body.pos - before))
    body.height = height
    if body.blocked_y:
        _velocity.y = 0.0
    if body.blocked_x:
        _velocity.x = 0.0
    if body.blocked_z:
        _velocity.z = 0.0
    if boat:
        _keep_boat_rider_clear(player, before, seat)
        _follow_boat_passenger(before, previous_yaw)
    _sync_position()
    _animate_legs(delta)
    player.global_position = global_position + Vector3.UP * seat
    if boat:
        player.body.pos = player.global_position
        player._update_water()
    elif _land_mount_water_depth() > 1:
        # Usa a saída lateral normal. Se houver parede, a posição atual
        # do cavaleiro já foi validada junto com a altura da montaria.
        player.dismount()
        player.body.pos = player.global_position
        player.velocity = Vector3.ZERO
        player.fall_peak = player.global_position.y
        player._update_water()


## O casco baixo cabe em locais onde a cabeça do remador não cabe.
## Testa só o volume daquele jogador montado; sem ampliar a hitbox do casco.
func _keep_boat_rider_clear(player: Node3D, before: Vector3, seat: float) -> void:
    if not player.body.overlaps(world, body.pos + Vector3.UP * seat):
        return
    var same_column := Vector3(before.x, body.pos.y, before.z)
    if player.body.overlaps(world, same_column + Vector3.UP * seat):
        body.pos = before
        _velocity.y = 0.0
    else:
        body.pos = same_column
    _velocity.x = 0.0
    _velocity.z = 0.0


func visual_seat_height() -> float:
    return _visual.position.y + _seat_local_y * _visual.scale.y


func _boat_model() -> void:
    _seat_local_y = .34 + .13 * .5
    var wood := Color("#916643") if boat_item == Ids.BOAT else Color(Ids.WOOD_TONES[boat_item-Ids.BOATS])
    _oars.clear()
    for side in [-1,1]:
        var pivot := Node3D.new()
        _visual.add_child(pivot)
        _oars.append(pivot)
        pivot.position = Vector3(side*.6,.47,.04)
        pivot.rotation.z = -side*.36
        _box(pivot,Vector3(1.1,.06,.06),Vector3(side*.28,0,0),wood.lightened(.22))
        _box(pivot,Vector3(.44,.075,.21),Vector3(side*.97,0,0),wood.darkened(.15))
    _box(self, Vector3(1.25,0.18,1.95), Vector3(0,0.12,0), wood)
    for side in [-1,1]:
        _box(self, Vector3(0.14,0.39,1.86), Vector3(side*0.59,0.32,0), wood.lightened(0.14))
    for end in [-1,1]:
        _box(self, Vector3(1.17,0.38,0.18), Vector3(0,0.32,end*0.88), wood)
    _box(self, Vector3(1.04,0.13,0.32), Vector3(0,0.34,0.05), wood.darkened(0.12))


static var _barrels: Dictionary = {}
static var _tile_mesh: Dictionary = {}
static var _color_material: Dictionary = {}
static var _unit_box := BoxMesh.new()

func _box(parent: Node3D, dimensions: Vector3, offset: Vector3, color: Color, tile: int = -1) -> void:
    if _composition:
        _composition.add(_visual if parent == self else parent, dimensions, offset, color, tile)
        return
    var instance := MeshInstance3D.new()
    if tile >= 0:
        if not _tile_mesh.has(tile):
            _tile_mesh[tile] = preload("res://scripts/voxel/voxel_geometry.gd").cube_mesh(tile,tile,tile,1.0,0.0)
        instance.mesh = _tile_mesh[tile]
        instance.material_override = world.mat_opaque
        instance.scale = dimensions
    else:
        if not _color_material.has(color):
            var material := StandardMaterial3D.new()
            material.albedo_color = color
            material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
            _color_material[color] = material
        instance.mesh = _unit_box
        instance.scale = dimensions
        instance.material_override = _color_material[color]
    instance.position = offset
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    (_visual if parent == self else parent).add_child(instance)


func _animal_model() -> void:
    if kind == Kind.BEE:
        _box(self, Vector3(0.8,0.63,1.12), Vector3(0,0.44,0), Color.WHITE, 200)
        var pollen: Color = [Color("#ebad37"),Color("#e48a2b"),Color("#ffdc79")][coat_variant]
        _box(self,Vector3(.81,.65,.12),Vector3(0,.44,.20),pollen)
        _box(self,Vector3(.12,.12,.16),Vector3(0,.41,.61),Color("#473130"))
        for side in [-1,1]:
            _box(self,Vector3(.05,.06,.04),Vector3(side*.295,.54,-.61),Color("#fff6dc"))
            _box(self,Vector3(0.16,0.21,0.08),Vector3(side*0.27,0.49,-0.56),Color("#282125"))
            var wing := Node3D.new()
            wing.position = Vector3(side * 0.29, 0.80, 0.04)
            _visual.add_child(wing)
            _wings.append(wing)
            _box(wing, Vector3(0.55, 0.045, 0.48), Vector3(side * 0.24, 0, 0), Color("#cce7e6"))
            _box(self,Vector3(0.07,0.24,0.08),Vector3(side*0.17,0.81,-0.41),Color("#4c3528"))
        return
    if kind == Kind.RABBIT:
        var fur: int = [198,192,223,219,224][coat_variant]
        _ears = Node3D.new()
        _ears.position = Vector3(0,.91,-.33)
        _visual.add_child(_ears)
        _box(self,Vector3(.25,.14,.09),Vector3(0,.65,-.60),Color("#eee1ce"))
        _box(self,Vector3(.10,.065,.06),Vector3(0,.69,-.66),Color("#b87167"))
        _box(self,Vector3(0.69,0.69,0.89),Vector3(0,0.42,0.13),Color.WHITE,fur)
        _box(self,Vector3(0.47,0.47,0.46),Vector3(0,0.72,-0.35),Color.WHITE,fur)
        _box(self,Vector3.ONE*0.23,Vector3(0,0.48,0.63),Color("#ede0cf"))
        for side in [-1,1]:
            _box(_ears,Vector3(.15,.50,.12),Vector3(side*.14,.23,0),Color.WHITE,fur)
            _box(_ears,Vector3(.084,.38,.025),Vector3(side*.14,.23,-.06),Color("#c7837c"))
            _box(self,Vector3(0.08,0.08,0.04),Vector3(side*0.17,0.76,-0.59),Color("#211f21"))
            var hock := Node3D.new()
            hock.position = Vector3(side * 0.27, 0.29, 0.25)
            _visual.add_child(hock)
            _legs.append(hock)
            _box(hock,Vector3(0.32,0.42,0.40),Vector3(0,0.02,0.03),Color.WHITE,fur)
            _box(hock,Vector3(0.22,0.16,0.50),Vector3(0,-0.19,-0.15),Color("#907462"))
            _box(self,Vector3(0.13,0.21,0.17),Vector3(side*0.20,0.15,-0.28),Color("#b6a08c"))
        return
    if kind == Kind.NESS:
        var crest: Color = [Color("#75a59b"),Color("#6c86af"),Color("#8ea378")][coat_variant]
        for i in range(6):
            _box(self,Vector3(.10,.21-.017*i,.125),Vector3(0,.80,-.37+.19*i),crest)
        _head = Node3D.new()
        _head.position = Vector3(0,.62,-.63)
        _visual.add_child(_head)
        _box(_head,Vector3(.23,.11,.37),Vector3(0,.90,-.23),crest.lightened(.25))
        _box(self,Vector3(0.89,0.54,1.55),Vector3(0,0.51,0),Color.WHITE,201)
        _box(_head,Vector3(0.24,1.05,0.28),Vector3(0,.44,0),Color.WHITE,201)
        _box(_head,Vector3(0.30,0.23,0.54),Vector3(0,.99,-.12),Color.WHITE,201)
        _tail = Node3D.new()
        _tail.position = Vector3(0, 0.51, 0.65)
        _visual.add_child(_tail)
        _box(_tail, Vector3(0.26, 0.20, 0.84), Vector3(0, 0, 0.40), Color.WHITE, 201)
        _box(_tail, Vector3(0.48, 0.065, 0.29), Vector3(0, 0.03, 0.84), Color("#759189"))
        for side in [-1,1]:
            for end in [-1,1]:
                _box(self,Vector3(0.56,0.08,0.24),Vector3(side*0.59,0.39,end*0.43),Color("#446762"))
            _box(_head,Vector3(0.04,0.05,0.06),Vector3(side*.15,1.04,-.24),Color("#17282a"))
        return
    if kind in [Kind.HORSE, Kind.PONY]:
        _equine_model()
        return
    var hide: int = 192 + kind
    if kind in [Kind.COW,Kind.OX]:
        hide = 194 if kind == Kind.OX and coat_variant == 0 else CATTLE_TILES[coat_variant]
    elif kind == Kind.SHEEP:
        hide = [192,219,223,194,222][coat_variant]
    elif kind == Kind.DEER:
        hide = [199,197,195][coat_variant]
    if kind == Kind.OX:
        _box(self,Vector3(0.89,0.44,0.66),Vector3(0,1.07,-0.27),Color.WHITE,hide)
    if kind == Kind.SHEEP:
        _box(self,Vector3(0.77,0.72,0.96),Vector3(0,0.77,0.02),Color.WHITE,hide)
    var model_kind: int = Kind.HORSE if kind in [Kind.PONY, Kind.DEER] else kind
    var palette: Array[Color] = [Color("#ded6b8"), Color("#976447"), Color("#675149"), Color("#935e3d")]
    var coat: Color = palette[model_kind]
    if kind == Kind.SHEEP:
        coat = [Color("#ded6b8"),Color("#66534b"),Color("#aaa9a7"),Color("#916b52"),Color("#dac19e")][coat_variant]
    var dark: Color = coat.darkened(0.44)
    var length: float = [0.88, 1.16, 1.28, 1.34][model_kind]
    var width: float = [0.62, 0.72, 0.87, 0.64][model_kind]
    if kind == Kind.DEER:
        width = 0.43
        length = 1.08
    elif kind == Kind.OX:
        width = 0.98
        length = 1.44
    elif kind == Kind.PONY:
        width = 0.72
        length = 1.10
    var knee: float = 0.64 if model_kind == Kind.HORSE else 0.53
    if kind == Kind.DEER:
        knee = 0.86
    elif kind == Kind.PONY:
        knee = 0.48
    var belly: float = 0.79 if kind in [Kind.COW, Kind.OX] else (0.45 if kind == Kind.DEER else 0.58)
    _box(self, Vector3(width, belly, length), Vector3(0, knee + 0.23, 0.03), coat, hide)
    var head_y: float = knee + (0.69 if model_kind == Kind.HORSE else 0.43)
    var head_z: float = -length * 0.54
    if kind == Kind.DEER:
        _box(self,Vector3(0.22,0.55,0.25),Vector3(0,head_y-0.22,head_z+0.08),Color.WHITE,hide)
    elif kind == Kind.COW:
        _box(self,Vector3(0.34,0.19,0.28),Vector3(0,knee-0.14,length*0.26),Color("#d39f8c"))

    elif kind == Kind.SHEEP:
        for shoulder in [-1,1]:
            _box(self,Vector3(0.20,0.53,0.70),Vector3(shoulder*0.35,0.78,0.02),Color.WHITE,hide)
    if kind in [Kind.COW,Kind.OX]:
        _tail = Node3D.new()
        _tail.position = Vector3(0,knee+.43,length*.5+.065)
        _visual.add_child(_tail)
        _box(_tail,Vector3(.065,.54,.065),Vector3(0,-.25,0),Color.WHITE,hide)
        _box(_tail,Vector3(.10,.16,.095),Vector3(0,-.56,0),dark)
    _head = Node3D.new()
    _visual.add_child(_head)
    _box(_head, Vector3(width * 0.69, 0.38, 0.42), Vector3(0, head_y, head_z), dark if kind == Kind.SHEEP else coat, -1 if kind == Kind.SHEEP else hide)
    _box(_head, Vector3(width * 0.58, 0.19, 0.23), Vector3(0, head_y - 0.085, head_z - 0.24), coat.lightened(0.28))
    for side in [-1.0, 1.0]:
        _box(_head,Vector3(.018,.018,.012),Vector3(side*width*.24+.009,head_y+.08,head_z-.232),Color("#fff4d2"))
        if kind != Kind.COW:
            _box(_head,Vector3(.041,.03,.018),Vector3(side*width*.135,head_y-.06,head_z-.357),dark)
        _box(_head, Vector3(0.057, 0.058, 0.03), Vector3(side * width * 0.24, head_y + 0.068, head_z - 0.215), Color("#232823"))
        _box(_head, Vector3(0.15, 0.105, 0.155), Vector3(side * width * 0.39, head_y + 0.12, head_z + 0.03), dark)
        if kind == Kind.OX:
            _box(_head, Vector3(0.19, 0.075, 0.10), Vector3(side * 0.37, head_y + 0.22, head_z), Color("#e0d2af"))
            _box(_head, Vector3(0.072, 0.16, 0.095), Vector3(side * 0.441, head_y + 0.28, head_z), Color("#e0d2af"))
        if model_kind == Kind.HORSE:
            _box(_head, Vector3(0.092, 0.21, 0.107), Vector3(side * 0.14, head_y + 0.24, head_z + 0.04), coat)
        if kind == Kind.COW:
            _box(_head,Vector3(0.10,0.16,0.11),Vector3(side*0.20,head_y+0.24,head_z),Color("#dbcead"))
            if side < 0:
                _box(_head,Vector3(0.44,0.21,0.17),Vector3(0,head_y-0.08,head_z-0.30),Color("#d5a095"))
            _box(_head,Vector3(0.064,0.047,0.02),Vector3(side*0.115,head_y-0.08,head_z-0.395),Color("#5e4241"))
            _box(self, Vector3(0.015, 0.30, 0.43), Vector3(side * (width * 0.5 + 0.002), knee + 0.19, side * 0.16), Color("#e5d7b8"))
        for end in [-1.0, 1.0]:
            var leg := Node3D.new()
            leg.position = Vector3(side * width * 0.34, knee, end * length * 0.35)
            _visual.add_child(leg)
            _legs.append(leg)
            _box(leg, Vector3(0.155, knee - 0.08, 0.17), Vector3(0, -knee * 0.44, 0), dark)
            _box(leg, Vector3(0.175, 0.12, 0.185), Vector3(0, -knee + 0.055, 0), Color("#483a34"))
    if not _tail:
        _box(self, Vector3(0.11, 0.30 if model_kind == Kind.HORSE else 0.18, 0.14), Vector3(0, knee + 0.10, length * 0.61), dark)

    if kind == Kind.DEER:
        for side in [-1,1]:
            _box(_head,Vector3(0.09,0.43,0.10),Vector3(side*0.18,head_y+0.34,head_z),dark)
            _box(_head,Vector3(0.095,0.31,0.10),Vector3(side*0.38,head_y+0.58,head_z+0.05),dark)
            _box(_head,Vector3(0.085,0.18,0.09),Vector3(side*0.27,head_y+0.51,head_z-0.04),dark)
            _box(_head,Vector3(0.31,0.075,0.11),Vector3(side*0.25,head_y+0.44,head_z),dark)
    _head.position = Vector3(0,head_y,head_z)
    if juvenile:
        _head.scale = Vector3.ONE * 1.13


# O pônei tem tronco mais curto e canelas menores. O pivô de cada perna continua no ombro/quadril.
func _equine_model() -> void:
    var pony := kind == Kind.PONY
    var coat: int = HORSE_TILES[coat_variant]
    if pony and coat_variant in [0, 6]:
        coat = 197 if coat_variant == 0 else 195
    var mane: int = MANE_TILES[mane_variant]
    var leg_y := 0.50 if pony else 0.69
    var length := 1.10 if pony else 1.34
    var body_y := leg_y+0.22
    var width := 0.68 if pony else 0.58
    if not _barrels.has(coat):
        _barrels[coat] = preload("res://scripts/voxel/voxel_geometry.gd").equine_barrel(coat)
    var barrel := MeshInstance3D.new()
    barrel.mesh = _barrels[coat]
    barrel.material_override = world.mat_opaque
    barrel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    barrel.position.y = body_y
    barrel.scale = Vector3(width,0.63,length)
    _visual.add_child(barrel)
    if saddle:
        _saddle_model(width, body_y)
    _head = Node3D.new()
    _head.position = Vector3(0,body_y+0.14,-length*0.36)
    _visual.add_child(_head)
    var neck := Node3D.new()
    neck.rotation.x = -0.40
    _head.add_child(neck)
    _box(neck,Vector3(0.32,0.50,0.32),Vector3(0,0.22,-0.03),Color.WHITE,coat)
    _box(neck,Vector3(0.26,0.32,0.26),Vector3(0,0.49,-0.06),Color.WHITE,coat)
    _box(neck,Vector3(0.13,0.61,0.11),Vector3(0,0.34,0.13),Color.WHITE,mane)
    var poll := Node3D.new()
    poll.position = Vector3(0,0.56,-0.33)
    poll.rotation.x = -0.32
    _head.add_child(poll)
    _box(poll,Vector3(0.29,0.30,0.36),Vector3(0,0.00,-0.07),Color.WHITE,coat)
    _box(poll,Vector3(0.22,0.20,0.29),Vector3(0,-0.035,-0.33),Color.WHITE,coat)
    _box(poll,Vector3(0.254,0.137,0.22),Vector3(0,-0.105,-0.16),Color.WHITE,coat)
    _box(poll,Vector3(0.235,0.14,0.16),Vector3(0,-0.065,-0.47),Color.WHITE,220)
    _box(poll,Vector3(0.126,0.074,0.225),Vector3(0,0.158,-0.024),Color.WHITE,mane)
    if markings != 1:
        _box(poll,Vector3(.073,.02,.24),Vector3(0,.073,-.30),Color("#e2cfad"))
    if markings >= 2:
        _box(poll,Vector3(.085,.112,.025),Vector3(0,.09,-.246),Color("#f1e2c1"))
    if pony:
        poll.scale = Vector3.ONE * 1.09
    _ears = Node3D.new()
    _ears.position = Vector3(0,.12,.035)
    poll.add_child(_ears)
    for side in [-1,1]:
        _box(_ears,Vector3(0.074,0.18,0.075),Vector3(side*0.093,.08,0),Color.WHITE,coat)
        _box(_ears,Vector3(0.035,0.105,0.012),Vector3(side*0.093,.09,-.041),Color("#61443b"))
        _box(poll,Vector3(0.016,0.045,0.064),Vector3(side*0.149,0.047,-0.146),Color("#211d1d"))
        _box(poll,Vector3(0.012,0.016,0.022),Vector3(side*0.158,0.059,-0.165),Color("#e8d3ad"))
        _box(poll,Vector3(0.035,0.028,0.012),Vector3(side*0.072,-0.052,-0.553),Color("#332b2d"))
        for end in [-1,1]:
            var leg := Node3D.new()
            leg.position = Vector3(side*width*0.34,leg_y,end*length*0.335)
            _visual.add_child(leg)
            _legs.append(leg)
            var hock := 0.038 if end > 0 else 0.0
            _box(leg,Vector3(0.18,leg_y*0.55,0.22),Vector3(0,-leg_y*0.19,0),Color.WHITE,coat)
            _box(leg,Vector3(0.112,leg_y*0.49,0.12),Vector3(0,-leg_y*0.62,hock),Color.WHITE,221)
            _box(leg,Vector3(0.125,leg_y*0.18,0.135),Vector3(0,-leg_y*0.83,0),Color.WHITE,222 if markings == 0 or (markings == 3 and end > 0) else coat)
            _box(leg,Vector3(0.143,leg_y*0.13,0.18),Vector3(0,-leg_y*0.94,-0.017),Color.WHITE,220)
    _tail = Node3D.new()
    _tail.position = Vector3(0,body_y+0.17,length*0.51)
    _visual.add_child(_tail)
    _box(_tail,Vector3(0.15,0.28,0.16),Vector3(0,-0.12,0.075),Color.WHITE,mane)
    _box(_tail,Vector3(0.15,0.43,0.17),Vector3(0,-0.43,0.13),Color.WHITE,mane)


func _saddle_model(width: float, body_y: float) -> void:
    var gear := Node3D.new()
    gear.name = "Sela"
    gear.position = Vector3(0, body_y, 0.04)
    _seat_local_y = gear.position.y + .415
    _visual.add_child(gear)
    var leather := Color("#763f28")
    var edge := Color("#48291e")
    var blanket := Color("#286563")
    var brass := Color("#d8a557")
    _box(gear, Vector3(width,0.055,0.70), Vector3(0,0.325,0), blanket)
    _box(gear, Vector3(0.44,0.07,0.48), Vector3(0,0.38,0), leather)
    _box(gear, Vector3(0.45,0.10,0.08), Vector3(0,0.43,0.22), edge)
    _box(gear, Vector3(0.38,0.08,0.075), Vector3(0,0.42,-0.21), edge)
    for side in [-1, 1]:
        var x: float = side * width * 0.49
        _box(gear, Vector3(0.055,0.35,0.70), Vector3(x,0.15,0), blanket)
        _box(gear, Vector3(0.06,0.035,0.70), Vector3(x,0,0), brass)
        _box(gear, Vector3(0.06,0.28,0.41), Vector3(x*1.08,0.22,0), leather)
        _box(gear, Vector3(0.035,0.45,0.075), Vector3(x*1.18,0.06,-0.04), edge)
        _box(gear, Vector3(0.10,0.045,0.15), Vector3(x*1.18,-0.15,-0.04), brass)


static var _heart_texture: ImageTexture

func show_affection() -> void:
    if _heart_texture == null:
        var shape := ["0110110","1222221","1222221","0122210","0012100","0001000"]
        var img := Image.create(7,6,false,Image.FORMAT_RGBA8)
        img.fill(Color.TRANSPARENT)
        for y in range(shape.size()):
            for x in range(7):
                if shape[y][x] != "0":
                    img.set_pixel(x,y,Color("#ff737e") if shape[y][x]=="2" else Color("#a7324b"))
        img.set_pixel(2,1,Color("#ffe4d6"))
        _heart_texture = ImageTexture.create_from_image(img)
    var nod := _visual.create_tween()
    nod.tween_property(_visual,"rotation:z",0.085,0.13)
    nod.tween_property(_visual,"rotation:z",-0.065,0.18)
    nod.tween_property(_visual,"rotation:z",0.0,0.19)
    for i in range(4):
        var heart := Sprite3D.new()
        heart.texture = _heart_texture
        heart.pixel_size = 0.034
        heart.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        heart.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
        heart.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(heart)
        var drift := Vector3.FORWARD.rotated(Vector3.UP,float(i)*TAU/4.0+0.3)
        heart.position = Vector3.UP*(body.height+0.12) + drift*0.20
        var rise := heart.create_tween().set_parallel(true)
        rise.tween_property(heart,"position",heart.position+Vector3.UP*(0.55+i*0.08)+drift*0.29,0.8)
        rise.tween_property(heart,"modulate:a",0.0,0.35).set_delay(0.45)
        rise.chain().tween_callback(heart.queue_free)

func _snow_model() -> void:
    _box(self, Vector3(0.84, 0.60, 0.80), Vector3(0, 0.30, 0), Color("#d9e8e9"))
    _box(self, Vector3(0.68, 0.53, 0.65), Vector3(0, 0.85, 0), Color("#e7f0ed"))
    _box(self, Vector3(0.51, 0.48, 0.51), Vector3(0, 1.34, 0), Color("#f0f4ed"))
    _box(self, Vector3(0.53, 0.10, 0.55), Vector3(0, 1.61, 0), Color("#5a455e"))
    _box(self, Vector3(0.37, 0.18, 0.38), Vector3(0, 1.71, 0), Color("#5a455e"))
    for side in [-1.0, 1.0]:
        _box(self, Vector3(0.06, 0.065, 0.018), Vector3(side * 0.11, 1.39, -0.26), Color("#32343c"))
        _box(self, Vector3(0.31, 0.075, 0.078), Vector3(side * 0.44, 0.92, -0.025), Color("#775741"))
    _box(self, Vector3(0.086, 0.10, 0.22), Vector3(0, 1.31, -0.35), Color("#d68a4d"))


func hurt(amount: float, from_position: Vector3, player_hit: bool = false) -> void:
    if hp <= 0.0 or amount <= 0.0:
        return
    if kind != Kind.BOAT:
        var clip: String = "snow" if kind == Kind.SNOW_GUARDIAN else VOICES[kind]
        var pitch := 1.18 if juvenile or kind == Kind.PONY else 1.0
        if player_hit:
            Sfx.play_hit_voice(clip, get_instance_id(), pitch)
        else:
            Sfx.play_animal(clip, global_position, true, get_instance_id(), pitch)
        _voice_time = 4.0
    Feedback.flash(_visual)
    hp -= amount
    if hp <= 0.0:
        if kind == Kind.BOAT:
            release_boat_passenger(true)
            if is_instance_valid(rider):
                rider.dismount()
            manager.drops.spawn(global_position,boat_item,1)
        if saddle:
            if is_instance_valid(rider):
                rider.dismount()
            for stack in cargo:
                if stack != null:
                    manager.drops.spawn(global_position, stack.id, stack.count, stack.durability, Vector3.ZERO, stack.protection, stack.art, stack.sharpness, stack.feather_falling)
            cargo.fill(null)
            manager.drops.spawn(global_position, Ids.SADDLE, 1)
        var cut: int = Ids.CUT_BY_KIND[kind]
        if cut >= 0:
            var amount_dropped: int = 1 if juvenile else [1,2,2,2,1,1,1,4][cut]
            manager.drops.spawn(global_position + Vector3.UP * 0.4, Ids.CUT_FIRST + cut, amount_dropped)
            if kind in [Kind.COW, Kind.OX] and not juvenile:
                manager.drops.spawn(global_position + Vector3.UP * 0.5, Ids.LEATHER, 2)
            elif kind == Kind.SHEEP:
                manager.drops.spawn(global_position + Vector3.UP * 0.5, Ids.WOOL, 1)
        died.emit(self)
        Feedback.fall(self, body.half_w)
        return
    if FLEE_SPEED[kind] > 0.0:
        var away: Vector3 = global_position - from_position
        _direction = Vector3(away.x, 0, away.z).normalized()
        if _direction.is_zero_approx():
            _direction = -global_basis.z
        _escape_heading = _direction
        _flee_time = 2.6
        _flight_planned = false
        _hop_time = 0.0
        _reroute = true
        _land_goal = Vector3i((body.pos + _direction * minf(9.0,FLEE_SPEED[kind]*2.1)).floor())


func _physics_process(delta: float) -> void:
    if world == null or hp <= 0.0 or is_instance_valid(rider):
        return
    if kind == Kind.BOAT:
        var previous: Vector3 = body.pos
        _boat_vertical(delta, _boat_surface())
        _velocity.x = move_toward(_velocity.x, 0.0, delta * 4.0)
        _velocity.z = move_toward(_velocity.z, 0.0, delta * 4.0)
        var current: Vector3 = world.water_current(body.pos + Vector3.UP * 0.05)
        current.y = 0.0
        body.move(world, (_velocity + current) * delta)
        if body.blocked_y:
            _velocity.y = 0.0
        _follow_boat_passenger(previous, rotation.y)
        _sync_position()
        return
    _update_voice(delta)
    if kind == Kind.SNOW_GUARDIAN:
        _guard(delta)
    elif kind == Kind.NESS:
        _swim_ness(delta)
        return
    elif kind == Kind.BEE:
        _fly_bee(delta)
        return
    elif kind == Kind.RABBIT:
        _move_rabbit(delta)
        return
    elif kind != Kind.BOAT:
        _graze(delta)
    var speed: float = FLEE_SPEED[kind] if _flee_time > 0.0 else (1.45 if kind == Kind.HORSE else 1.04)
    var accel:=38.0 if _flee_time>0.0 else 9.0
    _velocity.x = move_toward(_velocity.x, _direction.x * speed, delta * accel)
    _velocity.z = move_toward(_velocity.z, _direction.z * speed, delta * accel)
    _velocity.y = maxf(_velocity.y - 19.0 * delta, -25.0)
    var sample: Vector3 = body.pos + Vector3.UP * 0.15
    if world.water_contains(sample):
        _velocity.y = move_toward(_velocity.y, 0.35 if kind in [Kind.BOAT,Kind.NESS] else 1.2, delta * 8.0)
    body.move(world, (_velocity + world.water_current(sample)) * delta)
    if body.blocked_y:
        _velocity.y = 0.0
    if body.blocked_x:
        _velocity.x = 0.0
    if body.blocked_z:
        _velocity.z = 0.0
    _sync_position()
    if _direction.length_squared() > 0.1:
        rotation.y = lerp_angle(rotation.y, atan2(-_direction.x, -_direction.z), minf(1.0, delta * 5.0))
    _animate_legs(delta)


func _choose_flight_target() -> void:
    var heading := _direction if _flee_time>0.0 else Vector3.FORWARD.rotated(Vector3.UP,randf()*TAU)
    var length := randf_range(3.8,5.8) if _flee_time>0.0 else randf_range(2.4,4.2)
    var base: Vector3 = body.pos
    var height := randf_range(-0.36,0.48)
    # A altura local usa o piso sob a abelha, inclusive debaixo da copa.
    for depth in range(4):
        var y := floori(base.y)-depth
        if world.collision_height(floori(base.x),y,floori(base.z))>0.0:
            height = clampf(y+2.25-base.y,-0.58,1.35)+randf_range(-0.16,0.20)
            break
    var forage_target:=Vector3.INF
    if _flee_time<=0.0:
        _forage_cell=manager.apiary.nearest(base,nectar)
        if _forage_cell.y>=0:
            forage_target=manager.apiary.entrance(_forage_cell,base) if nectar else Vector3(_forage_cell)+Vector3(.5,.70,.5)
            if forage_target.is_finite():
                var reach: Vector3=forage_target-base
                if reach.length()<0.86:
                    if nectar:
                        if manager.apiary.enter(self,_forage_cell): return
                    else:
                        nectar=true
                    _flight_planned=false
                    return
                var flat:=Vector3(reach.x,0,reach.z)
                if flat.length_squared()>.001: heading=flat.normalized()
                length=minf(length,flat.length())
                height=clampf(reach.y,-1.15,1.35)
    var best_distance := 0.0
    var best_score := -INF
    _flight_target = base
    for angle in [0.0,0.7,-0.7,1.5,-1.5,PI]:
        var offset: Vector3 = heading.rotated(Vector3.UP,angle)*length + Vector3.UP*height
        for step in range(1,11):
            var dest: Vector3 = base + offset*(step/10.0)
            if body.overlaps(world,dest) or world.water_contains(dest+Vector3.UP*.05):
                break
            var covered := dest.distance_squared_to(base)
            var score := covered
            if forage_target.is_finite():
                score = -dest.distance_squared_to(forage_target)
            if score>best_score:
                best_score = score
                best_distance = covered
                _flight_target = dest
        if best_distance>0.04 and best_distance>=(length*length+height*height)*.78:
            break
    if best_distance<0.16:
        for side: Vector3 in [Vector3.UP,Vector3.LEFT,Vector3.RIGHT,Vector3.BACK,Vector3.FORWARD,Vector3.DOWN]:
            var probe:=base+side*.72
            if not body.overlaps(world,probe) and not world.water_contains(probe):
                _flight_target = probe
                break
    _flight_blocked = _flight_target.distance_squared_to(base)<0.09
    _flight_planned = true

func _fly_bee(delta: float) -> void:
    _flee_time=maxf(0.0,_flee_time-delta)
    if not _flight_planned or (not _flight_blocked and body.pos.distance_squared_to(_flight_target)<0.15):
        _choose_flight_target()
        if is_queued_for_deletion() or not _flight_planned: return
    var offset: Vector3 = _flight_target-body.pos
    var speed: float = FLEE_SPEED[kind] if _flee_time>0.0 else 1.72
    var desired := offset.normalized()*minf(speed,offset.length()*4.0)
    _velocity = _velocity.move_toward(desired,delta*9.0)
    body.move(world,_velocity*delta)
    if not _flight_blocked and (body.blocked_x or body.blocked_z or body.blocked_y):
        _flight_planned=false
    _sync_position()
    if _velocity.length_squared()>.10:
        rotation.y=lerp_angle(rotation.y,atan2(-_velocity.x,-_velocity.z),minf(delta*7.0,1.0))
    _animate_legs(delta)
    _visual.rotation.x = lerpf(_visual.rotation.x,-0.12*_velocity.length(),minf(delta*6.0,1.0))
    if _detail_step(delta):
        _visual.position.y = sin(_idle_phase * 2.0) * .065
    _wings[0].rotation.z = sin(_phase*23.0)*0.95
    _wings[1].rotation.z = -_wings[0].rotation.z


func _move_rabbit(delta: float) -> void:
    _flee_time = maxf(0.0, _flee_time - delta)
    if body.on_floor:
        _velocity = Vector3.ZERO
        _hop_time -= delta
        if _hop_time <= 0.0:
            if _flee_time <= 0.0:
                var heading := randf_range(-PI, PI) if _direction.is_zero_approx() else atan2(_direction.x, _direction.z) + randf_range(-0.85, 0.85)
                _direction = Vector3(sin(heading), 0, cos(heading))
            var step_up := false
            var pace: float = 3.6 if _flee_time > 0.0 else 2.25
            var safe := false
            for attempt in range(6):
                var aim: Vector3 = body.pos + _direction * 0.64
                step_up = body.overlaps(world, aim)
                var lift := 7.0 if step_up else 5.7
                var reach := pace * 2.0 * lift / 18.0
                var landing: Vector3 = body.pos + _direction * reach
                if step_up:
                    landing.y += 1.0
                if Navigation.stance(world,body,landing) and (step_up or Navigation.direct(world,body,body.pos,_direction,reach)):
                    safe = true
                    break
                _direction = _direction.rotated(Vector3.UP, PI / 3.0)
            if safe:
                _velocity = _direction * pace
                _velocity.y = 7.0 if step_up else 5.7
            _hop_time = randf_range(0.12, 0.38)
    if world.water_contains(body.pos + Vector3.UP * 0.12):
        _velocity.y = move_toward(_velocity.y, 2.2, delta * 9.0)
    else:
        _velocity.y = maxf(-20.0, _velocity.y - 18.0 * delta)
    body.move(world, _velocity * delta)
    if body.blocked_y:
        _velocity.y = 0.0
    _sync_position()
    if not _direction.is_zero_approx():
        rotation.y = lerp_angle(rotation.y, atan2(-_direction.x,-_direction.z), minf(1.0, delta * 11.0))
    var stretch: float = clampf(_velocity.y / 6.0, -0.8, 1.0)
    _visual.rotation.x = -0.26 * stretch
    if _detail_step(delta):
        _ears.rotation.x = .18 + .44 * absf(stretch) + .1 * sin(_idle_phase * 3.0)
    for foot in _legs:
        foot.rotation.x = -0.83 * stretch


func call_nearby() -> void:
    if not VOICES[kind].is_empty():
        Sfx.play_animal(VOICES[kind], global_position, false, get_instance_id())
        _voice_time = 1.25 if kind == Kind.BEE else randf_range(5.0, 10.0)


func _update_voice(delta: float) -> void:
    var clip: String = VOICES[kind]
    if clip.is_empty():
        return
    _voice_time -= delta
    if _voice_time > 0.0:
        return
    _voice_time = randf_range(2.80, 3.40) if kind == Kind.BEE else randf_range(5.5, 14.0)
    var distance_sq: float = manager.player.global_position.distance_squared_to(global_position)
    if distance_sq < (100.0 if kind == Kind.BEE else 840.0):
        Sfx.play_animal(clip, global_position, false, get_instance_id())


func _ness_in_water(at: Vector3) -> bool:
    return world.water_contains(at + Vector3.UP * 0.12)


func _swim_ness(delta: float) -> void:
    var player = manager.player
    var offset: Vector3 = player.global_position - global_position
    var swimming: bool = _ness_in_water(body.pos)
    if not swimming:
        # Recoloca ovos ou salvamentos antigos que começaram fora da superfície.
        for depth in [0.38, 0.7, 1.0]:
            var lower: Vector3 = body.pos - Vector3.UP * depth
            if _ness_in_water(lower) and not body.overlaps(world, lower):
                body.pos = lower
                global_position = lower
                return
        return
    var chasing: bool = not juvenile and not player.creative and player.in_water and offset.length_squared() < 400.0 and not player.spectator
    _wander_time -= delta
    if _wander_time <= 0.0:
        var bearing: float = atan2(offset.x, offset.z) if chasing else randf_range(-PI, PI)
        _direction = Vector3.ZERO
        for turn in [0.0, 0.65, -0.65, 1.3, -1.3, 2.1, -2.1, PI]:
            var heading := Vector3(sin(bearing + turn),0.0,cos(bearing + turn))
            var probe: Vector3 = body.pos + heading * 0.85
            if _ness_in_water(probe) and not body.overlaps(world, probe):
                _direction = heading
                break
        _wander_time = 0.45 if chasing else randf_range(1.4, 2.8)
        if not _direction.is_zero_approx():
            _direction.y = clampf(offset.y * 0.22,-0.35,0.35) if chasing else randf_range(-0.20,0.20)
    _velocity = _velocity.move_toward(_direction * (4.0 if chasing else 2.0), 5.5 * delta)
    var motion: Vector3 = _velocity * delta
    var ahead: Vector3 = body.pos + Vector3(motion.x, 0, motion.z).normalized() * 0.55
    if not _ness_in_water(ahead):
        motion.x = 0.0
        motion.z = 0.0
        _wander_time = 0.0
    if not _ness_in_water(body.pos + Vector3.UP * motion.y):
        motion.y = 0.0
    var previous: Vector3 = body.pos
    body.move(world, motion)
    if body.blocked_x or body.blocked_z:
        _wander_time = 0.0
    if not _ness_in_water(body.pos):
        body.pos = previous
    _sync_position()
    if _direction.length_squared() > 0.1:
        rotation.y = lerp_angle(rotation.y, atan2(-_direction.x, -_direction.z), minf(delta * 3.0, 1.0))
    _phase = fposmod(_phase + delta * 7.0, TAU)
    _tail.rotation.y = sin(_phase) * 0.37
    _visual.rotation.z = sin(_phase) * 0.065
    if _detail_step(delta):
        _head.rotation = Vector3(.065 * sin(_idle_phase), 0, .08 * sin(_idle_phase * 2.0))
    _attack_time -= delta
    if chasing and offset.length_squared() < 13.0 and _attack_time <= 0.0:
        _attack_time = 1.8
        _voice_time = 10.0
        Sfx.play_animal("ness", global_position, false, get_instance_id())
        player.take_damage(7.0, global_position, 3.0)


# Chamado apenas pela simulação já ativa deste indivíduo. A locomoção
# continua independente dos detalhes cosméticos, inclusive na montaria.
func _detail_step(delta: float) -> bool:
    if not _visual.visible or not is_instance_valid(manager.player):
        return false
    # A pose neutra é a mesma usada fora do alcance dos detalhes.
    var distance_sq: float = body.pos.distance_squared_to(manager.player.global_position) if _settings.animate_animals else INF
    if distance_sq > 1024.0:
        if _detail_active:
            _detail_active = false
            _detail_elapsed = 0.0
            for pivot in [_head, _tail, _ears]:
                if pivot != null and not (pivot == _tail and kind == Kind.NESS):
                    pivot.rotation = Vector3.ZERO
            if kind == Kind.BEE:
                _visual.position.y = 0.0
        return false
    _detail_elapsed += delta
    if _detail_active and distance_sq > 256.0 and _detail_elapsed < 1.0/15.0:
        return false
    _detail_active = true
    _idle_phase = fposmod(_idle_phase + _detail_elapsed * 2.7, TAU)
    _detail_elapsed = 0.0
    return true


func _animate_legs(delta: float) -> void:
    if _contact != null:
        _contact.visible = body.on_floor
    var moving: float = Vector2(_velocity.x, _velocity.z).length()
    _phase = fposmod(_phase + (3.0 if kind == Kind.BEE else moving * 4.0) * delta, TAU)
    # _detail_step zera o acumulador ao atualizar a pose a 15 Hz.
    var pose_delta := _detail_elapsed + delta
    if _head != null and _detail_step(delta):
        var calm := moving < .08 and _flee_time <= 0.0 and not is_instance_valid(rider)
        var rest := sin(_idle_phase)
        var flick := maxf(0.0, sin(_idle_phase * 2.0) - .72)
        if kind in [Kind.COW,Kind.OX]:
            _tail.rotation.z = rest * .24 + flick * 1.45
        elif kind in [Kind.HORSE,Kind.PONY]:
            _tail.rotation.z = rest * .12 + flick
            _tail.rotation.x = .09 + absf(sin(_phase))*minf(moving*.06,.30)
            _ears.rotation.x = -.16 if not calm else flick * 1.25
        elif kind == Kind.SQUIRREL:
            _tail.rotation.x = .18 * sin(_phase) + .09 * rest
        var head_pitch := sin(_phase * 2.0) * minf(.13, moving * .045)
        if calm:
            head_pitch = rest * .05
            if _wander_time < 1.7:
                var grazing := sin(PI * clampf(_wander_time / 1.7, 0.0, 1.0))
                head_pitch -= (.35 + .042 * sin(_idle_phase * 5.0)) * grazing
        var blend := 1.0 - exp(-9.0 * pose_delta)
        _head.rotation.x = lerpf(_head.rotation.x, head_pitch, blend)
        _head.rotation.y = lerpf(_head.rotation.y, .09 * rest if calm else 0.0, blend)
    for i in range(_legs.size()):
        var sign_value: float = 1.0 if i == 0 or i == 3 else -1.0
        _legs[i].rotation.x = sin(_phase) * sign_value * minf(moving * 0.52, 0.8)


func pause_grazing() -> void:
    _wander_time = maxf(_wander_time,1.6)
    _trail.clear()
    _reroute = false
    _direction = Vector3.ZERO


func _graze(delta: float) -> void:
    _flee_time = maxf(0, _flee_time - delta)
    _wander_time -= delta
    if _flee_time <= 0.0 and _wander_time <= 0.0:
        _wander_time = randf_range(3.5,7.0)
        _trail.clear()
        _direction = Vector3.ZERO
        if randf() > 0.32:
            var heading := Vector3.FORWARD.rotated(Vector3.UP,randf()*TAU)
            if pasture.is_finite() and pasture.distance_squared_to(body.pos)>36:
                heading = (pasture-body.pos).normalized()
            _land_goal = Vector3i((body.pos + heading*randf_range(3.0,6.0)).floor())
            _reroute = true
    if _reroute:
        if (_flee_time <= 0.0 and is_instance_valid(manager) and manager.has_method("claim_grazing_route")
                and not manager.claim_grazing_route()):
            _direction = Vector3.ZERO
            return
        var start := Vector3i(body.pos.floor())
        var away := _escape_heading if _flee_time > 0.0 else Vector3.ZERO
        _trail = Navigation.route(world, start, _land_goal, body, away)
        if _trail.is_empty() and not away.is_zero_approx():
            # Um animal largo pode estar entre células sem uma postura central válida.
            for turn in [0.0, 0.7, -0.7, PI * 0.5, -PI * 0.5]:
                var heading := away.rotated(Vector3.UP, turn)
                var candidate := Vector3i((body.pos + heading * 2.5).floor())
                var stride: Vector3 = Vector3(candidate) + Vector3(0.5, 0, 0.5) - body.pos
                stride.y = 0.0
                if Navigation.direct(world, body, body.pos, stride.normalized(), stride.length()):
                    _trail.append(candidate)
                    break
        if _trail.is_empty() and away.is_zero_approx():
            # Ao topar uma parede, procura uma saída lateral uma vez nessa decisão.
            var escape := Vector3(_land_goal-start).normalized()
            for turn in [PI*0.36,-PI*0.36,PI*0.5,-PI*0.5]:
                var side := escape.rotated(Vector3.UP,turn)
                if Navigation.direct(world,body,body.pos,side,1.7):
                    _land_goal=Vector3i((body.pos+side*2.5).floor())
                    _trail=Navigation.route(world,start,_land_goal,body)
                    if not _trail.is_empty(): break
        _reroute = false
    _direction = Vector3.ZERO
    while not _trail.is_empty():
        var toward: Vector3 = Vector3(_trail.front()) + Vector3(0.5,0,0.5) - body.pos
        var flat := Vector3(toward.x,0,toward.z)
        if flat.length_squared() > 0.035 or toward.y > 0.3:
            _direction = flat.normalized()
            # Freia antes da curva ou do fim da rota, sobretudo em fuga rápida.
            if _flee_time > 0.0 and body.on_floor and absf(toward.y) < 0.3:
                var corner := _trail.size() == 1 or _direction.dot(Vector3(_trail[1] - _trail[0])) < 0.95
                if corner:
                    var limit := sqrt(2.0 * 38.0 * flat.length())
                    _direction *= minf(1.0, limit / FLEE_SPEED[kind])
            if toward.y > 0.3 and body.on_floor and flat.length_squared() < 1.9:
                _velocity.y = 7.2
            break
        _trail.pop_front()

func _terrain_changed(p: Vector3i, old: int, new_id: int) -> void:
    if not Navigation.hazard_changed(old,new_id):
        return
    if kind==Kind.SNOW_GUARDIAN:
        if not _guard_dirty and Vector3(p).distance_squared_to(body.pos)<144:
            _guard_dirty=true
        return
    if kind==Kind.BEE:
        if _flight_blocked and Vector3(p).distance_squared_to(body.pos)<25:
            _flight_planned=false
        return
    if _trail.is_empty() or _reroute:
        return
    if absf(p.x-body.pos.x) <= 7 and absf(p.z-body.pos.z) <= 7:
        for cell in _trail:
            if absi(p.x-cell.x)<=1 and absi(p.z-cell.z)<=1 and p.y>=cell.y-1 and p.y<=cell.y+ceili(body.height):
                _reroute = true
                break

func _guard(delta: float) -> void:
    if _attack_time>0:
        _attack_time=maxf(0.0,_attack_time-delta)
        if _attack_time>0: return
        _guard_dirty=true
    if not _guard_dirty: return
    _guard_dirty=false
    var target: Node3D
    var best: float = 11.0
    var origin: Vector3 = global_position + Vector3.UP * 1.28
    for hostile in manager.mobs:
        if not is_instance_valid(hostile) or hostile.hp <= 0.0:
            continue
        var p: Vector3 = hostile.global_position + Vector3.UP
        var ray: Vector3 = p - origin
        if ray.length() < best and world.raycast(origin, ray, ray.length()).is_empty():
            best = ray.length()
            target = hostile
    if target == null:
        _direction = Vector3.ZERO
        return
    var aim: Vector3 = target.global_position - global_position
    rotation.y = atan2(-aim.x, -aim.z)
    _attack_time = 1.55
    _throw_snowball(origin, target)


func _throw_snowball(origin: Vector3, target: Node3D) -> void:
    var ball := Node3D.new()
    manager.add_child(ball)
    ball.global_position = origin
    _box(ball, Vector3.ONE * 0.15, Vector3.ZERO, Color("#edf9ff"))
    var end: Vector3 = target.global_position + Vector3.UP
    var flight: float = origin.distance_to(end) / 15.0
    var tween := ball.create_tween()
    tween.tween_property(ball, "global_position", end, flight)
    tween.tween_callback(func() -> void:
        if is_instance_valid(target) and target.global_position.distance_to(end - Vector3.UP) < 1.9:
            target.hurt(1.0, origin,0.2)
        ball.queue_free())
