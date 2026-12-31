extends Node
## Interação do jogador com o mundo: mira (raycast), mineração, colocação de blocos, ataque,
## comer, soltar itens e seleção da hotbar.

signal open_ui(kind: int, pos: Vector3i)
signal selected_changed(index: int)
signal progress_changed(value: float, label: String)
signal message(text: String)
signal energy_configuration_requested(cell: Vector3i)
signal alchemical_charge_requested(cell: Vector3i)
signal rest_finished

const Ids = preload("res://scripts/core/ids.gd")
const Tools = preload("res://scripts/systems/tool_enchantments.gd")
const ORE_EXPERIENCE := {Ids.COAL_ORE: 1, Ids.DIAMOND_ORE: 5, Ids.DEBORITE_ORE: 5}
const HOSTILE_EXPERIENCE := 5
const BlockDB = preload("res://scripts/voxel/block_database.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const BedPose = preload("res://scripts/voxel/bed_pose.gd")
const Geo = preload("res://scripts/voxel/voxel_geometry.gd")
const EnergyGrid = preload("res://scripts/systems/energy_grid.gd")
const ENERGY_PARTS := {
    Ids.WIND_GENERATOR: EnergyGrid.GENERATOR,
    Ids.HYDRO_GENERATOR: EnergyGrid.HYDRO,
    Ids.ELECTRIC_LAMP: EnergyGrid.LAMP,
}

const EAT_DURATION := 1.6
const REACH := 5.0
const POTION_ITEMS := [Ids.POTION_HEAL, Ids.POTION_BREATH, Ids.POTION_WARD]
const NON_PREFERRED_DAMAGE := 0.70
const NON_PREFERRED_COOLDOWNS := [0.45, 1.1, 1.7, 0.8, 1.0]

var world: Node3D = null
var player: CharacterBody3D = null
var inventory = null
var stats = null
var drops: Node3D = null
var mobs: Node = null
var creative: bool = false
var energy_controls_enabled := false
var brewing_enabled := false
var industrial_enabled := false
var windmills: Node
var selected: int = 0
var active_hand: int = 0
## Resultado do raycast atual: {} ou {"pos","normal","id","dist"}.
var target: Dictionary = {}

var _outline: MeshInstance3D = null
var _darken: MeshInstance3D = null
var _darken_mat: StandardMaterial3D = null
var _mine_pos: Vector3i = Vector3i(0, -1000, 0)
var _mine_progress: float = 0.0
var _mine_time: float = 1.0
var _mine_sound_t: float = 0.0
var _mining_active: bool = false
var _use_pending := false
const BOW_FULL_DRAW_SECONDS := 0.4
const BOW_TAP_DRAW := 0.12
var _bow_use_released := false
var _bow_button_down := false
var _bow_press_suppressed := false
var _bow_draw_time := 0.0
var _bow_slot := -1
var _bow_hand := 0
var _bow_stack = null

var _attack_pending := false
var _pick_pending := false
var _attack_consumed: bool = false
var _place_cd: float = 0.0
var _attack_ready_at: Array[int] = [0, 0]
var _creative_cd: float = 0.0
var _eat_time: float = 0.0
var _eat_sound_t: float = 0.0


const Paintings = preload("res://scripts/systems/paintings.gd")
var paintings := Paintings.new()


func setup(p_world: Node3D, p_player: CharacterBody3D, p_inv, p_stats, p_drops: Node3D, p_mobs: Node, p_creative: bool) -> void:
    world = p_world
    player = p_player
    inventory = p_inv
    stats = p_stats
    drops = p_drops
    mobs = p_mobs
    creative = p_creative
    var lm := StandardMaterial3D.new()
    lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    lm.albedo_color = Color(0.0, 0.0, 0.0, 0.9)
    lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    _outline = MeshInstance3D.new()
    _outline.mesh = Geo.wire_cube_mesh(0.004)
    _outline.material_override = lm
    _outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _outline.visible = false
    world.add_child(_outline)
    var bm := BoxMesh.new()
    bm.size = Vector3(1.004, 1.004, 1.004)
    _darken_mat = StandardMaterial3D.new()
    _darken_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _darken_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
    _darken_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    _darken = MeshInstance3D.new()
    _darken.mesh = bm
    _darken.material_override = _darken_mat
    _darken.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _darken.visible = false
    world.add_child(_darken)
    if get_window()!=null:
        get_window().focus_exited.connect(cancel_pending_input)
    inventory.changed.connect(_refresh_held_item)
    _refresh_held_item()


func select(i: int) -> void:
    if i == selected:
        return
    _cancel_bow_input()
    selected = clampi(i, 0, 8)
    _cancel_progress()
    _refresh_held_item()
    selected_changed.emit(selected)


func _refresh_held_item() -> void:
    if _bow_slot>=0 and (not _bow_selection_is_current() or (not creative and not _has_bow_ammo())):
        _cancel_bow_input()
    var stack = inventory.get_stack(selected)
    var left = inventory.get_stack(inventory.OFF_HAND)
    player.set_held_item(int(stack.id) if stack != null else Ids.AIR)
    player.set_left_item(int(left.id) if left != null else Ids.AIR)
    player.sync_art(stack.art if stack!=null else "",left.art if left!=null else "")
    if player.guard_slot>=0 and (inventory.get_stack(player.guard_slot)==null or inventory.get_stack(player.guard_slot).id!=Ids.SHIELD or player.guard_slot not in [selected,inventory.OFF_HAND]):
        player.guard_slot = -1
    player.refresh_torch()
    player.refresh_armor()


func active_slot() -> int:
    return selected if active_hand == 0 else inventory.OFF_HAND


func set_active_hand(hand: int) -> void:
    if clampi(hand,0,1)!=active_hand:
        _cancel_bow_input()
    active_hand = clampi(hand, 0, 1)
    player.set_active_hand(active_hand)
    _cancel_progress()
    selected_changed.emit(selected)



## Só a ação do jogador transfere itens. Restaurar um save apenas seleciona a mão.
func _switch_hand() -> void:
    var source := active_slot()
    var destination: int = inventory.OFF_HAND if active_hand == 0 else selected
    var held = inventory.slots[source]
    if held != null:
        inventory.slots[source] = inventory.slots[destination]
        inventory.slots[destination] = held
    set_active_hand(1 - active_hand)
    if held != null:
        inventory.changed.emit()


## A desativação pode acontecer antes do próximo tick (Esc logo após clique).
func cancel_pending_input() -> void:
    _cancel_bow_input()
    _cancel_progress()
    _attack_pending = false
    _use_pending = false
    _pick_pending = false


func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
        cancel_pending_input()


func _unhandled_input(event: InputEvent) -> void:
    if player == null or player.spectator or not player.input_enabled or player.frozen or player.stun_time>0.:
        return
    var mb := event as InputEventMouseButton
    if (mb != null and mb.button_index == MOUSE_BUTTON_RIGHT) or event.is_action("use"):
        if event.is_pressed() and not event.is_echo():
            _use_pending = true
            _bow_press_suppressed = false
            _bow_button_down = true
            _bow_use_released = false
        elif event.is_released():
            _bow_use_released = true
            _bow_button_down = false
        return
    if mb != null and mb.pressed:
        if mb.button_index == MOUSE_BUTTON_LEFT:
            _attack_pending = true
        elif mb.button_index == MOUSE_BUTTON_MIDDLE:
            _pick_pending = true
            get_viewport().set_input_as_handled()
        elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
            select((selected + 8) % 9)
        elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            select((selected + 1) % 9)
        return
    for i in range(9):
        if event.is_action_pressed("slot_%d" % (i + 1)):
            select(i)
            return
    # F troca as pilhas sem alterar a mão ativa do Cuboterra.
    if event.is_action_pressed("swap_offhand_java", false, true):
        _cancel_bow_input()
        var primary = inventory.slots[selected]
        var secondary = inventory.slots[inventory.OFF_HAND]
        inventory.slots[selected] = secondary
        inventory.slots[inventory.OFF_HAND] = primary
        if primary != null or secondary != null:
            _cancel_progress()
            inventory.changed.emit()
        get_viewport().set_input_as_handled()
        return
    if event.is_action_pressed("switch_hand"):
        if event is InputEventKey and event.shift_pressed:
            set_active_hand(1 - active_hand)
        else:
            _switch_hand()
        get_viewport().set_input_as_handled()
        return
    if event.is_action_pressed("drop_item"):
        _drop_selected((event is InputEventKey and event.ctrl_pressed) or Input.is_key_pressed(KEY_CTRL))


var _aim_revision := -1
var _aim_origin := Vector3.ZERO
var _aim_direction := Vector3.ZERO


func _physics_process(delta: float) -> void:
    if world == null or player == null:
        return
    player.guard_slot = -1
    _place_cd = maxf(0.0, _place_cd - delta)
    _creative_cd = maxf(0.0, _creative_cd - delta)
    if not player.input_enabled or player.frozen or player.stun_time>0. or player.spectator or player.seated or is_instance_valid(player.mount):
        cancel_pending_input()
        _aim_revision = -1
        target = {}
        _outline.visible = false
        return
    var origin: Vector3 = player.eye_position()
    var dir: Vector3 = -player.head.global_transform.basis.z
    if origin != _aim_origin or dir != _aim_direction or _aim_revision != world.terrain_revision:
        _aim_origin = origin
        _aim_direction = dir
        _aim_revision = world.terrain_revision
        target = world.raycast(origin, dir, REACH)
        _update_outline()
    if _pick_pending:
        _pick_pending = false
        _pick_aimed_item(origin, dir)
    var guard := shield_slot()
    if guard>=0 and (Input.is_physical_key_pressed(KEY_R) or (guard==active_slot() and Input.is_action_pressed("use") and not _use_pending and not Input.is_action_just_pressed("use"))):
        player.guard_slot = guard
        _attack_pending = false
        _use_pending = false
        _cancel_bow_input()
        _cancel_progress()
        return
    _handle_attack_and_mining(delta, origin, dir)
    var previous_eat := _eat_time
    _handle_use(delta)
    # Interações prioritárias podem interromper o consumo antes da próxima mordida.
    if previous_eat > 0.0 and delta > 0.0 and _eat_time == previous_eat:
        _stop_eating()


## Usa o mesmo raio do cursor e ignora estados internos (porta aberta, escada girada etc.).
func _block_pick_id() -> int:
    if target.is_empty():
        return Ids.AIR
    var cell: Vector3i = target["pos"]
    var id: int = target["id"]
    if energy_controls_enabled and Ids.is_energy_module(id):
        var device: int = get_parent().energy.device_item(cell)
        if device > 0:
            return device
    if windmills and (windmills.has_mill(cell) or windmills.blade_count(cell)>0):
        return Ids.WINDMILL
    if industrial_enabled:
        var kit: int = get_parent().industry.kit_at(cell)
        if kit > 0:
            return kit
    if brewing_enabled and id == Ids.POT and get_parent().is_brewing_station(cell):
        return Ids.BREWING_STAND
    if id >= Ids.PANELS and id < Ids.PANELS + 40:
        var variant: int = (id - Ids.PANELS) % 10
        return id - variant + (8 if variant >= 8 else 0)
    if id >= Ids.TURNED and id <= Ids.LAST_TURNED:
        @warning_ignore("integer_division")
        var family: int = (id - Ids.TURNED) / 3
        return Ids.STAIRS if family == 0 else Ids.STEPS + family - 1
    if id >= Ids.BED_END and id <= Ids.LAST_STATE:
        return Ids.BED
    if Ids.is_petal(id):
        return Ids.PETAL
    if Ids.is_snow_layer(id):
        return Ids.SNOW
    match id:
        Ids.DOOR_OPEN, Ids.DOOR_TOP, Ids.DOOR_TOP_OPEN, Ids.DOOR_X, Ids.DOOR_X_OPEN, Ids.DOOR_X_TOP, Ids.DOOR_X_TOP_OPEN:
            return Ids.DOOR
        Ids.TRAPDOOR_OPEN:
            return Ids.TRAPDOOR
        Ids.GATE_OPEN:
            return Ids.GATE
        Ids.FULL_HIVE:
            return Ids.HIVE
        Ids.ENERGY_LIT:
            return Ids.ENERGY_MODULE
        Ids.LONG_GRASS_TOP:
            return Ids.LONG_GRASS
        Ids.FALLEN_NUT:
            return Ids.NUT
    return id


func _pick_aimed_item(origin: Vector3, dir: Vector3) -> void:
    var id := _block_pick_id()
    # No Criativo, criaturas catalogadas podem fornecer seu ovo quando não há bloco na frente.
    if creative and is_instance_valid(mobs):
        var reach := minf(REACH, float(target.get("dist", REACH)))
        var hit: Dictionary = mobs.raycast_mob(origin, dir, reach)
        if not hit.is_empty() and float(hit["dist"]) < reach:
            var actor: Node3D = hit["mob"]
            if mobs.animals.has(actor):
                var kind: int = actor.kind
                if kind >= 0 and kind < Ids.EGG_COUNT:
                    id = Ids.EGG_FIRST + kind
                elif kind == 10:
                    id = actor.boat_item
                elif kind == 11:
                    id = Ids.SQUIRREL_EGG
                else:
                    return
            elif mobs.mobs.has(actor):
                id = Ids.SKELETON_EGG if actor.skeleton else Ids.ZOMBIE_EGG
            else:
                return
    if not ItemDB.is_valid(id) or (creative and id not in ItemDB.creative_list()):
        return
    var slot: int = inventory.pick_to_hotbar(id, selected, creative)
    if slot >= 0:
        select(slot)
        if active_hand != 0:
            set_active_hand(0)
        _cancel_progress()


func shield_slot() -> int:
    if active_hand==1 and player._left_id==Ids.SHIELD:
        return inventory.OFF_HAND
    if player._held_item_id==Ids.SHIELD:
        return selected
    return inventory.OFF_HAND if player._left_id==Ids.SHIELD else -1


func _update_outline() -> void:
    if target.is_empty():
        _outline.visible = false
        return
    var p: Vector3i = target["pos"]
    _outline.visible = true
    var bounds: AABB = BlockDB.selection_box(target["id"])
    _outline.position = Vector3(p) + bounds.position
    _outline.scale = bounds.size


# ------------------------------------------------------------------ atacar / minerar

func _handle_attack_and_mining(delta: float, origin: Vector3, dir: Vector3) -> void:
    var held: bool = Input.is_action_pressed("attack")
    if _attack_pending or Input.is_action_just_pressed("attack"):
        _attack_pending = false
        player.swing_arm()
        if _try_attack_mob(origin, dir) or paintings.take(self, target):
            _attack_consumed = true
            _stop_mining()
    if not held:
        _attack_consumed = false
        _stop_mining()
        return
    if _attack_consumed or target.is_empty():
        _stop_mining()
        return
    var pos: Vector3i = target["pos"]
    var id: int = target["id"]
    if pos != _mine_pos:
        _mine_pos = pos
        _mine_progress = 0.0
        _mine_time = _calc_time(id)
        _mine_sound_t = 0.0
    if _mine_time == INF:
        _stop_mining()
        return
    player.swing_arm()
    if creative:
        if _creative_cd <= 0.0:
            _break_block(pos)
            _creative_cd = 0.22
        return
    _mining_active = true
    _mine_progress += delta
    _mine_sound_t -= delta
    if _mine_sound_t <= 0.0:
        _mine_sound_t = 0.28
        Sfx.play_block("dig", BlockDB.sound_of(id), -4.0)
    var frac: float = clampf(_mine_progress / maxf(_mine_time, 0.001), 0.0, 1.0)
    progress_changed.emit(frac, "Minerando…")
    _darken.visible = true
    var bounds: AABB = BlockDB.selection_box(id)
    _darken.position = Vector3(pos) + bounds.get_center()
    _darken.scale = bounds.size
    _darken_mat.albedo_color = Color(0.0, 0.0, 0.0, frac * 0.5)
    if _mine_progress >= _mine_time:
        _break_block(pos)
        _stop_mining()


func _cancel_progress() -> void:
    _stop_mining()
    _stop_eating()


func _stop_eating() -> void:
    if _eat_time > 0.0:
        _eat_time = 0.0
        _eat_sound_t = 0.0
        progress_changed.emit(0.0, "")


func _stop_mining() -> void:
    _mine_pos = Vector3i(0, -1000, 0)
    _mine_progress = 0.0
    if _darken != null:
        _darken.visible = false
    if _mining_active:
        _mining_active = false
        progress_changed.emit(0.0, "")


func _calc_time(id: int) -> float:
    if not BlockDB.is_breakable(id) and not (creative and id == Ids.BEDROCK):
        return INF
    if creative:
        return 0.0
    var tt: int = 0
    var tier: int = 0
    var spd: float = 1.0
    var s = inventory.get_stack(active_slot())
    if s != null:
        tt = ItemDB.tool_type(s.id)
        tier = ItemDB.tool_tier(s.id)
        spd = ItemDB.tool_speed(s.id) * (1.0 + 0.35 * int(s.runes.get("efficiency", 0)))
    return BlockDB.mine_time(id, tt, tier, spd)


func _break_block(pos: Vector3i) -> void:
    var id: int = world.get_block(pos.x, pos.y, pos.z)
    if id <= 0 or (not BlockDB.is_breakable(id) and not (creative and id == Ids.BEDROCK)):
        return
    var tt: int = 0
    var tier: int = 0
    var s = inventory.get_stack(active_slot())
    if s != null:
        tt = ItemDB.tool_type(s.id)
        tier = ItemDB.tool_tier(s.id)
    var center := Vector3(float(pos.x) + 0.5, float(pos.y) + 0.5, float(pos.z) + 0.5)
    var is_brewing: bool = brewing_enabled and id == Ids.POT and get_parent().is_brewing_station(pos)
    var industrial_kit: int = get_parent().industry.kit_at(pos) if industrial_enabled else 0
    var sails: int = windmills.paid(pos) if windmills else 0
    var owned_device: int = 0
    var owned_blades: int = 0
    if energy_controls_enabled and Ids.is_energy_module(id):
        owned_device = get_parent().energy.device_item(pos)
        owned_blades = get_parent().energy.paid_blades(pos)
    if windmills and windmills.has_mill(pos):
        industrial_kit = Ids.WINDMILL
    var mate := _bed_mate(pos,id) if id == Ids.BED or (id >= Ids.BED_END and id <= Ids.LAST_STATE) else _door_mate(pos,id)
    if mate != pos:
        world.set_block(mate.x, mate.y, mate.z, Ids.AIR)
    var remaining := Ids.AIR
    if id==Ids.ENERGY_MODULE and energy_controls_enabled and get_parent().lighthouse:
        remaining = get_parent().lighthouse.support(pos)
    if industrial_kit==Ids.WINDMILL:
        if not windmills.dismantle(pos):
            return
    elif not world.set_block(pos.x, pos.y, pos.z, remaining):
        return
    get_parent().count_event("Blocos quebrados")
    Sfx.play_block("break", BlockDB.sound_of(id))
    if not creative:
        if owned_blades > 0:
            drops.spawn(center, Ids.WINDMILL, owned_blades)
        if sails>0:
            drops.spawn(center,Ids.WINDMILL,sails)
        var drop: Array = [industrial_kit, 4 if industrial_kit==Ids.WINDMILL else 1] if industrial_kit > 0 else (
            [Ids.BREWING_STAND, 1] if is_brewing else ([owned_device, 1] if owned_device > 0 else BlockDB.drop_for(id, tt, tier)))
        if drop.size() == 2:
            if ORE_EXPERIENCE.has(id):
                # Só minérios que viram material. Blocos recolocáveis não multiplicam.
                var fortune: int = s.runes.get("fortune", 0) if s != null else 0
                if fortune > 0 and randf() < 0.20 * fortune:
                    drop[1] += 1
                get_parent().award_experience(ORE_EXPERIENCE[id])
            drops.spawn(center, drop[0], drop[1])
        _use_tool_durability(1)
        stats.add_exhaustion(0.005)
    _drop_unsupported(pos)


## Remove plantas/tochas que ficaram sem suporte depois de quebrar um bloco.
func _drop_unsupported(pos: Vector3i) -> void:
    var todo: Array = world.unsupported_neighbors(pos)
    var guard: int = 0
    while not todo.is_empty() and guard < 24:
        guard += 1
        var q: Vector3i = todo.pop_back()
        var qid: int = world.get_block(q.x, q.y, q.z)
        if qid <= 0:
            continue
        world.set_block(q.x, q.y, q.z, Ids.AIR)
        if not creative:
            var dr: Array = BlockDB.drop_for(qid, 0, 0)
            if dr.size() == 2:
                drops.spawn(Vector3(float(q.x) + 0.5, float(q.y) + 0.5, float(q.z) + 0.5), dr[0], dr[1])
        todo.append_array(world.unsupported_neighbors(q))


func _use_tool_durability(amount: int) -> void:
    var s = inventory.get_stack(active_slot())
    if s == null or not ItemDB.is_tool_item(s.id):
        return
    var cost := Tools.wear(amount, s.runes.get("unbreaking", 0))
    if cost == 0:
        return
    s.durability -= cost
    if s.durability <= 0:
        var broken: String = ItemDB.item_name(s.id)
        inventory.slots[active_slot()] = null
        Sfx.play("hurt", -8.0, 1.7)
        message.emit(tr("%s quebrou!") % broken)
    inventory.changed.emit()


func _try_attack_mob(origin: Vector3, dir: Vector3) -> bool:
    if mobs == null or Time.get_ticks_msec() < _attack_ready_at[active_hand]:
        return false
    var max_d: float = REACH
    if not target.is_empty():
        max_d = minf(REACH, float(target["dist"]))
    var res: Dictionary = mobs.raycast_mob(origin, dir, max_d)
    if res.is_empty():
        return false
    var s = inventory.get_stack(active_slot())
    var item_id: int = s.id if s != null else Ids.AIR
    var damage := hand_damage(item_id, active_hand, s.sharpness if s != null else 0)
    if player.consume_jump_critical():
        damage *= 1.5
        message.emit(tr("Golpe crítico! ×1,5"))
        if res.mob != mobs.practice_actor:
            get_parent().count_event("Golpes críticos")
    var reward_hostile: bool = mobs.mobs.has(res.mob) and res.mob.hp > 0.0
    if res.get("human",false):
        if res.mob.sleeping and target.get("id",-1) in [Ids.BED,Ids.BED_END,Ids.BED_END+1,Ids.BED_END+2,Ids.BED_END+3]:
            return false
        res.mob.hurt(damage,player.position)
        mobs.village.report_attack(res.mob)
    elif mobs.animals.has(res.mob):
        res.mob.hurt(damage, player.global_position, true)
    else:
        res.mob.hurt(damage, player.global_position)
    if res.mob != mobs.practice_actor and not res.get("human",false) and res["mob"].hp <= 0.0:
        get_parent().count_event("Criaturas abatidas")
        if reward_hostile:
            get_parent().award_experience(HOSTILE_EXPERIENCE)
    _attack_ready_at[active_hand] = Time.get_ticks_msec() + roundi(hand_cooldown(item_id, active_hand) * 1000.0)
    if not creative:
        _use_tool_durability(2)
        stats.add_exhaustion(0.1)
    return true


func hand_damage(id: int, hand: int, sharpness := 0) -> float:
    var damage: float = ItemDB.attack_damage(id)
    if sharpness > 0 and ItemDB.is_sword(id):
        damage += 0.5 * float(mini(sharpness, 5)) + 0.5
    return damage if hand == Settings.preferred_hand else damage * NON_PREFERRED_DAMAGE


func hand_cooldown(id: int, hand: int) -> float:
    return 0.45 if hand == Settings.preferred_hand else NON_PREFERRED_COOLDOWNS[ItemDB.tool_type(id)]


# ------------------------------------------------------------------ usar / colocar / comer

func _harvest_hive(s) -> bool:
    if s==null or s.id not in [Ids.GLASS_BOTTLE,Ids.SHEARS] or target.is_empty():
        return false
    var pos: Vector3i=target.pos
    if not mobs.apiary.harvest(pos): return false
    if s.id==Ids.GLASS_BOTTLE:
        if s.count==1:
            inventory.slots[active_slot()]=preload("res://scripts/player/item_stack.gd").new(Ids.HONEY_BOTTLE,1)
            inventory.changed.emit()
        else:
            inventory.consume_from_slot(active_slot(),1)
            _give_harvest(Ids.HONEY_BOTTLE,1)
    else:
        _give_harvest(Ids.HONEYCOMB,3)
    player.swing_arm(2)
    Sfx.play("open",-8.0,1.2)
    return true

func _give_harvest(id: int,n: int) -> void:
    var remaining: int=inventory.add_item(id,n)
    if remaining>0:
        drops.spawn(player.eye_position(),id,remaining)


func _bed_mate(pos: Vector3i, id: int) -> Vector3i:
    if id == Ids.BED:
        for i in range(4):
            var foot: Vector3i = pos + Ids.BED_DIR[i]
            if world.get_block(foot.x,foot.y,foot.z) == Ids.BED_END+i:
                return foot
    else:
        var head: Vector3i = pos - Ids.BED_DIR[id-Ids.BED_END]
        if world.get_block(head.x,head.y,head.z) == Ids.BED:
            return head
    return pos


func _door_mate(pos: Vector3i, id: int) -> Vector3i:
    if BlockDB.DOOR_UPPER.has(id):
        if world.get_block(pos.x, pos.y + 1, pos.z) == BlockDB.DOOR_UPPER[id]:
            return pos + Vector3i.UP
    elif Ids.panel_base(id) in [Ids.DOOR_TOP, Ids.DOOR_TOP_OPEN, Ids.DOOR_X_TOP, Ids.DOOR_X_TOP_OPEN]:
        if BlockDB.DOOR_UPPER.get(world.get_block(pos.x, pos.y - 1, pos.z)) == id:
            return pos + Vector3i.DOWN
    return pos


func _toggle_panel(pos: Vector3i, id: int, by_player: bool = true) -> void:
    if world.get_block(pos.x, pos.y, pos.z) != id:
        return
    var cells: Array[Vector3i] = [pos]
    var mate := _door_mate(pos, id)
    if mate != pos:
        cells.append(mate)
    for cell in cells:
        if BlockDB.is_solid_block(BlockDB.TOGGLE[id]):
            if player.body.intersects_cell(cell.x, cell.y, cell.z) or (mobs != null and mobs.cell_blocked(cell)):
                return
    for cell in cells:
        var current: int = world.get_block(cell.x,cell.y,cell.z)
        world.set_block(cell.x,cell.y,cell.z,BlockDB.TOGGLE[current])
    if by_player:
        player.swing_arm(1)
    var opening := BlockDB.is_solid_block(id)
    var hatch := Ids.panel_base(id) in [Ids.TRAPDOOR,Ids.TRAPDOOR_OPEN]
    Sfx.play("panel_open" if opening else "panel_close", -3.0, 1.22 if hatch else 1.0)


func _bow_selection_is_current() -> bool:
    return _bow_slot == active_slot() and _bow_hand == active_hand and _bow_stack != null and inventory.get_stack(_bow_slot) == _bow_stack


func _cancel_bow_input() -> void:
    if _bow_slot >= 0:
        _clear_bow_draw()
    elif _use_pending and inventory != null:
        var holding = inventory.get_stack(active_slot())
        if holding != null and holding.id == Ids.BOW:
            _use_pending = false
    _bow_use_released = false
    _bow_button_down = false
    _bow_press_suppressed = true


func _clear_bow_draw() -> void:
    var drawing_left := _bow_hand == 1
    _bow_slot = -1
    _bow_stack = null
    _bow_draw_time = 0.0
    if is_instance_valid(player):
        player.set_bow_draw(0.0, drawing_left)


func _has_bow_ammo() -> bool:
    var offhand = inventory.get_stack(inventory.OFF_HAND)
    return (offhand != null and offhand.id == Ids.ARROW and offhand.count > 0) or inventory.count_of(Ids.ARROW) > 0


func _consume_bow_ammo() -> bool:
    var offhand = inventory.get_stack(inventory.OFF_HAND)
    if offhand != null and offhand.id == Ids.ARROW and offhand.count > 0:
        inventory.consume_from_slot(inventory.OFF_HAND, 1)
        return true
    return inventory.remove_item(Ids.ARROW, 1)


func _begin_bow_draw(stack, delta: float, released: bool) -> void:
    if Time.get_ticks_msec() < _attack_ready_at[active_hand]:
        return
    if not creative and not _has_bow_ammo():
        message.emit(tr("Sem flechas"))
        return
    _bow_slot = active_slot()
    _bow_hand = active_hand
    _bow_stack = stack
    _step_bow_draw(delta, released)


func _step_bow_draw(delta: float, released: bool) -> void:
    if not _bow_selection_is_current():
        _cancel_bow_input()
        return
    _bow_draw_time = minf(BOW_FULL_DRAW_SECONDS, _bow_draw_time + delta)
    var amount := _bow_draw_time / BOW_FULL_DRAW_SECONDS
    if not released:
        if not Input.is_action_pressed("use") and not _bow_button_down:

            _cancel_bow_input()
            return
        player.set_bow_draw(amount, _bow_hand == 1)
        return
    var drawing_left := _bow_hand == 1

    _bow_slot = -1
    _bow_stack = null
    _bow_draw_time = 0.0
    player.set_bow_draw(maxf(amount, BOW_TAP_DRAW), drawing_left)
    _shoot()
    player.set_bow_draw(0.0, drawing_left)


func _shoot() -> void:
    var now := Time.get_ticks_msec()
    if now < _attack_ready_at[active_hand]:
        return
    if not creative and not _consume_bow_ammo():
        message.emit(tr("Sem flechas"))
        return
    var origin: Vector3 = player.eye_position()
    var aim: Vector3 = -player.head.global_basis.z
    var wall: Dictionary = world.raycast(origin, aim, 32.0)
    var distance: float = wall.get("dist", 32.0)
    var hit: Dictionary = mobs.raycast_mob(origin, aim, distance)
    if not hit.is_empty():
        distance = hit.dist
        var reward_hostile: bool = mobs.mobs.has(hit.mob) and hit.mob.hp > 0.0
        if hit.get("human",false):
            hit.mob.hurt(5.0,player.position)
            mobs.village.report_attack(hit.mob)
        elif mobs.animals.has(hit.mob):
            hit.mob.hurt(5.0, player.position, true)
        else:
            hit.mob.hurt(5.0, player.position)
        if hit.mob != mobs.practice_actor and not hit.get("human",false) and hit.mob.hp <= 0:
            get_parent().count_event("Criaturas abatidas")
            if reward_hostile:
                get_parent().award_experience(HOSTILE_EXPERIENCE)
    var offset := Vector3(.23 if active_hand==0 else -.23,-.16,-.32)
    var release: Vector3 = origin + player.head.global_basis*offset*minf(1.,distance)
    mobs.trace_shot(release,origin+aim*distance)
    player.swing_arm(player.SWING_BOW)
    _attack_ready_at[active_hand] = now + 850
    if not creative:
        _use_tool_durability(1)


var resting_head := Vector3i(0,-1,0)
var _rest_pose: Transform3D
var _rest_camera: Transform3D
var _rest_health := 0.0


func _rest(cell: Vector3i, id: int) -> void:
    var mate := _bed_mate(cell,id)
    if cell == mate:
        message.emit(tr("Cama incompleta. Quebre e coloque de novo em um espaço de dois blocos."))
        return
    var head := cell if id == Ids.BED else mate
    var foot := mate if id == Ids.BED else cell
    var game := get_parent()
    if game.sky.time_of_day >= .25 and game.sky.time_of_day < .75:
        message.emit(tr("Você só pode dormir à noite."))
        return
    if world.is_solid(head.x,head.y+1,head.z) or world.is_solid(foot.x,foot.y+1,foot.z):
        message.emit(tr("Falta espaço sobre a cama."))
        return
    for actor in game.residents.people.values():
        if actor.sleeping and actor.room.head == head:
            message.emit(tr("Esta cama está ocupada."))
            return
    var sleep_day: int = game.sky.calendar_day
    resting_head = head
    _rest_health = stats.health
    player.frozen = true
    player.input_enabled = false
    player.set_process(false)
    _rest_pose = player._avatar.transform
    _rest_camera = player.camera.transform
    var rest_parts: Dictionary = {}
    var joints: Array = player._knees + player._elbows
    var joint_states: Array = []
    for joint in joints:
        joint_states.append([joint.pivot.rotation.x, joint.active])
        joint.set_bend(0.0, false)
    for part: Node3D in player._avatar_arms + player._avatar_legs + [player._avatar_head]:
        rest_parts[part] = part.transform
        part.rotation = Vector3.ZERO
        part.scale = Vector3.ONE
    player._avatar_head.position = Vector3.UP * player.EYE_STAND
    for arm: Node3D in player._avatar_arms:
        arm.position.y = 1.34
    var right_hand: bool = player._held_world.visible
    var left_hand: bool = player._left_world_item.visible
    player._held_world.hide()
    player._left_world_item.hide()

    var dir := Vector3(foot - head)
    var back := BedPose.rear_depth(player._avatar.get_child(0))
    if player._armor[1][0].visible:
        back = maxf(back, BedPose.rear_depth(player._armor[1][0]))
    player._avatar.global_transform = BedPose.laid_on_bed(head, dir, player.EYE_STAND, back)
    var head_back := BedPose.rear_depth(player._face_box)
    if player._armor[0][0].visible:
        head_back = maxf(head_back, BedPose.rear_depth(player._armor[0][0]))
    player._avatar_head.position.z -= BedPose.head_lift(back, head_back)
    player._avatar.show()
    player._first_person_arm.hide()
    player._left_arm.hide()

    # Evita pôr a câmera acima do teto ou fora da cama em casas baixas.
    var center := Vector3(head) + Vector3(.5, .61, .5) + dir * .5
    var camera_offset := Vector3.UP * 1.28 + dir * .60
    var roof: Dictionary = world.raycast(center, camera_offset, camera_offset.length(), true)
    if not roof.is_empty():
        camera_offset = camera_offset.normalized() * maxf(.28, float(roof.dist) - .16)
    player.camera.global_position = center + camera_offset
    player.camera.look_at(center, -dir)
    message.emit(tr("Dormindo…"))
    await get_tree().create_timer(1.6,false).timeout
    for part: Node3D in rest_parts:
        part.transform = rest_parts[part]
    for index in joints.size():
        joints[index].set_bend(joint_states[index][0], joint_states[index][1])
    player._held_world.visible = right_hand
    player._left_world_item.visible = left_hand
    player._avatar.transform = _rest_pose
    player._avatar.visible = player.camera_view != 0
    player.camera.transform = _rest_camera
    player._refresh_left_visibility()
    player.set_process(true)
    player.frozen = false
    player.input_enabled = not stats.dead
    resting_head = Vector3i(0,-1,0)
    if stats.dead or stats.health < _rest_health or world.get_block(head.x,head.y,head.z) != Ids.BED or _bed_mate(head,Ids.BED) != foot:
        message.emit(tr("Sono interrompido."))
    else:
        game.sky.wake_next_morning(sleep_day)
        game.sky.update_sky(0.0)
        message.emit(tr("Bom dia!"))
    rest_finished.emit()


## Ordem de interação dos altares compartilhando a mesma linha de visão.
func _use_encounter() -> bool:
    var game := get_parent()
    var origin: Vector3 = player.eye_position()
    var direction: Vector3 = -player.head.global_basis.z
    for encounter in [game.mine_encounter, game.dona_brota_encounter, game.vitral_encounter,
            game.barao_encounter, game.ferrum_encounter, game.ardelume_encounter,
            game.odran_ritual, game.odran_encounter]:
        if encounter != null and encounter.use_in_view(origin, direction, REACH, target):
            return true
    return false


func _handle_use(delta: float) -> void:
    var action_pressed := Input.is_action_just_pressed("use")
    var pressed := _use_pending or action_pressed
    var bow_pressed := pressed and not _bow_press_suppressed
    # Um clique novo pode chegar no mesmo tick em que a ação anterior terminou.
    var bow_released := _bow_use_released or (not _bow_button_down and Input.is_action_just_released("use"))
    _use_pending = false
    _bow_use_released = false
    if not action_pressed:
        _bow_press_suppressed = false
    if _bow_slot >= 0:
        _step_bow_draw(delta, bow_released)
        return
    var s = inventory.get_stack(active_slot())
    var crouching: bool = player.sneaking or Input.is_action_pressed("crouch")
    var transport_id: int = s.id if s != null else Ids.AIR
    var railway: Node3D = get_parent().get("railway")
    if transport_id in [Ids.MINE_TRACK, Ids.POWERED_TRACK, Ids.MINECART] and not is_instance_valid(railway):
        if pressed:
            message.emit(tr("Transporte sobre trilhos disponível em mundos solo."))
        return
    if pressed and is_instance_valid(railway) and not is_instance_valid(player.mount):
        var rail: Dictionary = railway.use(player, transport_id, target, crouching)
        if rail.get("handled", false):
            if rail.get("consume", false):
                if not creative:
                    inventory.consume_from_slot(active_slot(), 1)
                player.swing_arm(1)
            if not String(rail.get("message", "")).is_empty():
                message.emit(rail.message)
            return
    if s != null and Ids.boss_egg(s.id):
        if pressed:
            _use_boss_egg(s.id)
        return
    if brewing_enabled and s != null and s.id in POTION_ITEMS:
        if pressed:
            get_parent().drink_potion(active_slot())
        return
    if pressed and _use_encounter():
        return
    var held: bool = Input.is_action_pressed("use")
    var holding_kit := industrial_enabled and s != null and not Ids.industrial_kind(s.id).is_empty()
    # Uma ação por clique, inclusive em bancadas e módulos industriais.
    if s != null and ENERGY_PARTS.has(s.id):
        if pressed:
            if not energy_controls_enabled:
                message.emit(tr("Geradores e lâmpadas elétricas disponíveis em mundos solo."))
            elif not target.is_empty() and _try_place(s):
                player.swing_arm(1)
        return
    if (energy_controls_enabled and s == null and crouching and not target.is_empty()
            and get_parent().energy.device_item(target.pos) == Ids.WIND_GENERATOR):
        if pressed:
            var grid = get_parent().energy
            var detached: int = grid.detach_blade(target.pos)
            if detached >= 0:
                if detached == 1:
                    _give_harvest(Ids.WINDMILL, 1)
                message.emit(tr("Pás no eixo · %d/3") % grid.blade_count(target.pos))
                Sfx.play_block("break", BlockDB.sound_of(Ids.TIMBER))
        return
    if s!=null and s.id==Ids.WINDMILL:
        if pressed and not target.is_empty() and _try_place(s):
            player.swing_arm(1)
        return
    if windmills and not target.is_empty() and windmills.blade_count(target.pos)>0 and crouching and s==null:
        if pressed:
            var at: Vector3i = target.pos
            if windmills.detach(at) and not creative:
                _give_harvest(Ids.WINDMILL,1)
            message.emit(tr("Pás no eixo · %d/4") % windmills.blade_count(at))
            Sfx.play_block("break",BlockDB.sound_of(Ids.TIMBER))
        return
    if energy_controls_enabled and not target.is_empty() and is_instance_valid(get_parent().lighthouse) and target.pos==get_parent().lighthouse.SWITCH and Ids.is_energy_module(target.id) and not crouching:
        if pressed:
            energy_configuration_requested.emit(target.pos)
            player.swing_arm(1)
        return
    if industrial_enabled and not target.is_empty() and not (holding_kit and crouching):
        var cell: Vector3i = target["pos"]
        if get_parent().industry.kit_at(cell) > 0:
            if pressed:
                get_parent().open_industrial(cell, crouching)
            return
    if (brewing_enabled and not target.is_empty() and int(target["id"]) == Ids.POT
            and not crouching and get_parent().is_brewing_station(target["pos"])):
        if pressed:
            get_parent().open_brewing_station(target["pos"])
        return
    if (energy_controls_enabled and not target.is_empty() and Ids.is_energy_module(int(target["id"]))
            and not (holding_kit and crouching)):
        if s != null and s.id == Ids.COPPER_INGOT and not crouching:
            if pressed:
                var message: String = get_parent().energy.toggle_wire(target.pos)
                if not message.is_empty():
                    get_parent().hud.add_message(message)
            return
        if s != null and s.id == Ids.PHILOSOPHER_STONE:
            if pressed:
                alchemical_charge_requested.emit(target["pos"])
            return
        if s == null or crouching:
            if pressed:
                energy_configuration_requested.emit(target["pos"])
            return
    if s != null and s.id in [Ids.BUCKET, Ids.WATER_BUCKET]:
        if pressed and _use_bucket(s):
            player.swing_arm(1)
        return
    if not target.is_empty() and not player.sneaking and target.id in [Ids.CHAIR,Ids.BENCH]:
        if pressed:
            if not mobs.cell_blocked(target.pos) and player.sit(target.pos):
                message.emit(tr("Espaço ou Shift para levantar."))
            else:
                message.emit(tr("Assento ocupado ou sem espaço."))
        return
    if not target.is_empty() and not player.sneaking and (target.id == Ids.BED or (target.id >= Ids.BED_END and target.id <= Ids.LAST_STATE)):
        if pressed:
            _rest(target.pos,target.id)
        return
    if pressed and s != null and s.id == Ids.BOW:
        if bow_pressed:
            _begin_bow_draw(s,delta,bow_released)
        return
    if pressed and s != null and not target.is_empty():
        if paintings.use(self, target, s.id):
            return
    if pressed and _harvest_hive(s):
        return
    if pressed and s != null and s.id == Ids.COAL and player._balloon != null:
        if player.fuel_balloon():
            message.emit(tr("Carvão no queimador · +30 s"))
        else:
            message.emit(tr("Queimador cheio"))
        return
    if pressed and s != null and s.id == Ids.GAS_BALLOON:
        if not Game.lan_active() and player.inflate_balloon():
            if not creative:
                inventory.consume_from_slot(active_slot(),1)
            message.emit(tr("Balão · Use carvão na mão para somar 30 s · Shift desce"))
        elif inventory.count_of(Ids.COAL) == 0:
            message.emit(tr("Leve carvão para acender o balão."))
        else:
            message.emit(tr("Use o balão em solo, ao ar livre e com espaço acima."))
        return
    if pressed and _use_vehicle_or_animal(s):
        return
    # O botão pode ficar pressionado por vários passos de física. Só o primeiro
    # abre a interface. Os demais também precisam impedir a colocação acidental.
    if (pressed or held) and not target.is_empty() and not crouching:
        if BlockDB.TOGGLE.has(int(target.id)):
            if pressed:
                _toggle_panel(target.pos, int(target.id))
                _place_cd = 0.25
            return
        var act: int = BlockDB.interaction_of(int(target["id"]))
        if act != BlockDB.ACT_NONE:
            if pressed:
                open_ui.emit(act, target["pos"])
            return
    if held and s != null and s.id == Ids.SHIELD:
        player.guard_slot = active_slot()
        return
    if held and s != null and ItemDB.food_value(s.id) > 0.0 and not creative:
        if stats.hunger < 20.0:
            _eat_time += delta
            _eat_sound_t -= delta
            if _eat_sound_t <= 0.0:
                _eat_sound_t = 0.3
                player.swing_arm(2)
                Sfx.play("eat", -6.0, randf_range(0.9, 1.1))
            var drink: bool = s.id in [Ids.HONEY_BOTTLE, Ids.MILK]
            var action := "Bebendo…" if drink else "Comendo…"
            progress_changed.emit(clampf(_eat_time / EAT_DURATION, 0.0, 1.0), action)
            if _eat_time >= EAT_DURATION:
                stats.eat(ItemDB.food_value(s.id))
                inventory.consume_from_slot(active_slot(), 1)
                if drink:
                    _give_harvest(Ids.GLASS_BOTTLE, 1)
                _stop_eating()
        return
    if s != null and s.id == Ids.PETAL:
        if pressed and not target.is_empty() and _try_place(s):
            player.swing_arm(1)
        return
    if not held and not (holding_kit and pressed):
        return
    if _place_cd > 0.0 or s == null or target.is_empty():
        return
    if not ItemDB.is_block(s.id) and not holding_kit and not (brewing_enabled and s.id == Ids.BREWING_STAND):
        return
    if _try_place(s):
        player.swing_arm(1)
        _place_cd = 0.2


func _use_wildlife(id: int) -> bool:
    if target.is_empty():
        return false
    var cell: Vector3i = target.pos + target.normal
    if id == Ids.SQUIRREL_EGG:
        var oak: Vector3i = target.pos
        var state := {"persistent": true, "homeless": true}
        if target.id in [Ids.LOG_OAK, Ids.WALNUT]:
            for h in range(10):
                if world.get_block(oak.x,oak.y-1,oak.z) != target.id:
                    break
                oak.y -= 1
            if mobs.dens.has(oak):
                return false
            cell = oak + Vector3i.RIGHT
            state = {"persistent": true, "root": oak}
        if not world.is_simulation_active(cell.x, cell.z) or mobs.cell_blocked(cell) or player.body.intersects_cell(cell.x, cell.y, cell.z):
            return false
        if world.get_block(cell.x, cell.y, cell.z) != Ids.AIR or not world.supports(Ids.FALLEN_NUT, cell):
            return false
        return mobs.spawn_animal(mobs.Animal.Kind.SQUIRREL, Vector3(cell) + Vector3(.5, .002, .5), state) != null
    if Ids.is_grass_plant(target.id):
        cell = target.pos
    if id == Ids.NUT:
        return world.is_simulation_active(cell.x,cell.z) and world.get_block(cell.x,cell.y,cell.z) == Ids.AIR and world.supports(Ids.FALLEN_NUT,cell) and world.set_block(cell.x,cell.y,cell.z,Ids.FALLEN_NUT)
    return mobs.spawn_hostile(cell,id == Ids.SKELETON_EGG)


var _boss_practice: Node3D


func stop_boss_practice() -> void:
    if is_instance_valid(_boss_practice):
        _boss_practice.clear()


func _use_boss_egg(id: int) -> void:
    var game := get_parent()
    if not creative or Game.lan_active():
        message.emit(tr("Ovos de chefes funcionam apenas no Criativo solo."))
        return
    if target.is_empty():
        message.emit(tr("Mire em um piso livre para invocar o chefe."))
        return
    var cell: Vector3i = target.pos + target.normal
    if Ids.is_grass_plant(target.id) or Ids.is_petal(target.id):
        cell = target.pos
        if target.id == Ids.LONG_GRASS_TOP:
            cell += Vector3i.DOWN
    if not is_instance_valid(_boss_practice):
        _boss_practice = preload("res://scripts/systems/boss_practice.gd").new()
        game.add_child(_boss_practice)
        _boss_practice.setup(game)
    if _boss_practice.spawn(id, cell):
        player.swing_arm(1)
    else:
        message.emit(tr("Escolha um piso seco e livre, com espaço de 3×3 e altura de 3 blocos."))


func _use_vehicle_or_animal(stack) -> bool:
    var id: int = stack.id if stack != null else Ids.AIR
    var game: Node = get_parent()
    if id in [Ids.NUT,Ids.SQUIRREL_EGG,Ids.ZOMBIE_EGG,Ids.SKELETON_EGG]:
        if _use_wildlife(id):
            if not creative:
                inventory.consume_from_slot(active_slot(),1)
            player.swing_arm(1)
        elif id == Ids.SQUIRREL_EGG:
            message.emit(tr("Use no tronco de um carvalho com espaço livre a leste."))
        elif id == Ids.NUT:
            message.emit(tr("Escolha um piso livre para a noz."))
        else:
            message.emit(tr("Escolha um chão natural livre, sem teto."))
        return true
    if id == Ids.HG_BOOK:
        game.read_intro()
        return true
    var origin: Vector3 = player.eye_position()
    var facing: Vector3 = -player.head.global_basis.z
    var sight: float = minf(REACH, float(target["dist"])) if not target.is_empty() else REACH
    if id >= Ids.WATER_EGG_FIRST and id < Ids.WATER_EGG_FIRST + Ids.WATER_SPECIES.size():
        var aquatic := game.get_node_or_null("AquaticLife")
        if aquatic != null:
            var warning: String = aquatic.release(id - Ids.WATER_EGG_FIRST, origin, facing, sight)
            if warning.is_empty():
                if not creative:
                    inventory.consume_from_slot(active_slot(), 1)
                player.swing_arm(1)
            else:
                message.emit(warning)
        return true
    var hit: Dictionary = mobs.raycast_mob(origin,facing,sight)
    if hit.get("human",false) and not player.sneaking and not hit.mob.sleeping:
        mobs.village.production.offer(hit.mob)
        return true
    if not hit.is_empty() and mobs.animals.has(hit.mob):
        var animal = hit.mob
        if animal.kind == animal.Kind.BOAT and player.sneaking and id == Ids.AIR and is_instance_valid(animal.boat_passenger):
            if not animal.release_boat_passenger():
                message.emit(tr("Não há espaço livre para o passageiro desembarcar."))
            return true
        if id == Ids.SADDLE and not animal.saddle and ((animal.kind == 3 and not animal.juvenile) or (animal.kind == 5 and animal.dwarf)):
            animal.equip_saddle()
            if not creative:
                inventory.consume_from_slot(active_slot(),1)
            return true
        if (id == Ids.APPLE or id == Ids.BERRIES) and mobs.feed_for_breeding(animal,id,game.play_time):
            if not creative:
                inventory.consume_from_slot(active_slot(),1)
            return true
        if animal.can_ride() and not is_instance_valid(animal.rider):
            if not animal.start_ride(player):
                message.emit(tr("Falta espaço para montar."))
            return true
    var egg: bool = id >= Ids.EGG_FIRST and id < Ids.EGG_FIRST + Ids.EGG_COUNT
    if not egg and not Ids.boat_item(id):
        return false
    var kind: int = id - Ids.EGG_FIRST if egg else 10
    var point: Vector3
    if Ids.boat_item(id) or kind == 9:
        var found: bool = false
        for step in range(1, floori(sight * 8.0) + 1):
            point = origin + facing * (float(step) * 0.125)
            if world.water_contains(point):
                var cell := Vector3i(point.floor())
                if Ids.boat_item(id):
                    # O raio pode alcançar a água por baixo da superfície.
                    # Suba só nesta coluna e só em água contígua.
                    while Ids.is_water(world.get_block(cell.x, cell.y + 1, cell.z)):
                        cell.y += 1
                    point.y = cell.y + Ids.water_height(world.get_block(cell.x, cell.y, cell.z)) - 0.12
                found = true
                break
        if not found:
            if kind == 9:
                message.emit(tr("Mire na água ao usar o ovo do Ness."))
            return true
    else:
        if target.is_empty():
            return true
        point = Vector3(target["pos"] + target["normal"]) + Vector3(0.5,0.01,0.5)
    if not world.is_simulation_active(floori(point.x),floori(point.z)):
        return true
    var young: bool = kind == 5 or (egg and player.sneaking and kind != 4)
    if young and kind == 3:
        kind = 5
    var data := {"persistent":true,"juvenile":young,"growth":game.play_time+120.0}
    if kind == 10:
        data["boat_item"] = id
        data["heading"] = player.rotation.y
    var animal = mobs.spawn_animal(kind,point,data)
    if animal == null:
        message.emit(tr("O Ness precisa de espaço para nadar."))
        return true
    animal.call_nearby()
    if not creative:
        inventory.consume_from_slot(active_slot(),1)
    return true


func _use_bucket(stack) -> bool:
    var fill: bool = stack.id == Ids.BUCKET
    var hit: Dictionary = world.raycast(player.eye_position(), -player.head.global_basis.z, REACH, false, true)
    if hit.is_empty():
        return false
    var cell: Vector3i = hit.pos
    if fill:
        if hit.id != Ids.WATER:
            return false
    else:
        cell += hit.normal
        var old: int = world.get_block(cell.x,cell.y,cell.z)
        if old != Ids.AIR and not Ids.is_flowing_water(old):
            return false
    if not world.is_simulation_active(cell.x,cell.z) or not world.set_block(cell.x,cell.y,cell.z,Ids.AIR if fill else Ids.WATER):
        return false
    stack.id = Ids.WATER_BUCKET if fill else Ids.BUCKET
    inventory.changed.emit()
    return true


func _try_place(s) -> bool:
    var tpos: Vector3i = target["pos"]
    var normal: Vector3i = target["normal"]
    var tid: int = target["id"]
    var pos: Vector3i = tpos + normal
    if (s.id == Ids.WINDMILL and energy_controls_enabled
            and get_parent().energy.device_item(tpos) == Ids.WIND_GENERATOR):
        var grid = get_parent().energy
        if not grid.install_blade(tpos, creative):
            message.emit(tr("Gerador eólico · três pás já instaladas.") if grid.blade_count(tpos) >= 3 else tr("Módulo fora da área ativa."))
            return false
        if not creative:
            inventory.consume_from_slot(active_slot(), 1)
        Sfx.play_block("place", BlockDB.sound_of(Ids.TIMBER), -2.0)
        message.emit(tr("Pás no eixo · %d/3") % grid.blade_count(tpos))
        return true
    var energy_device: bool = energy_controls_enabled and (s.id == Ids.ENERGY_MODULE or ENERGY_PARTS.has(s.id))
    if ENERGY_PARTS.has(s.id) and not energy_controls_enabled:
        return false
    if energy_device:
        var grid = get_parent().energy
        if grid.tracked_count()>=grid.MAX_NODES:
            message.emit(tr("Limite de módulos atingido."))
            return false
    var repair: bool = s.id==Ids.ENERGY_MODULE and energy_controls_enabled and is_instance_valid(get_parent().lighthouse)
    if repair and get_parent().lighthouse.support(tpos)==tid:
        if not world.set_block(tpos.x,tpos.y,tpos.z,Ids.ENERGY_MODULE):
            return false
        if not creative:
            inventory.consume_from_slot(active_slot(),1)
        Sfx.play_block("place",BlockDB.sound_of(Ids.ENERGY_MODULE),-2.0)
        return true
    if energy_device and is_instance_valid(get_parent().lighthouse) and get_parent().lighthouse.support(pos) != Ids.AIR:
        return false
    if s.id==Ids.WINDMILL:
        if not windmills or not windmills.install(tpos,normal,creative):
            message.emit(tr("Use a lateral de um bloco alto. Deixe o giro das quatro pás livre."))
            return false
        if not creative:
            inventory.consume_from_slot(active_slot(),1)
        Sfx.play_block("place",BlockDB.sound_of(Ids.TIMBER),-2.0)
        message.emit(tr("Pás no eixo · %d/4") % windmills.blade_count(tpos))
        return true
    var join_slab: bool = tid == s.id and Ids.is_slab(tid) and normal == Vector3i.UP
    if join_slab and industrial_enabled and get_parent().industry.kit_at(tpos) > 0:
        join_slab = false
    if join_slab or Ids.is_grass_plant(tid) or (s.id == Ids.PETAL and Ids.is_petal(tid)):
        pos = tpos
    var cur: int = world.get_block(pos.x, pos.y, pos.z)
    if (cur != tid if join_slab else cur < 0 or not BlockDB.is_replaceable(cur)):
        return false
    if not world.build_height(pos.y):
        return false
    var is_brewing: bool = brewing_enabled and s.id == Ids.BREWING_STAND
    var machine := Ids.industrial_kind(s.id) if industrial_enabled else ""
    if is_brewing and (not world.is_solid(pos.x, pos.y - 1, pos.z)
            or player.body.intersects_cell(pos.x, pos.y, pos.z)
            or not get_parent().can_place_brewing_station(pos)):
        return false
    if not machine.is_empty() and not get_parent().can_place_industrial(pos):
        return false
    if machine == "plate" and not world.is_solid(pos.x, pos.y - 1, pos.z):
        return false
    var id: int = Ids.POT if is_brewing else (Ids.ENERGY_MODULE if energy_device else s.id)
    if windmills and windmills.reserved(pos):
        return false
    if not machine.is_empty():
        id = get_parent().industry.backing(machine)
    if join_slab:
        id = Ids.STONE if tid == Ids.SLAB else Ids.BUILD_MATERIALS[tid - Ids.SLABS]
    if Ids.is_stair(id):
        var aim := -player.global_basis.z
        var turn := (1 if aim.x > 0 else 3) if absf(aim.x) > absf(aim.z) else (2 if aim.z > 0 else 0)
        id = Ids.turn_stair(id, turn)
    if id == Ids.BED:
        var back: Vector3 = player.global_basis.z
        var dir := Vector3i(signi(roundi(back.x)),0,0) if absf(back.x)>absf(back.z) else Vector3i(0,0,signi(roundi(back.z)))
        var head := pos-dir
        for cell: Vector3i in [pos,head]:
            if not world.is_simulation_active(cell.x,cell.z) or not world.is_solid(cell.x,cell.y-1,cell.z):
                return false
            var old: int = world.get_block(cell.x,cell.y,cell.z)
            if (old != Ids.AIR and not Ids.is_grass_plant(old)) or world.is_solid(cell.x,cell.y+1,cell.z):
                return false
            if player.body.intersects_cell(cell.x,cell.y,cell.z) or mobs.cell_blocked(cell):
                return false
        var previous: int = world.get_block(head.x,head.y,head.z)
        if not world.set_block(head.x,head.y,head.z,Ids.BED):
            return false
        if not world.set_block(pos.x,pos.y,pos.z,Ids.BED_END+Ids.BED_DIR.find(dir)):
            world.set_block(head.x,head.y,head.z,previous)
            return false
    elif id == Ids.PETAL:
        id = Ids.add_petal(cur)
        if id == cur:
            return false
    if machine.is_empty() and id != Ids.BED and BlockDB.is_solid_block(id):
        if player.body.intersects_cell(pos.x, pos.y, pos.z):
            return false
        if mobs != null and mobs.cell_blocked(pos):
            return false
    if id != Ids.BED and not world.supports(id, pos):
        return false
    if Ids.panel_base(id) == Ids.DOOR:
        var high := pos + Vector3i.UP
        if world.get_block(high.x,high.y,high.z) != Ids.AIR or player.body.intersects_cell(high.x,high.y,high.z):
            return false
        if mobs != null and mobs.cell_blocked(high):
            return false
    if Ids.panel_base(id) == Ids.DOOR and absf(player.head.global_basis.z.x) > absf(player.head.global_basis.z.z):
        id = Ids.DOOR_X if id == Ids.DOOR else id + 4
    var placed := id == Ids.BED
    if id == Ids.LONG_GRASS:
        placed = world.place_long_grass(pos)
    elif id != Ids.BED:
        var axis := 0
        if id in Ids.ORIENTABLE_WOOD:
            axis = 1 if normal.x else 2 if normal.z else 0
        placed = world.set_block(pos.x,pos.y,pos.z,id,Callable(),axis)
    if not placed:
        return false
    if energy_device:
        # A face lateral escolhida aponta para fora; do chão, aponta para o jogador.
        var face := normal if normal.y == 0 else Vector3i.ZERO
        if face == Vector3i.ZERO:
            var backward := player.global_basis.z
            face = Vector3i(1 if backward.x > 0.0 else -1, 0, 0) if absf(backward.x) > absf(backward.z) else Vector3i(0, 0, 1 if backward.z > 0.0 else -1)
        var facing: int = [Vector3i.BACK, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.LEFT].find(face)
        if not get_parent().energy.configure_device(pos, int(ENERGY_PARTS.get(s.id, EnergyGrid.WIRE)), facing):
            world.set_block(pos.x, pos.y, pos.z, cur)
            return false
    if is_brewing and not get_parent().register_brewing_station(pos):
        world.set_block(pos.x, pos.y, pos.z, cur)
        return false
    if not machine.is_empty():
        var aim := -player.global_basis.z
        var facing := (1 if aim.x > 0.0 else 3) if absf(aim.x) > absf(aim.z) else (0 if aim.z > 0.0 else 2)
        if not get_parent().industry.register(pos, machine, facing):
            world.set_block(pos.x, pos.y, pos.z, cur)
            return false
    if BlockDB.DOOR_UPPER.has(id):
        world.set_block(pos.x, pos.y+1, pos.z, BlockDB.DOOR_UPPER[id])
    get_parent().count_event("Blocos colocados")
    Sfx.play_block("place", BlockDB.sound_of(id), -2.0)
    if not creative:
        inventory.consume_from_slot(active_slot(), 1)
    return true


func _drop_selected(whole: bool) -> void:
    var s = inventory.get_stack(active_slot())
    if s == null:
        return
    var n: int = s.count if whole else 1
    n = mini(n, s.count)
    var id: int = s.id
    var dur: int = s.durability
    var protection: int = s.protection
    inventory.consume_from_slot(active_slot(), n)
    var dir: Vector3 = -player.head.global_transform.basis.z
    drops.spawn(player.eye_position() + dir * 0.5, id, n, dur, dir * 5.0 + Vector3(0.0, 2.0, 0.0), protection, s.art, s.sharpness, s.feather_falling, s.runes)
