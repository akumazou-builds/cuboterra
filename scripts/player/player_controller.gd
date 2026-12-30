extends CharacterBody3D
## Jogador em primeira pessoa. O corpo é um CharacterBody3D; a colisão com o terreno é resolvida por
## varredura AABB contra a grade de voxels (VoxelBody): precisa, rápida e sem malhas de colisão.

signal landed(fall_distance: float)
signal footstep(snd: String)
signal splash
signal jumped
signal hurt
signal teleported(position: Vector3)
signal moved_cell(position: Vector3)
var report_moved_cell := false
var _reported_cell := Vector3i.ZERO
signal water_entered(position: Vector3)

const Ids = preload("res://scripts/core/ids.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Geo = preload("res://scripts/voxel/voxel_geometry.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const VoxelBody = preload("res://scripts/voxel/voxel_body.gd")

const WALK_SPEED := 3.20
const SPRINT_SPEED := 5.0
# ~0,59 s de voo, com espaço para sair meio bloco antes da borda.
const SPRINT_JUMP_SPEED := 7.8
const CHAIN_JUMP_SPEED := 8.1
const EDGE_GRACE := 0.07
const JUMP_BUFFER := 0.10
const SNEAK_SPEED := 1.45
const SWIM_SPEED := 2.6
const FLY_SPEED := 8.0
const FLY_SPRINT := 13.0
const JUMP_HEIGHT := 1.252
const JUMP_RISE_TIME := 0.30
const RISE_GRAVITY := 2.0 * JUMP_HEIGHT / (JUMP_RISE_TIME * JUMP_RISE_TIME)
# Perfil de queda por tick, convertido para a física do Godot em blocos/s.
const FALL_TICKS_PER_SECOND := 20.0
const FALL_TICK_DRAG := 0.98
const SLOW_FALL_SPEED := 2.0
const SLOW_FALL_GRAVITY := 4.0
const FALL_TICK_GRAVITY := 0.08
const FALL_TERMINAL_SPEED := FALL_TICK_GRAVITY * FALL_TICK_DRAG * FALL_TICKS_PER_SECOND / (1.0 - FALL_TICK_DRAG)
const JUMP_V := 2.0 * JUMP_HEIGHT / JUMP_RISE_TIME
const STANDING_HEIGHT := 1.8
const EYE_STAND := 1.62
const EYE_SNEAK := 1.27
const Bow = preload("res://scripts/voxel/bow_mesh.gd")
const ConsumableMeshes = preload("res://scripts/player/held_consumables.gd")
const SWING_BOW := 3
const SWING_CONSUME := 2
const BOW_VIEW_FLIGHT_SECONDS := 0.12
const BOW_VIEW_FOLLOW_SECONDS := 0.51
const BOW_VIEW_REST_SECONDS := 0.76
const BOW_DRAW_CONTACT_VIEW := Vector3(0.0, 0.0, -0.092)
const BOW_DRAW_CONTACT_WORLD := Vector3(0.0, -0.085, 0.0)
var _bow_view_arrow: Node3D
var _bow_view_nocked := false
var _bow_view_arrow_flying := false
var _bow_view_release := false
var _bow_view_release_time := 0.0
var _bow_view_last_pose := Transform3D.IDENTITY
var _bow_view_release_pose := Transform3D.IDENTITY
var _bow_view_release_arrow := Transform3D.IDENTITY
var _bow_draw_amount := 0.0
var _bow_draw_left := false
var _bow_release_amount := 0.0
var _bow_release_pose := 0.0
var _bow_release_peel := 0.0
var _bow_recoil := 0.0
var _bow_visual_pull := 0.0
var _bow_hand_pull := 0.0
var _bow_draw_pose := 0.0
var _bow_visual_left := false
var _bow_source_left := false
var _bow_aiming := false
var _bow_handoff := false
var _bow_handoff_source_left := false
var _bow_avatar_pose := false
var _bow_view_draw_side := -1
var _bow_view_support_side := -1
var _right_view_sleeve: MeshInstance3D
var _left_view_sleeve: MeshInstance3D
var _guard_visual_left := false

const SWING_DURATION := 0.33
const EQUIP_DURATION := 0.20

const HELD_ITEM_SHADER := """
shader_type spatial;
render_mode unshaded;

uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform float view_light = 1.0;

// Aproxima o item do plano de frente SEM destruir a sua profundidade relativa.
void vertex() {
    vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
    clip.z = mix(clip.z, clip.w, 0.96);
    POSITION = clip;
}

void fragment() {
    vec4 texel = texture(atlas, UV);
    if (texel.a < 0.5) {
        discard;
    }
    ALBEDO = texel.rgb * mix(0.32, 1.0, COLOR.b) * max(view_light, 0.52);
}
"""

var world: Node3D = null
var stats = null
var fall_damage_enabled := true
var inventory = null
var active_left: bool = false
var spectator: bool = false
var command_spectator_view: bool = false
var command_spectate_target: Node3D
var _command_camera_following := false
var _command_camera_focus := Vector3.INF
var _command_camera_forward := Vector3.INF
var _command_camera_terrain := -1
const COMMAND_SPECTATE_RANGE_SQ := 16.0 * 16.0
var mount: Node3D
var transport_push := Callable()
var _swing_left: bool = false
var _left_id: int = 0
var _left_arm: Node3D
var _left_wrist: Node3D
var _left_world_wrist: Node3D
var _left_view_item: MeshInstance3D
var _left_world_item: MeshInstance3D
var _armor: Array = [[],[],[],[]]
var body = VoxelBody.new()
var head: Node3D = null
var camera: Camera3D = null
var creative: bool = false
var flying: bool = false
## Congelado até o terreno ao redor ficar pronto.
var frozen: bool = true
## Falso quando algum menu/inventário está aberto.
var input_enabled: bool = false:
    set(value):
        input_enabled = value
        if not value:
            sprinting = false
            _flight_boost = false
            _swim_stroke = false
            _clear_jump_window()
var _water_exit: bool = false
var in_water: bool = false
var head_in_water: bool = false
const SwimJoint = preload("res://scripts/player/swim_joint.gd")
var _elbows: Array[SwimJoint] = []
var _knees: Array[SwimJoint] = []
var _swim_blend := 0.0
var _swim_depth := 0.0
var _swim_stroke: bool = false
var _swim_weight: float = 0.0
var _swim_phase: float = 0.0
var sneaking: bool = false
var sprinting: bool = false
var _flight_boost := false
var stun_time := 0.0

var _launch_speed: float = 0.0
var fall_peak: float = 0.0

var _step_accum: float = 0.0
var _last_jump_press: int = -10000
var _critical_jump := false
var _edge_time := 0.0
var _jump_buffer := 0.0
var _jump_held: bool = false
var _drown_timer: float = 0.0
var _fov_current: float = 75.0
var camera_view: int = 0
var _avatar: Node3D
var _avatar_head: Node3D
var _avatar_arms: Array[Node3D] = []
var _avatar_legs: Array[Node3D] = []
var _held_world: MeshInstance3D
var _held_first_person: MeshInstance3D
var _held_item_id: int = Ids.AIR
var _first_person_arm: Node3D
var _wrist: Node3D
var _avatar_wrist: Node3D
var _view_shader: Shader
var _view_materials: Array[ShaderMaterial] = []
var _equip_left := 0.0
var _landing := 0.0
var _view_roll := 0.0
var _equip_right: float = 0.0
var _swing_style: int = 0
var _face_box: MeshInstance3D
var _blink_meshes: Array[ArrayMesh] = []
var _blink_frame := 0
var _blink_in := 2.8
var _blink_index := 0
var _blink_enabled := false
var _lean := 0.0
var _lower := 0.0
var _idle_phase: float = 0.0
var _turn_sway := Vector2.ZERO
var _eye_cell := Vector3i.ZERO
var _light_revision := -1
var _outside := false
var _hand_light := -1.0
var _swing: float = 0.0
var _stride: float = 0.0
var _stride_weight: float = 0.0
var _pick_depth := 0.0
var _arm_bob := Vector2.ZERO
var _left_arm_bob := Vector2.ZERO
var _hands_still := false


func _ready() -> void:
    head = Node3D.new()
    head.name = "Head"
    head.position = Vector3(0.0, EYE_STAND, 0.0)
    add_child(head)
    camera = Camera3D.new()
    camera.name = "Camera"
    camera.fov = Settings.fov
    camera.near = 0.05
    head.add_child(camera)
    camera.current = true
    var listener := AudioListener3D.new()
    camera.add_child(listener)
    listener.make_current()
    _build_player_model()
    _refresh_left_visibility()
    _fov_current = Settings.fov
    body.half_w = 0.3
    body.height = STANDING_HEIGHT


var seated := false
var seat_cell := Vector3i.ZERO
var seat_exit := Vector3.ZERO
var _seat_yaw := 0.0


func sit(cell: Vector3i) -> bool:
    if seated or is_instance_valid(mount) or world.is_solid(cell.x,cell.y+1,cell.z) or world.is_solid(cell.x,cell.y+2,cell.z):
        return false
    seat_cell = cell
    seat_exit = global_position
    _seat_yaw = rotation.y
    seated = true
    velocity = Vector3.ZERO
    rotation.y = PI
    body.pos = Vector3(cell)+Vector3(.5,.53,.56)
    global_position = body.pos
    world.contacts.track(body)
    head.position.y = .93
    world.block_changed.connect(_seat_changed)
    return true


func _seat_changed(cell: Vector3i, _old: int, _new: int) -> void:
    if cell == seat_cell:
        stand_up()


func stand_up() -> void:
    if not seated:
        return
    seated = false
    world.block_changed.disconnect(_seat_changed)
    rotation.y = _seat_yaw
    head.position.y = EYE_STAND
    _avatar.position.y = 0
    body.pos = seat_exit
    global_position = seat_exit
    world.contacts.track(body)
    fall_peak = seat_exit.y
    velocity = Vector3.ZERO
    _animate_player(0)


var _balloon: Node3D
const COAL_SECONDS := 30.0
var _lift_time := 0.
var _heat_delay := 0.


func stun(seconds: float) -> void:
    stun_time = maxf(stun_time,seconds)
    sprinting = false
    _flight_boost = false


func _fold_balloon() -> void:
    if is_instance_valid(_balloon):
        _balloon.queue_free()
        _balloon = null
    _lift_time = 0.


func fuel_balloon() -> bool:
    if _balloon == null or _lift_time > COAL_SECONDS:
        return false
    if not inventory.remove_item(Ids.COAL,1):
        return false
    _lift_time += COAL_SECONDS
    _balloon.show_fuel(_lift_time)
    return true


func inflate_balloon() -> bool:
    if _balloon != null or flying or spectator or in_water or seated or is_instance_valid(mount):
        return false
    if not _can_rise() or inventory.count_of(Ids.COAL) == 0:
        return false
    _balloon = preload("res://scripts/player/gas_balloon.gd").new()
    add_child(_balloon)
    if not fuel_balloon():
        _fold_balloon()
        return false
    _critical_jump = false
    return true


func _can_rise() -> bool:
    var p := Vector3i(global_position.floor())
    if not world.build_height(p.y+6):
        return false
    for dy in range(2,7):
        if world.is_solid(p.x,p.y+dy,p.z):
            return false
    return true


func teleport(p: Vector3) -> void:
    stun_time = 0.
    _fold_balloon()
    stop_command_spectating()
    stand_up()
    dismount()
    _landing = 0.0
    body.pos = p
    global_position = p
    velocity = Vector3.ZERO
    _critical_jump = false
    _launch_speed = 0.0
    _clear_jump_window()
    sprinting = false
    _flight_boost = false
    fall_peak = p.y
    if not spectator:
        world.contacts.track(body)
    _reported_cell = Vector3i(p.floor())
    teleported.emit(p)


func dismount() -> void:
    if is_instance_valid(mount):
        mount.end_ride()
        var aside: Vector3 = mount.global_position + mount.global_basis.x * (mount.body.half_w + 0.45)
        if not body.overlaps(world, aside):
            global_position = aside
    mount = null


func eye_position() -> Vector3:
    return head.global_position


func start_command_spectating(actor: Node3D) -> void:
    command_spectate_target = actor
    velocity = Vector3.ZERO
    _command_camera_following = true
    _command_camera_focus = Vector3.INF
    camera.top_level = true
    _update_camera()


func stop_command_spectating() -> bool:
    if not _command_camera_following:
        return false
    _command_camera_following = false
    command_spectate_target = null
    camera.top_level = false
    _camera_revision = -1
    _update_camera()
    return true


func _follow_command_target() -> bool:
    var actor := command_spectate_target
    if not command_spectator_view or not is_instance_valid(actor) or actor.is_queued_for_deletion() or not actor.is_visible_in_tree() or actor.hp <= 0:
        return false
    var at := actor.global_position
    if not at.is_finite() or not world.is_simulation_active(floori(at.x), floori(at.z)) or global_position.distance_squared_to(at) > COMMAND_SPECTATE_RANGE_SQ:
        return false
    var forward := -actor.global_basis.z
    forward.y = 0
    if forward.length_squared() < .01:
        forward = Vector3.FORWARD
    forward = forward.normalized()
    var focus := at + Vector3.UP * maxf(.35, float(actor.body.height) * .72)
    if focus == _command_camera_focus and forward == _command_camera_forward and world.terrain_revision == _command_camera_terrain:
        return true
    _command_camera_focus = focus
    _command_camera_forward = forward
    _command_camera_terrain = world.terrain_revision
    var offset := -forward * 2.25 + Vector3.UP * .90
    var distance := offset.length()
    var hit: Dictionary = world.raycast(focus, offset.normalized(), distance, true)
    var clearance := maxf(.08, float(hit["dist"]) - .18) if not hit.is_empty() else distance
    var camera_position := focus + offset.normalized() * clearance
    camera.global_transform = Transform3D(Basis.IDENTITY, camera_position).looking_at(focus + forward * .5)
    return true


func set_command_spectator_view(enabled: bool, saved_camera: int) -> void:
    if not enabled:
        stop_command_spectating()
    command_spectator_view = enabled
    spectator = enabled
    flying = enabled
    camera_view = 0 if enabled else saved_camera
    _avatar.visible = not enabled and camera_view != 0
    sneaking = false
    body.height = STANDING_HEIGHT
    body.on_floor = false
    body.blocked_x = false
    body.blocked_y = false
    body.blocked_z = false
    body.border_blocked_x = false
    body.border_blocked_z = false
    guard_slot = -1
    _refresh_left_visibility()
    _update_camera()
    refresh_torch()


func cycle_camera() -> void:
    if spectator:
        return
    camera_view = (camera_view + 1) % 3
    _avatar.visible = camera_view != 0
    _first_person_arm.visible = camera_view == 0
    _refresh_left_visibility()
    _animate_player(0.0)
    _update_camera()


func set_bow_draw(amount: float, left: bool) -> void:
    _bow_draw_amount = clampf(amount, 0.0, 1.0)
    _bow_draw_left = left
    if _bow_draw_amount <= 0.0 and _bow_view_arrow != null:
        _bow_view_arrow.hide()


func swing_arm(style: int = 0) -> void:
    if _swing <= 0.0:
        if style == SWING_BOW:


            _bow_release_amount = _bow_visual_pull
            _bow_release_pose = _bow_draw_pose
            _bow_view_release = camera_view == 0 and _bow_view_nocked and _bow_draw_pose >= 0.86
            _bow_view_release_time = 0.0
            if _bow_view_release:
                _bow_view_release_pose = _bow_view_last_pose
                _bow_view_release_arrow = _bow_view_arrow.transform
        _swing_left = active_left
        _swing_style = style
        _swing = SWING_DURATION


const Art = preload("res://scripts/player/shield_art.gd")
var right_art := ""
var left_art := ""
var guard_slot := -1
var _guard_raise := 0.0
var _guard_hit := 0.0


func sync_art(right: String, left: String) -> void:
    right = right if _held_item_id == Ids.SHIELD else ""
    left = left if _left_id == Ids.SHIELD else ""
    if right != right_art:
        right_art = right
        Art.apply(_held_world,right)
        Art.apply_view(_held_first_person,right)
    if left != left_art:
        left_art = left
        Art.apply(_left_world_item,left)
        Art.apply_view(_left_view_item,left)


var _hand_atlas: Image


func refresh_hand_atlas() -> void:
    var current := Atlas.display_image()
    if current == _hand_atlas or _held_first_person == null:
        return
    _hand_atlas = current
    if _held_item_id != Ids.AIR:
        _pose_item(_held_item_id, _held_first_person, _held_world, 1.0)
    if _left_id != Ids.AIR:
        _pose_item(_left_id, _left_view_item, _left_world_item, -1.0)


func set_held_item(id: int) -> void:
    if id == _held_item_id:
        return
    _clear_bow_presentation()
    if _held_item_id == Ids.BOW and _swing_style == SWING_BOW and not _swing_left:
        _swing = 0.0
    _held_item_id = id
    _refresh_left_visibility()
    _pose_item(id, _held_first_person, _held_world, 1.0)
    if not frozen:
        _equip_right = EQUIP_DURATION


func set_active_hand(hand: int) -> void:
    if active_left != (hand==1):
        _clear_bow_presentation()
    active_left = hand == 1
    _refresh_left_visibility()


var _interface_hidden := false


func set_interface_hidden(hidden: bool) -> void:
    if hidden:
        _clear_bow_presentation()
    _interface_hidden = hidden
    _refresh_left_visibility()


func _refresh_left_visibility() -> void:
    if _first_person_arm != null:
        _first_person_arm.visible = not _interface_hidden and not spectator and camera_view == 0 and (_swim_weight > 0.0 or not active_left or _held_item_id != Ids.AIR or _bow_aiming)
    if _left_arm != null:
        _left_arm.visible = not _interface_hidden and not spectator and camera_view == 0 and (_swim_weight > 0.0 or active_left or _left_id != Ids.AIR or _bow_aiming)


func set_left_item(id: int) -> void:
    if _left_id == id:
        return
    _clear_bow_presentation()
    if _left_id == Ids.BOW and _swing_style == SWING_BOW and _swing_left:
        _swing = 0.0
    _left_id = id
    _pose_item(id, _left_view_item, _left_world_item, -1.0)
    if not frozen:
        _equip_left = EQUIP_DURATION
    _refresh_left_visibility()


func _pose_item(id: int, view: MeshInstance3D, held: MeshInstance3D, side: float) -> void:
    var sleeve := _right_view_sleeve if side>0 else _left_view_sleeve
    if is_instance_valid(sleeve):
        _restore_bow_view_sleeve(sleeve,id)
    view.scale = Vector3.ONE
    held.scale = Vector3.ONE
    var piece := ItemDB.armor_piece(id)
    if piece>=0:
        var worn: MeshInstance3D = _armor[piece][0]
        var plate := WornArmor.material_for(id)
        view.mesh = WornArmor.mesh_for(worn.get_meta("size"),piece,WornArmor.family_of(id))
        view.material_override.set_shader_parameter("atlas",plate.albedo_texture)
        held.mesh = view.mesh
        held.material_override = plate
        var factor: float = [.455,.475,.53,.66][piece]
        view.scale = Vector3.ONE*factor
        held.scale = view.scale
        var rise := .159 if piece==0 else .131
        view.position = Vector3(.006*side,rise,-.108)
        view.rotation = Vector3(-.22,PI-.58*side,.19*side)
        held.position = Vector3(.017*side,rise-.085,-.14)
        held.rotation = Vector3(-.22,.47*side,.1*side)
        return
    view.material_override.set_shader_parameter("atlas",Atlas.get_texture())
    view.mesh = ConsumableMeshes.mesh_for(id) if id != Ids.AIR else null
    if id != Ids.AIR and view.mesh == null:
        view.mesh = Geo.hand_mesh(id)
    held.mesh = view.mesh
    held.material_override = world.mat_opaque
    if id == Ids.AIR:
        return
    if id==Ids.SHIELD:
        view.position = Vector3(.04*side,-.03,-.14)
        view.rotation = Vector3(-.25,-.38*side,.14*side)
        held.position = Vector3(0,0,-.16)
        held.rotation = Vector3(-.4,-.4*side,0)
    elif id==Ids.WINDMILL:
        view.position = Vector3(.012*side,.128,-.101)
        view.rotation = Vector3(-.21,-.41*side,.25*side)
        held.position = Vector3(0,.09,-.13)
        held.rotation = Vector3(-.15,-.24*side,.12*side)
    elif id in [Ids.APPLE_PIE,Ids.BERRY_TART,Ids.MUSHROOM_STEW,Ids.BREAD]:
        view.position = Vector3(-.015*side,.138,-.117)
        # Deixe o prato de frente e compense o giro natural do punho.
        view.rotation = Vector3(.45,-.24*side,.4*side)
        held.position = Vector3(0,.084,-.149)
        held.rotation = Vector3(.18,-.15*side,-.06*side)
    elif Ids.boat_item(id):
        view.position = Vector3(-0.022 * side, .12, -.10)
        view.rotation = Vector3(.33, -.39 * side, -.12 * side)
        held.position = Vector3(.012 * side, .04, -.13)
        held.rotation = Vector3(.24, -.33 * side, .16 * side)
    elif id==Ids.BOW:
        view.transform = Bow.first_person_pose(side)
        held.transform = Bow.third_person_pose(side)
    elif Geo.rounded_item(id):
        view.position = Vector3(.008*side,.174,-.099)
        view.rotation = Vector3(-.21,-.57*side,.19*side)
        held.position = Vector3(0,.088,-.15)
        held.rotation = Vector3(-.3,-.28*side,.17*side)
    elif ItemDB.tool_type(id) == BlockDB.TOOL_PICKAXE:
        # No perfil da forja, X une as pontas e Y percorre o cabo. Gire em torno
        # do cabo na empunhadura, mantendo o gume de trabalho no plano do golpe.
        var grip := Basis(Vector3.UP, -side * PI * 0.5)
        view.transform = Transform3D(Basis(Vector3.RIGHT, 0.12) * grip, Vector3(0, 0.012, -0.02))
        held.transform = Transform3D(Basis(Vector3.RIGHT, -0.72) * grip, Vector3(0, 0.02, -0.07))
    elif ItemDB.is_tool_item(id) or id in [Ids.STICK,Ids.TORCH,Ids.ARROW]:
        view.position = Vector3(0.018 * side, 0.012, -0.02)
        # Dar a face larga à câmera. De perfil o machado ocultava o próprio gume.
        view.rotation = Vector3(-0.11, -0.36 * side, -0.13 * side)
        held.position = Vector3(0, 0.02, -0.07)
        held.rotation = Vector3(-0.38, 0.40 * side, -0.11 * side)
    elif ItemDB.is_block(id) and BlockDB.shape_of(id) != BlockDB.SHAPE_CROSS:
        view.position = Vector3(0, 0.13, -0.15)
        view.rotation = Vector3(0.16, -0.35 * side, -0.15 * side)
        held.position = Vector3(0.025 * side, -0.04, -0.19)
        held.rotation = Vector3(0.12, -0.35 * side, -0.30 * side)
    else:
        view.position = Vector3(0, 0.12, -0.08)
        view.rotation = Vector3(-0.18, -0.44 * side, 0.12 * side)
        held.position = Vector3(0, 0.06, -0.13)
        held.rotation = Vector3(-0.36, -0.24 * side, 0.14 * side)


func _apply_bow_draw(view: MeshInstance3D, held: MeshInstance3D, side: float, pull: float) -> void:
    var step := roundf(pull * (Bow.POSE_COUNT - 1)) / (Bow.POSE_COUNT - 1)
    var next_view := Bow.mesh(step, true)
    if view.mesh == next_view:
        return
    view.mesh = next_view
    held.mesh = Bow.mesh(step)
    view.transform = Bow.first_person_pose(side, step)
    held.transform = Bow.third_person_pose(side, step)


const WornArmor = preload("res://scripts/player/worn_armor.gd")


func refresh_armor() -> void:
    if inventory == null:
        return
    for i in range(_armor.size()):
        var stack = inventory.get_stack(inventory.ARMOR_START + i)
        for part: MeshInstance3D in _armor[i]:
            part.visible = stack != null
            if stack != null:
                part.mesh = WornArmor.mesh_for(part.get_meta("size"),part.get_meta("role"),WornArmor.family_of(stack.id))
                part.material_override = WornArmor.material_for(int(stack.id))
    var chest = inventory.get_stack(inventory.ARMOR_START+1)
    for bracer in _bracers:
        bracer.mesh = Tailor.mesh("brace",1,1+WornArmor.family_of(chest.id) if chest!=null else 0)
    _collar.visible = not _armor[1][0].visible
    for shoe in _shoes:
        shoe.visible = not _armor[3][0].visible
    _refresh_hair()


func _armor_box(piece: int, parent: Node3D, dimensions: Vector3, offset: Vector3) -> void:
    var part := _item_mount(parent, offset, Vector3.ZERO)
    var role := WornArmor.SHOULDER if piece == 1 and parent != _avatar else piece
    part.set_meta("size",dimensions)
    part.set_meta("role",role)
    part.mesh = WornArmor.mesh_for(dimensions,role)
    part.hide()
    _armor[piece].append(part)


func refresh_torch() -> void:
    if world==null or world.mat_opaque==null:
        return
    var point := Vector3.INF
    if not spectator and (_held_item_id==Ids.TORCH or _left_id==Ids.TORCH):
        var side := -1.0 if _left_id==Ids.TORCH and (_held_item_id!=Ids.TORCH or active_left) else 1.0
        point = head.global_position+global_basis*Vector3(.29*side,-.26,-.27)
    world.set_portable_light(point)


func _process(delta: float) -> void:
    if _held_item_id==Ids.TORCH or _left_id==Ids.TORCH or world.portable_light.is_finite():
        refresh_torch()
    _animate_player(delta)
    _update_camera()


func _animate_player(delta: float) -> void:
    if _bow_avatar_pose:
        _bow_avatar_pose = false
        for i in 2:
            _avatar_arms[i].rotation.y = 0.0
            _elbows[i].set_bend(0.0, false)
            _elbows[i].pivot.basis = Basis.IDENTITY
        _left_world_wrist.basis = Basis.IDENTITY
        _avatar_wrist.basis = Basis.IDENTITY
        _left_world_item.show()
        _held_world.show()
    var speed: float = Vector2(velocity.x, velocity.z).length()
    var riding := is_instance_valid(mount)
    var swimming: bool = _swim_stroke and not frozen and not riding and not seated
    var was_swimming := _swim_weight > 0.0
    if seated or riding:
        _swim_weight = 0.0
        _stride_weight = 0.0
    _swim_blend = move_toward(_swim_blend, 1.0 if swimming else 0.0, delta * 5.0)
    if seated or riding:
        _swim_blend = 0.0
    _swim_weight = smoothstep(0.0, 1.0, _swim_blend)
    if was_swimming != (_swim_weight > 0.0):
        _refresh_left_visibility()
        if was_swimming:
            _swim_depth = 0.0
            for i in 2:
                _knees[i].set_bend(0.0, false)
                _elbows[i].set_bend(0.0, false)
    if _swim_weight > 0.0:
        _swim_phase = fposmod(_swim_phase + delta * lerpf(3.7, 5.65, clampf(speed / SWIM_SPEED, 0.0, 1.0)), TAU)
    else:
        _swim_phase = 0.0
    var stepping: bool = not riding and not seated and not frozen and not swimming and (body.on_floor or in_water) and speed > 0.08
    var target_weight: float = clampf(speed / WALK_SPEED, 0.0, 1.0) if stepping else 0.0
    _stride_weight = move_toward(_stride_weight, target_weight, delta * 7.0)
    if stepping:
        _stride = fposmod(_stride + speed * delta * 3.1, TAU)

    _pick_depth = 0.0
    var t: float = 1.0 - _swing / SWING_DURATION
    var equip_progress := _equip_right / EQUIP_DURATION
    var left_equip_progress := _equip_left / EQUIP_DURATION
    _swing = maxf(0.0, _swing - delta)
    _equip_left = maxf(0.0, _equip_left - delta)
    _equip_right = maxf(0.0, _equip_right - delta)
    _landing = maxf(0.0, _landing - delta)
    _idle_phase = fposmod(_idle_phase + delta * 2.8, TAU)
    var guarding := guard_slot >= 0 and input_enabled and not frozen and not seated
    _guard_raise = move_toward(_guard_raise, 1.0 if guarding else 0.0, delta * 7.0)
    _guard_hit = maxf(0, _guard_hit - 5 * delta)
    var left_guard: bool = _left_id == Ids.SHIELD and (guard_slot == inventory.OFF_HAND or _held_item_id != Ids.SHIELD)
    if guarding:
        _guard_visual_left = left_guard
    var lift_guard := _guard_raise * (1.0 - 0.2 * _guard_hit)
    if camera_view == 0 and not Settings.animate_hands:
        if not _hands_still:
            _hands_still = true
            _view_roll = 0.0
            _turn_sway = Vector2.ZERO
            _swim_depth = 0.0
            _pose_view_hand(_first_person_arm, _wrist, 1.0, 0, 0, 0, 0, 0, 0)
            _pose_view_hand(_left_arm, _left_wrist, -1.0, 0, 0, 0, 0, 0, 0)
            _pose_bows(0.0)
        _arm_bob = Vector2.ZERO
        _left_arm_bob = Vector2.ZERO
        _update_view_guard_and_light(left_guard, float(guarding))
        return
    _hands_still = false
    var stride_angle: float = sin(_stride) * _stride_weight
    var step_height := cos(_stride)
    var lift := step_height * step_height * _stride_weight
    var motion: float = Settings.view_motion * 0.01
    var sway := stride_angle * motion
    _view_roll = -0.009 * sway
    var dip := 0.0
    if _landing > 0.0:
        dip = sin(PI * _landing / 0.22) * 0.048
    var bounce := (lift * 0.042 - dip) * motion
    var airborne: bool = not riding and not seated and not frozen and not body.on_floor and not in_water and not flying
    var jump_pose: float = clampf(velocity.y / JUMP_V, -0.35, 1.0) if airborne else 0.0
    var swing: float = smoothstep(0.1, 0.43, t) * (1.0 - smoothstep(0.49, 1.0, t))
    var windup: float = smoothstep(0.0, 0.13, t) * (1.0 - smoothstep(0.16, 0.31, t))
    var equip: float = smoothstep(0.0, 1.0, equip_progress)
    var left_equip := smoothstep(0.0, 1.0, left_equip_progress)

    _turn_sway *= exp(-8.0 * delta)
    var action_size: float = 1.0 if _swing_style == 0 else 0.62
    var swing_item: int = _left_id if _swing_left else _held_item_id
    var is_bow_swing := _swing_style == SWING_BOW and swing_item == Ids.BOW
    var holding_bow := _bow_draw_amount > 0.0 and (_left_id if _bow_draw_left else _held_item_id) == Ids.BOW
    if _bow_view_release:
        _bow_view_release_time += delta
        if (not is_bow_swing or holding_bow or _swing_left != active_left or camera_view != 0
                or not input_enabled or frozen or spectator or _interface_hidden or seated or riding
                or swimming or _swim_weight > 0.0 or guard_slot >= 0
                or _bow_view_release_time >= BOW_VIEW_REST_SECONDS):
            _bow_view_release = false
    _bow_source_left = _bow_draw_left if holding_bow else _swing_left
    _bow_visual_pull = 0.0
    _bow_hand_pull = 0.0
    _bow_draw_pose = 0.0
    _bow_release_peel = 0.0
    _bow_recoil = 0.0
    if input_enabled and not frozen and not spectator and not seated and not riding and not swimming and _swim_weight <= 0.0 and guard_slot < 0:
        if holding_bow:

            _bow_draw_pose = smoothstep(0.015, 0.31, _bow_draw_amount)
            _bow_visual_pull = smoothstep(0.31, 1.0, _bow_draw_amount)
            _bow_hand_pull = _bow_visual_pull
        elif is_bow_swing and (t < 0.91 or _bow_view_release):
            _bow_visual_pull = _bow_release_amount * (1.0 - smoothstep(0.0, 0.15, t))
            _bow_hand_pull = _bow_release_amount
            _bow_recoil = (0.4 + 0.6 * _bow_release_amount) * smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.12, 0.56, t))
            if _bow_view_release:
                var rest_blend := _bow_view_return()
                _bow_draw_pose = _bow_release_pose * (1.0 - rest_blend)
                _bow_release_peel = smoothstep(0.025, 0.15, _bow_view_release_time) * (1.0 - rest_blend)
            else:
                _bow_draw_pose = _bow_release_pose * (1.0 - smoothstep(0.1, 0.9, t))
                _bow_release_peel = smoothstep(0.0, 0.13, t) * (1.0 - smoothstep(0.28, 0.73, t))
    _sync_bow_presentation(_bow_draw_pose > 0.0 or _bow_visual_pull > 0.0)
    _bow_visual_left = not _bow_source_left if _bow_aiming else _swing_left
    var bow_pulse := _bow_visual_pull
    if is_bow_swing:
        swing = 0.0
        windup = 0.0
    if _held_item_id == Ids.BOW:
        _apply_bow_draw(_held_first_person, _held_world, -1.0 if _bow_handoff and not _bow_source_left else 1.0, 0.0 if _bow_source_left else bow_pulse)
    if _left_id == Ids.BOW:
        _apply_bow_draw(_left_view_item, _left_world_item, 1.0 if _bow_handoff and _bow_source_left else -1.0, bow_pulse if _bow_source_left else 0.0)
    var sword_slash: bool = swing > 0.0 and _swing_style == 0 and ItemDB.tool_type(swing_item) == BlockDB.TOOL_SWORD
    var slash: float = swing if sword_slash else 0.0
    var hit: float = swing * action_size
    var eat: float = swing if _swing_style == SWING_CONSUME else 0.0

    var pick := t < 1.0 and _swing_style == 0 and ItemDB.tool_type(swing_item) == BlockDB.TOOL_PICKAXE
    var pull := 0.0
    var strike := 0.0
    var pick_recoil := 0.0
    if pick:
        # Preparação, impacto curto e retorno. O pulso gira no plano vertical.
        pull = smoothstep(0.0, 0.23, t) * (1.0 - smoothstep(0.23, 0.49, t))
        strike = smoothstep(0.23, 0.49, t) * (1.0 - smoothstep(0.53, 1.0, t))
        hit = 0.0
        windup = 0.0
        # Desencaixa a ponta antes de voltar ao repouso.
        pick_recoil = smoothstep(0.53, 0.72, t) * (1.0 - smoothstep(0.72, 1.0, t))
        _pick_depth = 0.15 * pull - 0.065 * strike + 0.10 * pick_recoil
    var left_eat := eat if _swing_left else 0.0
    var left_hit: float = hit if _swing_left else 0.0
    var left_windup: float = windup if _swing_left else 0.0
    if _swing_left:
        hit = 0.0
        windup = 0.0
        eat = 0.0

    if camera_view != 0:
        if not frozen and _blink_enabled:
            _blink(delta)
        _avatar_legs[0].rotation.x = 0.78 * stride_angle - 0.25 * jump_pose
        _avatar_legs[1].rotation.x = -0.78 * stride_angle + 0.39 * jump_pose
        _avatar_arms[0].rotation.x = -0.48 * stride_angle + 0.3 * jump_pose + left_hit * 1.18 - 0.27 * left_windup + (0.42 if _left_id != Ids.AIR else 0.0)
        _left_world_wrist.rotation.x = -0.27 * left_hit + 0.23 * left_eat
        var hold: float = 0.42 if _held_item_id != Ids.AIR else 0.0
        _avatar_arms[1].rotation.x = hold + 0.34 * stride_angle + 1.18 * hit - 0.27 * windup + 0.24 * jump_pose
        _avatar_arms[0 if _bow_visual_left else 1].rotation.x += 0.45 * bow_pulse + 0.085 * _bow_recoil


        if _left_id == Ids.BOW or _held_item_id == Ids.BOW:
            var aim_pitch := clampf(head.rotation.x, -1.32, 1.32)
            if _left_id == Ids.BOW:
                _avatar_arms[0].rotation.x += aim_pitch
            if _held_item_id == Ids.BOW:
                _avatar_arms[1].rotation.x += aim_pitch
        _avatar_wrist.rotation.x = -0.27 * hit + 0.23 * eat
        if pick:
            var tool_arm: Node3D = _avatar_arms[0 if _swing_left else 1]
            tool_arm.rotation.x = (tool_arm.rotation.x * (1.0 - pull - strike)
                + 2.25 * pull + (1.57 + head.rotation.x) * strike)
            var tool_wrist := _left_world_wrist if _swing_left else _avatar_wrist
            tool_wrist.rotation.x += 0.50 * pick_recoil - 0.34 * pull - 0.87 * strike


        if not frozen and not riding and not seated and not swimming and _swim_weight <= 0.0:
            if _left_id != Ids.AIR and (_swing <= 0.0 or not _swing_left) and (_guard_raise <= 0.0 or not _guard_visual_left):

                _avatar_arms[0].rotation.x -= 0.26 * left_equip
                _left_world_wrist.rotation.x += 0.11 * left_equip
            if _held_item_id != Ids.AIR and (_swing <= 0.0 or _swing_left) and (_guard_raise <= 0.0 or _guard_visual_left):

                _avatar_arms[1].rotation.x -= 0.26 * equip
                _avatar_wrist.rotation.x += 0.11 * equip
        if riding:
            if _left_id == Ids.AIR and left_hit == 0.0:
                _avatar_arms[0].rotation.x = 0.72
            if _held_item_id == Ids.AIR and hit == 0.0:
                _avatar_arms[1].rotation.x = 0.72
        if _guard_raise > 0:
            var idx := 0 if left_guard else 1
            _avatar_arms[idx].rotation.x = lerpf(_avatar_arms[idx].rotation.x, 1.36, lift_guard)
        var two_shields := _held_item_id == Ids.SHIELD and _left_id == Ids.SHIELD
        if _held_item_id == Ids.SHIELD:
            _held_world.rotation.x = -_avatar_arms[1].rotation.x
            _held_world.position.x = 0.072 if two_shields else 0.0
        if _left_id == Ids.SHIELD:
            _left_world_item.rotation.x = -_avatar_arms[0].rotation.x
            _left_world_item.position.x = -0.072 if two_shields else 0.0
        _pose_body(delta, stride_angle, lift, dip, riding)
        if _held_item_id == Ids.BOW:
            _present_avatar_bow(_held_world, _left_world_wrist if _bow_handoff and not _bow_source_left else _avatar_wrist,
                -1.0 if _bow_handoff and not _bow_source_left else 1.0, 0.0 if _bow_source_left else bow_pulse)
        if _left_id == Ids.BOW:
            _present_avatar_bow(_left_world_item, _avatar_wrist if _bow_handoff and _bow_source_left else _left_world_wrist,
                1.0 if _bow_handoff and _bow_source_left else -1.0, bow_pulse if _bow_source_left else 0.0)
        if _bow_draw_pose > 0.0 and _avatar.visible:
            _pose_avatar_draw()
        if _swim_weight > 0.0:
            _crawl(lift_guard, left_guard, hit, left_hit)
        return

    var drift := (_turn_sway * 0.25 + Vector2(0.0, sin(_idle_phase) * 0.009)) * motion
    drift.y += bounce - 0.057 * jump_pose
    _arm_bob = drift + _pose_view_hand(_first_person_arm, _wrist, 1.0, sway, hit, windup, eat, equip,
        0.0 if _swing_left else slash)
    _left_arm_bob = drift + _pose_view_hand(_left_arm, _left_wrist, -1.0, sway, left_hit, left_windup,
        left_eat, left_equip, slash if _swing_left else 0.0)
    if pick:
        var arm := _left_arm if _swing_left else _first_person_arm
        var wrist := _left_wrist if _swing_left else _wrist
        var side := -1.0 if _swing_left else 1.0
        arm.rotation.x += 0.34 * pull + 0.65 * strike
        arm.rotation.y += side * (0.11 * pull + 0.22 * strike)
        arm.rotation.z *= 1.0 - strike - 0.52 * pull
        wrist.rotation.x += 0.36 * pull - 0.84 * strike
        var offset := Vector2(0.142 * pull + 0.315 * strike, 0.11 * pull + 0.038 * strike)
        if _swing_left:
            _left_arm_bob += offset
        else:
            _arm_bob += Vector2(-offset.x, offset.y)
    if bow_pulse != 0.0:
        if _bow_visual_left:
            _left_arm_bob += Vector2(0.07, 0.09) * bow_pulse
        else:
            _arm_bob += Vector2(-0.07, 0.09) * bow_pulse
    if in_water:
        var wade := 0.025 * sway * (1.0 - _swim_weight)
        _arm_bob.y += wade
        _left_arm_bob.y -= wade
    if _held_item_id == Ids.BOW or (_bow_handoff and _bow_source_left):
        _first_person_arm.rotation.z += 0.17
        _wrist.rotation.y -= 0.16
    if _left_id == Ids.BOW or (_bow_handoff and not _bow_source_left):
        _left_arm.rotation.z -= 0.17
        _left_wrist.rotation.y += 0.16
    if _swim_weight > 0.0:
        var reach := cos(_swim_phase)
        var sweep := sin(_swim_phase)
        var amount := motion * _swim_weight
        _swim_depth = reach * 0.19 * amount
        _first_person_arm.rotation.x += (0.28 * reach - 0.12) * amount
        _left_arm.rotation.x -= (0.28 * reach + 0.12) * amount
        _arm_bob += Vector2(-reach * 0.125 + absf(sweep) * 0.09, reach * 0.115 - sweep * 0.065) * amount
        _left_arm_bob += Vector2(-reach * 0.125 - absf(sweep) * 0.09, -reach * 0.115 + sweep * 0.065) * amount
    _update_view_guard_and_light(left_guard, lift_guard)


