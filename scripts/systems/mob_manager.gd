extends Node3D
## Gerencia os inimigos: geração noturna na superfície e local em cavernas, remoção por distância e raycast de ataque.

const Ids = preload("res://scripts/core/ids.gd")
const Animal = preload("res://scripts/systems/animal.gd")
const Mob = preload("res://scripts/systems/mob.gd")

const Squirrel = preload("res://scripts/systems/squirrel.gd")
const MAX_DENS := 3
var dens := {}
const MAX_MOBS := 8
const SPAWN_DELAY := [0.0,12.0,8.0,5.5,3.5]
const SPAWN_LIMIT := [0,4,6,7,MAX_MOBS]
const SURFACE_ONLY := -1024
const GALLERY := [Vector3i(-57,32,-10), Vector3i(-61,33,-12)]
var _gallery_seen := 0
var _spawn_timer := Timer.new()
var natural_spawning := true
var natural_monsters := true

var world: Node3D = null
var player: CharacterBody3D = null
var drops: Node3D = null
var sky: Node3D = null
var difficulty: int = 2
var daylight: float = 1.0
var apiary = preload("res://scripts/systems/apiary.gd").new()
var village: Node3D
var guardians: Array[Node3D] = []
var guardian_revision := 0
var mobs: Array = []
var animals: Array = []
var _stored_guardians: Array = []
var _stored_saddled: Dictionary = {}
var _population_timer: Timer
var _lighting_step := -1
var _night := false
var _grazing_route_frame := -1
var _boats: Dictionary = {}
var _transport_cells: Dictionary = {}
var _transport_index: Dictionary = {}
const PASSENGER := &"boat_passenger_owner"


## Um recálculo de passeio por passo de física no mundo. O animal conserva
## seu pedido até o próximo passo; fuga e montaria não usam essa cota.
func claim_grazing_route() -> bool:
    var frame := Engine.get_physics_frames()
    if frame == _grazing_route_frame:
        return false
    _grazing_route_frame = frame
    return true


func setup(p_world: Node3D, p_player: CharacterBody3D, p_drops: Node3D, p_sky: Node3D, p_difficulty: int) -> void:
    world = p_world
    player = p_player
    drops = p_drops
    sky = p_sky
    difficulty = p_difficulty
    add_child(_spawn_timer)
    _spawn_timer.one_shot = true
    _spawn_timer.timeout.connect(_spawn_tick)
    add_child(apiary)
    apiary.setup(self)
    _population_timer = Timer.new()
    _population_timer.one_shot = true
    add_child(_population_timer)
    _population_timer.timeout.connect(_refresh_population)
    if world.living:
        player.teleported.connect(_gallery_approach)
        player.moved_cell.connect(_gallery_approach)
        player.report_moved_cell = true
    world.surface_window_changed.connect(request_population)
    world.simulation_activated.connect(_active_chunk_added)
    world.simulation_deactivated.connect(_active_chunk_removed)
    request_population()
    _schedule_spawn()

static func _transport_key(at: Vector3) -> Vector2i:
    return Vector2i(floori(at.x) >> 2, floori(at.z) >> 2)


func _unindex_transport(actor: Variant) -> void:
    if _transport_index.has(actor):
        var key: Vector2i = _transport_index[actor]
        _transport_index.erase(actor)
        if _transport_cells.has(key):
            _transport_cells[key].erase(actor)
            if _transport_cells[key].is_empty():
                _transport_cells.erase(key)


func _index_transport(actor: Node3D) -> void:
    var key := _transport_key(actor.global_position)
    if _transport_index.has(actor) and _transport_index[actor] == key:
        return
    _unindex_transport(actor)
    _transport_index[actor] = key
    _transport_cells.get_or_add(key, {})[actor] = true


func _track_transport(actor: Node3D, is_boat: bool) -> void:
    if is_boat:
        _boats[actor] = true
    _index_transport(actor)
    actor.tree_exiting.connect(func() -> void:
        _unindex_transport(actor)
        _boats.erase(actor), CONNECT_ONE_SHOT)


func transport_displaced(actor: Node3D, _before: Vector3) -> void:
    # Só atores cadastrados por _track_transport têm limpeza ao sair da árvore.
    if actor.has_meta(PASSENGER) or not _transport_index.has(actor):
        return
    _index_transport(actor)
    if _boats.is_empty():
        return
    if _boats.has(actor):
        if (actor.has_meta(&"pending_boat_passenger") and not is_instance_valid(actor.boat_passenger)
                and actor.get_meta(&"pending_boat_cell", Vector3i.ZERO) != Vector3i(actor.global_position.floor())):
            var pending: Variant = actor.get_meta(&"pending_boat_passenger")
            actor.remove_meta(&"pending_boat_passenger")
            actor.remove_meta(&"pending_boat_cell")
            _restore_passenger(actor, pending)
        _board_near(actor)
        return
    var key := _transport_key(actor.global_position)
    for dx in range(-1, 2):
        for dz in range(-1, 2):
            for boat: Node3D in _transport_cells.get(key + Vector2i(dx, dz), {}):
                if _boats.has(boat) and boat.try_board_passenger(actor):
                    return


