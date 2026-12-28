extends Node3D
## Habilidades da descida. Somente o ator ativo mantém avisos na arena.
## Só o peito de Ferrúm exige uma abertura após o ataque.
const UI = preload("res://scripts/ui/ui_theme.gd")
const TIPS := [
    "Atraia raízes para perto dela e saia do círculo. Os espinhos ficam no chão.",
    "Mire no cristal aceso. Saia da linha do reflexo!",
    "Pule contra a ressaca. Golpes no ar causam dano dobrado.",
    "Desvie dos três martelos. Quando o peito abrir, acerte o núcleo.",
    "Dois golpes durante o sopro apagam a chama. Desvie das brasas.",
    "Obedeça à ordem antes do fim da contagem e desvie da coroa."
]
const ORDERS := ["Aproxime-se a menos de 2,4 blocos", "Afaste-se mais de 2,6 blocos", "Pule no fim da contagem"]
const COLORS := ["b2fb74","ffc2ff","75ecff","7afcff","ffa05b","ffdc80"]
const FACETS := [Vector3(-.69,1.4,-.45),Vector3(0,1.96,-.4),Vector3(.69,1.4,-.45)]
var boss
var player
var kind: int
var label: Label
var token: MeshInstance3D
var beam: MeshInstance3D
var gems: Array[MeshInstance3D] = []
var step := 0
var meter := 0
var order := -1
var charged := false
var timer := 0.0
var cooldown := 0.0
var fields: Array[Dictionary] = []
var _feedback := ""
var _notice := 0.


static func attach(actor, game, index: int) -> void:
    var art := new()
    actor.duel = art
    art.kind = index
    art.boss = actor
    art.player = game.player
    actor.add_child(art)
    art.label = UI.outlined(UI.label("",17,Color(COLORS[index])),5)
    art.label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    art.label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    UI.place(art.label,.5,0.,-390.,49.,390.,81.)
    game.hud.add_child(art.label)
    actor.phase_changed.connect(art._phase)
    if index == 1:
        for point in FACETS:
            var gem := art._block(Color("4b627b"))
            gem.position = point
            gem.scale = Vector3.ONE*.26
            gem.rotation.z = PI/4
            art.gems.append(gem)
        art._move_token()
        art.beam = art._block(Color("ef52ee"))
        art.beam.top_level = true
        art.beam.hide()


func _exit_tree() -> void:
    if is_instance_valid(label):
        label.queue_free()


func _block(color: Color) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.albedo_color = color
    node.mesh = BoxMesh.new()
    node.material_override = material
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(node)
    return node


func _move_token() -> void:
    if token != null:
        token.material_override.albedo_color = Color("4b627b")
        token.scale = Vector3.ONE*.26
    token = gems[step%3]
    token.material_override.albedo_color = Color("fff787")
    token.scale = Vector3.ONE*.39


func weak_center() -> Vector3:
    if kind == 1:
        return token.global_position
    return boss._visual._core.to_global(Vector3(0,0,-.14))


func weak_distance(origin: Vector3, direction: Vector3, reach: float) -> float:
    if kind != 1 and kind != 3:
        return -1.
    var offset := weak_center()-origin
    var dir := direction.normalized()
    var along := offset.dot(dir)
    var radius := .29 if kind==1 else .245
    if along<0. or along>reach+radius or (offset-dir*along).length_squared()>radius*radius:
        return -1.
    return maxf(0.,along-radius)


func _aimed() -> bool:
    return weak_distance(player.eye_position(),-player.head.global_basis.z,32.)>=0.


func _say(text: String) -> void:
    _feedback = text
    _notice = 1.1


func _harm(damage: float, point: Vector3) -> void:
    if boss.creative_practice or not boss._active or boss.hp <= 0.:
        return
    var direction: Vector3 = player.global_position - point
    if boss._world.raycast(point+Vector3.UP*.6,direction,direction.length(),true).is_empty():
        player.take_damage(damage,point,2.3)


func _patch(point: Vector3, color: Color, radius: float, seconds: float) -> void:
    var square := _block(color)
    square.global_position = point + Vector3.UP*.065
    square.scale = Vector3(radius*2,.09,radius*2)
    fields.append({"node":square,"left":seconds,"radius":radius})


# A armadilha cresce onde a erupção acertou. Enganar a planta enraíza a própria copa.
func sprout(point: Vector3, caught: bool) -> void:
    _patch(point,Color("83ba38"),.83,4.1)
    if caught:
        boss.hp = minf(boss.MAX_HP,boss.hp+5.)
        boss.damaged.emit(0.)
        _say("Dona Brota roubou seiva!")
    elif point.distance_to(boss.global_position) <= 2.15:
        _say("Raízes presas na própria copa!")
        boss.hurt(13.,player.global_position)