func _pose_bows(pulse: float) -> void:
    if _held_item_id == Ids.BOW:
        _apply_bow_draw(_held_first_person, _held_world, 1.0, 0.0 if _swing_left else pulse)
    if _left_id == Ids.BOW:
        _apply_bow_draw(_left_view_item, _left_world_item, -1.0, pulse if _swing_left else 0.0)


func _update_view_guard_and_light(left_guard: bool, lift_guard: float) -> void:
    if left_guard:
        _left_arm_bob += Vector2(.26,.21)*lift_guard
    elif _held_item_id==Ids.SHIELD:
        _arm_bob += Vector2(-.26,.21)*lift_guard
    var eye_cell := Vector3i(head.global_position.floor())
    if eye_cell != _eye_cell or _light_revision != world.terrain_revision:
        _eye_cell = eye_cell
        _light_revision = world.terrain_revision
        _outside = world.sky_exposed(eye_cell.x, eye_cell.y, eye_cell.z)
    var light := 1.0 if world.portable_light.is_finite() else clampf(0.47 + world.light_level * (0.53 if _outside else 0.19), 0.47, 1.0)
    if absf(light - _hand_light) >= 0.002:
        _hand_light = light
        for material in _view_materials:
            material.set_shader_parameter("view_light", light)


## A mesma curva serve às duas mãos. Só os eixos laterais são espelhados.
static func _pose_view_hand(arm: Node3D, wrist: Node3D, side: float, sway: float, hit: float,
        windup: float, eat: float, equip: float, slash: float) -> Vector2:
    arm.rotation = Vector3(
        0.29 + 0.70 * hit - 0.32 * windup + 0.19 * equip,
        side * (0.22 + 0.52 * hit - 0.30 * eat),
        side * (-0.27 + 0.09 * sway))
    wrist.rotation = Vector3(
        -0.17 * hit + 0.32 * eat,
        side * (0.38 * hit - 0.21 * windup),
        -side * (0.35 * hit + 0.58 * slash))
    return Vector2(
        side * (0.047 * sway - 0.19 * hit - 0.09 * eat + 0.06 * windup),
        0.060 * hit + 0.14 * eat - 0.23 * equip)