func _board_near(boat: Node3D) -> void:
    if is_instance_valid(boat.boat_passenger):
        return
    var key := _transport_key(boat.global_position)
    for dx in range(-1, 2):
        for dz in range(-1, 2):
            for actor: Node3D in _transport_cells.get(key + Vector2i(dx, dz), {}):
                if not _boats.has(actor) and boat.try_board_passenger(actor):
                    return


func push_boats(at: Vector3, direction: Vector3) -> void:
    if _boats.is_empty():
        return
    var key := _transport_key(at)
    for dx in range(-1, 2):
        for dz in range(-1, 2):
            for actor: Node3D in _transport_cells.get(key + Vector2i(dx, dz), {}).keys():
                if not is_instance_valid(actor):
                    continue
                var offset: Vector3 = actor.global_position - at
                var flat := Vector3(offset.x, 0, offset.z)
                if absf(offset.y) >= .60 or flat.length_squared() >= 1.35 or direction.dot(flat) <= .05:
                    continue
                if _boats.has(actor):
                    if not is_instance_valid(actor.rider):
                        actor._velocity.x = direction.x * 1.9
                        actor._velocity.z = direction.z * 1.9
                        _board_near(actor)
                    continue
                if (actor.has_meta(PASSENGER) or actor.hp <= 0.0 or (animals.has(actor) and (actor.kind not in [0,1,2,3,5,6,7]
                        or is_instance_valid(actor.rider)))) or not _boat_near(actor.global_position):
                    continue
                var previous: Vector3 = actor.global_position
                actor.body.move(world, direction * .042)
                actor.global_position = actor.body.pos
                if actor.global_position != previous:
                    transport_displaced(actor, previous)


func _boat_near(at: Vector3) -> bool:
    var key := _transport_key(at)
    for dx in range(-1, 2):
        for dz in range(-1, 2):
            for actor: Node3D in _transport_cells.get(key + Vector2i(dx, dz), {}):
                if _boats.has(actor) and actor.global_position.distance_squared_to(at) < 6.25:
                    return true
    return false

func _active_chunk_added(key: Vector2i) -> void:
    var waiting: Array = _stored_saddled.get(key, [])
    _stored_saddled.erase(key)
    for state: Dictionary in waiting:
        spawn_animal(int(state["kind"]), _saved_animal_position(state), state)
    var center := Vector2i(floori(player.position.x)>>4,floori(player.position.z)>>4)
    if (key-center).length_squared()<=9:
        request_population()

## O mesmo índice espacial dos transportes cobre só os 16 setores deste chunk.
func _active_chunk_removed(key: Vector2i) -> void:
    for dz in range(4):
        for dx in range(4):
            var sector := key * 4 + Vector2i(dx, dz)
            var bucket: Dictionary = _transport_cells.get(sector, {})
            for actor: Variant in bucket.keys():
                if not is_instance_valid(actor):
                    _unindex_transport(actor)
                    bucket.erase(actor)
                    continue
                if actor is Animal and actor.saddle:
                    _park_saddled(actor)
            if bucket.is_empty():
                _transport_cells.erase(sector)


func saddled_chunk_crossed(actor: Node3D) -> bool:
    return not _in_active_area(actor.global_position) and _park_saddled(actor)


func _park_saddled(actor: Node3D) -> bool:
    if (actor.hp <= 0.0 or actor.is_queued_for_deletion()
            or actor.has_meta(PASSENGER) or is_instance_valid(actor.rider)):
        return false
    _store_saddled(_guard_state(actor))
    _unindex_transport(actor)
    animals.erase(actor)
    actor.set_physics_process(false)
    actor.queue_free()
    return true


static func _saved_animal_position(state: Dictionary) -> Vector3:
    return Vector3(float(state.x), float(state.y), float(state.z))


func _store_saddled(state: Dictionary) -> void:
    var point := _saved_animal_position(state)
    var key := Vector2i(floori(point.x) >> 4, floori(point.z) >> 4)
    _stored_saddled.get_or_add(key, []).append(state)


func request_population() -> void:
    if _population_timer.is_stopped():
        _population_timer.start(0.4)



