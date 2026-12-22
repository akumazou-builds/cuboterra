extends Node3D
## O percurso é decidido na mudança de turno ou de terreno, não a cada quadro.
const Ids = preload("res://scripts/core/ids.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const Nav = preload("res://scripts/systems/mob_navigation.gd")
const BedPose = preload("res://scripts/voxel/bed_pose.gd")
const Model = preload("res://scripts/systems/resident_model.gd")
var knight := false
var archer := false
var enchanter := ""
var hp := 12.0
var bucket := Vector2i.ZERO
var _enemy: Node3D
var _cooldown := 0.0
var _away := Vector3.ZERO
var body := Body.new()
var manager: Node3D
var world: Node3D
var who: Dictionary
var home: Vector3i
var work: Vector3i
var square: Vector3i
var goal: Vector3i
var route: Array[Vector3i] = []
var phase := -1
var _model := Node3D.new()
var _label := Label3D.new()
var _stride := 0.0
var _rise := 0.0
var _speed := 1.3
var _last_greeting := -99.0
var _speaking := 0.0
var _speech_key := ""
var _segments := 0
var _blocked := 0.0
var _leg_time := 0.0
var _detour := false
var _flee := 0.0
var _chat := 0.0
var room := {}
var _stairs_pending := false
var work_queue := []
var busy := false
var work_timer := Timer.new()
var _door := Vector3i(0,-1,0)
var _line := 0
var _hurt_time := 0.0
var sleeping := false
var _rest_face_position := Vector3.ZERO
var _wake_pending := false
var _wake_preferred := Vector3i.ZERO
var _wake_retry: Timer
var _returning := false
var _entered := false
var _retry := 0.0
var _stalls := 0
var _attack_blocked := false
var _last_gap := Vector3.INF
var _last_origin := Vector3.INF


func setup(town: Node3D, identity: Dictionary, door: Vector3i, job: Vector3i, plaza: Vector3i, at: Vector3i) -> void:
    manager = town
    work_timer.one_shot = true
    add_child(work_timer)
    work_timer.timeout.connect(func(): manager.production.finish(self))
    world = town.game.world
    who = identity
    var specialty := String(who.get("enchanter", ""))
    enchanter = specialty if specialty in ["cleric", "mage", "witch"] else ""
    archer = who.job == "Arqueiro"
    knight = archer or who.job == "Cavaleiro"
    if knight:
        hp = 18.0 if archer else 32.0
    home = door
    work = job
    square = plaza
    body.pos = Vector3(at) + Vector3(.5,.002,.5)
    position = body.pos
    body.half_w = .28
    body.height = who.height
    world.contacts.place(world,body)
    position = body.pos
    self.tree_exiting.connect(world.contacts.remove.bind(body))
    _speed = 1.82 if who.age == "criança" else (1.04 if who.age == "idoso" else 1.44)
    add_child(_model)
    Model.new().make(_model, who)
    if archer:
        _aim_bow(0.0)
    add_child(_label)
    _label.position.y = who.height + .37
    _label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    _label.font = preload("res://scripts/ui/ui_theme.gd").get_theme().default_font
    _label.font_size = 27
    _label.outline_size = 7
    _label.pixel_size = .005
    _label.modulate = Color("#ffebbb")
    _label.hide()
    world.block_changed.connect(_changed)


func _changed(cell: Vector3i, old: int, current: int) -> void:
    if not Nav.hazard_changed(old,current):
        return
    if sleeping:
        if cell == room.head or cell == room.head+room.dir:
            _wake(cell if current == Ids.AIR else room.aisle)
            # O morador permanece junto à cama quebrada até decidir uma nova rota.
            _returning = false
            route.clear()
            goal = Vector3i(position.floor())
            return
        if _wake_pending and (cell.distance_squared_to(room.head) <= 9 or cell.distance_squared_to(room.head + room.dir) <= 9):
            _retry_wake.call_deferred()
        return
    var foot := Vector3i(body.pos.floor())
    if cell.distance_squared_to(foot) <= 4 or cell in route or cell+Vector3i.UP in route or cell-Vector3i.UP in route or (not room.is_empty() and cell == room.entry):
        _segments = 0
        _stalls = 0
        _last_gap = Vector3.INF
        manager.enqueue(self)


## Abre espaço somente no cômodo: corredor preferido ou lado imediato da cama.
func _wake(at: Vector3i = Vector3i.ZERO) -> bool:
    if not sleeping:
        return true
    if at != Vector3i.ZERO:
        _wake_preferred = at
    var head: Vector3i = room.head
    var foot: Vector3i = head + room.dir
    var side := Vector3i(-room.dir.z, 0, room.dir.x)
    var candidates: Array[Vector3i] = [
        _wake_preferred if _wake_preferred != Vector3i.ZERO else room.aisle,
        room.aisle, foot + side, foot - side, head + side, head - side, head - room.dir,
    ]
    var old_height := body.height
    body.height = who.height
    var stand := Vector3.INF
    var temporary_blocker := false
    for cell in candidates:
        if not world.is_simulation_active(cell.x, cell.z):
            continue
        var spot := Vector3(cell) + Vector3(.5, .002, .5)
        if not Nav.stance(world, body, spot):
            continue
        if world.contacts.contact(body, spot) != null:
            temporary_blocker = true
            continue
        stand = spot
        break
    if not stand.is_finite():
        body.height = old_height
        _wake_pending = true
        # Terreno volta por sinal. Somente outro corpo pode exigir uma nova
        # tentativa sem edição; um timer pontual, criado só neste caso.
        if temporary_blocker:
            if not is_instance_valid(_wake_retry):
                _wake_retry = Timer.new()
                _wake_retry.one_shot = true
                add_child(_wake_retry)
                _wake_retry.timeout.connect(_retry_wake)
            if _wake_retry.is_stopped():
                _wake_retry.start(1.5)
        return false
    _restore_awake_model()
    show()
    body.pos = stand
    world.contacts.track(body)
    position = body.pos
    _rise = 0.0
    set_physics_process(true)
    manager.track(self)
    return true


func _restore_awake_model() -> void:
    sleeping = false
    _wake_pending = false
    _wake_preferred = Vector3i.ZERO
    if is_instance_valid(_wake_retry):
        _wake_retry.stop()
    _model.rotation = Vector3.ZERO
    _model.position = Vector3.ZERO
    _model.get_node("Rosto").position = _rest_face_position
    body.height = who.height


func _retry_wake() -> void:
    if not _wake_pending or hp <= 0.0 or not sleeping:
        return
    if _wake() and phase >= 0 and phase != 0:
        choose(phase)

func _sleep() -> void:
    var head: Vector3i = room.head
    var dir: Vector3i = room.dir
    var foot := head+dir
    if world.get_block(head.x,head.y,head.z) != Ids.BED or world.get_block(foot.x,foot.y,foot.z) != Ids.BED_END+Ids.BED_DIR.find(dir):
        return
    if world.is_solid(head.x,head.y+1,head.z) or world.is_solid(foot.x,foot.y+1,foot.z):
        return
    if manager.game.interaction.resting_head == head:
        return
    sleeping = true
    _label.hide()
    _speaking = 0.0
    _chat = 0.0
    body.height = .59
    body.pos = Vector3(head)+Vector3(.5,.42,.5)+Vector3(dir)*.50
    world.contacts.track(body)
    position = body.pos
    rotation.y = atan2(-dir.x,-dir.z)
    for part: Node3D in _model.get_children():
        part.rotation = Vector3.ZERO
    var face: MeshInstance3D = _model.get_node("Rosto")
    var torso: MeshInstance3D = _model.get_node("Tronco")
    _rest_face_position = face.position
    var scale_now := _model.scale.y
    var person_back := BedPose.rear_depth(torso) * scale_now
    var face_back := BedPose.rear_depth(face) * scale_now
    _model.global_transform = BedPose.laid_on_bed(head, Vector3(dir), face.position.y + .27, person_back, scale_now)
    face.position.z -= BedPose.head_lift(person_back, face_back) / scale_now
    manager.track(self)
    set_physics_process(false)


func stop_work() -> void:
    work_queue.clear()
    work_timer.stop()
    busy = false


func choose(turn: int) -> void:
    stop_work()
    phase = turn
    if hp <= 0.0:
        return
    if not _wake():
        return
    route.clear()
    _segments = 0
    _stalls = 0
    _retry = 0.0
    _flee = 0.0
    _stairs_pending = room.has("approach") and room.head.y > room.entry.y
    _entered = false
    _returning = turn == 0 and not room.is_empty()
    if _returning:
        _speaking = 0
        _chat = 0
        _label.hide()
    goal = home
    if phase == 1:
        if not knight and (manager.production.plots.has(who.index) or manager.production.forges.has(who.index) or manager.production.dairy == who.index):
            manager.production.start(self)
        goal = square if who.age == "criança" else work
        if manager.production.dairy == who.index and not work_queue.is_empty():
            goal = work_queue.front()[1]
    elif phase == 2:
        goal = square
    if goal != home and (not world.is_simulation_active(goal.x, goal.z) or not Nav.stance(world, body, Vector3(goal) + Vector3(.5,.002,.5))):
        goal = home
    show()
    manager.track(self)
    # Espaçar as partidas apenas entre moradores que usam a mesma entrada.
    if _returning and room.get("order", 0) > 0:
        _retry = 1.5 * int(room.order)
        return
    manager.enqueue(self)


func plan() -> void:
    if hp <= 0.0 or sleeping:
        return
    route.clear()
    _blocked = 0.0
    _leg_time = 0
    var start := Vector3i(body.pos.floor())
    if not world.is_simulation_active(goal.x, goal.z):
        if _flee <= 0.0:
            return
        goal = start + Vector3i(_away.round()) * 2
    var destination := goal
    if not _returning and _flee <= 0.0:
        destination = manager.production.forge_destination(self, start)
    if _returning:
        if start == room.entry or start == room.aisle:
            _entered = true
        destination = room.aisle if _entered else room.entry
        if _entered and _stairs_pending:
            if start == room.approach or start.y > room.entry.y:
                _stairs_pending = false
            else:
                destination = room.approach
    if start == destination and _flee <= 0:
        if _returning:
            _returning = false
            if phase == 0:
                _sleep()
            else:
                choose(phase)
        else:
            manager.arrival(self)
        return
    if _segments >= 12:
        return
    _segments += 1
    var enemy: Vector3 = _enemy.position if knight and not archer and is_instance_valid(_enemy) else Vector3.INF
    route = Nav.route(world,start,destination,body,_away if _flee > 0 else Vector3.ZERO,true,enemy,_detour)
    _detour = false
    if route.is_empty() and _stalls < 3 and _flee <= 0.0:
        _retry = .4 + .25*_stalls
        _stalls += 1


func converse(friend: Vector3) -> void:
    var offset := friend - position
    rotation.y = atan2(-offset.x,-offset.z)
    _chat = 4.0


func is_enchanter() -> bool:
    return not enchanter.is_empty()


func greet(point: Vector3) -> void:
    if sleeping or _returning or not visible or _flee > 0.0 or manager.game.play_time - _last_greeting < 20.0:
        return
    var eye: Vector3 = position + Vector3.UP * who.height * .85
    var ray: Vector3 = point - eye
    if not world.raycast(eye,ray,ray.length()).is_empty():
        return
    _last_greeting = manager.game.play_time
    var lines := [who.greeting,"O pão sai cedo da padaria.","A praça fica bonita ao entardecer."]
    if who.get("market",false):
        lines = preload("res://scripts/living/village.gd").DATA.people[who.index].lines.duplicate()
    elif is_enchanter():
        lines = ["Tenho uma missão para quem quer aprender encantamentos. Fale comigo."]
    elif who.age=="criança":
        lines.append_array(["Você viu o esquilo esconder a noz?","Aposto que chego primeiro ao poço!"])
    elif knight:
        lines.append_array(["Fique perto da vila à noite.","Vou vigiar a estrada."])
    elif who.job=="Ferreiro":
        lines.append_array(["Traga dois lingotes de ferro e pago um de cobre.","Seguro o cabo, aqueço o metal e acerto o fio.","Com a peça gasta na mão, fale comigo na fornalha."])
    elif who.job=="Ordenhador":
        lines.append_array(["Só ordenho vacas adultas.","As vacas precisam descansar entre as ordenhas.","Traga cobre se quiser um frasco de leite."])
    elif who.job=="Lavrador":
        lines.append_array(["Guardei trigo para a próxima fornada.","A chuva faz bem à lavoura.","Troco uma espiga por um lingote de cobre.","Depois da colheita, é hora de semear."])
    elif who.job=="Apicultor":
        lines.append_array(["Sem flores não há mel.","Só recolho o mel quando a colmeia enche.","O mel custa três lingotes de cobre."])
    if manager.game.weather.kind!=0:
        lines.append("Melhor procurar abrigo.")
    if manager.game.sky.time_of_day>.75:
        lines.append("Já é tarde. Hora de voltar.")
    say(lines[_line%lines.size()])
    _line += 1
    manager.speak(self)


func say(line: String) -> void:
    _speaking = 2.5
    _speech_key = line
    _refresh_speech()
    _label.show()


func _refresh_speech() -> void:
    _label.text = "%s · %s\n%s" % [who.full_name, tr(who.job), tr(_speech_key)]


func _notification(what: int) -> void:
    if what == NOTIFICATION_TRANSLATION_CHANGED and _speaking>0 and is_instance_valid(_label):
        _refresh_speech()


func flee(from: Vector3) -> void:
    if not visible or _flee > 0:
        return
    if not _wake():
        return
    stop_work()
    _returning = false
    _retry = 0.0
    _flee = 2.4
    var away := position - from
    away.y = 0.0
    _away = away.normalized() if away.length_squared() > 0.001 else Vector3.RIGHT
    goal = Vector3i((position + _away * 9.0).floor())
    route.clear()
    _speaking = 0.0
    _chat = 0.0
    _label.hide()
    _segments = 0
    manager.enqueue(self)


func hurt(amount: float, source: Vector3) -> void:
    if not visible or hp <= 0.0:
        return
    _wake()
    hp = maxf(0.0, hp - amount)
    _hurt_time = .32
    preload("res://scripts/systems/mob_feedback.gd").flash(_model)
    if hp == 0.0:
        if sleeping:
            _restore_awake_model()
        stop_work()
        route.clear()
        _enemy = null
        manager.untrack(self)
        world.contacts.remove(body)
        hide()
        get_tree().create_timer(30.0, false).timeout.connect(_recover)
    elif not knight:
        flee(source)


func _recover() -> void:
    hp = 18.0 if archer else (32.0 if knight else 12.0)
    body.pos = Vector3(home) + Vector3(.5,.002,.5)
    world.contacts.place(world,body)
    position = body.pos
    _rise = 0.0
    choose(phase)


func _in_patrol(at: Vector3i) -> bool:
    var radius: int = manager.info.radius
    return world.is_simulation_active(at.x, at.z) and at.distance_squared_to(manager.info.center) <= 2 * radius * radius


func _can_defend(at: Vector3i) -> bool:
    if not _in_patrol(at):
        return false
    var floor_id: int = world.get_block(at.x, at.y - 1, at.z)
    if floor_id in [Ids.THATCH, Ids.ROOF_TILE, Ids.LOG_PINE, Ids.MUSHROOM_CAP]:
        return false
    var dx := at.x - floori(position.x)
    var dz := at.z - floori(position.z)
    return absi(at.y - floori(position.y)) <= 2 or dx * dx + dz * dz > 9


func defend(mob: Node3D) -> void:
    if hp <= 0.0 or not visible:
        return
    var player_target: bool = mob == manager.game.player
    if not player_target and _enemy == manager.game.player and manager.wanted():
        return
    var at := Vector3i(mob.position.floor())
    if archer:
        if _enemy == mob:
            return
        var gap: Vector3 = mob.position - position
        if gap.length_squared() > 22*22 or not world.raycast(position + Vector3.UP, gap, gap.length(),true).is_empty():
            return
        if player_target or not is_instance_valid(_enemy) or _enemy == manager.game.player or _enemy.hp <= 0 or position.distance_squared_to(_enemy.position) > gap.length_squared():
            _enemy = mob
        return
    if not _can_defend(at):
        return
    if not player_target and is_instance_valid(_enemy) and _enemy != manager.game.player and _enemy.hp > 0 and _enemy != mob and position.distance_squared_to(_enemy.position) <= position.distance_squared_to(mob.position):
        return
    if _enemy != mob or goal != at:
        _enemy = mob
        _stalls = 0
        _retry = 0.0
        _last_gap = Vector3.INF
        goal = at
        _segments = 0
        manager.enqueue(self)


func _guard(delta: float) -> void:
    _cooldown = maxf(0.0, _cooldown - delta)
    var player_target: bool = _enemy == manager.game.player
    var lost: bool = not is_instance_valid(_enemy) or _enemy.is_queued_for_deletion()
    if not lost:
        lost = not manager.wanted() if player_target else (_enemy.hp <= 0 or _enemy._dead)
    if lost:
        if goal != home or is_instance_valid(_enemy):
            _enemy = null
            choose(1)
            for mob in manager.game.mobs.mobs:
                if is_instance_valid(mob):
                    mob.village_dirty = true
        return
    if archer:
        if _cooldown > 0.0:
            return
        var aim: Vector3 = _enemy.position - position
        if aim.length_squared() > 22*22 or not world.raycast(position + Vector3.UP, aim, aim.length(),true).is_empty():
            _enemy = null
            for other in manager.game.mobs.mobs:
                if is_instance_valid(other):
                    other.village_dirty = true
            return
        rotation.y = atan2(-aim.x, -aim.z)
        _cooldown = 1.65
        manager.game.mobs.trace_shot(position + Vector3.UP, _enemy.position + Vector3.UP)
        if player_target:
            _enemy.take_damage(3.0, position, .10)
        else:
            _enemy.hurt(3.0, position, .10)
        return
    var at := Vector3i(_enemy.position.floor())
    var gap: Vector3 = _enemy.position - position
    var separated := absf(gap.y) > 2.0 and gap.x * gap.x + gap.z * gap.z <= 9.0
    if separated or not _in_patrol(at) or (at != goal and not _can_defend(at)):
        _enemy = null
        choose(1)
        return
    var close := gap.length_squared() <= 1.65 * 1.65
    if close and (gap != _last_gap or position != _last_origin):
        _last_gap = gap
        _last_origin = position
        _attack_blocked = not world.raycast(position+Vector3.UP,gap,gap.length(),true).is_empty()
    if not close or _attack_blocked:
        if goal != at:
            defend(_enemy)
        elif route.is_empty() and _retry <= 0.0 and _segments < 12 and _stalls < 3:
            manager.enqueue(self)
        return
    route.clear()
    _retry = 0.0
    _segments = 0
    _stalls = 0
    rotation.y = atan2(-gap.x,-gap.z)
    if _cooldown <= 0.0:
        _cooldown = .95
        if player_target:
            _enemy.take_damage(4.0, position, 0.25)
        else:
            _enemy.hurt(4.0, position, 0.25)


func _physics_process(delta: float) -> void:
    if not visible or sleeping:
        return
    if _retry > 0.0:
        _retry = maxf(.0,_retry-delta)
        if _retry == 0.0 and route.is_empty():
            manager.enqueue(self)
    if knight:
        _guard(delta)
    _chat = maxf(0.0, _chat-delta)
    if _flee > 0.0:
        _flee = maxf(0.0,_flee-delta)
        if _flee == 0.0:
            choose(phase)
            if not room.is_empty():
                _returning = true
                goal = home
    var motion := Vector3.ZERO
    var facing := Vector3.ZERO
    _rise = maxf(-22.0,_rise-20.0*delta)
    if _speaking > 0:
        _speaking = maxf(0.0,_speaking-delta)
        facing = manager.game.player.position - position
        if _speaking == 0.0:
            _label.hide()
    if not route.is_empty() and (_speaking <= 0.0 or _flee > 0):
        var cell: Vector3i = route[0]
        if not world.is_simulation_active(cell.x,cell.z):
            route.clear()
            return
        var panel: int = world.get_block(cell.x,cell.y,cell.z)
        if Ids.panel_base(panel) in [Ids.DOOR,Ids.DOOR_X] and position.distance_squared_to(Vector3(cell)+Vector3(.5,0,.5)) < 2.25:
            manager.game.interaction._toggle_panel(cell,panel,false)
        if Ids.panel_base(panel) in [Ids.DOOR,Ids.DOOR_X,Ids.DOOR_OPEN,Ids.DOOR_X_OPEN] and position.distance_squared_to(Vector3(cell)+Vector3(.5,0,.5))<2.25:
            _door = cell
        var offset := Vector3(cell)+Vector3(.5,0,.5)-body.pos
        facing = Vector3(offset.x,0,offset.z)
        var reached := facing.length_squared() < .012
        # Ao atravessar a soleira, libere o centro da porta para o próximo morador.
        if _returning and not _entered and cell == room.entry and Vector3i(body.pos.floor()) == cell:
            reached = true
        if not reached and absf(offset.y)<.2 and facing.length_squared()<.52 and world.contacts.contact(body,Vector3(cell)+Vector3(.5,.002,.5))!=null:
            reached = route.size()>1 and route[1].y==cell.y and not Ids.is_stair(world.get_block(cell.x,cell.y-1,cell.z))
        if reached and absf(offset.y) < .52:
            _leg_time = 0
            route.pop_front()
            if route.is_empty() and (_segments < 12 or cell == goal):
                manager.enqueue(self)
        else:
            _leg_time += delta
            if _leg_time>2.0:
                route.clear()
                _detour = true
                manager.enqueue(self)
            var pace := 5.2 if _flee>0 else (3.5 if knight else (3.25 if _returning else _speed))
            motion = facing.limit_length(delta*pace)
            if offset.y > .51 and body.on_floor and not Ids.is_stair(world.get_block(cell.x,cell.y-1,cell.z)):
                _rise = 7.3
    if absf(facing.x)+absf(facing.z) > .04:
        rotation.y = lerp_angle(rotation.y,atan2(-facing.x,-facing.z),minf(1,delta*8.0))
    motion.y = _rise*delta
    body.move(world,motion,true,true)
    if body.blocked_y:
        _rise = 0.0
    if body.blocked_x or body.blocked_z:
        _blocked += delta
        if _blocked > .5:
            _detour = true
            route.clear()
            manager.enqueue(self)
    else:
        _blocked = 0.0
    var distance := Vector2(body.pos.x-position.x,body.pos.z-position.z).length()
    var moved_cell := Vector3i(position.floor()) != Vector3i(body.pos.floor())
    position = body.pos
    if moved_cell:
        manager.track(self)
        if _door.y>=0 and Vector3i(position.floor())!=_door and _door not in route:
            manager.close_later(_door)
            _door.y = -1
    _stride += distance*5.6
    var swing := sin(_stride)*.55 if distance > .001 else 0.0
    var now: float = manager.game.play_time + who.index
    var working: bool = busy or (phase == 1 and route.is_empty() and who.age != "criança" and not manager.production.plots.has(who.index))
    var wave := 1.95 + sin(now*12)*.29 if _speaking > 0 or _chat > 0 else (1.0 + sin(now*4)*.48 if working else 0.0)
    if who.job == "Ferreiro" and busy:
        wave = 1.25 + .78*sin(now*11)
    if knight:
        wave = 1.3 * sin(PI * clampf((_cooldown - 0.6) / 0.35, 0.0, 1.0))
        if archer:
            wave = 1.35 if is_instance_valid(_enemy) else .35
        working = false
    if who.age == "criança":
        _model.position.y = absf(sin(now*7.0))*.1 if _chat > 0 or distance > .001 else 0.0
    _model.get_child(1).rotation.x = sin(now*3.0)*.06 - (.14 if working else 0.0)
    _model.get_child(2).rotation.x = swing
    _model.get_child(3).rotation.x = -swing
    _model.get_child(4).rotation.x = -swing
    _model.get_child(5).rotation.x = swing+wave
    if archer:
        _aim_bow(swing)
    if _hurt_time>0:
        _hurt_time = maxf(0,_hurt_time-delta)
        var flinch := sin(PI*_hurt_time/.32)
        _model.rotation.x = -.22*flinch
        _model.rotation.z = .13*flinch
        _model.get_child(1).rotation.x += .24*flinch


func _aim_bow(swing: float) -> void:
    var aim := is_instance_valid(_enemy)
    var grip: Node3D = _model.get_child(5)
    var draw: Node3D = _model.get_child(4)
    var bow: Node3D = _model.get_child(6)
    var release := clampf((_cooldown-1.42)/.23,0,1)
    grip.rotation = Vector3(1.50-.12*release if aim else .68+swing*.22,.56 if aim else -.12,0)
    draw.rotation = Vector3(1.38 if aim else .25-swing*.5,-1.04+.28*release if aim else 0.0,0)
    bow.position = grip.transform*Vector3(0,-.41,-.045)
    bow.rotation = Vector3(0,0,.06+release*.12 if aim else -.18)