# Só a malha da cabeça muda nos quatro instantes da piscada.
func _blink(delta: float) -> void:
    _blink_in -= delta
    if _blink_in > 0.0:
        return
    var frame := 1 if _blink_in > -.035 or _blink_in <= -.105 else 2
    if _blink_in <= -.15:
        frame = 0
        _blink_index = (_blink_index+1)%4
        _blink_in = 2.9 + .49 * ((_blink_index*3)%4)
    if frame != _blink_frame:
        _blink_frame = frame
        _face_box.mesh = _blink_meshes[frame]


# Crawl de seis batidas. A mão entra estendida, puxa sob o ombro
# e volta pelo lado. A flexão do joelho antecede a extensão do pé.
func _crawl(guard: float, guard_left: bool, hit: float, left_hit: float) -> void:
    var kick := _swim_phase*3.0
    for i in 2:
        var side := -1.0 if i==0 else 1.0
        var phase := _swim_phase + (PI if i==0 else 0.0)
        var reach := cos(phase)
        var sweep := sin(phase)
        var pull := maxf(0.0,sweep)
        var recovery := maxf(0.0,-sweep)
        var arm := _avatar_arms[i]
        var free := 1.0-(left_hit if i==0 else hit)
        if guard_left == (i==0):
            free *= 1.0-guard
        var w := _swim_weight*free
        # O ombro avança na entrada da mão e recua ao terminar a puxada.
        arm.position.y += (.072*maxf(reach,0.0)-.032*maxf(-reach,0.0))*w
        var extension := 1.5 + 1.47*reach
        arm.rotation = arm.rotation.lerp(Vector3(extension,0,side*(.13+.19*pull+1.61*recovery*recovery)),w)
        _elbows[i].set_bend((.11+.74*pull+.97*recovery)*w,true)
        var leg := _avatar_legs[i]
        leg.rotation.x = lerpf(leg.rotation.x,.07+side*.24*sin(kick),_swim_weight)
        var flex := maxf(0.0,side*sin(kick+.82))
        _knees[i].set_bend(-(.06+.39*flex)*_swim_weight,true)