func _damage_for_difficulty() -> float:
    if difficulty <= 1:
        return 2.0
    if difficulty == 2:
        return 3.0
    return 3.75 if difficulty==3 else 4.5


func _process(_delta: float) -> void:
    daylight = sky.daylight
    var light_step := roundi(daylight*60)
    if light_step != _lighting_step:
        _lighting_step = light_step
        for m in mobs:
            if is_instance_valid(m):
                m.set_light(lerpf(0.4,1.0,daylight))
    _night = roundi(daylight * 8) == 0


func set_level(level: int) -> void:
    difficulty = clampi(level,0,4)
    _spawn_timer.stop()
    for mob in mobs:
        mob.damage_amount = _damage_for_difficulty()
    _schedule_spawn()


func set_natural_spawning(enable_population: bool, enable_monsters: bool) -> void:
    var was_populating := natural_spawning
    natural_spawning = enable_population
    natural_monsters = enable_monsters
    if not natural_spawning or not natural_monsters:
        _spawn_timer.stop()
    else:
        _schedule_spawn()
    if natural_spawning and not was_populating:
        request_population()


func _schedule_spawn() -> void:
    if natural_spawning and natural_monsters and difficulty>0 and mobs.size()<SPAWN_LIMIT[difficulty] and _spawn_timer.is_stopped():
        _spawn_timer.start(SPAWN_DELAY[difficulty])


func _spawn_tick() -> void:
    if not natural_spawning or not natural_monsters or difficulty == 0:
        return
    var at := Vector3i(player.global_position.floor())
    var underground: bool = world.is_simulation_active(at.x, at.z) and not world.sky_exposed(at.x, at.y + 1, at.z)
    if player.frozen or (not _night and not underground):
        _schedule_spawn()
        return
    for attempt in range(3):
        var before := mobs.size()
        _try_spawn(at.y if underground else SURFACE_ONLY)
        if mobs.size()>before:
            break
    _schedule_spawn()

func _refresh_population() -> void:
    if player.frozen:
        return
    var i: int = mobs.size() - 1
    while i >= 0:
        var m = mobs[i]
        if not is_instance_valid(m):
            mobs.remove_at(i)
        elif not m.has_meta(PASSENGER) and (not _in_active_area(m.global_position) or m.global_position.distance_to(player.global_position) > 64.0):
            m.queue_free()
            mobs.remove_at(i)
        i -= 1
    _update_animals()
    if world.living:
        _gallery_approach(player.global_position)
    _schedule_spawn()


func _update_animals() -> void:
    if player.frozen:
        return
    for i in range(animals.size() - 1, -1, -1):
        var animal = animals[i]
        if not is_instance_valid(animal):
            animals.remove_at(i)
        elif animal.saddle:
            if not _in_active_area(animal.global_position):
                _park_saddled(animal)
        elif (not animal.has_meta(PASSENGER) and not is_instance_valid(animal.rider)
                and (not _in_active_area(animal.global_position) or animal.global_position.distance_squared_to(player.global_position) > 68.0 * 68.0)):
            if animal.persistent or animal.kind == Animal.Kind.SNOW_GUARDIAN or animal.kind == Animal.Kind.BOAT:
                _stored_guardians.append(_guard_state(animal))
            if animal.kind == Animal.Kind.BOAT and is_instance_valid(animal.boat_passenger):
                var passenger: Node3D = animal.boat_passenger
                var passenger_index := animals.find(passenger)
                # Não altere o índice do laço reverso: o passageiro fica
                # marcado para sair e será removido pela passagem normal.
                if passenger_index >= 0 or mobs.has(passenger):
                    passenger.queue_free()
            animal.queue_free()
            animals.remove_at(i)
    for i in range(_stored_guardians.size() - 1, -1, -1):
        var saved: Dictionary = _stored_guardians[i]
        var point := Vector3(float(saved.x), float(saved.y), float(saved.z))
        if point.distance_squared_to(player.global_position) < 48.0 * 48.0 and _in_active_area(point):
            if spawn_animal(int(saved.get("kind", Animal.Kind.SNOW_GUARDIAN)), point, saved) != null:
                _stored_guardians.remove_at(i)
    if not natural_spawning:
        return
    _populate_oaks()
    if animals.size() - dens.size() >= 13 or animals.size() >= 16:
        return
    for _attempt in range(4):
        var angle: float = randf_range(0.0, TAU)
        var distance: float = randf_range(12.0, 33.0)
        var x: int = floori(player.global_position.x + cos(angle) * distance)
        var z: int = floori(player.global_position.z + sin(angle) * distance)
        var y: int = world.find_standing_y(x, z)
        if y < 0 or not world.is_simulation_active(x, z) or world.get_block(x, y - 1, z) != Ids.GRASS:
            continue
        var biome: int = world.get_biome(x, z)
        var variants: Array = [0,1,2,3,6,8] if biome in [Ids.BIOME_PLAINS, Ids.BIOME_SAVANNA, Ids.BIOME_MEADOW, Ids.BIOME_LAVENDER] else [0,1,6,7,8]
        var species: int = variants.pick_random()
        spawn_animal(species, Vector3(x + 0.5, y + 0.02, z + 0.5))
        return