func _phase(value: StringName) -> void:
    if value == &"windup":
        if kind == 4:
            meter = 0
        if kind == 5:
            order = (order+1)%3
    if value == &"sweep" and kind == 4:
        for distance in [1.8,3.3,4.8]:
            if distance < boss._reach:
                _patch(boss._fan_origin+boss._fan_axis*distance,Color("ed541f"),.62,2.15)
    if value == &"ring" and kind == 5:
        var dist := _flat(player.global_position-boss.global_position).length()
        charged = [dist<2.4,dist>2.6,_airborne()][order]
        if charged:
            _say("Ordem cumprida · golpe real carregado")
        else:
            _say("Sentença de Odran!")
            _harm(5.,boss.global_position)


func _airborne() -> bool:
    return not player.body.on_floor and not player.in_water and not player.flying


static func _flat(v: Vector3) -> Vector3:
    return Vector3(v.x,0.,v.z)


func strike(amount: float, origin: Vector3) -> float:
    match kind:
        1:
            var aim := _flat(origin-boss.global_position).normalized()
            if timer <= 0. and not aim.is_zero_approx():
                timer = .86
                beam.show()
                beam.global_position = boss.global_position + Vector3.UP*.48 + aim*2.25
                beam.global_rotation = Vector3(0,atan2(aim.x,aim.z),0)
                beam.scale = Vector3(.12,.09,4.5)
            if _aimed():
                step += 1
                _move_token()
                _say("Prisma quebrado · acerte a próxima luz")
                return amount*2.6
            return amount*.48
        2:
            if _airborne():
                _say("Golpe de maré!")
                return amount*2.
        3:
            if boss.phase != &"exposed" or not _aimed():
                return 0.
            return amount*2.8
        4:
            if boss.phase == &"windup":
                meter += 1
                if meter == 2:
                    boss._clear_front()
                    if boss._active and boss.phase == &"windup":
                        boss._enter(&"exposed",1.45)
                        _say("Sopro interrompido!")
                        return amount+9.
        5:
            if charged:
                charged = false
                return amount+16.
    return amount


func _physics_process(delta: float) -> void:
    var live: bool = boss._active and boss.hp > 0. and not boss.is_queued_for_deletion()
    label.visible = live
    visible = live
    if not live:
        timer = 0.
        if beam != null:
            beam.hide()
        for field in fields:
            field.node.queue_free()
        fields.clear()
        return
    var feet: Vector3 = player.global_position
    var hint: String = TIPS[kind]
    _notice -= delta
    cooldown -= delta
    if token != null:
        token.scale = Vector3.ONE*(.37+.04*sin(Time.get_ticks_msec()*.009))
        token.rotate_y(delta*2.7)
    if kind in [1,3]:
        var face := _flat(feet-boss.global_position)
        if face.length_squared()>.01:
            boss.global_rotation.y = atan2(-face.x,-face.z)
    for i in range(fields.size()-1,-1,-1):
        var field := fields[i]
        field.left -= delta
        var offset: Vector3 = feet-field.node.global_position
        if field.left <= 0.:
            field.node.queue_free()
            fields.remove_at(i)
        elif cooldown <= 0. and absf(offset.y)<.45 and maxf(absf(offset.x),absf(offset.z))<field.radius:
            cooldown = .85
            _harm(3.,field.node.global_position)
            if not boss._active:
                return
    match kind:
        1:
            if timer > 0.:
                timer -= delta
                beam.scale.x = .12 + .64*(1.-maxf(timer,0.)/.86)
                if timer <= 0.:
                    var local := beam.to_local(feet+Vector3.UP*.48)
                    beam.hide()
                    if absf(local.x)<.5 and absf(local.z)<.5 and absf(local.y)<8.:
                        _harm(5.,boss.global_position)
        2:
            if boss.phase == &"windup" and not _airborne() and not boss.creative_practice:
                var pull := _flat(boss.global_position-feet)
                if pull.length()>1.45:
                    player.velocity += pull.normalized()*delta*21.
        3:
            if boss.phase == &"exposed":
                hint = "Peito aberto · acerte o núcleo laranja!"
        4:
            if boss.phase == &"windup":
                hint = "Interrompa o sopro · %d/2 golpes" % meter
        5:
            if boss.phase == &"windup" and order>=0:
                hint = "Odran ordena · %s · %.1f s" % [ORDERS[order],boss._remaining]
                _notice = 0.
    label.text = _feedback if _notice > 0. else hint