# Transferência do arco entre os pulsos, apoio da mão e flexão dos cotovelos.
func _sync_bow_presentation(aiming: bool) -> void:
    if not aiming:
        _clear_bow_presentation()
        return
    if not _bow_handoff or _bow_handoff_source_left != _bow_source_left:
        _clear_bow_presentation()
        _bow_aiming = true
        _bow_handoff = true
        _bow_handoff_source_left = _bow_source_left
        var bow_view := _left_view_item if _bow_source_left else _held_first_person
        var bow_world := _left_world_item if _bow_source_left else _held_world
        bow_view.reparent(_wrist if _bow_source_left else _left_wrist, false)
        bow_world.reparent(_avatar_wrist if _bow_source_left else _left_world_wrist, false)
        var side := 1.0 if _bow_source_left else -1.0
        bow_view.transform = Bow.first_person_pose(side)
        bow_world.transform = Bow.third_person_pose(side)
    var opposite_view := _held_first_person if _bow_source_left else _left_view_item
    var opposite_world := _held_world if _bow_source_left else _left_world_item
    var other_id := _held_item_id if _bow_source_left else _left_id
    opposite_view.visible = _bow_draw_pose < 0.45 and other_id != Ids.BOW
    opposite_world.visible = opposite_view.visible
    _refresh_left_visibility()


func _clear_bow_presentation() -> void:
    if not _bow_handoff:
        return
    _bow_aiming = false
    _bow_handoff = false
    var was_left := _bow_handoff_source_left
    var bow_view := _left_view_item if was_left else _held_first_person
    var bow_world := _left_world_item if was_left else _held_world
    bow_view.reparent(_left_wrist if was_left else _wrist, false)
    bow_world.reparent(_left_world_wrist if was_left else _avatar_wrist, false)
    var side := -1.0 if was_left else 1.0
    bow_view.transform = Bow.first_person_pose(side)
    bow_world.transform = Bow.third_person_pose(side)
    var target_sleeve := _right_view_sleeve if was_left else _left_view_sleeve
    var target_id := _held_item_id if was_left else _left_id
    var extension := 0.37 if target_id == Ids.BOW else 0.0
    target_sleeve.transform = Transform3D(
        Basis.IDENTITY.scaled(Vector3(0.144, 0.144, 0.3 + extension)),
        Vector3(0.0, 0.0, extension * 0.5))
    _held_first_person.show()
    _held_world.show()
    _left_view_item.show()
    _left_world_item.show()
    _refresh_left_visibility()


func _present_avatar_bow(model: MeshInstance3D, wrist: Node3D, side: float, pulse: float) -> void:
    if _swim_weight > 0.0 or seated or is_instance_valid(mount):
        model.basis = Bow.third_person_pose(side, pulse).basis
        return


    var yaw := -PI * 0.5 - (0.68 + 0.09 * pulse) * side
    var carry_lean := -0.32 * side
    var display_basis := Basis(Vector3.BACK, carry_lean) * Basis(Vector3.UP, yaw)

    var frame := head.global_basis.orthonormalized() * display_basis
    model.basis = (wrist.global_basis.inverse() * frame).scaled(Vector3.ONE * 1.1)


func _bow_limb_basis(direction: Vector3, reference: Vector3) -> Basis:
    var y := -direction.normalized()
    var x := reference.cross(y).normalized()
    if x.length_squared() < 0.001:
        x = Vector3.UP.cross(y).normalized()
    if x.length_squared() < 0.001:
        x = Vector3.RIGHT.cross(y).normalized()
    return Basis(x, y, x.cross(y))


func _bow_avatar_wrist_at(index: int, wrist: Node3D, goal: Vector3, wrist_basis: Basis, aim: Basis) -> void:
    var arm := _avatar_arms[index]
    var joint := _elbows[index]
    var origin := arm.global_position
    var delta := goal - origin
    var upper_len := absf(joint.pivot.position.y)
    var fore_len := absf(wrist.position.y)
    var distance := clampf(delta.length(), 0.02, upper_len + fore_len - 0.002)
    var axis := delta.normalized() if delta.length_squared() > 0.0001 else -aim.z
    var outside := -1.0 if index == 0 else 1.0
    var bend_hint := aim * Vector3(0.72 * outside, -1.0, 0.1)
    var bend := (bend_hint - axis * bend_hint.dot(axis)).normalized()
    if bend.length_squared() < 0.01:
        bend = axis.cross(aim.z).normalized()
    var adjacent := (distance * distance + upper_len * upper_len - fore_len * fore_len) / (2.0 * distance)
    var height := sqrt(maxf(0.0, upper_len * upper_len - adjacent * adjacent))
    var elbow := origin + axis * adjacent + bend * height
    var destination := origin + axis * distance
    var upper_basis := _bow_limb_basis(elbow - origin, aim.z)
    var fore_basis := _bow_limb_basis(destination - elbow, aim.z)
    arm.basis = _avatar.global_basis.inverse() * upper_basis
    joint.set_bend(0.0, true)
    joint.pivot.basis = upper_basis.inverse() * fore_basis
    wrist.basis = fore_basis.inverse() * wrist_basis


func _pose_avatar_draw() -> void:
    _bow_avatar_pose = true
    var side := -1.0 if _bow_visual_left else 1.0
    var bow_index := 0 if _bow_visual_left else 1
    var draw_index := 1 - bow_index
    var bow := _left_world_item if _bow_source_left else _held_world
    var bow_wrist := _left_world_wrist if _bow_visual_left else _avatar_wrist
    var draw_wrist := _avatar_wrist if _bow_visual_left else _left_world_wrist
    var aim := head.global_basis.orthonormalized()
    var shoulder := _avatar_arms[bow_index].global_position

    var reach_shift := lerpf(-0.015, 0.105, _bow_hand_pull)
    var bow_wrist_target := shoulder + aim * Vector3(reach_shift * side, 0.015 - 0.018 * _bow_recoil, -0.4 - 0.022 * _bow_recoil)

    bow.position = Bow.third_person_pose(side, _bow_visual_pull).origin
    var draw_rest := draw_wrist.global_transform
    var carry := draw_rest * Bow.third_person_pose(-side)
    var idle_basis := bow.global_basis.orthonormalized()
    var ready_basis := aim * Basis.from_euler(Vector3(0.0, -PI * 0.5 - 0.77 * side, -0.08 * side))
    var pose := _bow_draw_pose
    _bow_avatar_wrist_at(bow_index, bow_wrist, bow_wrist.global_position.lerp(bow_wrist_target, pose), aim, aim)
    var prop_basis := idle_basis.slerp(ready_basis, pose)
    bow.basis = (bow_wrist.global_basis.inverse() * prop_basis).scaled(Vector3.ONE * 1.1)
    if _bow_handoff:
        bow.global_transform = carry.interpolate_with(bow.global_transform, smoothstep(0.0, 0.7, pose))

    var string_point := bow.global_transform * Bow.string_grip_point(_bow_hand_pull)
    var fingers_basis := _bow_limb_basis(-prop_basis.x, aim.z)
    var fingers_target := string_point - fingers_basis * BOW_DRAW_CONTACT_WORLD

    fingers_target += aim * Vector3(-0.045 * side, -0.028, 0.042) * _bow_release_peel
    fingers_target += aim * Vector3(0.0, -0.025, 0.016) * sin(PI * pose)
    var hand_reach := smoothstep(0.68, 1.0, pose) if _bow_handoff else pose
    var draw_basis := draw_rest.basis.orthonormalized().slerp(fingers_basis, hand_reach)
    var draw_start := draw_rest.origin
    if _bow_handoff:

        draw_start = bow.global_position - draw_rest.basis * Bow.third_person_pose(-side).origin
    _bow_avatar_wrist_at(draw_index, draw_wrist, draw_start.lerp(fingers_target, hand_reach), draw_basis, aim)


func _reset_view_draw() -> void:
    var left := _bow_view_draw_side == 0
    var sleeve := _left_view_sleeve if left else _right_view_sleeve
    var item := _left_view_item if left else _held_first_person
    var id := _left_id if left else _held_item_id
    _restore_bow_view_sleeve(sleeve, id)
    if not _bow_aiming:
        item.show()
    _bow_view_draw_side = -1
    _refresh_left_visibility()


func _restore_bow_view_sleeve(sleeve: MeshInstance3D, id: int) -> void:
    var extension := 0.37 if id == Ids.BOW else 0.0
    sleeve.transform = Transform3D(
        Basis.IDENTITY.scaled(Vector3(0.144, 0.144, 0.3 + extension)),
        Vector3(0.0, 0.0, extension * 0.5))