# Somente na atualização de população. Nove consultas de índice, no máximo.
func _populate_oaks() -> void:
    if dens.size() >= MAX_DENS or animals.size() >= 16:
        return
    var key := Vector2i(floori(player.position.x) >> 4, floori(player.position.z) >> 4)
    for dx in range(-1,2):
        for dz in range(-1,2):
            var chunk = world.chunks.get(key + Vector2i(dx,dz))
            if chunk == null or chunk.state != 1 or chunk.oak_root < 0:
                continue
            var root: Vector3i = chunk.world_cell(chunk.oak_root)
            if dens.has(root) or not world.is_simulation_active(root.x,root.z):
                continue
            if world.get_block(root.x,root.y,root.z) != Ids.LOG_OAK or world.get_block(root.x+1,root.y,root.z) != Ids.AIR:
                continue
            var point := Vector3(root) + Vector3(1.5,.002,.5)
            if world.get_block(root.x+2,root.y,root.z) not in [Ids.AIR,Ids.FALLEN_NUT]:
                continue
            if not world.is_solid(root.x+1,root.y-1,root.z) or cell_blocked(root+Vector3i.RIGHT):
                continue
            spawn_animal(Animal.Kind.SQUIRREL, point, {"root":root})
            if dens.size() >= MAX_DENS or animals.size() >= 16:
                return


func _in_active_area(point: Vector3) -> bool:
    return world.is_simulation_active(floori(point.x), floori(point.z))


func spawn_animal(species: int, point: Vector3, data: Dictionary = {}):
    if species == Animal.Kind.NESS:
        # Resolve a posição uma vez, inclusive para ovos lançados na lâmina superficial.
        var water_seat: Vector3 = _lake_spawn_position(point)
        if not water_seat.is_finite():
            return null
        point = water_seat
    var instance = Squirrel.new() if species == Animal.Kind.SQUIRREL else Animal.new()
    add_child(instance)
    instance.global_position = point
    instance.setup(self, species, data)
    animals.append(instance)
    if instance.has_signal("actor_displaced"):
        _track_transport(instance, species == Animal.Kind.BOAT)
        instance.actor_displaced.connect(transport_displaced)
    if species == Animal.Kind.BOAT:
        _restore_passenger(instance, data.get("passenger"))
    if species == Animal.Kind.SQUIRREL:
        # A toca pode mudar depois do nascimento ou da perda da árvore.
        instance.tree_exiting.connect(func():
            var root: Vector3i = instance.oak
            if dens.get(root) == instance:
                dens.erase(root), CONNECT_ONE_SHOT)
    if species == Animal.Kind.SNOW_GUARDIAN:
        guardians.append(instance)
        guardian_revision += 1
        instance.tree_exiting.connect(func():
            guardians.erase(instance)
            guardian_revision += 1, CONNECT_ONE_SHOT)
    instance.died.connect(func(dead: Node3D) -> void:
        animals.erase(dead)
        request_population())
    return instance


func nearest_guardian(origin: Vector3, radius: float) -> Node3D:
    var best := radius*radius
    var answer: Node3D
    for guardian in guardians:
        if guardian.hp <= 0 or guardian.is_queued_for_deletion():
            continue
        var d := origin.distance_squared_to(guardian.global_position)
        if d < best:
            answer = guardian
            best = d
    return answer


func _lake_spawn_position(point: Vector3) -> Vector3:
    var base := Vector3i(point.floor())
    for radius in range(5):
        for dz in range(-radius, radius + 1):
            for dx in range(-radius, radius + 1):
                if maxi(absi(dx), absi(dz)) != radius:
                    continue
                for dy in [0, -1, 1, -2, 2, -3, 3]:
                    var seat := Vector3(base) + Vector3(dx + 0.5, dy + 0.08, dz + 0.5)
                    if not world.water_contains(seat + Vector3.UP * 0.65):
                        continue
                    var clear := true
                    for side in [Vector3(0.67,0,0.67), Vector3(-0.67,0,0.67), Vector3(0.67,0,-0.67), Vector3(-0.67,0,-0.67)]:
                        var cell := Vector3i((seat + side).floor())
                        if world.collision_height(cell.x, cell.y, cell.z) > 0.0 or world.collision_height(cell.x, cell.y+1, cell.z) > 0.0:
                            clear = false
                            break
                    if clear:
                        return seat
    return Vector3.INF