func _pose_view_draw(view_scale: float, pose: float, source_left: bool, relaxed: float) -> void:
    if pose <= 0.0 or _interface_hidden or spectator:
        return
    var left := source_left
    _bow_view_draw_side = 0 if left else 1
    var arm := _left_arm if left else _first_person_arm
    var sleeve := _left_view_sleeve if left else _right_view_sleeve
    var wrist := _left_wrist if left else _wrist
    var bow := _left_view_item if source_left else _held_first_person
    var side := -1.0 if left else 1.0
    var hand_pull := _bow_hand_pull
    if _bow_view_release:
        hand_pull *= 1.0 - _bow_view_return()
    var string_point := camera.to_local(bow.global_transform * Bow.string_grip_point(hand_pull, true))
    var fingers := camera.global_basis.inverse() * -bow.global_basis.x.normalized()
    var fingers_basis := Basis.looking_at(fingers, Vector3.UP)
    var magnification := lerpf(1.0, 0.84 * minf(view_scale, 1.0), pose)
    var fingers_target := string_point - fingers_basis * BOW_DRAW_CONTACT_VIEW * magnification
    var clear_cord := Vector3(0.053 * side * view_scale, -0.025 * view_scale, 0.041)
    if _bow_view_release:
        clear_cord = Vector3(0.058 * side * view_scale, -0.132 * view_scale, 0.038)
    fingers_target += clear_cord * _bow_release_peel
    fingers_target += Vector3(0.0, -0.028 * view_scale, 0.015) * sin(PI * pose)
    fingers_target += Vector3(0.026 * side, -0.052, -0.045) * relaxed
    var canvas := camera.get_viewport().get_visible_rect()
    var corner := canvas.position + canvas.size * Vector2(0.5 + 0.53 * side, 1.04)
    var arm_anchor := camera.to_local(camera.project_position(corner, 0.72))
    var natural_wrist := arm.transform * wrist.position
    var natural_basis := (arm.basis * wrist.basis).orthonormalized()
    var hand_reach := pose
    if _bow_handoff:

        natural_wrist = camera.to_local(bow.global_position) - natural_basis * Bow.first_person_pose(side).origin * magnification
        hand_reach = smoothstep(0.68, 1.0, pose)
    var wrist_center := natural_wrist.lerp(fingers_target, hand_reach)
    var planned_sleeve := Basis.looking_at(wrist_center - arm_anchor, Vector3.UP)
    var sleeve_basis := arm.basis.orthonormalized().slerp(planned_sleeve, pose)
    var wrist_basis := natural_basis.slerp(fingers_basis, hand_reach)
    var scaled_sleeve := sleeve_basis.scaled(Vector3.ONE * magnification)
    arm.transform = Transform3D(scaled_sleeve, wrist_center - scaled_sleeve * wrist.position)
    wrist.basis = sleeve_basis.inverse() * wrist_basis

    var length := maxf(lerpf(0.92, 0.68, pose), wrist_center.distance_to(arm_anchor) / magnification + 0.04)


    sleeve.transform = Transform3D(
        Basis.IDENTITY.scaled(Vector3(0.144, 0.144, length)),
        Vector3(0.0, 0.0, length * 0.5 - 0.19))
    arm.visible = true


func _pose_body(delta: float, stride: float, lift: float, dip: float, riding: bool) -> void:
    var crouch := sneaking and not riding and not seated and _swim_weight==0.0
    var target := -.26 if crouch else (-.14 * _stride_weight if sprinting else 0.0)
    if riding or seated:
        _lean = 0.0
        _lower = 0.0
    else:
        _lean = move_toward(_lean,target,delta*2.5)
        _lower = move_toward(_lower,.23 if crouch else 0.0,delta*2.4)
    var breath := sin(_idle_phase)*.009*(1.0-_stride_weight)*(1.0-_swim_weight)
    var spread := 0.0
    var yaw := 0.0
    var offset := lift*.042 - _lower - dip
    var pitch := head.rotation.x
    if riding:
        var boat: bool = mount.kind == mount.Kind.BOAT
        offset = mount.global_position.y + mount.visual_seat_height() - global_position.y - .745
        yaw = wrapf(mount.global_rotation.y-global_rotation.y,-PI,PI)
        var cart := mount.has_method("shove")
        spread = 0.0 if boat or cart else .62
        if boat:
            for i in 2:
                if (_left_id if i==0 else _held_item_id)==Ids.AIR and _swing<=0.0:
                    _avatar_arms[i].rotation.x += mount._oars[i].rotation.y * (.48 if i==0 else -.48)
        for leg in _avatar_legs:
            leg.rotation.x = 1.36 if boat or cart else .32
    elif seated:
        offset = -.72
        for leg in _avatar_legs:
            leg.rotation.x = 1.46
    # Inclinação ao redor do quadril, independente da câmera e da colisão.
    var incline := lerpf(_lean,-PI*.5,_swim_weight)
    _avatar.position = Vector3(0,offset+.75*(1.0-cos(incline)),-.75*sin(incline))
    _avatar.rotation = Vector3(incline,yaw,-.037*stride)
    if _swim_weight>0.0:
        # Rotação no eixo comprido do corpo, com o quadril como pivô.
        var roll := .28*sin(_swim_phase-.45)*_swim_weight
        _avatar.rotate_object_local(Vector3.UP,roll)
        _avatar.position.y += (.31+.023*sin(2.0*_swim_phase))*_swim_weight
    var bend := _lower + dip if not seated and not riding else 0.0
    for i in 2:
        var side := -1.0 if i==0 else 1.0
        var leg := _avatar_legs[i]
        leg.rotation.z = side*spread
        leg.rotation.x -= _lean*(1.0-_swim_weight)
        leg.scale.y = 1.0 - bend/.75
        _avatar_arms[i].position.y = 1.34 + breath
        var guard_width := .105 if _armor[1][0].visible else .058
        var visible_bow := (_left_id if i==0 else _held_item_id)==Ids.BOW and _swim_weight<=0.
        if visible_bow and not seated and not riding:
            guard_width = lerpf(.575,.45,_bow_draw_pose)
        _avatar_arms[i].rotation.z = side * (guard_width + absf(stride)*.07 + breath*.9)
    _avatar_head.position.y = (EYE_STAND if riding else head.position.y-offset) + breath*.5
    _avatar_head.rotation = Vector3(clampf(pitch-incline,-.91,1.08),clampf(-yaw,-1.15,1.15),.037*stride)
    if _swim_weight>0.0:
        _avatar_head.position.y -= .036*_swim_weight
        _avatar_head.rotation.y = -.19*sin(_swim_phase-.45)*_swim_weight


var _camera_revision := -1
var _camera_origin := Vector3.ZERO
var _camera_direction := Vector3.ZERO


# Projeção da corda no enquadramento, soltura e retorno da flecha.
func _bow_vertical_roll(aim: Transform3D) -> float:
    var optical := camera.global_transform.affine_inverse() * aim
    var tip := Bow.limb_tip_center(_bow_visual_pull)
    var top := optical.basis * tip
    var low := optical.basis * Vector3(tip.x, -tip.y, tip.z)
    var top_depth := -optical.origin.z - top.z
    var low_depth := -optical.origin.z - low.z
    if minf(top_depth, low_depth) <= camera.near:
        return 0.0
    var ax := top.x / top_depth - low.x / low_depth
    var ay := top.y / top_depth - low.y / low_depth
    var center_offset := optical.origin.x * (1.0 / top_depth - 1.0 / low_depth)
    var span := Vector2(ax, ay).length()
    if span < 0.0001:
        return 0.0
    return clampf(atan2(ax, ay) + asin(clampf(center_offset / span, -1.0, 1.0)), -0.5, 0.5)


func _bow_sketch_projection(aim: Transform3D, side: float, relaxed: float = 0.0) -> Basis:
    var frame := camera.global_basis.orthonormalized()
    var grip := camera.to_local(aim.origin)
    var depth := -grip.z
    if depth <= camera.near:
        return aim.basis
    var area := camera.get_viewport().get_visible_rect()
    var narrow := 1.0 - smoothstep(50.0, 75.0, camera.fov)
    var wide := smoothstep(75.0, 110.0, camera.fov)
    var pull := _bow_visual_pull
    var outer := 0.151 - 0.026 * narrow - 0.028 * wide
    var nock_x := lerpf(lerpf(0.097, outer, pull), 0.104, relaxed)
    var nock_y := lerpf(lerpf(0.739, 0.824, pull), 0.675, relaxed)
    var nock_px := area.position + area.size * Vector2(0.5 + side * nock_x, nock_y)
    var nock := camera.to_local(camera.project_position(nock_px, clampf(depth * lerpf(0.83, 0.6, pull), 0.5, depth - 0.025)))
    var point := Bow.string_grip_point(pull, true)
    var tip := Bow.limb_tip_center(pull, true)
    var along := (nock - grip) / point.x
    var chord := grip + along * tip.x
    var top_px := area.position + area.size * Vector2(0.5 + side * (0.315 - 0.039 * narrow - 0.056 * wide - 0.031 * relaxed),
        0.163 + 0.034 * narrow + 0.096 * wide + 0.069 * relaxed)
    var lower_px := area.position + area.size * Vector2(0.5, 0.834 - 0.022 * narrow - 0.011 * wide)
    var top_ray := frame.inverse() * camera.project_ray_normal(top_px)
    var low_ray := frame.inverse() * camera.project_ray_normal(lower_px)
    var slope := low_ray.y / -low_ray.z
    var divisor := top_ray.y + slope * top_ray.z
    if absf(divisor) < 0.001:
        return aim.basis
    var tip_dist := 2.0 * (chord.y + slope * chord.z) / divisor
    if tip_dist <= camera.near:
        return aim.basis
    var rise := (top_ray * tip_dist - chord) / tip.y
    var thickness := along.cross(rise).normalized() * aim.basis.z.length()
    return frame * Basis(along, rise, thickness)


func _present_bow_view_arrow(bow: MeshInstance3D) -> void:
    if _bow_view_arrow == null or _interface_hidden or spectator or frozen or _bow_draw_amount < 0.27:
        return
    var nock := camera.to_local(bow.to_global(Bow.string_grip_point(_bow_hand_pull, true)))
    var grip := camera.to_local(bow.global_position)


    var tail_plane := Vector2(nock.x, nock.y)
    var grip_plane := Vector2(grip.x, grip.y)
    var toward_tip := clampf(1.0 - grip_plane.dot(tail_plane) / maxf(0.001, tail_plane.length_squared()), 0.5, 0.94)
    var tip_depth := clampf(-nock.z + (nock.z - grip.z) / toward_tip, -grip.z + 0.075, -grip.z + 0.8)
    var tip := camera.to_local(camera.project_position(camera.get_viewport().get_visible_rect().get_center(), tip_depth))
    var shaft := tip - nock
    if shaft.length_squared() < 0.001:
        return
    _bow_view_arrow.transform = Transform3D(
        Basis.looking_at(shaft, Vector3.UP).scaled_local(Vector3(1.0, 1.0, shaft.length())), nock)
    _bow_view_nocked = true
    _bow_view_arrow.show()


func _bow_view_return() -> float:
    return smoothstep(BOW_VIEW_FOLLOW_SECONDS, BOW_VIEW_REST_SECONDS, _bow_view_release_time)


func _released_bow_transform(carry: Transform3D, progress: float, ready_stance: bool = false) -> Transform3D:
    var start := _bow_view_release_pose
    var rest := camera.global_transform.affine_inverse() * carry
    if progress <= 0.0:
        return camera.global_transform * start
    if ready_stance:


        var stable := Basis(start.basis.x.lerp(rest.basis.x, progress),
            start.basis.y.lerp(rest.basis.y, progress), start.basis.z.lerp(rest.basis.z, progress))
        return camera.global_transform * Transform3D(stable, start.origin.lerp(rest.origin, progress))
    var mix_pose := start.interpolate_with(rest, progress)
    mix_pose.origin.y += 0.032 * sin(PI * progress)


    var plain := start.interpolate_with(start, 0.5).basis
    var blend := mix_pose.basis
    var residual := 1.0 - progress
    mix_pose.basis = Basis(
        blend.x + (start.basis.x - plain.x) * residual,
        blend.y + (start.basis.y - plain.y) * residual,
        blend.z + (start.basis.z - plain.z) * residual)
    return camera.global_transform * mix_pose


func _present_bow_arrow_departure() -> void:
    if not _bow_view_release or _bow_view_release_time >= BOW_VIEW_FLIGHT_SECONDS:
        return
    var progress := _bow_view_release_time / BOW_VIEW_FLIGHT_SECONDS
    var arrow := _bow_view_release_arrow


    var distance := 2.7 * (0.3 * progress + 0.7 * progress * progress)
    arrow.origin += Vector3.FORWARD * distance
    arrow.origin.x *= 1.0 - smoothstep(0.0, 1.0, progress)
    arrow.origin.y *= 1.0 - smoothstep(0.0, 1.0, progress)
    arrow.basis = arrow.basis.scaled_local(Vector3.ONE * (1.0 - 0.88 * smoothstep(0.48, 1.0, progress)))
    _bow_view_arrow.transform = arrow
    _bow_view_arrow_flying = true
    _bow_view_arrow.show()


func _build_bow_view_arrow() -> void:
    _bow_view_arrow = Node3D.new()
    _bow_view_arrow.name = "NockedArrowView"
    camera.add_child(_bow_view_arrow)
    _bow_view_arrow.hide()
    var surface := _view_material(12)
    var parts: Array[Array] = [
        [Vector3(0.023, 0.023, 0.91), Vector3(0.0, 0.0, -0.456), Atlas.SANDSTONE_TOP],
        [Vector3(0.035, 0.025, 0.062), Vector3(0.0, 0.0, -0.94), Atlas.STONE],
        [Vector3(0.02, 0.018, 0.035), Vector3(0.0, 0.0, -0.982), Atlas.STONE],
        [Vector3(0.041, 0.01, 0.105), Vector3(0.0, 0.0, -0.099), Atlas.WOOL],
        [Vector3(0.01, 0.031, 0.087), Vector3(0.0, 0.011, -0.106), Atlas.WOOL],
    ]
    for part in parts:
        var mesh := _item_mount(_bow_view_arrow, part[1], Vector3.ZERO)
        mesh.scale = part[0]
        mesh.mesh = Geo.cube_mesh(part[2], part[2], part[2], 1.0, 0.0)
        mesh.material_override = surface


func _update_camera() -> void:
    _bow_view_nocked = false
    _bow_view_arrow_flying = false
    if _bow_view_arrow != null:
        _bow_view_arrow.hide()
    if _bow_view_draw_side != -1:
        _reset_view_draw()
    if _bow_view_support_side != -1:
        var left_support := _bow_view_support_side == 0
        _restore_bow_view_sleeve(_left_view_sleeve if left_support else _right_view_sleeve,
            _left_id if left_support else _held_item_id)
        _bow_view_support_side = -1
    if not _bow_handoff:
        if _held_item_id == Ids.BOW:
            _held_first_person.transform = Bow.first_person_pose(1.0)
        if _left_id == Ids.BOW:
            _left_view_item.transform = Bow.first_person_pose(-1.0)
    if _command_camera_following:
        if not _follow_command_target():
            stop_command_spectating()
        return
    if camera_view == 0:
        _camera_revision = -1
        camera.position = Vector3.ZERO
        camera.rotation = Vector3(0, 0, _view_roll)
        var view_scale: float = tan(deg_to_rad(camera.fov * 0.5)) / tan(deg_to_rad(37.5))
        _first_person_arm.position = Vector3((0.48 + _arm_bob.x) * view_scale, (-0.45 + _arm_bob.y) * view_scale, -0.68 - _swim_depth)
        _left_arm.position = Vector3((-0.48 + _left_arm_bob.x) * view_scale, (-0.45 + _left_arm_bob.y) * view_scale, -0.68 + _swim_depth)
        if _swing_left:
            _left_arm.position.z += _pick_depth
        else:
            _first_person_arm.position.z += _pick_depth


        var bow_offset := Vector3(0.022 * view_scale, 0.145 * view_scale, -0.13)
        if _held_item_id == Ids.BOW or (_bow_handoff and _bow_source_left):
            _first_person_arm.position += bow_offset
        if _left_id == Ids.BOW or (_bow_handoff and not _bow_source_left):
            _left_arm.position += Vector3(-bow_offset.x, bow_offset.y, bow_offset.z)


        var right_scale := Vector3.ONE
        var left_scale := Vector3.ONE
        if camera.fov < 55.0 and (_held_item_id == Ids.SHIELD or _left_id == Ids.SHIELD):
            var reduction := 0.15 * (1.0 - smoothstep(50.0, 55.0, camera.fov))
            var lifted := smoothstep(0.0, 0.65, _guard_raise)
            if _held_item_id == Ids.SHIELD:
                right_scale *= 1.0 - reduction * (1.0 if _guard_visual_left else 1.0 - lifted)
            if _left_id == Ids.SHIELD:
                left_scale *= 1.0 - reduction * (1.0 - lifted if _guard_visual_left else 1.0)
        if _first_person_arm.scale != right_scale:
            _first_person_arm.scale = right_scale
        if _left_arm.scale != left_scale:
            _left_arm.scale = left_scale


        var active_bow := (_left_id if active_left else _held_item_id) == Ids.BOW
        var other_id := _held_item_id if active_left else _left_id
        var ready_stance := active_bow and other_id == Ids.AIR and guard_slot < 0 and input_enabled and not frozen and not seated and mount == null and not in_water and not _interface_hidden and not spectator and _swim_weight <= 0.0


        var source_left := active_left if ready_stance else _bow_source_left
        var view_pose := 1.0 if ready_stance else _bow_draw_pose
        var relaxed := 1.0 - smoothstep(0.0, 0.8, _bow_visual_pull) if ready_stance else 0.0
        var paired_view := _bow_handoff or ready_stance
        var rest_bow: MeshInstance3D = null
        var rest_transform := Transform3D.IDENTITY
        if view_pose > 0.0 or _bow_recoil > 0.0:
            var holding_left := not source_left if paired_view else _bow_visual_left
            var aiming_arm := _left_arm if holding_left else _first_person_arm
            if ready_stance:
                aiming_arm.show()
            var scale_side := -1.0 if holding_left else 1.0
            aiming_arm.position += Vector3(0.216 * scale_side * view_scale,
                0.075 * view_scale, -0.23) * view_pose
            aiming_arm.position.y -= 0.022 * _bow_recoil * view_scale
            aiming_arm.position.z -= 0.045 * _bow_recoil


            var steady := smoothstep(0.75, 1.0, view_pose)
            var late_sway: float = sin(_stride) * _stride_weight * Settings.view_motion * 0.01
            var aim_bob_y := (_left_arm_bob if holding_left else _arm_bob).y
            aiming_arm.position.x -= 0.047 * scale_side * late_sway * steady * 0.78 * view_scale
            aiming_arm.position.y += (-0.065 + maxf(0.0, 0.085 * _bow_visual_pull - aim_bob_y)) * steady * view_scale
            aiming_arm.basis = Basis(Vector3.BACK, scale_side * (0.16 * view_pose - 0.09 * late_sway * steady * 0.78)) * aiming_arm.basis
            aiming_arm.scale *= lerpf(1.0, 0.84 * minf(view_scale, 1.0), view_pose)
        if paired_view:
            var source_wrist := _left_wrist if source_left else _wrist
            var target_wrist := _wrist if source_left else _left_wrist
            var held_bow := _left_view_item if source_left else _held_first_person
            var target_sleeve := _right_view_sleeve if source_left else _left_view_sleeve
            var side_sign := -1.0 if source_left else 1.0
            var carry := source_wrist.global_transform * Bow.first_person_pose(side_sign)
            var aim := target_wrist.global_transform * Bow.first_person_pose(-side_sign, _bow_visual_pull)

            var composition := smoothstep(0.3, 0.92, view_pose)
            var depth := -camera.to_local(aim.origin).z
            if depth > camera.near:
                var visible_area := camera.get_viewport().get_visible_rect()
                var settle_lift := 0.032 * sin(PI * composition) if _bow_draw_amount <= 0.0 else 0.0
                var grip := visible_area.position + visible_area.size * Vector2(
                    0.5 + (0.02 + 0.032 * relaxed) * side_sign, 0.554 + 0.096 * relaxed - settle_lift)
                var shift := (camera.to_local(camera.project_position(grip, depth)) -
                    camera.to_local(aim.origin)) * composition
                var holding_arm := _first_person_arm if source_left else _left_arm
                holding_arm.position += shift
                aim.origin += camera.global_basis * shift


            var aimed_size := lerpf(1.86, 2.04, smoothstep(50.0, 75.0, camera.fov))
            var late_aim := smoothstep(0.7, 1.0, view_pose)
            var size := lerpf(1.0, aimed_size, late_aim)

            var limb_height := lerpf(1.0, 1.15, late_aim)
            aim.basis = aim.basis * Basis.from_scale(Vector3(size, size * limb_height, size))
            var aim_frame := camera.global_basis.orthonormalized()


            var perspective := Basis(Vector3.RIGHT, 0.25 * late_aim)
            aim.basis = aim_frame * perspective * aim_frame.inverse() * aim.basis
            var tilt := Basis(Vector3.BACK, _bow_vertical_roll(aim) * late_aim)
            aim.basis = aim_frame * tilt * aim_frame.inverse() * aim.basis
            var display := carry.interpolate_with(aim, smoothstep(0.0, 0.7, view_pose))
            if late_aim > 0.0:
                var sketch := _bow_sketch_projection(aim, side_sign, relaxed)
                display.basis = Basis(display.basis.x.lerp(sketch.x, late_aim),
                    display.basis.y.lerp(sketch.y, late_aim), display.basis.z.lerp(sketch.z, late_aim))
            if _bow_view_release and _bow_draw_amount <= 0.0:
                var recovery := _bow_view_return()
                display = _released_bow_transform(display if ready_stance else carry, recovery, ready_stance)
                var slack := 1.0 - clampf(_bow_visual_pull / maxf(0.02, _bow_release_amount), 0.0, 1.0)
                display.basis.y *= 1.0 - 0.036 * slack * (1.0 - recovery)
                var bracing_arm := _first_person_arm if source_left else _left_arm
                bracing_arm.position += camera.global_basis.inverse() * (display.origin - aim.origin) * (1.0 - recovery)
            held_bow.global_transform = display
            if not _bow_handoff:
                rest_bow = held_bow
                rest_transform = display
            if _bow_draw_amount > 0.0:
                _bow_view_last_pose = camera.global_transform.affine_inverse() * display
                _present_bow_view_arrow(held_bow)


            target_sleeve.transform = Transform3D(
                Basis.IDENTITY.scaled(Vector3(0.144, 0.144, 0.88)), Vector3(0, 0, 0.29))
            var visible_area := camera.get_viewport().get_visible_rect()
            var lower_corner := visible_area.position + visible_area.size * Vector2(
                0.5 - 0.38 * side_sign, 1.03)
            var shoulder := camera.to_local(camera.project_position(lower_corner, 0.84))
            var end := camera.to_local(target_wrist.global_position)
            var pointing := (end - shoulder).normalized()
            end -= pointing * 0.035
            var width := 0.092 * minf(view_scale, 1.0)
            var sleeve_basis := Basis.looking_at(pointing, Vector3.UP) * Basis.from_scale(
                Vector3(width, width, shoulder.distance_to(end)))
            var crossed_sleeve := camera.global_transform * Transform3D(sleeve_basis, shoulder.lerp(end, 0.5))
            target_sleeve.global_transform = target_sleeve.global_transform.interpolate_with(crossed_sleeve, composition)
            _bow_view_support_side = 1 if source_left else 0
        _pose_view_draw(view_scale, view_pose, source_left, relaxed)
        if rest_bow != null:


            rest_bow.global_transform = rest_transform
        if _bow_view_arrow != null and not _interface_hidden and input_enabled and not frozen and not spectator:
            _present_bow_arrow_departure()
        return
    var side: float = 1.0 if camera_view == 1 else -1.0
    var distance: float = 4.0
    var direction: Vector3 = head.global_transform.basis.z * side
    var eye := eye_position()
    if eye == _camera_origin and direction == _camera_direction and _camera_revision == world.terrain_revision:
        return
    _camera_origin = eye
    _camera_direction = direction
    _camera_revision = world.terrain_revision
    var hit: Dictionary = world.raycast(eye, direction, distance)
    if not hit.is_empty():
        distance = clampf(float(hit["dist"]) - 0.18, 0.08, distance)
    camera.position.z = side * distance
    camera.rotation = Vector3(0, 0.0 if camera_view == 1 else PI, 0)


const Tailor = preload("res://scripts/player/tailor.gd")
var _collar: MeshInstance3D
var _beard: MeshInstance3D
var _bracers: Array[MeshInstance3D] = []
var _shoes: Array[MeshInstance3D] = []
const Appearance = preload("res://scripts/player/appearance.gd")
var skin_texture: ImageTexture
var skin_revision := 0
var _skin_material: Material
var _skin_views: Array[ShaderMaterial] = []
var _hair_parts: Array[MeshInstance3D] = []
var _palms: Array[MeshInstance3D] = []
var _cut := 0


func _trim(parent: Node3D, mesh: Mesh, at := Vector3.ZERO, surface: Material = null) -> MeshInstance3D:
    var node := _item_mount(parent,at,Vector3.ZERO)
    node.mesh = mesh
    node.material_override = _skin_material if surface == null else surface
    return node


func _build_avatar(material: Material) -> void:
    _skin_material = material
    _avatar = Node3D.new()
    add_child(_avatar)
    _avatar.hide()
    _box(_avatar, Vector3(0.49, 0.61, 0.28), Vector3(0, 1.06, 0), Atlas.PLAYER_JACKET, Atlas.PLAYER_JACKET_FRONT)
    _collar = _trim(_avatar,Tailor.mesh("coat"))
    _armor_box(1, _avatar, Vector3(0.53,0.49,0.32), Vector3(0,1.08,0))
    for side in [-1.0, 1.0]:
        var leg := Node3D.new()
        leg.position = Vector3(side * 0.15, 0.75, 0)
        _avatar.add_child(leg)
        _avatar_legs.append(leg)
        _armor_box(2, leg, Vector3(0.274,0.46,0.32), Vector3(0,-0.24,0))
        _box(leg, Vector3(0.26, 0.58, 0.31), Vector3(0, -0.29, 0), Atlas.PLAYER_DENIM)
        var knee := SwimJoint.new(leg.get_child(-1),.58,.65)
        _knees.append(knee)
        _armor_box(3,knee.pivot,Vector3(.285,.21,.38),Vector3(0,-.65-knee.pivot.position.y,-.04))
        _box(knee.pivot,Vector3(.27,.18,.36),Vector3(0,-.66-knee.pivot.position.y,-.04),Atlas.PLAYER_BOOT)
        var arm := Node3D.new()
        _shoes.append(_trim(knee.pivot,Tailor.mesh("boot",int(side)),Vector3(0,-.651-knee.pivot.position.y,-.032)))
        arm.position = Vector3(side * 0.355, 1.34, 0)
        _avatar.add_child(arm)
        _box(arm, Vector3(0.18, 0.42, 0.20), Vector3(0, -0.21, 0), Atlas.PLAYER_JACKET)
        var elbow := SwimJoint.new(arm.get_child(-1),.42,.62)
        _elbows.append(elbow)
        _trim(elbow.pivot,Tailor.mesh("cuff"),Vector3(0,-.088,0))
        var wrist := Node3D.new()
        wrist.position.y = -.49-elbow.pivot.position.y
        elbow.pivot.add_child(wrist)
        _box(wrist, Vector3(0.17, 0.19, 0.19), Vector3.ZERO, Atlas.PLAYER_SKIN)
        _palms.back().set_meta("side",int(side))
        _armor_box(1, arm, Vector3(0.215, 0.155, 0.242), Vector3(side * 0.018, -0.076, 0))
        if side > 0.0:
            _avatar_wrist = wrist
        else:
            _left_world_wrist = wrist
        _avatar_arms.append(arm)
    _avatar_head = Node3D.new()
    _avatar.add_child(_avatar_head)
    _box(_avatar_head, Vector3(0.47, 0.46, 0.46), Vector3.ZERO, Atlas.PLAYER_SKIN, Atlas.PLAYER_FACE)
    _face_box = _avatar_head.get_child(0)
    _blink_meshes = [Appearance.mesh(Atlas.PLAYER_SKIN,Atlas.PLAYER_FACE),
        Appearance.mesh(Atlas.PLAYER_SKIN,Atlas.PLAYER_FACE+16),
        Appearance.mesh(Atlas.PLAYER_SKIN,Atlas.PLAYER_FACE+17)]
    _trim(_avatar_head,Tailor.mesh("face"))
    _beard = _trim(_avatar_head,null)
    _armor_box(0,_avatar_head,Vector3(.51,.17,.50),Vector3(0,.18,0))
    for name_id in ["hair","fringe","back","bun","braid"]:
        _hair_parts.append(_trim(_avatar_head,Tailor.mesh(name_id)))