func spawn_snow_guardian(point: Vector3, naturally: bool = true) -> bool:
    if naturally and not natural_spawning:
        return false
    for animal in animals:
        if is_instance_valid(animal) and animal.kind == Animal.Kind.SNOW_GUARDIAN and animal.global_position.distance_squared_to(point) < 36.0:
            return false
    if animals.size() >= 18 or not _in_active_area(point):
        return false
    spawn_animal(Animal.Kind.SNOW_GUARDIAN, point)
    return true


func _guard_state(animal: Node3D) -> Dictionary:
    var p: Vector3 = animal.global_position
    var state := {"type": 5, "x": p.x, "y": p.y, "z": p.z, "hp": animal.hp,
        "kind": animal.kind, "persistent": true, "juvenile": animal.juvenile, "dwarf": animal.dwarf,
        "nectar":animal.nectar,"coat": animal.coat_variant, "saddle": animal.saddle, "speed": animal.run_speed, "jump": animal.jump_height,
        "growth": animal.growth_at, "breed_again": animal.breed_again}
    if animal.kind in [Animal.Kind.HORSE,Animal.Kind.PONY]:
        state["mane"] = animal.mane_variant
        state["markings"] = animal.markings
    if animal.kind == Animal.Kind.COW:
        state["milk_ready"] = animal.milk_ready
        if animal.pasture.is_finite():
            state["pasture"] = [animal.pasture.x,animal.pasture.y,animal.pasture.z]
    if animal.kind == Animal.Kind.BOAT:
        state["boat_item"] = animal.boat_item
        state["heading"] = animal.rotation.y
        if animal.has_meta(&"pending_boat_passenger"):
            state["passenger"] = animal.get_meta(&"pending_boat_passenger")
        var passenger: Node3D = animal.boat_passenger
        if is_instance_valid(passenger) and passenger.hp > 0.0:
            if animals.has(passenger):
                state["passenger"] = _guard_state(passenger)
            elif mobs.has(passenger):
                state["passenger"] = {"hostile": true, "skeleton": passenger.skeleton, "hp": passenger.hp}
    if animal is Squirrel:
        state["homeless"] = animal.homeless
        if not animal.homeless:
            state["root"] = [animal.oak.x, animal.oak.y, animal.oak.z]
        state["carrying"] = animal.carrying
        state["stored_nuts"] = animal.stored_nuts
        state["harvest_round"] = animal._round
    if animal.saddle:
        var packed: Array = []
        for stack in animal.cargo:
            packed.append(player.inventory.pack_slot(stack))
        state["cargo"] = packed
    return state


func saved_guardians() -> Array:
    var saved: Array = _stored_guardians.duplicate()
    for bucket: Array in _stored_saddled.values():
        saved.append_array(bucket)
    for animal in animals:
        if (is_instance_valid(animal) and not animal.is_queued_for_deletion() and not animal.has_meta(PASSENGER)
                and (animal.persistent or animal.kind in [Animal.Kind.SNOW_GUARDIAN, Animal.Kind.BOAT]) and animal.hp > 0.0):
            saved.append(_guard_state(animal))
    return saved


func restore_guardian(data: Dictionary) -> void:
    if not data.has_all(["x", "y", "z", "hp"]):
        return
    if bool(data.get("saddle", false)) and int(data.get("kind", -1)) in [Animal.Kind.HORSE, Animal.Kind.PONY]:
        var point := _saved_animal_position(data)
        if _in_active_area(point):
            spawn_animal(int(data["kind"]), point, data)
        else:
            _store_saddled(data)
    else:
        _stored_guardians.append(data)


func _restore_passenger(boat: Node3D, raw: Variant) -> void:
    if not raw is Dictionary:
        return
    var hp: Variant = raw.get("hp", 0)
    if not (hp is int or hp is float) or not is_finite(float(hp)) or float(hp) <= 0.0:
        return
    var point := boat.global_position + Vector3.UP * .34
    var actor: Node3D
    var species: Variant = raw.get("kind", -1)
    if raw.get("hostile") is bool and raw.hostile:
        actor = _new_hostile(point, raw.get("skeleton") is bool and raw.skeleton)
        actor.hp = minf(actor.hp, float(hp))
    elif (species is int or species is float) and is_finite(float(species)) and int(species) in [0,1,2,3,5,6,7]:
        actor = spawn_animal(int(species), point, raw)
    if is_instance_valid(actor) and not boat.try_board_passenger(actor, false):
        # Solo ainda carregando ou teto editado: não perca o passageiro.
        boat.set_meta(&"pending_boat_passenger", raw.duplicate(true))
        boat.set_meta(&"pending_boat_cell", Vector3i(boat.global_position.floor()))
        animals.erase(actor)
        mobs.erase(actor)
        actor.queue_free()


func feed_for_breeding(animal: Node3D, food: int, now: float) -> bool:
    if not animals.has(animal) or animal.juvenile or animal.kind in [Animal.Kind.SNOW_GUARDIAN, Animal.Kind.PONY, Animal.Kind.BOAT, Animal.Kind.SQUIRREL]:
        return false
    if animal.breed_again > now or animal.fed_until > now or (animal.kind == Animal.Kind.HORSE and food != Ids.APPLE):
        return false
    if food != Ids.APPLE and food != Ids.BERRIES:
        return false
    animal.fed_until = now + 24.0
    animal.show_affection()
    for mate in animals:
        if mate == animal or not is_instance_valid(mate) or mate.juvenile or mate.fed_until <= now:
            continue
        var cattle: bool = animal.kind in [Animal.Kind.COW,Animal.Kind.OX] and mate.kind in [Animal.Kind.COW,Animal.Kind.OX]
        if mate.kind != animal.kind and not cattle:
            continue
        if mate.global_position.distance_squared_to(animal.global_position) > 36.0:
            continue
        var cradle: Vector3 = (animal.global_position + mate.global_position) * 0.5
        if animal.kind == Animal.Kind.NESS:
            cradle = _lake_spawn_position(cradle)
            if not cradle.is_finite():
                continue
        elif animal.kind != Animal.Kind.BEE and not Animal.Navigation.stance(world,animal.body,cradle):
            cradle = animal.global_position
        mate.fed_until = 0.0
        animal.fed_until = 0.0
        mate.breed_again = now + 60.0
        animal.breed_again = now + 60.0
        var horse: bool = animal.kind == Animal.Kind.HORSE
        var birth_roll: int = randi_range(1,512) if horse else 0
        var birth: Dictionary = inherited_traits(animal.run_speed,mate.run_speed,animal.jump_height,mate.jump_height,birth_roll)
        birth.merge({"juvenile": true, "persistent": true, "growth": now + 120.0})
        var offspring: int = Animal.Kind.PONY if horse else animal.kind
        if cattle and animal.kind != mate.kind:
            offspring = [Animal.Kind.COW, Animal.Kind.OX].pick_random()
        var cosmetic := RandomNumberGenerator.new()
        cosmetic.seed = hash([world.seed_value, cradle, now, offspring])
        birth["coat"] = Animal.Appearance.inherit_coat(animal.coat_variant, mate.coat_variant,
            Animal.COATS[offspring], cosmetic.randi_range(0,99), cosmetic.randi())
        if horse:
            birth["mane"] = animal.mane_variant if cosmetic.randi() % 2 else mate.mane_variant
            birth["markings"] = animal.markings if cosmetic.randi() % 2 else mate.markings
        spawn_animal(offspring, cradle, birth)
        get_parent().count_event("Filhotes nascidos")
        break
    return true


static func inherited_traits(speed_a: float, speed_b: float, jump_a: float, jump_b: float, roll: int) -> Dictionary:
    return {"speed": clampf((speed_a+speed_b)*0.5+0.5,7.0,15.0),
        "jump": clampf((jump_a+jump_b)*0.5+0.5,1.6,6.0), "dwarf": roll == 512}


func try_lake_monster(point: Vector3, played: float) -> bool:
    if not natural_spawning or played < 28800.0 or randi_range(1,256) != 1:
        return false
    var coord := Vector3i(point.floor())
    if world.generator.n_lake.get_noise_2d(coord.x,coord.z) < 0.38:
        return false
    if not world.water_contains(point + Vector3.DOWN * 2.0):
        return false
    for animal in animals:
        if animal.kind == Animal.Kind.NESS:
            return false
    return spawn_animal(Animal.Kind.NESS,point+Vector3.DOWN*1.5,{"persistent":true}) != null