func _build_player_model() -> void:
    _build_avatar(world.mat_skin)
    _view_shader = Shader.new()
    _view_shader.code = HELD_ITEM_SHADER
    _first_person_arm = Node3D.new()
    camera.add_child(_first_person_arm)
    _box(_first_person_arm, Vector3(0.144, 0.144, 0.30), Vector3.ZERO, Atlas.PLAYER_JACKET, -1, 10)
    _right_view_sleeve = _first_person_arm.get_child(-1) as MeshInstance3D
    _bracers.append(_trim(_first_person_arm,Tailor.mesh("brace"),Vector3.ZERO,_skin_views.back()))
    _wrist = Node3D.new()
    _wrist.position = Vector3(0, 0, -0.23)
    _first_person_arm.add_child(_wrist)
    _box(_wrist, Vector3(0.125, 0.128, 0.158), Vector3(0, 0, -0.022), Atlas.PLAYER_SKIN, -1, 13)
    _palms.back().set_meta("side",1)

    _held_world = _item_mount(_avatar_wrist, Vector3.ZERO, Vector3.ZERO)
    _held_first_person = _item_mount(_wrist, Vector3.ZERO, Vector3.ZERO)
    _held_first_person.material_override = _view_material(12)
    _left_arm = Node3D.new()
    camera.add_child(_left_arm)
    _left_arm.hide()
    _box(_left_arm, Vector3(0.144,0.144,0.30), Vector3.ZERO, Atlas.PLAYER_JACKET, -1, 10)
    _left_view_sleeve = _left_arm.get_child(-1) as MeshInstance3D
    _bracers.append(_trim(_left_arm,Tailor.mesh("brace"),Vector3.ZERO,_skin_views.back()))
    _left_wrist = Node3D.new()
    _left_wrist.position.z = -0.23
    _left_arm.add_child(_left_wrist)
    _box(_left_wrist, Vector3(0.125,0.128,0.158), Vector3(0,0,-0.022), Atlas.PLAYER_SKIN, -1, 13)
    _palms.back().set_meta("side",-1)
    _left_world_item = _item_mount(_left_world_wrist, Vector3(0,0.02,-0.07), Vector3(-0.38,-0.40,0.11))
    _left_world_item.material_override = world.mat_opaque
    _left_view_item = _item_mount(_left_wrist, Vector3(-0.018,0.012,-0.02), Vector3(0.12,-0.58,0.22))
    _left_view_item.material_override = _view_material(12)
    _build_bow_view_arrow()
    apply_skin(Appearance.read_profile())


func apply_skin(profile: Dictionary, image: Image = null) -> void:
    if image == null:
        image = Appearance.compose(profile)
    # O editor pode reutilizar a imagem exportada. Decoração e piscadas ficam na cópia.
    image = image.duplicate()
    Tailor.dye(image,profile)
    _beard.mesh = Tailor.mesh("beard",1,profile.beard) if profile.beard>0 else null
    _blink_enabled = _skin_material is ShaderMaterial and Appearance.prepare_blink(image,profile)
    _blink_frame = 0
    _blink_in = 2.8
    _face_box.mesh = _blink_meshes[0]
    if not image.has_mipmaps():
        image.generate_mipmaps()
    if skin_texture == null:
        skin_texture = ImageTexture.create_from_image(image)
    else:
        skin_texture.update(image)
    if _skin_material is ShaderMaterial:
        _skin_material.set_shader_parameter("atlas",skin_texture)
    else:
        _skin_material.albedo_texture = skin_texture
    for view in _skin_views:
        view.set_shader_parameter("atlas",skin_texture)
    for palm in _palms:
        palm.mesh = Tailor.mesh("hand",int(palm.get_meta("side")),int(profile.gloves))
        palm.scale = Vector3(1.04,1.03,1.) if palm.get_parent() in [_wrist,_left_wrist] else Vector3(1.20,1.45,1.13)
    _cut = profile.cut
    _refresh_hair()
    skin_revision += 1


func _refresh_hair() -> void:
    if _hair_parts.is_empty():
        return
    var bare: bool = not _armor[0][0].visible
    _hair_parts[0].visible = bare and _cut>0
    _hair_parts[1].visible = bare and _cut in [2,3,5]
    _hair_parts[2].visible = bare and _cut in [3,4,5]
    _hair_parts[3].visible = bare and _cut==4
    _hair_parts[4].visible = bare and _cut==5
    _hair_parts[2].scale.y = 1. if _cut==3 else .57
    _hair_parts[2].position.y = -.15 if _cut==3 else -.055


func _view_material(priority: int) -> ShaderMaterial:
    var overlay := ShaderMaterial.new()
    overlay.shader = _view_shader
    overlay.render_priority = priority
    overlay.set_shader_parameter("atlas", Atlas.get_texture())
    _view_materials.append(overlay)
    return overlay


func _item_mount(parent: Node3D, offset: Vector3, angles: Vector3) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    instance.position = offset
    instance.rotation = angles
    parent.add_child(instance)
    return instance


func _box(parent: Node3D, dimensions: Vector3, offset: Vector3, tile: int, front: int = -1, priority: int = 0) -> void:
    var instance := MeshInstance3D.new()
    instance.mesh = Appearance.mesh(tile,front)
    instance.material_override = _skin_material
    if priority>0:
        var overlay := _view_material(priority)
        _skin_views.append(overlay)
        instance.material_override = overlay
    if tile == Atlas.PLAYER_HAIR:
        _hair_parts.append(instance)
    if tile == Atlas.PLAYER_SKIN and front<0:
        _palms.append(instance)
    instance.position = offset
    instance.scale = dimensions
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(instance)


func _unhandled_input(event: InputEvent) -> void:
    if not input_enabled or frozen or _command_camera_following:
        return
    var mm := event as InputEventMouseMotion
    if mm != null:
        if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
            if Settings.animate_hands:
                _turn_sway -= mm.relative * 0.010
                _turn_sway = _turn_sway.clamp(Vector2(-0.32, -0.32), Vector2(0.32, 0.32))
            var sens: float = Settings.mouse_sens * 0.0175
            rotate_y(-mm.relative.x * sens)
            if seated:
                rotation.y = PI+clampf(wrapf(rotation.y-PI,-PI,PI),-1.1,1.1)
            var dy: float = mm.relative.y * sens
            if Settings.invert_y:
                dy = -dy
            head.rotation.x = clampf(head.rotation.x - dy, -1.55, 1.55)
        return
    if creative and not command_spectator_view and not is_instance_valid(mount) and event.is_action_pressed("jump"):
        var now: int = Time.get_ticks_msec()
        if now - _last_jump_press < 300:
            flying = not flying
            velocity.y = 0.0
        _last_jump_press = now


func take_damage(amount: float, source_pos: Vector3 = Vector3.ZERO, knock: float = 0.0) -> void:
    if stats == null or spectator:
        return
    if guard_slot>=0 and knock>0 and amount>0 and input_enabled and not frozen and not seated and not spectator and not is_instance_valid(mount):
        var shield = inventory.get_stack(guard_slot)
        var incoming: Vector3 = source_pos-body.pos
        incoming.y = 0
        if shield!=null and shield.id==Ids.SHIELD and incoming.normalized().dot(-global_basis.z)>=.5:
            _guard_hit = 1.0
            Sfx.play_block("place","wood",-2.0)
            if not creative:
                shield.durability -= maxi(1,ceili(amount*.5))
                if shield.durability<=0:
                    inventory.slots[guard_slot] = null
                    guard_slot = -1
                    Sfx.play("hurt",-8.0,1.7)
                inventory.changed.emit()
            return
    var reduction: float = inventory.armor_reduction() if inventory != null else 0.0
    if stats.damage(amount * (1.0 - reduction)):
        stand_up()
        if inventory != null:
            inventory.wear_armor(amount)
        if knock > 0.0:
            var away: Vector3 = body.pos - source_pos
            away.y = 0.0
            if away.length() > 0.01:
                away = away.normalized()
                velocity.x += away.x * knock
                velocity.z += away.z * knock
                velocity.y = maxf(velocity.y, 4.5)
        hurt.emit()


func _update_water() -> void:
    var was: bool = in_water
    in_water = world.water_contains(body.pos + Vector3.UP * 0.08)
    head_in_water = world.water_contains(body.pos + Vector3.UP * head.position.y)
    if in_water and not was:
        water_entered.emit(body.pos)
        if velocity.y < -2.0:
            splash.emit()


func _swim_surface_y() -> float:
    var cell := Vector3i((body.pos + Vector3.UP * 0.08).floor())
    return cell.y + Ids.water_height(world.get_block(cell.x, cell.y, cell.z))


## Só empurra para fora ao nadar em direção a apoio seco e alcançável.
## Consulta posições próximas, apenas na ação subir à superfície.
func _water_has_exit(direction: Vector3, surface_y: float) -> bool:
    if direction.length_squared() < 0.01:
        return false
    direction = direction.normalized()
    if _water_exit_along(direction, surface_y):
        return true
    # A colisão resolve X e Z separadamente: uma quina alta pode bloquear
    # a diagonal, mas deixar um degrau seco livre em um de seus eixos.
    if absf(direction.x) <= 0.2 or absf(direction.z) <= 0.2:
        return false
    return (_water_exit_along(Vector3(signf(direction.x), 0.0, 0.0), surface_y)
        or _water_exit_along(Vector3(0.0, 0.0, signf(direction.z)), surface_y))


func _water_exit_along(direction: Vector3, surface_y: float) -> bool:
    var level := floori(surface_y)
    for reach: float in [0.44, 0.72, 1.02]:
        var ahead: Vector3 = body.pos + direction * reach
        var x := floori(ahead.x)
        var z := floori(ahead.z)
        if not world.is_simulation_active(x, z):
            continue
        for y in [level + 1, level]:
            var top: float = world.collision_height(x, y, z,
                ahead.z - body.half_w, ahead.x - body.half_w, body.half_w * 2.0)
            if top < 0.01:
                continue
            var foot := Vector3(ahead.x, y + top + 0.002, ahead.z)
            if foot.y <= body.pos.y or foot.y - body.pos.y > 1.56:
                continue
            if world.water_contains(foot + Vector3.UP * 0.08) or body.overlaps(world, foot):
                continue
            if not body.overlaps(world, Vector3(body.pos.x, foot.y, body.pos.z)):
                return true
    return false


## Apoio embaixo da sola, com tolerância para lajes e escadas.
## O jogador agachado pode espiar para fora do bloco sem largar o pé.
func _sneak_support(at: Vector3) -> bool:
    var lower := at.y - 0.55
    var left: float = at.x - body.half_w
    var front: float = at.z - body.half_w
    var width: float = body.half_w * 2.0
    for y in range(floori(lower), floori(at.y) + 1):
        for z in range(floori(front + 0.004), ceili(front + width - 0.004)):
            for x in range(floori(left + 0.004), ceili(left + width - 0.004)):
                if world.get_block(x, y, z) < 0:
                    continue
                var thickness: float = world.collision_height(x, y, z, front, left, width)
                if thickness > 0.0 and y + thickness >= lower and y + thickness <= at.y + 0.003:
                    return true
    return false


func _sneak_axis(at: Vector3, along: Vector3) -> Vector3:
    if along.is_zero_approx() or _sneak_support(at + along):
        return along
    var safe := 0.0
    var beyond := 1.0
    for _slice in 5:
        var fraction := (safe + beyond) * 0.5
        if _sneak_support(at + along * fraction):
            safe = fraction
        else:
            beyond = fraction
    return along * safe


func _sneak_horizontal(displacement: Vector3) -> Vector3:
    var x := _sneak_axis(body.pos, Vector3(displacement.x, 0.0, 0.0))
    var z := _sneak_axis(body.pos + x, Vector3(0.0, 0.0, displacement.z))
    return Vector3(x.x, displacement.y, z.z)


func _update_sneak(want: bool) -> void:
    if want:
        sneaking = true
        body.height = 1.5
    elif sneaking:
        body.height = STANDING_HEIGHT
        if body.overlaps(world, body.pos):
            body.height = 1.5
        else:
            sneaking = false