# Encontro local em colunas novas. Não repõe baixas ao cruzar a sala.
func _gallery_approach(at: Vector3) -> void:
    if _gallery_seen == 3 or player.frozen or player.spectator or not natural_spawning or not natural_monsters or difficulty == 0:
        return
    if at.distance_squared_to(Vector3(-58,32,-12)) > 12*12:
        return
    if world.get_block(-61,32,-14) != Ids.PLANKS or world.get_block(-57,32,-13) != Ids.TIMBER:
        return
    for i in GALLERY.size():
        var cell: Vector3i = GALLERY[i]
        if _gallery_seen & (1<<i) or mobs.size() >= SPAWN_LIMIT[difficulty]:
            continue
        if at.distance_squared_to(Vector3(cell)) < 4 or not world.is_simulation_active(cell.x,cell.z):
            continue
        if not world.is_solid(cell.x,cell.y-1,cell.z) or world.get_block(cell.x,cell.y,cell.z) != 0 or world.get_block(cell.x,cell.y+1,cell.z) != 0:
            continue
        if _place_hostile(cell,i == 1):
            _gallery_seen |= 1<<i
            mobs.back().rotation.y = -PI/2
            mobs.back().yaw = -PI/2
            mobs.back()._wander_t = 6.0


func _try_spawn(cave_y: int = SURFACE_ONLY) -> void:
    if not natural_spawning or not natural_monsters or difficulty == 0 or player.frozen:
        return
    if mobs.size() >= SPAWN_LIMIT[difficulty]:
        return
    var a: float = randf() * TAU
    var d: float = randf_range(18.0, 30.0)
    var wx: int = floori(player.global_position.x + cos(a) * d)
    var wz: int = floori(player.global_position.z + sin(a) * d)
    if not world.is_simulation_active(wx, wz):
        return
    # Não assumir escuridão antes de chegarem os índices dos vizinhos.
    for cx in range((wx-10)>>4,((wx+10)>>4)+1):
        for cz in range((wz-10)>>4,((wz+10)>>4)+1):
            var chunk = world.chunks.get(Vector2i(cx,cz))
            if chunk==null or chunk.state!=1:
                return
    if cave_y != SURFACE_ONLY:
        # No máximo 13 alturas próximas por tentativa, sem percorrer a coluna.
        for offset in [0, -1, 1, -2, 2, -3, 3, -4, 4, -5, 5, -6, 6]:
            var cell := Vector3i(wx, cave_y + offset, wz)
            if world.hostile_floor(wx, cell.y - 1, wz) and world.allows_hostile_light(cell,1):
                _place_hostile(cell, randf() < .3)
                return
    if _night:
        var sy: int = world.hostile_spawn_y(wx, wz)
        var surface := Vector3i(wx, sy, wz)
        if sy >= 0 and world.allows_hostile_light(surface):
            _place_hostile(surface, randf() < .3)


# Os ovos continuam restritos à superfície e independem da luz natural.
func spawn_hostile(cell: Vector3i, skeleton: bool) -> bool:
    if not world.is_simulation_active(cell.x,cell.z) or cell.y < 1 or world.hostile_spawn_y(cell.x,cell.z) != cell.y:
        return false
    return _place_hostile(cell, skeleton)


func _place_hostile(cell: Vector3i, skeleton: bool) -> bool:
    for h in [cell,cell+Vector3i.UP]:
        if cell_blocked(h) or player.body.intersects_cell(h.x,h.y,h.z):
            return false
    _new_hostile(Vector3(cell) + Vector3(.5, .01, .5), skeleton)
    return true


func _new_hostile(at: Vector3, skeleton: bool) -> Node3D:
    var m = Mob.new()
    m.skeleton = skeleton
    add_child(m)
    m.global_position = at
    m.setup(self, world, player, _damage_for_difficulty())
    m.set_light(lerpf(0.4,1.0,daylight))
    m.died.connect(_on_mob_died)
    mobs.append(m)
    _track_transport(m, false)
    return m


# O dano é resolvido na ação. O traço visual só existe durante o voo.
const ArrowModel = preload("res://scripts/player/held_consumables.gd")

func trace_shot(origin: Vector3, end: Vector3) -> void:
    if origin.distance_squared_to(end) < 0.01:
        return
    var trail := MeshInstance3D.new()
    trail.mesh = ArrowModel.mesh_for(Ids.ARROW)
    trail.material_override = world.mat_opaque
    trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(trail)
    trail.global_position = origin
    var up := Vector3.RIGHT if absf((end-origin).normalized().y) > .99 else Vector3.UP
    trail.look_at(end, up)
    trail.rotate_object_local(Vector3.RIGHT,-PI*.5)
    var impact := end-(end-origin).normalized()*minf(.41,origin.distance_to(end)*.5)
    var tween := trail.create_tween()
    tween.tween_property(trail, "global_position", impact, clampf(origin.distance_to(end)*.015, .07, .36))
    tween.tween_callback(trail.queue_free)


func _on_mob_died(m) -> void:
    mobs.erase(m)
    request_population()


func drop_loot(pos: Vector3) -> void:
    if drops == null:
        return
    if randf() < 0.75:
        drops.spawn(pos, Ids.RAW_MEAT, randi_range(1, 2))