func _physics_process(delta: float) -> void:
    if _balloon != null and (flying or spectator or seated or is_instance_valid(mount) or in_water):
        _fold_balloon()
    if world == null or frozen or seated or _command_camera_following:
        _clear_jump_window()
        sprinting = false
        _flight_boost = false
        _swim_stroke = false
        return
    delta = minf(delta, 0.05)
    if is_instance_valid(mount):
        _clear_jump_window()
        sprinting = false
        _flight_boost = false
        _swim_stroke = false
        _critical_jump = false
        mount.ride_step(self, delta)
        return
    body.pos = global_position
    _update_water()
    _heat_delay = maxf(0.,_heat_delay-delta)
    if not creative and not spectator and body.pos.y < 0. and _heat_delay <= 0.:
        var feet := Vector3i((body.pos-Vector3.UP*.025).floor())
        if Ids.is_lava(world.get_block(feet.x,feet.y,feet.z),feet.y) and body.pos.y-feet.y <= .56:
            take_damage(4.)
            _heat_delay = .65
    var dir_in := Vector2.ZERO
    var want_jump: bool = false
    var want_sneak: bool = false
    var want_sprint: bool = false
    stun_time = maxf(0.,stun_time-delta)
    if input_enabled and stun_time<=0.:
        dir_in = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
        want_jump = Input.is_action_pressed("jump")
        want_sneak = Input.is_action_pressed("crouch")
        want_sprint = Input.is_action_pressed("sprint")
    var moving_in_air := not dir_in.is_zero_approx() or want_jump != want_sneak
    _flight_boost = flying and moving_in_air and (want_sprint or (Settings.keep_sprint and _flight_boost))
    var jump_pressed: bool = want_jump and not _jump_held
    _jump_held = want_jump
    _update_sneak(want_sneak and not flying)
    var food_ok: bool = stats == null or not stats.enabled or stats.hunger > 6.0
    # A tecla sozinha nunca prepara uma corrida futura.
    var running := want_sprint or (Settings.keep_sprint and sprinting)
    sprinting = running and not dir_in.is_zero_approx() and not flying and not in_water and not sneaking and food_ok and guard_slot < 0
    var speed: float = WALK_SPEED
    if flying:
        speed = FLY_SPRINT if _flight_boost else FLY_SPEED
    elif sneaking:
        speed = SNEAK_SPEED
    elif in_water:
        speed = SWIM_SPEED
    elif sprinting:
        speed = SPRINT_SPEED
    if stats != null and not flying:
        speed *= stats.movement_effect_factor()
        if not in_water:
            speed *= stats.land_speed_factor()
    var steer_swim: bool = in_water and not flying and want_sprint and not want_sneak and dir_in.y < -0.01
    var wish: Vector3 = global_transform.basis * Vector3(dir_in.x, 0.0, dir_in.y)
    if steer_swim:
        # A ação de corrida durante o nado segue a mira, inclusive em altura.
        wish = global_basis.x * dir_in.x + head.global_basis.z * dir_in.y
    var swim_vertical := wish.y
    wish.y = 0.0
    if guard_slot>=0:
        speed *= .52
    var desired := Vector2(wish.x, wish.z).limit_length() * speed
    var horizontal := Vector2(velocity.x, velocity.z)
    var on_ground: bool = body.on_floor
    if flying or in_water or spectator or _balloon != null or not input_enabled or stun_time > 0.0:
        _clear_jump_window()
    else:
        _edge_time = EDGE_GRACE if on_ground and velocity.y <= 0.0 else maxf(0.0, _edge_time - delta)
        _jump_buffer = JUMP_BUFFER if jump_pressed else maxf(0.0, _jump_buffer - delta)
    var repeat_jump := on_ground and sprinting and want_jump
    var takeoff := _edge_time > 0.0 and (_jump_buffer > 0.0 or repeat_jump) and velocity.y <= 0.0
    if on_ground or flying or in_water:
        _water_exit = false
    if on_ground or flying or in_water or _water_exit:
        var accel: float = (48.0 if _flight_boost else 24.0) if flying else (12.0 if in_water else 18.0)
        if desired.is_zero_approx() and not flying and not in_water:
            accel = 14.0
        # Ao emendar na aterrissagem, preserve o embalo só se a direção continuar alinhada.
        var carry := (takeoff and sprinting and horizontal.dot(desired) > speed * speed
            and horizontal.normalized().dot(desired.normalized()) > 0.94)
        if not carry:
            horizontal = horizontal.move_toward(desired, accel * delta).limit_length(speed)
    elif velocity.y > 0.0 and not desired.is_zero_approx():
        # A subida permite orientar o impulso já adquirido. Na descida ele não é recalculado.
        horizontal = horizontal.move_toward(desired.normalized() * _launch_speed, 4.0 * delta).limit_length(_launch_speed)
    velocity.x = horizontal.x
    velocity.z = horizontal.y

    var ballistic: bool = not flying and not in_water
    var vertical_step: float = 0.0
    if flying:
        var vy: float = 0.0
        if want_jump:
            vy += 1.0
        if want_sneak:
            vy -= 1.0
        velocity.y = move_toward(velocity.y, vy * speed * 0.8, 70.0 * delta)
    elif in_water:
        velocity.y -= 1.875 * delta
        if want_jump:
            velocity.y = move_toward(velocity.y, 4.4, 32.0 * delta)
            if not world.water_contains(body.pos + Vector3.UP * 0.42):
                var surface_y := _swim_surface_y()
                if _water_has_exit(wish, surface_y):
                    velocity.y = maxf(velocity.y, JUMP_V + 1.1)
                    _water_exit = true
                    _launch_speed = SWIM_SPEED
                    fall_peak = body.pos.y
                else:
                    # Em água aberta mantenha os pés dentro da lâmina ao subir.
                    velocity.y = minf(velocity.y, maxf(0.0, surface_y - 0.1 - body.pos.y) / maxf(delta, 0.001))
        elif steer_swim:
            velocity.y = move_toward(velocity.y, swim_vertical * speed, 12.0 * delta)
            if velocity.y > 0.0 and not world.water_contains(body.pos + Vector3.UP * 0.42):
                # Nadar para cima alcança a lâmina, sem lançar o jogador
                # ao ar. Espaço continua com a saída assistida na margem.
                velocity.y = minf(velocity.y, maxf(0.0, _swim_surface_y() - 0.1 - body.pos.y) / maxf(delta, 0.001))
        else:
            velocity.y = move_toward(velocity.y, -1.4, 12.0 * delta)
    else:
        if _balloon != null:
            if _lift_time > 0.:
                var previous := _lift_time
                _lift_time = maxf(0.,_lift_time-delta)
                if _lift_time == 0. or (previous > COAL_SECONDS and _lift_time <= COAL_SECONDS):
                    _balloon.show_fuel(_lift_time)
            var lift := -3.5 if want_sneak else -1.75 if _lift_time <= 0. else 6.0 if want_jump else 2.3
            if lift > 0. and not _can_rise():
                lift = 0.
            velocity.y = move_toward(velocity.y,lift,18.*delta)
            vertical_step = velocity.y*delta
            fall_peak = body.pos.y
        else:
            if takeoff:
                _launch_jump(horizontal)
            vertical_step = _gravity_displacement(delta)

    var was_floor: bool = body.on_floor
    var current: Vector3 = Vector3.ZERO
    if in_water and not flying:
        current = world.water_current(body.pos + Vector3.UP * 0.08)
    var displacement: Vector3 = (velocity + current) * delta
    if ballistic:
        displacement.y = vertical_step
        if sneaking and was_floor and not want_jump and velocity.y <= 0.0 and not horizontal.is_zero_approx():
            displacement = _sneak_horizontal(displacement)
            velocity.x = displacement.x / maxf(delta, 0.001)
            velocity.z = displacement.z / maxf(delta, 0.001)
    if spectator:
        world.contacts.remove(body)
        body.pos += displacement
    else:
        body.move(world, displacement, true, false, ballistic)
    if body.blocked_x or body.border_blocked_x:
        velocity.x = 0.0
    if body.blocked_z or body.border_blocked_z:
        velocity.z = 0.0
    if body.blocked_y:
        velocity.y = 0.0
    if Settings.auto_jump and not takeoff and _balloon == null and (body.blocked_x or body.blocked_z) and was_floor and dir_in.length() > 0.1 and not flying and not in_water and not sneaking and input_enabled:
        var ahead: Vector3 = wish.normalized() * 0.35
        if not body.overlaps(world, body.pos + Vector3(0.0, 1.02, 0.0)) and not body.overlaps(world, body.pos + Vector3(ahead.x, 1.02, ahead.z)):
            _launch_jump(horizontal)
    var stopped: bool = Vector2(velocity.x, velocity.z).is_zero_approx()
    if stopped:
        sprinting = false
        if is_zero_approx(velocity.y):
            _flight_boost = false
    global_position = body.pos
    if transport_push.is_valid() and input_enabled and not spectator and not flying and not dir_in.is_zero_approx():
        var push := Vector3(displacement.x, 0.0, displacement.z)
        if body.border_blocked_x:
            push.x = 0.0
        if body.border_blocked_z:
            push.z = 0.0
        if not push.is_zero_approx():
            transport_push.call(body.pos, push.normalized())
    if report_moved_cell and not command_spectator_view:
        var cell := Vector3i(body.pos.floor())
        if cell != _reported_cell:
            _reported_cell = cell
            moved_cell.emit(body.pos)
    _swim_stroke = steer_swim and head_in_water and (not stopped or not is_zero_approx(swim_vertical))
    _after_move(delta, was_floor, _flight_boost)
    if body.on_floor or in_water or flying or spectator:
        _critical_jump = false


func consume_jump_critical() -> bool:
    if not _critical_jump or velocity.y >= 0.0 or body.on_floor or in_water or flying or spectator or is_instance_valid(mount):
        return false
    _critical_jump = false
    return true


func _clear_jump_window() -> void:
    _edge_time = 0.0
    _jump_buffer = 0.0


func _launch_jump(momentum: Vector2) -> void:
    _clear_jump_window()
    var impulse: Vector2 = momentum
    if sprinting:
        var sprint_cap: float = CHAIN_JUMP_SPEED * (stats.movement_effect_factor() * stats.land_speed_factor() if stats != null else 1.0)
        impulse = (momentum * (SPRINT_JUMP_SPEED / SPRINT_SPEED)).limit_length(sprint_cap)
    velocity.x = impulse.x
    velocity.z = impulse.y
    _launch_speed = impulse.length()
    velocity.y = JUMP_V + (stats.jump_effect_bonus() if stats != null else 0.0)
    _critical_jump = true
    jumped.emit()
    if stats != null:
        stats.add_exhaustion(0.2 if sprinting else 0.05)


## Integra a subida e a queda separadamente quando o ápice cai dentro do passo.
func _gravity_displacement(delta: float) -> float:
    var distance: float = 0.0
    if velocity.y > 0.0:
        var rise: float = minf(delta, velocity.y / RISE_GRAVITY)
        distance = velocity.y * rise - 0.5 * RISE_GRAVITY * rise * rise
        velocity.y = maxf(0.0, velocity.y - RISE_GRAVITY * rise)
        delta -= rise
        if delta <= 0.0:
            return distance
        velocity.y = 0.0
    if stats != null and stats.has_slow_falling():
        # Clamp the existing descent even when the effect starts mid-air.
        var initial := maxf(velocity.y, -SLOW_FALL_SPEED)
        var ramp := minf(delta, (initial + SLOW_FALL_SPEED) / SLOW_FALL_GRAVITY)
        velocity.y = maxf(-SLOW_FALL_SPEED, initial - SLOW_FALL_GRAVITY * ramp)
        return distance + (initial + velocity.y) * 0.5 * ramp - SLOW_FALL_SPEED * (delta - ramp)
    var drag_rate: float = -log(FALL_TICK_DRAG) * FALL_TICKS_PER_SECOND
    var retention: float = exp(-drag_rate * delta)
    var speed_above_terminal: float = velocity.y + FALL_TERMINAL_SPEED
    velocity.y = speed_above_terminal * retention - FALL_TERMINAL_SPEED
    return distance - FALL_TERMINAL_SPEED * delta + speed_above_terminal * (1.0 - retention) / drag_rate


func _after_move(delta: float, was_floor: bool, flight_boost: bool) -> void:
    # queda
    var landed_now: bool = body.on_floor and not was_floor
    if _balloon != null and body.on_floor and (landed_now or _lift_time <= 0.):
        _fold_balloon()
    if stats != null and stats.has_slow_falling() and velocity.y <= 0.0 and not flying and not in_water:
        # On expiry a new fall begins here, rather than counting distance already protected.
        fall_peak = body.pos.y
    if body.on_floor or in_water or flying:
        if landed_now and not in_water and not flying:
            var dist: float = fall_peak - body.pos.y
            if dist > 0.5:
                _landing = 0.22
                landed.emit(dist)
            if dist > 3.0 and fall_damage_enabled and stats != null and stats.enabled:
                var scale: float = inventory.fall_damage_multiplier() if inventory != null else 1.0
                if stats.damage(ceilf(dist - 3.0) * scale):
                    hurt.emit()
        fall_peak = body.pos.y
    else:
        fall_peak = maxf(fall_peak, body.pos.y)
    # passos e exaustão
    var moved: float = Vector2(velocity.x, velocity.z).length() * delta
    if body.on_floor and not flying and not in_water:
        _step_accum += moved
        if _step_accum >= 1.9:
            _step_accum = 0.0
            var below: int = world.get_block(floori(body.pos.x), floori(body.pos.y - 0.2), floori(body.pos.z))
            if below > 0:
                footstep.emit(BlockDB.sound_of(below))
    if stats != null and sprinting and body.on_floor:
        stats.add_exhaustion(moved * 0.1)
    # afogamento
    if stats != null and stats.enabled:
        if head_in_water and stats.can_breathe_underwater():
            _drown_timer = 0.0
        elif head_in_water:
            stats.air = maxf(0.0, stats.air - delta)
            if stats.air <= 0.0:
                _drown_timer += delta
                if _drown_timer >= 1.0:
                    _drown_timer = 0.0
                    if stats.damage(2.0, true):
                        hurt.emit()
        else:
            stats.air = minf(10.0, stats.air + delta * 5.0)
            _drown_timer = 0.0
    # câmera
    var target_fov: float = Settings.fov
    if sprinting or flight_boost:
        target_fov += 8.0
    _fov_current = lerpf(_fov_current, target_fov, minf(1.0, 8.0 * delta))
    camera.fov = _fov_current
    var eye: float = EYE_SNEAK if sneaking else EYE_STAND
    head.position.y = lerpf(head.position.y, eye, minf(1.0, 14.0 * delta))