func _ray_aabb(o: Vector3, d: Vector3, bmin: Vector3, bmax: Vector3) -> float:
    var tmin: float = 0.0
    var tmax: float = 1.0e30
    for axis in range(3):
        var oa: float = o[axis]
        var da: float = d[axis]
        if absf(da) < 1.0e-8:
            if oa < bmin[axis] or oa > bmax[axis]:
                return -1.0
        else:
            var t1: float = (bmin[axis] - oa) / da
            var t2: float = (bmax[axis] - oa) / da
            if t1 > t2:
                var tmp: float = t1
                t1 = t2
                t2 = tmp
            tmin = maxf(tmin, t1)
            tmax = minf(tmax, t2)
            if tmin > tmax:
                return -1.0
    return tmin


## Mob mais próximo atingido pelo raio: {} ou {"mob": mob, "dist": float}.
var encounter_actor: Node3D
var practice_actor: Node3D


func raycast_mob(origin: Vector3, dir: Vector3, max_dist: float) -> Dictionary:
    var best: Dictionary = {}
    var best_t: float = max_dist
    var dn: Vector3 = dir.normalized()
    for m in mobs + animals:
        if not is_instance_valid(m) or m.hp <= 0.0 or (m is Squirrel and m.inside):
            continue
        var p: Vector3 = m.global_position
        var w: float = m.body.half_w + 0.10
        var t: float = _ray_aabb(origin, dn, p + Vector3(-w, 0, -w), p + Vector3(w, m.body.height + 0.08, w))
        # A cabeça e a garupa ultrapassam a caixa de colisão do cavalo.
        if m is Animal and m.kind in [Animal.Kind.HORSE, Animal.Kind.PONY]:
            var local: Vector3 = m._visual.to_local(origin)
            var ray: Vector3 = m._visual.global_basis.inverse() * dn
            var pony: bool = m.kind == Animal.Kind.PONY
            var length := 0.58 if pony else 0.71
            var back := 1.08 if pony else 1.27
            var torso := _ray_aabb(local, ray, Vector3(-0.34, back-0.7, -length), Vector3(0.34, back, length))
            var head := _ray_aabb(local, ray, Vector3(-0.18, back-0.27, -length-0.63), Vector3(0.18, back+0.68, -length+0.25))
            for hit: float in [torso, head]:
                if hit >= 0.0 and (t < 0.0 or hit < t):
                    t = hit
        if t >= 0.0 and t <= best_t:
            best_t = t
            best = {"mob": m, "dist": t}
    for boss_actor: Node3D in [encounter_actor, practice_actor]:
        if is_instance_valid(boss_actor) and boss_actor.hp > 0.0:
            var t: float = boss_actor.raycast_distance(origin, dn, best_t)
            if t >= 0.0 and t < best_t:
                best_t = t
                best = {"mob": boss_actor, "dist": t}
    if village != null:
        # Consulta apenas os setores que o raio pode atravessar.
        var end := origin + dn*best_t
        for bx in range(floori(minf(origin.x,end.x)-1)>>3,(floori(maxf(origin.x,end.x)+1)>>3)+1):
            for bz in range(floori(minf(origin.z,end.z)-1)>>3,(floori(maxf(origin.z,end.z)+1)>>3)+1):
                for human in village._buckets.get(Vector2i(bx,bz),{}):
                    if human.hp <= 0 or not human.visible or human.is_queued_for_deletion():
                        continue
                    var w: float = human.body.half_w
                    var point: Vector3 = human.position
                    var hit := _ray_aabb(origin,dn,point-Vector3(w,0,w),point+Vector3(w,human.body.height,w))
                    if hit >= 0.0 and hit < best_t:
                        best_t = hit
                        best = {"mob":human, "dist":hit, "human":true}
    return best


## Algum mob ocupa a célula (para impedir colocar blocos dentro de criaturas)?
func cell_blocked(pos: Vector3i, ignored_actor: Node3D = null) -> bool:
    for actor: Node3D in [encounter_actor, practice_actor]:
        if (is_instance_valid(actor) and actor != ignored_actor and not actor.is_queued_for_deletion()
                and actor.hp > 0.0 and actor.body.intersects_cell(pos.x, pos.y, pos.z)):
            return true
    if village != null and village.cell_blocked(pos):
        return true
    for m in mobs + animals:
        if m != ignored_actor and is_instance_valid(m) and not (m is Squirrel and m.inside) and m.body.intersects_cell(pos.x, pos.y, pos.z):
            return true
    return false


func clear_all() -> void:
    for m in mobs:
        if is_instance_valid(m):
            m.queue_free()
    mobs.clear()
