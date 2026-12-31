extends Node3D
## Cena de jogo: monta mundo, jogador e interface; cuida de carregamento, salvamento, morte e saída.

const Ids = preload("res://scripts/core/ids.gd")
const Villages = preload("res://scripts/voxel/villages.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const STORAGE := [Ids.CHEST, Ids.BARREL, Ids.CRATE, Ids.CABINET, Ids.BOOKCASE]
const GOODS := {
    "Ferraria": [Ids.COAL, Ids.IRON_INGOT], "Carpintaria": [Ids.PLANKS, Ids.STICK],
    "Taverna": [Ids.APPLE, Ids.COOKED_MEAT], "Mercado": [Ids.BERRIES, Ids.WOOL],
    "Padaria": [Ids.WHEAT, Ids.APPLE], "Moinho": [Ids.WHEAT, Ids.PLANKS],
    "Torre": [Ids.TORCH, Ids.COAL], "Cais": [Ids.PLANKS, Ids.THREAD],
    "Celeiro": [Ids.WHEAT, Ids.WOOL], "Estábulo": [Ids.APPLE, Ids.WHEAT]
}
const VoxelWorldScript = preload("res://scripts/voxel/voxel_world.gd")
const SunShadows = preload("res://scripts/voxel/ray_shadows.gd")
var _sun_shadows: CompositorEffect
const PlayerScript = preload("res://scripts/player/player_controller.gd")
const DistantSurfaceScript = preload("res://scripts/voxel/distant_surface.gd")
const DebugProfileScript = preload("res://scripts/systems/command_debug.gd")
const WaypointScript = preload("res://scripts/systems/command_waypoint.gd")
const CommandDialogScript = preload("res://scripts/ui/command_dialog.gd")
const ChatScript = preload("res://scripts/ui/command_chat.gd")
const LanDialogScript = preload("res://scripts/ui/lan_dialog.gd")
const TransferConsent = preload("res://scripts/ui/lan_transfer_consent.gd")
const TransferAdmission = preload("res://scripts/network/lan_transfer_admission.gd")
const SpawnCommands = preload("res://scripts/systems/command_spawn.gd")
const WeatherScript = preload("res://scripts/systems/weather.gd")
const CommandLoot = preload("res://scripts/systems/command_loot.gd")
const CommandGameRules = preload("res://scripts/systems/command_game_rules.gd")
const FurnaceScript = preload("res://scripts/systems/furnace.gd")
const EnergyWorldScript = preload("res://scripts/systems/energy_world.gd")
const BrewingStationScript = preload("res://scripts/systems/brewing_station.gd")
const IndustrialWorldScript = preload("res://scripts/systems/industrial_world.gd")
const EnchantmentQuest = preload("res://scripts/systems/enchantment_quest.gd")
const EnchantmentDialogue = preload("res://scripts/systems/enchantment_dialog.gd")
const BREWING_ENTITY_KEY := "brewing_stands"
const ENERGY_ENTITY_KEY := "energy_grid"
const INDUSTRIAL_ENTITY_KEY := "industrial_workshop"
const RAILWAY_ENTITY_KEY := "railway_v1"
const NO_INDUSTRIAL_STORAGE := Vector3i(0, -1, 0)
const ALCHEMICAL_CHARGE := 6
const InventoryScript = preload("res://scripts/player/inventory.gd")
const CommandAdvancement = preload("res://scripts/systems/command_advancement.gd")
const CommandAttribute = preload("res://scripts/systems/command_attribute.gd")
const ExperienceScript = preload("res://scripts/systems/player_experience.gd")
const CommandDataPack = preload("res://scripts/systems/command_datapack.gd")
const CommandSchedule = preload("res://scripts/systems/command_schedule.gd")
var _command_schedule: CommandSchedule
const WorldBorderScript = preload("res://scripts/systems/command_world_border.gd")
var _command_world_border: WorldBorderScript
const EXPERIENCE_SAVE_KEY := "player_experience_v1"
const StatsScript = preload("res://scripts/player/player_stats.gd")
const InteractionScript = preload("res://scripts/player/player_interaction.gd")
const SkyScript = preload("res://scripts/systems/day_night_cycle.gd")
const DropManagerScript = preload("res://scripts/systems/drop_manager.gd")
const MobManagerScript = preload("res://scripts/systems/mob_manager.gd")
const HudScript = preload("res://scripts/ui/hud.gd")
const InvUIScript = preload("res://scripts/ui/inventory_ui.gd")
const PauseScript = preload("res://scripts/ui/pause_menu.gd")
const UI = preload("res://scripts/ui/ui_theme.gd")

const AUTOSAVE_SECONDS := 60.0
const LAN_POSE_INTERVAL := 0.10
const LanAvatarScript = preload("res://scripts/network/lan_avatar.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")
const LAN_BUILD_REACH := 4.75
const LAN_BUILD_INTERVAL_US := 250_000
const LAN_START_PLANKS := 64
const LAN_MAX_PLANKS := 2112
const LAN_POSITION_LIMIT := 1_048_576.0
const LAN_BUILD_DIRS: Array[Vector3i] = [
    Vector3i.DOWN, Vector3i.UP, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK,
]

var world_id: String = ""
var meta: Dictionary = {}
var creative: bool = false
var difficulty: int = 2
var world: Node3D = null
var player: CharacterBody3D = null
var sky: Node3D = null
var interaction: Node = null
var drops: Node3D = null
var mobs: Node3D = null
var hud: Control = null
var inv_ui: Control = null
var pause_menu: Control = null
var inventory = null
var weather: Node3D = null
var stats = null
var energy: Node
var brewing: Node
var industry: Node
var railway: Node3D
var _industrial_storage := NO_INDUSTRIAL_STORAGE
var _enchantment_quest: Dictionary = {}
var _enchantment_popup: AcceptDialog
var _enchantment_provider := ""
var _quest_enabled_movement := false
## Conteúdo dos baús: "x,y,z" -> lista de 27 espaços (pilha ou null).
var chests: Dictionary = {}
var action_stats: Dictionary = {}
var experience: ExperienceScript
var hunger_games: bool = false
var spectator: bool = false
var solo_spectator: bool = false
var command_spectator: bool = false
var _spectator_pos := Vector3.ZERO
var _spectator_yaw := 0.0
var _spectator_pitch := 0.0
var _spectator_camera := 0
var _spectator_restore_flight := false
var _validate_spectator_anchor_on_load := false
var furnaces: Dictionary = {}
var _furnaces_by_chunk := {}
var _active_furnaces := {}
var _furnace_tick: float = 0.0
var started: bool = false
var play_time: float = 0.0

var _env: Environment = null
var _ui_root: Control = null
var _ui_layer: CanvasLayer = null
var _loading: Control = null
var _loading_bar: ProgressBar = null
var _loading_status: Label = null
var _loading_log: float = 0.0
var _loading_elapsed: float = 0.0
var _death: Control = null
var _death_problem: Label
var immediate_respawn_enabled := false
var _immediate_respawn_pending := false
var _start_pos: Vector3 = Vector3.ZERO
var _needs_ground: bool = false
var _spawn_xz: Vector2i = Vector2i.ZERO
var _command_spawn_candidates: Array[Vector3i] = []
var _autosave: float = 0.0
var _periodic_save_paused := false
var _autosave_chunks: Array = []
var _autosave_index := 0
var _autosave_running := false
var _autosave_second_pass := false
var _autosave_had_error := false
var _leaving: bool = false
var _save_failure: ConfirmationDialog
var _craft_recovery: Array = []
# A sessão pode ser encerrada antes desta cena sair. Não volte a salvar se
# o gerenciador desligar a rede durante o retorno ao menu.
var _lan_mode := false
var _lan_build_enabled := false
var _lan_last_build_us := -LAN_BUILD_INTERVAL_US
var _lan_avatar_positions: Dictionary[int, Vector3] = {}
var _lan_avatar_yaws: Dictionary[int, float] = {}
var _lan_profiles: Dictionary = {}
var _lan_planks := LAN_START_PLANKS
var _lan_restoring_position := false
var _lan_avatars: Node3D
var _lan_remote_avatars: Dictionary[int, Node3D] = {}
var _lan_pose_timer: Timer
var distant_surface: Node3D
var chat: Control
var _command_publish_dialog: CanvasLayer
var _command_transfer_panel: TransferConsent
var _command_transfer_attempt: TransferAdmission
var _transfer_epoch := -1
var _transfer_seed := 0
var _transfer_source_peer: MultiplayerPeer
var _transfer_destination: Dictionary = {}
var command_dialog: Control
var mine_encounter: Node3D
var root_grotto: Node3D
var dona_brota_encounter: Node3D
var vitral_encounter: Node3D
var barao_encounter: Node3D
var ferrum_encounter: Node3D
var ardelume_encounter: Node3D
var odran_ritual: Node3D
var odran_encounter: Node3D
var petals
var residents
var windmills
var lighthouse
var lantern_trail: Node3D


# Os atalhos de visita usam Alt para manter a troca de mão e a câmera.
const LANDMARKS := {
    KEY_H: [Vector3(8.5,65.001,25.5),PI,0.0],
    KEY_M: [Vector3(3.5,65.001,25.5),PI/2,.43],
    KEY_P: [Vector3(55.5,58.001,20.5),0.0,-.36],
    KEY_L: [Vector3(56.5,62.001,33.5),-PI/2,.42],
    KEY_C: [Vector3(-46.5,32.001,-16.5),-.48,.04],
    KEY_R: [Vector3(8.5,65.001,11.5),-.095,.10],
    KEY_I: [Vector3(37.5,74.001,10.5),-1.45,-.16],
    KEY_Y: [Vector3(-72.5,32.001,-11.5),2.16,-.10],
    KEY_G: [Vector3(-52.5,32.001,-11.5),PI/2,-.065],
    KEY_V: [Vector3(8.5,128,8.5),-1.31,-.46],
}


func _visit_landmark(code: int) -> bool:
    if code == KEY_N:
        if sky.is_night():
            sky.wake_next_morning(sky.calendar_day)
            sky.time_of_day = .386
        else:
            sky.time_of_day = .92
        sky.update_sky(0.0)
        return true
    if code == KEY_F and creative and not spectator:
        player.flying = not player.flying
        return true
    if not LANDMARKS.has(code):
        return false
    var view: Array = LANDMARKS[code]
    if code == KEY_Y:
        if world.get_block(-73,32,-12) > 0 or world.get_block(-73,33,-12) > 0:
            hud.add_message(tr("Entrada bloqueada. Procure a mina em um mundo novo."),true)
            return true
        hud.add_message(tr("Mina do Sino Partido • Use o botão direito no pedestal."),true)
    if code == KEY_G:
        var floor_id: int = world.get_block(-53,31,-12)
        if floor_id >= 0 and (floor_id != Ids.STONE or world.get_block(-53,32,-12) != Ids.AIR or world.get_block(-53,33,-12) != Ids.AIR or world.get_block(-57,32,-13) != Ids.TIMBER):
            view = [Vector3(-48.5,32.001,-10.5),.278,.228]
        else:
            hud.add_message(tr("A Galeria Perdida • Siga os dormentes até o veio de ouro."),true)
    player.teleport(view[0])
    player.flying = spectator or code == KEY_V
    player.rotation.y = view[1]
    player.head.rotation.x = view[2]
    return true


func _ready() -> void:
    _lan_mode = Game.lan_active()
    _lan_build_enabled = _lan_mode and Lan.lan_build_enabled()
    meta = Game.current_meta
    world_id = Game.current_id
    if world_id == "" or meta.is_empty():
        push_error("Nenhum mundo selecionado; voltando ao menu.")
        Game.call_deferred("return_to_menu")
        return
    var chunk_format: int = SaveManager.chunk_format(meta)
    if chunk_format == 0:
        push_error("Formato de chunks incompatível; o mundo não será aberto.")
        Game.call_deferred("return_to_menu")
        return
    var mode := int(meta.get("mode", Ids.MODE_SURVIVAL))
    hunger_games = mode == Ids.MODE_HG
    solo_spectator = not _lan_mode and mode == Ids.MODE_SPECTATOR
    spectator = solo_spectator or (hunger_games and bool(meta.get("spectator", false)))
    action_stats = meta.get("statistics", {})
    if not _lan_mode and not hunger_games and not solo_spectator:
        experience = ExperienceScript.new()
        experience.restore(meta.get(EXPERIENCE_SAVE_KEY))
        _command_world_border = WorldBorderScript.new()
        _command_world_border.restore(meta.get(WorldBorderScript.SAVE_KEY))
    creative = not _lan_mode and int(meta.get("mode", 0)) == Ids.MODE_CREATIVE
    difficulty = Ids.world_difficulty(meta)
    play_time = float(meta.get("play_time", 0.0))
    if not _lan_mode and not hunger_games and not solo_spectator:
        _command_schedule = CommandSchedule.new()
        # Não restaurar rotinas pendentes em metadados inconsistentes.
        if CommandDataPack.routines_enabled(meta):
            _command_schedule.restore(meta.get(CommandSchedule.SAVE_KEY), play_time)
    get_tree().auto_accept_quit = false
    Settings.render_distance = clampi(int(meta.get("render_distance", Settings.render_distance)), 2, 16)
    if _lan_build_enabled and multiplayer.is_server():
        var state: Variant = SaveManager.load_lan_state(world_id)
        if not state is Dictionary:
            _leaving = true
            push_error("O progresso LAN não pôde ser lido; voltando ao menu.")
            Game.call_deferred("return_to_menu")
            return
        _lan_profiles = state.get("players", {})
    _build_environment()
    var published = Lan.published_terrain_image() if _lan_build_enabled else null
    var recipe := {}
    if published != null:
        var parsed: Variant = JSON.parse_string(published.manifest_bytes().get_string_from_utf8())
        if parsed is Dictionary:
            recipe = parsed
    if _lan_build_enabled and meta.has("lan_baseline_digest") and recipe.is_empty():
        _leaving = true
        push_error("Terreno base da sala publicada ausente; voltando ao menu.")
        Game.call_deferred("return_to_menu")
        return
    _build_world(chunk_format, recipe)
    if _lan_build_enabled and (not world.apply_lan_edits(Lan.terrain_snapshot()) \
            or (published != null and not world.install_ram_terrain_image(published))):
        _leaving = true
        push_error("Edições da sessão LAN inválidas; voltando ao menu.")
        Game.call_deferred("return_to_menu")
        return
    world.set_startup_loading(true)
    _build_player()
    _build_systems()
    _build_ui()
    if _enchantment_enabled():
        _enchantment_quest = EnchantmentQuest.sanitize(meta.get(EnchantmentQuest.SAVE_KEY))
        _sync_enchantment_movement()
    if not _lan_mode and world.cave_layout > 0 and int(meta.get("brocaco_layout", 0)) == 1 and not hunger_games and not solo_spectator:
        mine_encounter = preload("res://scripts/systems/mine_encounter.gd").new()
        add_child(mine_encounter)
        mine_encounter.setup(self)
        player.report_moved_cell = true
    if world.cave_layout > 0 and not hunger_games:
        root_grotto = preload("res://scripts/systems/root_grotto.gd").new()
        add_child(root_grotto)
        root_grotto.setup(self)
        player.report_moved_cell = true
        if not _lan_mode and world.cave_layout == 2 and not solo_spectator:
            dona_brota_encounter = preload("res://scripts/systems/dona_brota_encounter.gd").new()
            add_child(dona_brota_encounter)
            dona_brota_encounter.setup(self)
            if not creative or world.living:
                vitral_encounter = preload("res://scripts/systems/vitral_encounter.gd").new()
                add_child(vitral_encounter)
                vitral_encounter.setup(self)
                ferrum_encounter = preload("res://scripts/systems/ferrum_encounter.gd").new()
                add_child(ferrum_encounter)
                ferrum_encounter.setup(self)
                ardelume_encounter = preload("res://scripts/systems/ardelume_encounter.gd").new()
                add_child(ardelume_encounter)
                ardelume_encounter.setup(self)
                odran_ritual = preload("res://scripts/systems/odran_ritual.gd").new()
                add_child(odran_ritual)
                odran_ritual.setup(self)
                odran_encounter = preload("res://scripts/systems/odran_encounter.gd").new()
                add_child(odran_encounter)
                odran_encounter.setup(self)
                if world.living or world.generator.silent_lakes_layout == 1:
                    barao_encounter = preload("res://scripts/systems/barao_encounter.gd").new()
                    add_child(barao_encounter)
                    barao_encounter.setup(self)
    if _lan_mode:
        _bind_lan_world()
    else:
        _restore_world_entities()
        residents = preload("res://scripts/systems/residents.gd").new()
        petals = preload("res://scripts/systems/cherry_petals.gd").new()
        add_child(residents)
        residents.setup(self)
        add_child(petals)
        petals.setup(self)
        interaction.paintings.setup_village(world)
        world.block_changed.connect(interaction.paintings.support_changed)
        world.block_changed.connect(_on_furnace_block_changed)
        world.block_changed.connect(_storage_changed)
        world.simulation_activated.connect(_set_furnace_activity.bind(true))
        world.simulation_deactivated.connect(_set_furnace_activity.bind(false))
    Settings.changed.connect(_on_settings_changed)
    _on_settings_changed()
    set_gameplay(false)


func _exit_tree() -> void:
    if _sun_shadows != null:
        _sun_shadows.close()
        _sun_shadows = null
    if _lan_mode:
        if is_instance_valid(_lan_pose_timer):
            _lan_pose_timer.stop()
        var transport := get_node_or_null("/root/Lan")
        if is_instance_valid(transport):
            if transport.private_message_received.is_connected(_on_lan_private_message):
                transport.private_message_received.disconnect(_on_lan_private_message)
            if transport.private_message_refused.is_connected(_on_lan_private_refusal):
                transport.private_message_refused.disconnect(_on_lan_private_refusal)
            if transport.team_message_received.is_connected(_on_lan_team_message):
                transport.team_message_received.disconnect(_on_lan_team_message)
            if transport.team_message_refused.is_connected(_on_lan_team_refusal):
                transport.team_message_refused.disconnect(_on_lan_team_refusal)
            if transport.team_operator_changed.is_connected(_on_lan_team_operator_changed):
                transport.team_operator_changed.disconnect(_on_lan_team_operator_changed)
            if transport.team_operator_result.is_connected(_on_lan_team_operator_result):
                transport.team_operator_result.disconnect(_on_lan_team_operator_result)
            if transport.remote_pose.is_connected(_on_lan_remote_pose):
                transport.remote_pose.disconnect(_on_lan_remote_pose)
            if transport.remote_left.is_connected(_on_lan_remote_left):
                transport.remote_left.disconnect(_on_lan_remote_left)
            if transport.terrain_edited.is_connected(_on_lan_terrain_edited):
                transport.terrain_edited.disconnect(_on_lan_terrain_edited)
            if transport.terrain_requested.is_connected(_on_lan_terrain_requested):
                transport.terrain_requested.disconnect(_on_lan_terrain_requested)
            if transport.lan_player_updated.is_connected(_on_lan_player_updated):
                transport.lan_player_updated.disconnect(_on_lan_player_updated)
            if transport.lan_player_departing.is_connected(_on_lan_player_departing):
                transport.lan_player_departing.disconnect(_on_lan_player_departing)
        _lan_remote_avatars.clear()
        _lan_avatar_positions.clear()
        _lan_avatar_yaws.clear()
    if is_inside_tree():
        get_tree().auto_accept_quit = true


# ------------------------------------------------------------------ LAN

func _bind_lan_world() -> void:
    _lan_avatars = Node3D.new()
    _lan_avatars.name = "LanAvatars"
    add_child(_lan_avatars)
    Lan.private_message_received.connect(_on_lan_private_message)
    Lan.private_message_refused.connect(_on_lan_private_refusal)
    Lan.team_message_received.connect(_on_lan_team_message)
    Lan.team_message_refused.connect(_on_lan_team_refusal)
    Lan.team_operator_changed.connect(_on_lan_team_operator_changed)
    Lan.team_operator_result.connect(_on_lan_team_operator_result)
    Lan.remote_pose.connect(_on_lan_remote_pose)
    Lan.remote_left.connect(_on_lan_remote_left)
    if _lan_build_enabled:
        Lan.terrain_edited.connect(_on_lan_terrain_edited)
        Lan.lan_player_updated.connect(_on_lan_player_updated)
        if multiplayer.is_server():
            Lan.terrain_requested.connect(_on_lan_terrain_requested)
            Lan.lan_player_departing.connect(_on_lan_player_departing)
    _lan_pose_timer = Timer.new()
    _lan_pose_timer.name = "LanPoseTimer"
    _lan_pose_timer.wait_time = LAN_POSE_INTERVAL
    _lan_pose_timer.timeout.connect(_send_lan_pose)
    add_child(_lan_pose_timer)


func lan_chat_allowed() -> bool:
    return _lan_mode and started and not _leaving and (lan_admin_allowed() or Lan.local_messages_allowed() or Lan.local_team_chat_allowed())


func _on_lan_private_message(from_id: int, text: String) -> void:
    if _lan_mode and started and not _leaving and is_instance_valid(chat):
        var sender := tr("Anfitrião") if from_id == Lan.HOST_ID else str(from_id)
        chat.record_lan_notice(tr("Privado de %s: %s") % [sender, text])


func _on_lan_private_refusal() -> void:
    if _lan_mode and started and not _leaving and is_instance_valid(chat):
        chat.record_lan_notice(tr("Mensagem privada não encaminhada. Confira /list ou tente novamente."))


func _on_lan_team_message(from_id: int, team_id: String, text: String) -> void:
    if _lan_mode and started and not _leaving and is_instance_valid(chat):
        var sender := tr("Anfitrião") if from_id == Lan.HOST_ID else str(from_id)
        chat.record_lan_notice(tr("Equipe %s · %s: %s") % [team_id, sender, text])


func _on_lan_team_refusal() -> void:
    if _lan_mode and started and not _leaving and is_instance_valid(chat):
        chat.record_lan_notice(tr("Mensagem de equipe indisponível. Confira sua equipe ou tente novamente."))


func _on_lan_team_operator_changed(enabled: bool) -> void:
    if _lan_mode and started and not _leaving and is_instance_valid(chat):
        chat.record_lan_notice(tr("Você recebeu permissão para organizar equipes. Use /help team.") if enabled \
            else tr("Sua permissão para organizar equipes foi revogada."))


func _on_lan_team_operator_result(error: int) -> void:
    if _lan_mode and started and not _leaving and is_instance_valid(chat):
        chat.record_lan_notice(tr("O anfitrião atualizou a equipe.") if error == OK \
            else tr("O anfitrião recusou o pedido. Confira a equipe, o visitante ou sua permissão."))


func _send_lan_pose() -> void:
    if started and not _leaving and is_instance_valid(player):
        Lan.send_pose(player.global_position, player.rotation.y)


func _on_lan_remote_pose(peer_id: int, pose_position: Vector3, yaw: float) -> void:
    if not started or _leaving or peer_id <= 0 or not pose_position.is_finite() or not is_finite(yaw):
        return
    var avatar: Node3D = _lan_remote_avatars.get(peer_id)
    if not is_instance_valid(avatar):
        if not _lan_remote_avatars.has(peer_id) and _lan_remote_avatars.size() >= Lan.MAX_PLAYERS - 1:
            return
        avatar = LanAvatarScript.new()
        avatar.name = "Peer_%d" % peer_id
        avatar.set_meta("lan_peer_id", peer_id)
        avatar.set_peer(peer_id)
        _lan_remote_avatars[peer_id] = avatar
        _lan_avatars.add_child(avatar)
    avatar.set_target(pose_position, yaw)
    if _lan_build_enabled:
        _lan_avatar_positions[peer_id] = pose_position
        _lan_avatar_yaws[peer_id] = yaw


func _on_lan_remote_left(peer_id: int) -> void:
    var avatar: Node3D = _lan_remote_avatars.get(peer_id)
    _lan_remote_avatars.erase(peer_id)
    _lan_avatar_positions.erase(peer_id)
    _lan_avatar_yaws.erase(peer_id)
    if is_instance_valid(avatar):
        _lan_avatars.remove_child(avatar)
        avatar.queue_free()


# ------------------------------------------------------------------ construção LAN

func _lan_build_input(placing: bool) -> void:
    var ray: Dictionary = world.raycast(player.eye_position(), -player.head.global_basis.z, LAN_BUILD_REACH)
    if ray.is_empty():
        return
    var target: Vector3i = ray["pos"]
    if placing:
        var normal: Vector3i = ray["normal"]
        if normal != Vector3i.ZERO and _lan_supports(int(ray["id"])):
            request_lan_build(target + normal, Ids.PLANKS)
    elif int(ray["id"]) == Ids.PLANKS:
        request_lan_build(target, Ids.AIR)


## Em um convidado, true significa apenas que a proposta foi enviada.
## Nunca altera voxels localmente antes da confirmação do anfitrião.
func request_lan_build(cell: Vector3i, id: int) -> bool:
    if not _lan_build_enabled or not started or _leaving or not player.input_enabled:
        return false
    if id not in [Ids.AIR, Ids.PLANKS] or not _lan_edit_reachable(cell, id, player.eye_position()):
        return false
    var now := Time.get_ticks_usec()
    if now - _lan_last_build_us < LAN_BUILD_INTERVAL_US:
        return false
    _lan_last_build_us = now
    if id == Ids.PLANKS and _lan_planks == 0:
        hud.add_message("Sem tábuas para colocar.")
        return false
    if id == Ids.AIR and _lan_planks >= LAN_MAX_PLANKS:
        hud.add_message("Seu estoque de tábuas está cheio.")
        return false
    if not multiplayer.is_server():
        return Lan.request_terrain_edit(cell, id)
    return _commit_lan_build(Lan.HOST_ID, cell, id)


func _on_lan_terrain_requested(peer_id: int, cell: Vector3i, id: int) -> void:
    if not started or _leaving or not multiplayer.is_server() or id not in [Ids.AIR, Ids.PLANKS]:
        return
    var feet: Vector3 = Lan.peer_position(peer_id)
    if feet.is_finite() and (
            _lan_edit_reachable(cell, id, feet + Vector3.UP * PlayerScript.EYE_STAND)
            or _lan_edit_reachable(cell, id, feet + Vector3.UP * PlayerScript.EYE_SNEAK)):
        _commit_lan_build(peer_id, cell, id)


func _lan_edit_reachable(cell: Vector3i, id: int, eye: Vector3) -> bool:
    if not eye.is_finite() or not world.is_lan_cell_loaded(cell):
        return false
    var center := Vector3(cell) + Vector3.ONE * 0.5
    if eye.distance_squared_to(center) > (LAN_BUILD_REACH + 0.9) * (LAN_BUILD_REACH + 0.9):
        return false
    var current: int = world.get_block(cell.x, cell.y, cell.z)
    if id == Ids.AIR:
        if current != Ids.PLANKS or not world.is_lan_edit_at(cell):
            return false
        var hit: Dictionary = world.raycast(eye, center - eye, LAN_BUILD_REACH)
        return hit.get("pos") == cell
    if id != Ids.PLANKS or current != Ids.AIR:
        return false
    # Só um vizinho cúbico com face visível sustenta a nova tábua.
    for step: Vector3i in LAN_BUILD_DIRS:
        var support := cell + step
        if not _lan_supports(world.get_block(support.x, support.y, support.z)):
            continue
        var face := center + Vector3(step) * 0.52
        var hit: Dictionary = world.raycast(eye, face - eye, LAN_BUILD_REACH)
        if hit.get("pos") == support and hit.get("normal") == -step:
            return true
    return false


static func _lan_supports(id: int) -> bool:
    return BlockDB.is_solid_block(id) and BlockDB.shape_of(id) == BlockDB.SHAPE_CUBE


func _commit_lan_build(peer_id: int, cell: Vector3i, id: int) -> bool:
    if not Lan.can_commit_terrain_edit(cell, id):
        return false
    var key: String = Lan.peer_profile_key(peer_id)
    if key.is_empty():
        return false
    var profile := _lan_profile(key)
    var next: int = int(profile["planks"]) + (-1 if id == Ids.PLANKS else 1)
    if next < 0 or next > LAN_MAX_PLANKS:
        if peer_id == Lan.HOST_ID:
            hud.add_message("Sem tábuas para colocar." if next < 0 else "Seu estoque de tábuas está cheio.")
        return false
    if id == Ids.PLANKS:
        if player.body.intersects_cell(cell.x, cell.y, cell.z):
            return false
        # No máximo os 23 pares do lobby; nenhuma varredura por quadro.
        var block_box := AABB(Vector3(cell), Vector3.ONE)
        for feet: Vector3 in _lan_avatar_positions.values():
            var avatar_box := AABB(feet - Vector3(0.3, 0.0, 0.3), Vector3(0.6, 1.8, 0.6))
            if block_box.intersects(avatar_box):
                return false
    var edited: PackedInt32Array = Lan.terrain_snapshot()
    if id == Ids.PLANKS:
        edited.append_array(PackedInt32Array([cell.x, cell.y, cell.z, id]))
    else:
        for i in range(0, edited.size(), 4):
            if edited[i] == cell.x and edited[i + 1] == cell.y and edited[i + 2] == cell.z:
                for _field in range(4):
                    edited.remove_at(i)
                break
    # Uma gravação atômica para o bloco e o estoque pessoal. Sem confirmação
    # em disco, nada muda no mundo ou no inventário.
    profile["planks"] = next
    var profiles := _lan_profiles.duplicate()
    profiles[key] = profile
    if not SaveManager.save_lan_state(world_id, edited, profiles):
        hud.add_message("Não foi possível gravar a edição LAN; o bloco não mudou.")
        return false
    _lan_profiles = profiles
    var committed: bool = Lan.commit_terrain_edit(cell, id)
    if committed:
        Lan.sync_lan_player(peer_id, profile)
        if peer_id == Lan.HOST_ID:
            _on_lan_player_updated(profile)
        else:
            Lan.note_guest_gameplay(peer_id)
    return committed


func _on_lan_terrain_edited(cell: Vector3i, id: int) -> void:
    if not _leaving and not world.apply_lan_edit(cell, id):
        push_error("Falha ao aplicar a edição confirmada da sessão LAN.")


## Quantidade de tábuas pessoal confirmada pelo anfitrião.
func lan_stock() -> int:
    return _lan_planks


func _lan_profile(key: String) -> Dictionary:
    if not _lan_profiles.has(key):
        return {"pos": [], "yaw": 0.0, "planks": LAN_START_PLANKS}
    return _lan_profiles[key].duplicate()


func _on_lan_player_updated(profile: Dictionary) -> void:
    _lan_planks = clampi(int(profile.get("planks", LAN_START_PLANKS)), 0, LAN_MAX_PLANKS)
    if is_instance_valid(hud):
        hud.refresh_mode()


static func _lan_valid_pose(feet: Vector3, yaw: float) -> bool:
    return feet.is_finite() and is_finite(yaw) and absf(feet.x) <= LAN_POSITION_LIMIT \
        and absf(feet.z) <= LAN_POSITION_LIMIT and feet.y >= -8.0 and feet.y <= 256.0


func _lan_profile_with_pose(key: String, feet: Vector3, yaw: float) -> Dictionary:
    var profile := _lan_profile(key)
    if _lan_valid_pose(feet, yaw):
        profile["pos"] = [feet.x, feet.y, feet.z]
        profile["yaw"] = wrapf(yaw, -PI, PI)
    return profile


func _on_lan_player_departing(peer_id: int, key: String, feet: Vector3, yaw: float) -> void:
    if _leaving or not started or key.is_empty() or not multiplayer.is_server() or not _lan_valid_pose(feet, yaw):
        return
    if not _write_lan_departure_pose(peer_id, key, feet, yaw) and is_instance_valid(hud):
        hud.add_message("Não foi possível gravar a última posição de um visitante LAN.")


func _write_lan_departure_pose(peer_id: int, key: String, feet: Vector3, yaw: float) -> bool:
    var profile := _lan_profile_with_pose(key, feet, yaw)
    var profiles := _lan_profiles.duplicate()
    profiles[key] = profile
    if not SaveManager.save_lan_state(world_id, Lan.terrain_snapshot(), profiles):
        return false
    _lan_profiles = profiles
    Lan.sync_lan_player(peer_id, profile)
    return true


func lan_admin_allowed() -> bool:
    return _lan_mode and started and not _leaving and Lan.local_admin_allowed()


func set_lan_idle_timeout(minutes: int) -> bool:
    return lan_admin_allowed() and Lan.set_idle_timeout(minutes, _prepare_lan_kick, _on_lan_idle_result)


func _on_lan_idle_result(peer_id: int, result: int) -> void:
    if not lan_admin_allowed():
        return
    if result == OK:
        hud.add_message(tr("Visitante %d desconectado por inatividade.") % peer_id)
    elif result == ERR_CANT_CREATE:
        hud.add_message(tr("Não foi possível salvar o visitante %d; ele ficou conectado. O prazo só volta com atividade ou nova configuração.") % peer_id, true)


func kick_lan_guest(peer_id: int) -> Error:
    if not lan_admin_allowed():
        return ERR_UNAUTHORIZED
    return Lan.kick_guest(peer_id, _prepare_lan_kick)


func stop_lan_session() -> String:
    if not lan_admin_allowed() or is_instance_valid(_save_failure):
        return tr("Comando indisponível. Use /help.")
    if not save_game():
        return tr("Não foi possível salvar a sessão. Ela continua aberta.")
    var notice := tr("Sessão LAN salva e encerrada.") if _lan_build_enabled else tr("Sessão LAN encerrada.")
    Game.lan_menu_notice = notice
    # _finish_exit marks the world as leaving before Game closes the room,
    # preventing a second checkpoint and extra per-peer departure writes.
    _finish_exit(false)
    return notice


func lan_moderation_allowed() -> bool:
    return lan_admin_allowed() and _lan_build_enabled


func ban_lan_guest(peer_id: int) -> Dictionary:
    if not lan_moderation_allowed():
        return {"error": ERR_UNAUTHORIZED}
    return Lan.ban_guest(peer_id, _prepare_lan_kick, _persist_lan_moderation)


func pardon_lan_guest(receipt: String) -> Error:
    if not lan_moderation_allowed():
        return ERR_UNAUTHORIZED
    return Lan.pardon_guest(receipt, _persist_lan_moderation)


func change_lan_address_ban(address: String, blocked: bool) -> Error:
    if not lan_moderation_allowed():
        return ERR_UNAUTHORIZED
    return Lan.change_address_ban(address, blocked, _prepare_lan_kick)


func change_lan_whitelist(action: String, target: String) -> Dictionary:
    if not lan_moderation_allowed():
        return {"error": ERR_UNAUTHORIZED}
    return Lan.whitelist_change(action, target, _persist_lan_moderation)


func _persist_lan_moderation(state: Dictionary) -> bool:
    return lan_moderation_allowed() and SaveManager.save_lan_moderation(world_id, state)


func _prepare_lan_kick(peer_id: int, key: String, feet: Vector3, yaw: float) -> bool:
    if not lan_admin_allowed() or not _lan_build_enabled or key.is_empty():
        return false
    # A just-admitted visitor may not have sent a pose; its existing profile
    # is already retained and must not be overwritten with an invalid pose.
    if feet == Vector3.INF and is_nan(yaw):
        return true
    return _lan_valid_pose(feet, yaw) and _write_lan_departure_pose(peer_id, key, feet, yaw)


## Checkpoint do anfitrião ao sair da sala. Os convidados nunca gravam o progresso.
func save_lan_session_state() -> bool:
    if not _lan_build_enabled or not multiplayer.is_server() or not started:
        return true
    var profiles := _lan_profiles.duplicate()
    profiles["host"] = _lan_profile_with_pose("host", player.global_position, player.rotation.y)
    for peer_id: int in Lan.active_peer_ids():
        var key: String = Lan.peer_profile_key(peer_id)
        var feet: Vector3 = _lan_avatar_positions.get(peer_id, Vector3.INF)
        var yaw: float = _lan_avatar_yaws.get(peer_id, NAN)
        if not key.is_empty() and _lan_valid_pose(feet, yaw):
            profiles[key] = _lan_profile_with_pose(key, feet, yaw)
    if not SaveManager.save_lan_state(world_id, Lan.terrain_snapshot(), profiles):
        return false
    _lan_profiles = profiles
    return true


# ------------------------------------------------------------------ montagem

func _build_environment() -> void:
    _env = Environment.new()
    _env.background_mode = Environment.BG_COLOR
    _env.background_color = Color(0.5, 0.72, 0.96)
    var we := WorldEnvironment.new()
    we.environment = _env
    add_child(we)


func command_world_border_get_diameter() -> float:
    return WorldBorderScript.DEFAULT_DIAMETER if _command_world_border == null else _command_world_border.diameter


func command_world_border_set_diameter(value: float) -> bool:
    return _command_world_border != null and _command_world_border.set_diameter(value)


func command_world_border_set_center(value: Vector2) -> bool:
    return _command_world_border != null and _command_world_border.set_center(value)


func _build_world(chunk_format: int, published_recipe: Dictionary = {}) -> void:
    world = VoxelWorldScript.new()
    world.name = "VoxelWorld"
    add_child(world)
    var published := not published_recipe.is_empty()
    var generation := published_recipe if published else meta
    var terrain_path := "" if published else SaveManager.world_path(world_id)
    var lake_flag: Variant = generation.get("silent_lakes_layout")
    var lake_layout := int(chunk_format == 1 and not hunger_games
        and typeof(lake_flag) in [TYPE_INT, TYPE_FLOAT] and lake_flag == 1)
    var house_flag: Variant = generation.get("enchanter_layout")
    var house_layout := int(chunk_format == 1 and (published or not _lan_mode) and not hunger_games
        and typeof(house_flag) in [TYPE_INT, TYPE_FLOAT] and house_flag == 1)
    var farm_flag: Variant = generation.get("farm_water_layout")
    var farm_layout := int(chunk_format == 1 and (published or not _lan_mode) and not hunger_games
        and typeof(farm_flag) in [TYPE_INT, TYPE_FLOAT] and farm_flag == 1)
    world.living = not _lan_mode and not hunger_games and int(meta.get("living_layout",0))==1
    if world.living and int(meta.get("living_regions",0))==1:
        world.region_chunks = 64 if float(meta.get("biome_scale",1.0))>=1.5 else 32
    if not _lan_mode:
        world.wood_axes = meta.get_or_add("wood_axes",{})
    world.setup(int(meta["seed"]), terrain_path, Settings.render_distance,
        Settings.quality > 0, float(generation.get("biome_scale", 1.0)), int(generation.get("biome_layout", 1)) < 2,
        int(generation.get("cave_layout", 0)), chunk_format, lake_layout, house_layout, farm_layout)
    if DisplayServer.get_name() != "headless":
        world.enable_terrain_occlusion()
    if not _lan_mode and not hunger_games and not solo_spectator:
        world.restore_biome_columns(meta.get(VoxelWorldScript.BIOME_COLUMNS_SAVE_KEY))


func _build_player() -> void:
    stats = StatsScript.new()
    stats.enabled = not _lan_mode and not creative and not spectator
    if experience != null:
        var saved_speed: Variant = meta.get(CommandAttribute.SAVE_KEY)
        if typeof(saved_speed) in [TYPE_FLOAT, TYPE_INT]:
            stats.set_command_movement_speed(float(saved_speed))
    inventory = InventoryScript.new()
    player = PlayerScript.new()
    player.name = "Player"
    player.world = world
    player.body.movement_border = _command_world_border
    player.inventory = inventory
    player.spectator = spectator
    player.flying = spectator
    player.teleported.connect(world.chunk_priority.reset)
    add_child(player)
    player.stats = stats
    player.creative = creative
    var saved = meta.get("spawn", null)
    if saved is Array and saved.size() >= 2:
        _spawn_xz = Vector2i(int(saved[0]), int(saved[1]))
    else:
        _spawn_xz = world.generator.find_spawn()
        meta["spawn"] = [_spawn_xz.x, _spawn_xz.y]
    var pdata = {} if _lan_mode else meta.get("player", {})
    _needs_ground = true
    _start_pos = Vector3(float(_spawn_xz.x) + 0.5, 100.0, float(_spawn_xz.y) + 0.5)
    if _lan_mode and not multiplayer.is_server():
        # O visitante procura chão ao lado do mesmo patamar, sem sobrepor
        # sua câmera ao avatar do anfitrião na maioria dos terrenos.
        _start_pos.x += 2.0
    if _lan_build_enabled:
        var profile: Dictionary = Lan.lan_initial_player()
        _on_lan_player_updated(profile)
        var saved_pos: Variant = profile.get("pos")
        var yaw := float(profile.get("yaw", 0.0))
        if saved_pos is Array and saved_pos.size() == 3:
            var feet := Vector3(float(saved_pos[0]), float(saved_pos[1]), float(saved_pos[2]))
            if _lan_valid_pose(feet, yaw):
                _lan_restoring_position = true
                _needs_ground = false
                _start_pos = feet
                player.rotation.y = wrapf(yaw, -PI, PI)
    if pdata is Dictionary:
        var inv_data = pdata.get("inventory", [])
        if inv_data is Array:
            inventory.deserialize(inv_data)
        inventory.furnace_heat = float(pdata.get("heat", 0.0))
        var recovery = pdata.get("craft_recovery", [])
        if recovery is Array:
            _craft_recovery = recovery
        if pdata.has("pos") and not bool(pdata.get("dead", false)):
            var p: Array = pdata["pos"]
            _start_pos = Vector3(float(p[0]), float(p[1]), float(p[2]))
            _validate_spectator_anchor_on_load = not _lan_mode and not hunger_games and not solo_spectator and pdata.get("validate_spectator_anchor", false) == true
            _needs_ground = false
            player.rotation.y = float(pdata.get("yaw", 0.0))
            player.head.rotation.x = float(pdata.get("pitch", 0.0))
            stats.health = clampf(float(pdata.get("health", 20.0)), 1.0, 20.0)
            stats.hunger = clampf(float(pdata.get("hunger", 20.0)), 0.0, 20.0)
            stats.air = clampf(float(pdata.get("air", 10.0)), 0.0, 10.0)
            if not _lan_mode and not hunger_games:
                stats.restore_brewing_effects(pdata.get("brewing_effects"))
                if not solo_spectator:
                    stats.restore_command_effects(pdata.get("command_effects"))
            player.flying = spectator or (bool(pdata.get("flying", false)) and creative)
    if world.living and not solo_spectator and not meta.get("market_welcome",false):
        inventory.add_item(Ids.COPPER_INGOT,2)
        meta["market_welcome"] = true
    if _needs_ground:
        _select_command_spawn(bool(pdata.get("dead", false)) if pdata is Dictionary else false)
    player.teleport(_start_pos)
    if world.living and (not pdata is Dictionary or not pdata.has("pos")):
        player.rotation.y = -0.095
        player.head.rotation.x = 0.10
    player.frozen = true
    world.focus = _start_pos


func _build_systems() -> void:
    sky = SkyScript.new()
    sky.name = "Sky"
    add_child(sky)
    sky.time_of_day = float(meta.get("time_of_day", 0.3))
    if not _lan_mode and not hunger_games and not solo_spectator:
        sky.restore_calendar(meta.get(SkyScript.CALENDAR_SAVE_KEY))
    sky.day_length = Settings.day_length_min * 60.0
    sky.setup(world, player.camera, _env)
    if world.living:
        var life := preload("res://scripts/living/life.gd").new()
        add_child(life)
        life.setup(world, player.camera, sky)
        var water_sound := preload("res://scripts/living/water_sound.gd").new()
        water_sound.name = "WaterSound"
        add_child(water_sound)
        water_sound.setup(self)
        var meadow := preload("res://scripts/living/meadow.gd").new()
        add_child(meadow)
        meadow.setup(self)
    if not _lan_mode and not hunger_games:
        var aquatic := preload("res://scripts/living/aquatic_life.gd").new()
        aquatic.name = "AquaticLife"
        add_child(aquatic)
        aquatic.setup(self)
    weather = WeatherScript.new()
    weather.name = "Weather"
    if _lan_mode:
        # Neve e raios podem editar voxels. Ficam fora do MVP LAN.
        weather.process_mode = Node.PROCESS_MODE_DISABLED
    add_child(weather)
    weather.setup(self, int(meta["seed"]))
    # O HUD observa o sinal picked, mas em LAN não há conexão do
    # gerenciador com o mapa; chamadas de spawn não criam entidades.
    drops = DropManagerScript.new()
    drops.name = "Drops"
    add_child(drops)
    if not _lan_mode:
        drops.connect_world(world)
        drops.player = null if solo_spectator else player
        drops.inventory = inventory
        mobs = MobManagerScript.new()
        mobs.name = "Mobs"
        add_child(mobs)
        mobs.setup(world, player, drops, sky, difficulty)
        if not hunger_games and not solo_spectator:
            CommandGameRules.restore(self)
            var saved_player: Variant = meta.get("player")
            if immediate_respawn_enabled and saved_player is Dictionary and saved_player.get("dead") == true:
                # A checkpoint taken during death/loading still needs safe
                # revalidation. Restore the pending transition, not a death event.
                _immediate_respawn_pending = true
                stats.dead = true
                stats.health = 0.0
    interaction = InteractionScript.new()
    interaction.add_child(interaction.paintings)
    interaction.name = "Interaction"
    if _lan_mode:
        # Inclui ataque segurado entre ticks, uso, descarte e hotbar.
        interaction.process_mode = Node.PROCESS_MODE_DISABLED
    add_child(interaction)
    interaction.setup(world, player, inventory, stats, drops, mobs, creative)
    var pdata = {} if _lan_mode else meta.get("player", {})
    if pdata is Dictionary:
        interaction.select(clampi(int(pdata.get("selected", 0)), 0, 8))
        interaction.set_active_hand(int(pdata.get("active_hand", Settings.preferred_hand)))
    interaction.open_ui.connect(_on_open_ui)
    player.footstep.connect(func(snd: String) -> void: Sfx.play_step(snd))
    player.splash.connect(func() -> void: Sfx.play("splash", -4.0))
    player.jumped.connect(func():
        count_event("Saltos")
        Sfx.play("jump", -7.0))
    if not _lan_mode:
        if not solo_spectator:
            player.water_entered.connect(func(point: Vector3): mobs.try_lake_monster(point, play_time))
        drops.picked.connect(func(_item: int, n: int): count_event("Itens recolhidos", n))
    player.hurt.connect(func() -> void: Sfx.play("hurt", -4.0))
    stats.died.connect(_on_died)


func _build_ui() -> void:
    _ui_layer = CanvasLayer.new()
    _ui_layer.layer = 10
    add_child(_ui_layer)
    _ui_root = Control.new()
    _ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _ui_layer.add_child(_ui_root)
    get_viewport().size_changed.connect(_resize_game_ui)
    _resize_game_ui()
    hud = HudScript.new()
    _ui_root.add_child(hud)
    hud.setup(self)
    if not hunger_games:
        windmills = preload("res://scripts/systems/windmills.gd").new()
        add_child(windmills)
        windmills.setup(self)
        if not _lan_mode:
            interaction.windmills = windmills
    if world.living:
        lantern_trail = preload("res://scripts/living/lantern_trail.gd").new()
        add_child(lantern_trail)
        lantern_trail.setup(self)
    if _lan_mode:
        hud.refresh_mode()
    world.storage_warning.connect(hud.add_message)
    inv_ui = InvUIScript.new()
    _ui_root.add_child(inv_ui)
    inv_ui.setup(self)
    inv_ui.closed.connect(_on_inventory_closed)
    pause_menu = PauseScript.new()
    if _lan_mode:
        pause_menu.lan_explore = true
        pause_menu.lan_session_hint = Game.lan_session_hint
    _ui_root.add_child(pause_menu)
    pause_menu.difficulty_changed.connect(set_difficulty)
    pause_menu.statistics_requested.connect(_open_statistics)
    pause_menu.skin_changed.connect(func(profile): player.apply_skin(profile))
    pause_menu.resume_requested.connect(_resume)
    pause_menu.save_menu_requested.connect(_leave_to_menu)
    pause_menu.save_quit_requested.connect(_leave_quit)
    _build_loading()
    _build_death()
    command_dialog = CommandDialogScript.new()
    _ui_root.add_child(command_dialog)
    command_dialog.anchor_left = 0.5
    command_dialog.anchor_right = 0.5
    command_dialog.anchor_top = 0.10
    command_dialog.anchor_bottom = 0.10
    command_dialog.dismissed.connect(_close_command_dialog)
    _layout_command_dialog()
    chat = ChatScript.new()
    _ui_root.add_child(chat)
    chat.setup(self)
    UI.place(chat, 0.0, 1.0, 20.0, -322.0, 590.0, -110.0)
    chat.closed.connect(_on_chat_closed)


func _resize_game_ui() -> void:
    _ui_root.size = get_viewport().get_visible_rect().size
    _layout_command_dialog()


func _layout_command_dialog() -> void:
    if command_dialog == null:
        return
    var half_width := minf(260.0, maxf(120.0, _ui_root.size.x * 0.5 - 12.0))
    command_dialog.offset_left = -half_width
    command_dialog.offset_right = half_width


func _close_command_dialog() -> void:
    command_dialog.dismiss()
    if started and not chat.visible and not _death.visible and not _leaving and not inv_ui.visible and not pause_menu.visible:
        set_gameplay(true)


func _full_rect_color(c: Color) -> ColorRect:
    var r := ColorRect.new()
    r.color = c
    r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    return r


func _build_loading() -> void:
    _loading = Control.new()
    _loading.theme = UI.get_theme()
    _loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _loading.add_child(_full_rect_color(Color("#201912")))
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 14)
    UI.place(box, 0.5, 0.5, -240.0, -70.0, 240.0, 70.0)
    var t: Label = UI.label("Gerando o mundo...", 28, UI.AMBER)
    t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    box.add_child(t)
    _loading_bar = ProgressBar.new()
    _loading_bar.max_value = 100.0
    _loading_bar.show_percentage = true
    _loading_bar.custom_minimum_size = Vector2(480.0, 20.0)
    box.add_child(_loading_bar)
    var sub: Label = UI.label(tr("%s · semente %d") % [str(meta.get("name", "")), int(meta.get("seed", 0))], 15, UI.TEXT_DIM)
    sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    box.add_child(sub)
    _loading_status = UI.label("Preparando chunks...", 14, UI.TEXT_DIM)
    _loading_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    box.add_child(_loading_status)
    var cancel: Button = UI.button("Voltar ao menu", 220.0, 38.0)
    cancel.pressed.connect(_leave_to_menu)
    box.add_child(cancel)
    _loading.add_child(box)
    _ui_root.add_child(_loading)


func _build_death() -> void:
    _death = Control.new()
    _death.theme = UI.get_theme()
    _death.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _death.visible = false
    _death.add_child(_full_rect_color(Color(0.35, 0.02, 0.02, 0.68)))
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 14)
    UI.place(box, 0.5, 0.5, -190.0, -120.0, 190.0, 120.0)
    var t: Label = UI.outlined(UI.label("Você morreu!", 46, UI.DANGER), 8)
    t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    box.add_child(t)
    var b1: Button = UI.button("Reaparecer", 320.0, 48.0)
    b1.pressed.connect(_respawn)
    box.add_child(b1)
    var b2: Button = UI.button("Voltar ao menu principal", 320.0, 48.0)
    b2.pressed.connect(_leave_to_menu)
    box.add_child(b2)
    _death_problem = UI.label("Nenhum ponto de retorno seguro foi encontrado.", 15, UI.TEXT)
    _death_problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _death_problem.hide()
    box.add_child(_death_problem)
    _death.add_child(box)
    _ui_root.add_child(_death)


# ------------------------------------------------------------------ laço principal

func set_gameplay(on: bool) -> void:
    player.input_enabled = on
    if not on and is_instance_valid(interaction):
        interaction.cancel_pending_input()
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
    if _leaving or world == null:
        return
    world.focus = player.global_position if started else _start_pos
    if not started:
        _loading_elapsed += delta
        _loading_log += delta
        _check_ready()
        return
    world.chunk_priority.record(player.global_position, delta)
    if _sun_shadows != null:
        var sun: Vector3 = sky.solar_direction()
        var strength := smoothstep(.02,.28,sun.y)*(1.0-clampf(sky.cloud_cover,0.0,1.0))
        _sun_shadows.sync(world,player.camera,Vector4(sun.x,sun.y,sun.z,strength))
    if _lan_mode:
        sky.underwater = player.head_in_water
        return
    _tick_furnaces(delta)
    if not command_spectator:
        play_time += delta
        stats.tick(delta, difficulty)
        if _command_schedule != null:
            _command_schedule.tick(self)
    sky.underwater = player.head_in_water
    if _autosave_running:
        _advance_autosave()
        return
    if _periodic_save_paused:
        return
    _autosave += delta
    if _autosave >= AUTOSAVE_SECONDS:
        _autosave = 0.0
        _autosave_chunks = world.modified_chunk_keys()
        _autosave_index = 0
        _autosave_second_pass = false
        _autosave_had_error = false
        _autosave_running = true
        _advance_autosave()


func command_periodic_save(enabled: bool) -> String:
    if _lan_mode or hunger_games or spectator or not started or _leaving or stats.dead:
        return tr("Comando indisponível. Use /help.")
    if not enabled and _autosave_running:
        return tr("Há um salvamento periódico em andamento. Tente de novo quando terminar.")
    var paused := not enabled
    if _periodic_save_paused != paused:
        _periodic_save_paused = paused
        _autosave = 0.0
    if enabled:
        return tr("Salvamentos periódicos ativos nesta sessão.")
    return tr("Salvamentos periódicos pausados nesta sessão. O salvamento manual e ao sair continuam ativos.")


func _advance_autosave() -> void:
    if _autosave_index < _autosave_chunks.size():
        var key: Vector2i = _autosave_chunks[_autosave_index]
        _autosave_index += 1
        if not world.save_modified_chunk(key):
            _autosave_had_error = true
        return
    if _autosave_had_error:
        # Um arquivo ruim não impede os demais chunks de chegar ao disco;
        # deixamos o problemático sujo e não anunciamos um checkpoint completo.
        _finish_autosave(false)
        return
    if world.has_unsaved_chunks():
        if _autosave_second_pass:
            _finish_autosave(false)
            return
        # Edições feitas enquanto a fila andava têm uma segunda passagem
        # limitada; não regrava em laço se água/neve continuarem mexendo.
        _autosave_second_pass = true
        _autosave_chunks = world.modified_chunk_keys()
        _autosave_index = 0
        return
    # Sem terreno pendente, o caminho usual publica o jogador e entidades.
    _finish_autosave(save_game())


func _cancel_autosave() -> void:
    _autosave_running = false
    _autosave_chunks.clear()
    _autosave_index = 0


func _finish_autosave(ok: bool) -> void:
    _cancel_autosave()
    if ok:
        hud.add_message("Jogo salvo.")
    else:
        hud.add_message("Não foi possível salvar tudo. O jogo vai tentar novamente.")


## Espera os chunks ao redor do ponto de partida e então libera o jogador.
func _check_ready() -> void:
    if world.loading_error != "":
        _loading_status.text = world.loading_error
        return
    var prog: float = world.area_progress(_start_pos, 1)
    _loading_status.text = tr("%d / %d chunks") % [roundi(prog * 9.0), 9]
    if _loading_log >= 5.0:
        _loading_log = 0.0
        print("[Cuboterra] Carregamento %.0fs: %s" % [_loading_elapsed, world.debug_counts()])
    if _loading_elapsed >= 60.0 and prog < 1.0:
        _loading_status.text += "\n" + tr("Demorando mais que o esperado. Consulte a aba Saída.")
    _loading_bar.value = prog * 100.0
    if prog < 1.0:
        return
    if _lan_restoring_position:
        _lan_restoring_position = false
        if player.body.overlaps(world, _start_pos):
            # Outro participante pode ter erguido uma parede no ponto salvo.
            # Reencontre o chão local; se não houver espaço, volte ao spawn.
            _resolve_ground_spawn()
            if player.body.overlaps(world, _start_pos):
                _start_pos = Vector3(float(_spawn_xz.x) + 0.5, 100.0, float(_spawn_xz.y) + 0.5)
                _needs_ground = true
                _loading_elapsed = 0.0
                return
    if not _command_spawn_candidates.is_empty():
        var point: Vector3i = _command_spawn_candidates.pop_front()
        if not SpawnCommands.is_safe(world, player.body, point):
            _needs_ground = _command_spawn_candidates.is_empty()
            _start_pos = _legacy_spawn_position() if _needs_ground else SpawnCommands.feet(_command_spawn_candidates.front())
            _loading_elapsed = 0.0
            return
        _command_spawn_candidates.clear()
    if _validate_spectator_anchor_on_load:
        _validate_spectator_anchor_on_load = false
        if not _safe_spectator_anchor(_start_pos, false):
            _start_pos = _legacy_spawn_position()
            _needs_ground = true
            _loading_elapsed = 0.0
            return
    if _needs_ground and not _resolve_ground_spawn(_immediate_respawn_pending):
        # If every native fallback was invalidated by edits, don't release a
        # living player into water/solids or start an automatic death loop.
        _immediate_respawn_pending = false
        started = true
        world.set_startup_loading(false)
        _loading.hide()
        _death_problem.show()
        _death.show()
        return
    if hunger_games and not bool(meta.get("hg_structure",false)):
        _build_hg_start()
    player.teleport(_start_pos)
    if _immediate_respawn_pending:
        stats.reset()
        _immediate_respawn_pending = false
    if spectator:
        player.flying = true
        stats.enabled = false
    player.frozen = false
    started = true
    if _lan_mode:
        _lan_pose_timer.start()
        if not Game.lan_status_message.is_empty():
            hud.add_message(Game.lan_status_message)
        if _lan_build_enabled:
            hud.add_message("Construção LAN: direito coloca tábua; esquerdo remove tábuas da sessão.")
        else:
            hud.add_message("Exploração LAN: edição, combates, inventário e comandos desativados.")
    else:
        mobs.request_population()
    for raw in _craft_recovery:
        inv_ui._return_stack(inventory.unpack_slot(raw))
    _craft_recovery.clear()
    world.set_startup_loading(false)
    if world.living and mine_encounter != null:
        mine_encounter._on_player_cell(player.global_position)
    if root_grotto != null:
        root_grotto.start_at(player.global_position)
    if distant_surface == null:
        distant_surface = DistantSurfaceScript.new()
        distant_surface.setup(world, player.camera)
        add_child(distant_surface)
    print("[Cuboterra] Mundo pronto.")
    _loading.visible = false
    set_gameplay(true)


func _legacy_spawn_position() -> Vector3:
    return Vector3(float(_spawn_xz.x) + 0.5, 100.0, float(_spawn_xz.y) + 0.5)


func _select_command_spawn(use_personal: bool) -> void:
    _command_spawn_candidates.clear()
    if _lan_mode or hunger_games or solo_spectator:
        return
    _command_spawn_candidates = SpawnCommands.candidates(meta, use_personal)
    if not _command_spawn_candidates.is_empty():
        _start_pos = SpawnCommands.feet(_command_spawn_candidates.front())
        _needs_ground = false


func _resolve_ground_spawn(require_safe := false) -> bool:
    var x: int = floori(_start_pos.x)
    var z: int = floori(_start_pos.z)
    for r in range(0, 7):
        for dz in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if maxi(absi(dx), absi(dz)) != r:
                    continue
                var gy: int = world.find_standing_y(x + dx, z + dz)
                var point := Vector3i(x + dx, gy, z + dz)
                if gy >= 0 and (not require_safe or (gy <= SpawnCommands.MAX_Y and SpawnCommands.is_safe(world, player.body, point))):
                    _start_pos = SpawnCommands.feet(point)
                    _needs_ground = false
                    return true
    if require_safe:
        return false
    var g2: int = world.ground_y(x, z)
    _start_pos = Vector3(float(x) + 0.5, float(maxi(g2, 60)) + 1.5, float(z) + 0.5)
    _needs_ground = false
    return true


func _input(event: InputEvent) -> void:
    if not _leaving and is_instance_valid(_command_transfer_attempt) and event.is_action_pressed("pause"):
        _end_command_transfer(_command_transfer_attempt)
        hud.add_message(tr("Troca cancelada. Você continua na sala atual."), true)
        get_viewport().set_input_as_handled()
        return
    if not started or _death.visible or _leaving or pause_menu.visible or is_instance_valid(_command_publish_dialog) or is_instance_valid(_command_transfer_panel):
        return
    if interaction.resting_head.y >= 0:
        return
    if inv_ui.visible and inv_ui.searching() and event is InputEventKey:
        return
    if chat.visible:
        if chat.handle_key(event):
            get_viewport().set_input_as_handled()
        return
    var key := event as InputEventKey
    var slash: bool = key != null and key.pressed and not key.echo and (key.unicode == 47 or key.keycode == KEY_SLASH or key.physical_keycode == KEY_SLASH or key.keycode == KEY_KP_DIVIDE)
    if command_dialog.visible:
        if event.is_action_pressed("pause"):
            _close_command_dialog()
            get_viewport().set_input_as_handled()
            return
        if not slash and not event.is_action_pressed("command_chat"):
            return
    if key and key.pressed and not key.echo and key.keycode == KEY_J and not key.alt_pressed \
            and not Settings.bindings.values().has(KEY_J) and lantern_trail and player.input_enabled and not inv_ui.visible and not spectator:
        get_viewport().set_input_as_handled()
        lantern_trail.open()
        return
    if key and key.pressed and not key.echo and key.alt_pressed and not inv_ui.visible \
            and world.living and (creative or solo_spectator) and _visit_landmark(key.keycode):
        get_viewport().set_input_as_handled()
        return
    if _lan_build_enabled and (event.is_action_pressed("use") or event.is_action_pressed("attack")):
        get_viewport().set_input_as_handled()
        _lan_build_input(event.is_action_pressed("use"))
        return
    if player.seated and not inv_ui.visible and (event.is_action_pressed("jump") or event.is_action_pressed("crouch") or event.is_action_pressed("use")):
        player.stand_up()
        get_viewport().set_input_as_handled()
        return
    if _lan_mode and (event.is_action_pressed("interact") or ((slash or event.is_action_pressed("command_chat")) and not lan_chat_allowed())):
        get_viewport().set_input_as_handled()
        return
    if not inv_ui.visible and (event.is_action_pressed("command_chat") or slash):
        get_viewport().set_input_as_handled()
        set_gameplay(false)
        chat.open("/" if slash else "")
        return
    if not inv_ui.visible and is_instance_valid(player.mount) and event.is_action_pressed("crouch"):
        player.dismount()
        get_viewport().set_input_as_handled()
        return
    if not spectator and event.is_action_pressed("interact"):
        get_viewport().set_input_as_handled()
        if inv_ui.visible:
            inv_ui.close()
        elif is_instance_valid(player.mount) and player.mount.saddle:
            _on_open_ui(inv_ui.MODE_MOUNT, Vector3i.ZERO)
        else:
            _on_open_ui(0, Vector3i.ZERO)
        return
    if event.is_action_pressed("camera_view") and not inv_ui.visible:
        get_viewport().set_input_as_handled()
        player.cycle_camera()
        return
    if event.is_action_pressed("pause"):
        get_viewport().set_input_as_handled()
        if inv_ui.visible:
            inv_ui.close()
        else:
            _pause()


func _pause() -> void:
    set_gameplay(false)
    # Pausar menus só congela a entrada local em LAN; a rede segue ativa.
    if not _lan_mode:
        get_tree().paused = true
    pause_menu.difficulty_option.select(difficulty)
    pause_menu.difficulty_option.disabled = _lan_mode or solo_spectator or (hunger_games and not spectator)
    pause_menu.open()


func _resume() -> void:
    pause_menu.close()
    get_tree().paused = false
    set_gameplay(true)


func _on_open_ui(kind: int, pos: Vector3i) -> void:
    if _lan_mode or solo_spectator or inv_ui.visible or pause_menu.visible or _death.visible or command_dialog.visible:
        return
    set_gameplay(false)
    _industrial_storage = pos if kind in [BlockDB.ACT_CHEST, inv_ui.MODE_DISPENSER] else NO_INDUSTRIAL_STORAGE
    inv_ui.open(kind, pos)
    if kind == 2:
        count_event("Fornalhas abertas")
    elif kind == 3:
        count_event("Baús abertos")
    Sfx.play("open", -6.0)


func _on_inventory_closed() -> void:
    var storage := _industrial_storage
    _industrial_storage = NO_INDUSTRIAL_STORAGE
    if storage != NO_INDUSTRIAL_STORAGE and is_instance_valid(industry) and not _leaving:
        industry.wake_near(storage)
    if started and not _death.visible and not _immediate_respawn_pending:
        set_gameplay(true)


func _on_chat_closed() -> void:
    if started and not _death.visible and not _immediate_respawn_pending and not _leaving and not command_dialog.visible \
            and not is_instance_valid(_command_publish_dialog) and not is_instance_valid(_command_transfer_panel):
        set_gameplay(true)


func command_transfer_available() -> bool:
    return started and _lan_mode and _lan_build_enabled and not _leaving and not hunger_games \
        and not spectator and not _death.visible and not pause_menu.visible and not inv_ui.visible \
        and Game.guest_transfer_epoch(self) >= 0


func command_open_transfer() -> Error:
    if not command_transfer_available():
        return ERR_UNAUTHORIZED
    if is_instance_valid(_command_transfer_panel) or is_instance_valid(_command_transfer_attempt):
        return ERR_BUSY
    _transfer_epoch = Game.guest_transfer_epoch(self)
    _transfer_source_peer = multiplayer.multiplayer_peer
    var panel := TransferConsent.new()
    _command_transfer_panel = panel
    panel.consent_granted.connect(_on_transfer_consent)
    panel.consent_declined.connect(_dispose_transfer_panel)
    add_child(panel)
    set_gameplay(false)
    var result := panel.present()
    if result != OK:
        _dispose_transfer_panel()
    return result


func _dispose_transfer_panel() -> void:
    if is_instance_valid(_command_transfer_panel):
        _command_transfer_panel.queue_free()
        _command_transfer_panel = null
    if not _leaving and not chat.visible and not _death.visible and not pause_menu.visible:
        set_gameplay(true)


func _on_transfer_consent(address: String, port: int, invite: String) -> void:
    _dispose_transfer_panel()
    if chat.visible:
        chat.close()
    if not command_transfer_available():
        return
    var attempt := TransferAdmission.new()
    _command_transfer_attempt = attempt
    attempt.preview_ready.connect(_on_transfer_preview.bind(attempt), CONNECT_DEFERRED)
    attempt.offer_received.connect(_on_transfer_offer.bind(attempt), CONNECT_DEFERRED)
    attempt.failed.connect(_on_transfer_failed.bind(attempt), CONNECT_DEFERRED)
    add_child(attempt)
    var status := Game.begin_guest_transfer(self, attempt, _transfer_epoch, address, port, invite)
    if status != OK:
        _on_transfer_failed("", attempt)
        return
    hud.add_message(tr("Verificando a sala LAN de destino… Esc cancela."), true)


func _on_transfer_preview(seed_value: int, attempt: TransferAdmission) -> void:
    if _command_transfer_attempt != attempt or _leaving:
        return
    _transfer_seed = seed_value
    _transfer_destination = Game.prepare_guest_transfer(self, _transfer_epoch, seed_value)
    if _transfer_destination.is_empty() or attempt.commit_ready_destination() != OK:
        _on_transfer_failed("", attempt)


func _on_transfer_offer(seed_value: int, attempt: TransferAdmission) -> void:
    if _command_transfer_attempt != attempt or _leaving:
        return
    if seed_value != _transfer_seed or Game.finish_guest_transfer(self, attempt, _transfer_epoch,
            seed_value, _transfer_source_peer, _transfer_destination) != OK:
        _on_transfer_failed("", attempt)


func _on_transfer_failed(_private_reason: String, attempt: TransferAdmission) -> void:
    if _command_transfer_attempt != attempt:
        return
    _end_command_transfer(attempt)
    if not _leaving:
        hud.add_message(tr("A troca não foi concluída. Confira se o convite já foi usado neste destino. A sala atual continua aberta."), true)


func _end_command_transfer(attempt: TransferAdmission) -> void:
    _command_transfer_attempt = null
    _transfer_destination = {}
    _transfer_source_peer = null
    if is_instance_valid(attempt):
        attempt.cancel()
        attempt.queue_free()


func command_publish_available() -> bool:
    return started and not _lan_mode and not hunger_games and not spectator and not _leaving \
        and not stats.dead and not inv_ui.visible and not pause_menu.visible and not command_dialog.visible \
        and not is_instance_valid(_command_publish_dialog)


func command_open_publish(port: int) -> bool:
    if not command_publish_available() or port < 1 or port > LanDialogScript.MAX_PORT:
        return false
    var panel := LanDialogScript.new()
    panel.host_only = true
    panel.initial_port = port
    panel.before_host = _save_before_publish
    panel.publish_host = _start_current_world_lan
    panel.process_mode = Node.PROCESS_MODE_ALWAYS
    panel.closed.connect(_on_command_publish_closed)
    _command_publish_dialog = panel
    set_gameplay(false)
    get_tree().paused = true
    add_child(panel)
    return true


func _start_current_world_lan(port: int, bind_address: String, player_limit: int) -> Error:
    if not is_instance_valid(_command_publish_dialog) or _leaving or _lan_mode or not get_tree().paused:
        return ERR_UNAUTHORIZED
    return Game.host_current_lan_world(self, port, bind_address, player_limit)


func _save_before_publish() -> bool:
    return not _leaving and not _lan_mode and save_game()


func _on_command_publish_closed() -> void:
    _command_publish_dialog = null
    if not _leaving:
        get_tree().paused = false
        if not chat.visible and not _death.visible and not _immediate_respawn_pending:
            set_gameplay(true)


func set_difficulty(level: int) -> void:
    if _lan_mode or solo_spectator or (hunger_games and not spectator) or level < 0 or level >= Ids.DIFFICULTY_NAMES.size():
        return
    difficulty = level
    mobs.set_level(level)
    if not creative:
        hud.refresh_mode()


func command_change_mode(mode: int) -> String:
    if _lan_mode or hunger_games or not started or _leaving or stats.dead or (solo_spectator and not command_spectator):
        return tr("Comando indisponível. Use /help.")
    if mode == Ids.MODE_SPECTATOR:
        if command_spectator:
            return tr("Modo: %s.") % tr("Espectador")
        if is_instance_valid(mobs.encounter_actor) or is_instance_valid(mobs.practice_actor):
            return tr("Encerre o encontro com o chefe antes de entrar no modo espectador.")
        if player.frozen or player.seated or is_instance_valid(player.mount) or not _safe_spectator_anchor(player.global_position):
            return tr("Fique de pé em piso seco e livre antes de entrar no modo espectador.")
        command_dialog.dismiss()
        WaypointScript.clear(self)
        DebugProfileScript.cancel(self)
        _spectator_pos = player.global_position
        _spectator_yaw = player.rotation.y
        _spectator_pitch = player.head.rotation.x
        _spectator_camera = player.camera_view
        _spectator_restore_flight = player.flying
        command_spectator = true
        solo_spectator = true
        spectator = true
        world.contacts.remove(player.body)
        interaction.cancel_pending_input()
        stats.enabled = false
        if is_instance_valid(industry):
            industry.actor_moved(_spectator_pos, false)
        player.set_command_spectator_view(true, 0)
        player.teleport(_spectator_pos)
        hud.refresh_spectator_mode()
        return tr("Modo: %s.") % tr("Espectador")
    if mode not in [Ids.MODE_SURVIVAL, Ids.MODE_CREATIVE]:
        return tr("Comando indisponível. Use /help.")
    if command_spectator:
        if not _safe_spectator_anchor(_spectator_pos):
            return tr("Volte para perto do ponto de entrada (%.1f, %.1f, %.1f). O piso precisa estar carregado, seco e desobstruído.") % [_spectator_pos.x, _spectator_pos.y, _spectator_pos.z]
        command_spectator = false
        solo_spectator = false
        spectator = false
        player.set_command_spectator_view(false, _spectator_camera)
        player.rotation.y = _spectator_yaw
        player.head.rotation.x = _spectator_pitch
        player.teleport(_spectator_pos)
        set_command_mode(mode == Ids.MODE_CREATIVE)
        player.flying = creative and _spectator_restore_flight
        hud.refresh_spectator_mode()
    else:
        set_command_mode(mode == Ids.MODE_CREATIVE)
    return tr("Modo: %s.") % tr("Criativo" if creative else "Sobrevivência")


func _safe_spectator_anchor(at: Vector3, require_active: bool = true) -> bool:
    if not at.is_finite() or not world.build_height(floori(at.y)):
        return false
    # Use the standing body regardless of whether the player was crouching.
    var body = player.body
    var original_height: float = body.height
    body.height = 1.8
    var safe := _spectator_clear(body, at, require_active)
    body.height = original_height
    return safe


func _spectator_clear(body, at: Vector3, require_active: bool) -> bool:
    for x in range(floori(at.x - body.half_w), floori(at.x + body.half_w) + 1):
        for z in range(floori(at.z - body.half_w), floori(at.z + body.half_w) + 1):
            var ch = world.chunks.get(Vector2i(x >> 4, z >> 4))
            if ch == null or ch.state != 1 or ch.storage_error != OK or (require_active and not ch.simulating):
                return false
            for y in range(floori(at.y - .06), ceili(at.y + body.height)):
                if Ids.is_water(world.get_block(x, y, z)):
                    return false
                if require_active and y >= floori(at.y + .001) and mobs.cell_blocked(Vector3i(x, y, z)):
                    return false
    if body.overlaps(world, at) or not body.overlaps(world, at - Vector3.UP * .06):
        return false
    return world.contacts.contact(body, at) == null


func set_command_mode(enable_creative: bool) -> void:
    if _lan_mode or hunger_games or solo_spectator:
        return
    creative = enable_creative
    meta["mode"] = Ids.MODE_CREATIVE if creative else Ids.MODE_SURVIVAL
    stats.enabled = not creative
    player.creative = creative
    interaction.creative = creative
    if not creative:
        interaction.stop_boss_practice()
    mobs.request_population()
    if not creative:
        player.flying = false
    hud.refresh_stats()
    hud.refresh_mode()


func _on_settings_changed() -> void:
    if world == null or player == null:
        return
    player.refresh_hand_atlas()
    if Settings.ray_tracing and SunShadows.supported() and _sun_shadows == null:
        _sun_shadows = SunShadows.new()
        player.camera.compositor = Compositor.new()
        player.camera.compositor.compositor_effects = [_sun_shadows]
    elif not Settings.ray_tracing and _sun_shadows != null:
        player.camera.compositor = null
        _sun_shadows.close()
        _sun_shadows = null
    world.set_render_distance(Settings.render_distance)
    world.set_render_pace(Settings.render_pace)
    world.use_ao = Settings.quality > 0
    var far: float = float(world.render_distance + 2) * 16.0 * 1.6 + 60.0
    if distant_surface == null:
        player.camera.far = far
    sky.day_length = Settings.day_length_min * 60.0


# ------------------------------------------------------------------ morte e reaparecimento

func _on_died() -> void:
    command_dialog.dismiss()
    DebugProfileScript.cancel(self)
    player.stand_up()
    Sfx.play("death")
    count_event("Mortes")
    if hunger_games:
        spectator = true
        player.spectator = true
        player.dismount()
        player.flying = true
        stats.enabled = false
        if inv_ui.visible:
            inv_ui.close()
        set_gameplay(true)
        hud.add_message("Você agora é espectador.")
        save_game()
        return
    _immediate_respawn_pending = immediate_respawn_enabled and started and not _leaving and not _lan_mode and not solo_spectator and not spectator
    if chat.visible:
        chat.close()
    if inv_ui.visible:
        inv_ui.close()
    set_gameplay(false)
    if _immediate_respawn_pending:
        player.frozen = true
        # All death listeners and the damage/command stack must run before
        # loading a respawn; some listeners still clean up their encounter.
        _begin_immediate_respawn.call_deferred()
    else:
        _death.visible = true


func _begin_immediate_respawn() -> void:
    if not _immediate_respawn_pending or not started or _leaving or not stats.dead:
        return
    if interaction.resting_head.y >= 0:
        # The bed transition still owns the camera/pose. Let its one-shot
        # cleanup complete before teleporting so it cannot unlock input.
        interaction.rest_finished.connect(_begin_immediate_respawn, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
        return
    player.dismount()
    player.sneaking = false
    player.body.height = PlayerScript.STANDING_HEIGHT
    _respawn()


func _respawn() -> void:
    if _death_problem.visible and immediate_respawn_enabled:
        # The retry button may revalidate a changed spawn, but never
        # bypass automatic respawn safety checks after an explicit failure.
        _immediate_respawn_pending = true
    _death.visible = false
    _death_problem.hide()
    if not _immediate_respawn_pending:
        stats.reset()
    player.flying = false
    player.frozen = true
    started = false
    if _lan_mode:
        _lan_pose_timer.stop()
    _loading_elapsed = 0.0
    _loading_log = 0.0
    world.set_startup_loading(true)
    _needs_ground = true
    _start_pos = _legacy_spawn_position()
    _select_command_spawn(true)
    _loading.visible = true
    if is_instance_valid(mobs):
        mobs.clear_all()
    set_gameplay(false)


# ------------------------------------------------------------------ baús

func count_event(key: String, by: int = 1) -> void:
    if _lan_mode:
        return
    action_stats[key] = int(action_stats.get(key,0)) + by
    CommandAdvancement.on_event(self, key, by)
    if key == "Chefes derrotados" and by == 1:
        award_experience(25)


func award_experience(points: int) -> void:
    # Only real, ordinary solo survival actions earn XP. Creative commands
    # still work, but Creative actions don't feed progression.
    if experience != null and not creative and not spectator and stats != null and not stats.dead:
        experience.award(points)


func _open_statistics() -> void:
    var popup := AcceptDialog.new()
    popup.name = "WorldStatistics"
    popup.theme = UI.get_theme()
    popup.title = tr("Estatísticas")
    popup.ok_button_text = tr("Voltar")
    var column := VBoxContainer.new()
    popup.add_child(column)
    UI.banner(column,"Estatísticas",53)
    column.add_child(UI.label(tr("Tempo de jogo: %s") % UI.format_duration(int(play_time)),17,UI.MOSS))
    var scroll := ScrollContainer.new()
    scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    scroll.follow_focus = true
    column.add_child(scroll)
    var rows := VBoxContainer.new()
    rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    scroll.add_child(rows)
    var counters := {"Blocos quebrados":61,"Blocos colocados":19,"Itens recolhidos":33,
        "Itens fabricados":29,"Criaturas abatidas":70,"Saltos":135,"Mortes":82}
    for caption: String in counters:
        UI.stat(rows,tr(caption),str(int(action_stats.get(caption,0))),counters[caption])
    if world.living and not solo_spectator:
        var cove = preload("res://scripts/living/cove.gd")
        UI.stat(rows,tr("Rota das Lanternas"),"%d / 3" % cove.count(int(meta.get("lanterns",0))),28,UI.MOSS)
        UI.stat(rows,tr("Enseada das Tartarugas"),"%d / 3" % cove.count(int(meta.get("turtles",0))),27,UI.MOSS)
    if not _lan_mode and not hunger_games and (not solo_spectator or command_spectator):
        var advancements := CommandAdvancement.read(meta)
        UI.stat(rows,tr("Avanços"),"%d / %d" % [advancements.size(),CommandAdvancement.NAMES.size()],51,UI.AMBER)
        for id: String in CommandAdvancement.NAMES:
            var done := advancements.has(id)
            UI.stat(rows,tr(CommandAdvancement.NAMES[id]),tr("Concluído") if done else tr("Pendente"),-1,UI.MOSS if done else UI.TEXT_DIM)
    var extras := UI.button("Detalhes",160,34)
    extras.toggle_mode = true
    extras.focus_mode = Control.FOCUS_ALL
    rows.add_child(extras)
    var details := VBoxContainer.new()
    rows.add_child(details)
    details.hide()
    for caption in ["Fornalhas abertas","Itens fundidos","Baús abertos","Filhotes nascidos"]:
        UI.stat(details,tr(caption),str(int(action_stats.get(caption,0))))
    extras.toggled.connect(func(on: bool):
        details.visible = on
        if on:
            scroll.set_deferred("scroll_vertical",10000))
    popup.process_mode = Node.PROCESS_MODE_ALWAYS
    add_child(popup)
    popup.confirmed.connect(popup.queue_free)
    popup.canceled.connect(popup.queue_free)
    popup.popup_centered_clamped(Vector2i(550,650),.90)


func _open_popup(popup: AcceptDialog) -> void:
    popup.process_mode = Node.PROCESS_MODE_ALWAYS
    add_child(popup)
    popup.confirmed.connect(popup.queue_free)
    popup.canceled.connect(popup.queue_free)
    popup.popup_centered(Vector2i(480,420))


func _enchantment_enabled() -> bool:
    return not _lan_mode and not hunger_games and int(meta.get("mode", Ids.MODE_SURVIVAL)) == Ids.MODE_SURVIVAL


func open_enchanter_dialog(actor: Node3D) -> bool:
    if not started or _leaving or not _enchantment_enabled() or not player.input_enabled \
            or not is_instance_valid(actor) or not actor.is_enchanter() or actor.sleeping \
            or not actor.visible or actor._flee > 0.0 or not is_finite(actor.hp) or actor.hp <= 0.0 \
            or player.global_position.distance_squared_to(actor.global_position) > 6.5 * 6.5 \
            or is_instance_valid(_enchantment_popup):
        return false
    var popup := EnchantmentDialogue.new()
    _enchantment_popup = popup
    _enchantment_provider = actor.enchanter
    popup.title = "%s · %s" % [actor.who.full_name, actor.who.job]
    popup.quest_accepted.connect(_accept_enchantment_quest)
    popup.book_selected.connect(_claim_enchantment_book)
    popup.confirmed.connect(_close_enchanter_dialog)
    popup.canceled.connect(_close_enchanter_dialog)
    popup.close_requested.connect(_close_enchanter_dialog)
    add_child(popup)
    _refresh_enchanter_dialog()
    set_gameplay(false)
    get_tree().paused = true
    popup.popup_centered(Vector2i(520, 260))
    _play_enchanter_greeting(actor)
    return true


func _play_enchanter_greeting(actor: Node3D) -> void:
    Sfx.play_effect_at(actor.enchanter + "_talk", actor.global_position + Vector3.UP * 1.2,
        actor.get_instance_id(), -8.0, 1.0, 10.0)


func _enchantment_biome(at: Vector3) -> int:
    if not at.is_finite():
        return -1
    var x := floori(at.x)
    var z := floori(at.z)
    return world.generator.column(x, z).y if world.is_simulation_active(x, z) else -1


func _accept_enchantment_quest() -> void:
    if not is_instance_valid(_enchantment_popup):
        return
    var biome := _enchantment_biome(player.global_position)
    if EnchantmentQuest.start(_enchantment_quest, biome, _enchantment_provider):
        meta[EnchantmentQuest.SAVE_KEY] = EnchantmentQuest.sanitize(_enchantment_quest)
        _sync_enchantment_movement()
        var notice := "Missão aceita. O bioma atual não conta." if _enchantment_provider == "cleric" else "Missão aceita."
        _refresh_enchanter_dialog(notice)
    else:
        _refresh_enchanter_dialog("A missão não pôde começar aqui. Tente quando o terreno estiver carregado.")


func _claim_enchantment_book(book: int) -> void:
    if not is_instance_valid(_enchantment_popup):
        return
    if not EnchantmentQuest.claim(_enchantment_quest, book, inventory, _enchantment_provider):
        _refresh_enchanter_dialog("Não foi possível entregar o livro. A recompensa continua disponível.")
        return
    meta[EnchantmentQuest.SAVE_KEY] = EnchantmentQuest.sanitize(_enchantment_quest)
    _sync_enchantment_movement()
    _refresh_enchanter_dialog("", true)


func _refresh_enchanter_dialog(notice: String = "", delivered: bool = false) -> void:
    var active: bool = EnchantmentQuest.is_active(_enchantment_quest)
    var owner: String = EnchantmentQuest.provider_for(_enchantment_quest)
    var other := _enchantment_provider_name(owner) if active and owner != _enchantment_provider else ""
    var options: Array[int] = EnchantmentQuest.reward_options(_enchantment_provider)
    var first: int = options[0] if not options.is_empty() else 0
    var second: int = options[1] if options.size() > 1 else 0
    _enchantment_popup.show_state(active, EnchantmentQuest.is_ready(_enchantment_quest),
        EnchantmentQuest.progress(_enchantment_quest), EnchantmentQuest.target_count(_enchantment_quest),
        EnchantmentQuest.description(_enchantment_provider), first, second,
        EnchantmentQuest.can_claim(_enchantment_quest, first, inventory, _enchantment_provider),
        EnchantmentQuest.can_claim(_enchantment_quest, second, inventory, _enchantment_provider),
        other, notice, delivered)


static func _enchantment_provider_name(provider: String) -> String:
    match provider:
        "mage": return "Mago"
        "witch": return "Bruxa do pântano"
        _: return "Clérigo"


func _close_enchanter_dialog() -> void:
    if not is_instance_valid(_enchantment_popup):
        return
    var popup := _enchantment_popup
    _enchantment_popup = null
    _enchantment_provider = ""
    popup.hide()
    popup.queue_free()
    get_tree().paused = false
    if started and not _leaving and not stats.dead:
        set_gameplay(true)


func _sync_enchantment_movement() -> void:
    var active: bool = EnchantmentQuest.is_active(_enchantment_quest) and not EnchantmentQuest.is_ready(_enchantment_quest)
    var connected: bool = player.moved_cell.is_connected(_on_enchantment_moved)
    if active and not connected:
        _quest_enabled_movement = not player.report_moved_cell
        player.report_moved_cell = true
        player.moved_cell.connect(_on_enchantment_moved)
    elif not active and connected:
        # Outros sistemas usam moved_cell; retire apenas nosso próprio callback.
        player.moved_cell.disconnect(_on_enchantment_moved)
        if _quest_enabled_movement and player.moved_cell.get_connections().is_empty():
            player.report_moved_cell = false
        _quest_enabled_movement = false


func _on_enchantment_moved(at: Vector3) -> void:
    if not started or _leaving or command_spectator:
        return
    var biome := _enchantment_biome(at)
    var provider: String = EnchantmentQuest.provider_for(_enchantment_quest)
    var in_swamp_water: bool = (provider == "witch" and biome == Ids.BIOME_SWAMP
        and world.water_contains(at + Vector3.UP * 0.08))
    if not EnchantmentQuest.observe(_enchantment_quest, biome, Vector3i(at.floor()), in_swamp_water):
        return
    var teacher := _enchantment_provider_name(provider)
    if EnchantmentQuest.is_ready(_enchantment_quest):
        hud.add_message(tr("Missão concluída. Volte ao mesmo tipo de especialista: %s.") % tr(teacher))
        _sync_enchantment_movement()
    else:
        hud.add_message(tr("Missão · %s: %d/%d.") % [
            tr(teacher), EnchantmentQuest.progress(_enchantment_quest), EnchantmentQuest.target_count(_enchantment_quest)
        ])


func open_trade(actor, item: int, title: String, price: int) -> void:
    var question := tr("Comprar uma unidade de %s?\nPreço em lingotes de cobre: %d\nNa mochila: %d") % [title,price,inventory.count_of(Ids.COPPER_INGOT)]
    confirm_service(actor,question,"Comprar",residents.production.buy.bind(actor,item))


func confirm_service(actor, question: String, action: String, transaction: Callable) -> void:
    var dialog := ConfirmationDialog.new()
    dialog.theme = UI.get_theme()
    dialog.title = actor.who.full_name + " · " + tr(actor.who.job)
    dialog.dialog_text = question
    dialog.ok_button_text = action
    dialog.cancel_button_text = tr("Voltar")
    dialog.process_mode = Node.PROCESS_MODE_ALWAYS
    add_child(dialog)
    set_gameplay(false)
    get_tree().paused = true
    var finish := func(purchase: bool):
        if dialog.is_queued_for_deletion():
            return
        dialog.hide()
        dialog.queue_free()
        get_tree().paused = false
        set_gameplay(true)
        if purchase:
            hud.add_message(transaction.call())
    dialog.confirmed.connect(finish.bind(true))
    dialog.canceled.connect(finish.bind(false))
    dialog.popup_centered(Vector2i(410,180))


func read_intro() -> void:
    set_gameplay(false)
    var popup := AcceptDialog.new()
    popup.theme = UI.get_theme()
    popup.title = tr("Hunger Games · Guia do sobrevivente")
    popup.dialog_text = tr("Você começa com suprimentos perto do baú central. Explore, fabrique e sobreviva. A primeira morte encerra a participação e transforma você em espectador. Durante a partida, os comandos ficam fechados.")
    popup.confirmed.connect(func(): set_gameplay(true))
    popup.canceled.connect(func(): set_gameplay(true))
    _open_popup(popup)


func _build_hg_start() -> void:
    var p := Vector3i(_start_pos.floor())
    p.y = mini(118, p.y + 2)
    for z in range(-4,5):
        for x in range(-4,5):
            world.set_block(p.x+x,p.y-1,p.z+z,Ids.POLISHED_STONE if absi(x)==4 or absi(z)==4 else Ids.PLANKS)
            for y in range(3):
                world.set_block(p.x+x,p.y+y,p.z+z,Ids.AIR)
    for x in [-4,4]:
        for z in [-4,4]:
            for y in range(3):
                world.set_block(p.x+x,p.y+y,p.z+z,Ids.LOG_OAK)
            world.set_block(p.x+x,p.y+3,p.z+z,Ids.TORCH)
    world.set_block(p.x,p.y,p.z,Ids.CHEST)
    var supplies: Array = get_chest_slots(p)
    var stack_class = load("res://scripts/player/item_stack.gd")
    for i in range(5):
        supplies[i] = stack_class.new([Ids.HG_BOOK,Ids.APPLE,Ids.PICK_WOOD,Ids.TORCH,Ids.SWORD_WOOD][i],[1,3,1,5,1][i])
    _start_pos = Vector3(p) + Vector3(2.5,0.03,0.5)
    meta["hg_structure"] = true
    save_game.call_deferred()


func _storage_changed(pos: Vector3i, previous: int, current: int) -> void:
    if previous in STORAGE:
        spill_chest(pos, previous)
    if current in STORAGE:
        # Recipientes colocados manualmente começam vazios, inclusive no mesmo lugar.
        var empty: Array = []
        empty.resize(27)
        chests["%d,%d,%d" % [pos.x,pos.y,pos.z]] = empty


func get_chest_slots(pos: Vector3i, original: int = -1) -> Array:
    var key: String = "%d,%d,%d" % [pos.x, pos.y, pos.z]
    if not chests.has(key):
        var arr: Array = []
        arr.resize(27)
        var block: int = original if original >= 0 else world.get_block(pos.x,pos.y,pos.z)
        if block in STORAGE:
            var role := Villages.new().storage_role(world.generator, pos, block)
            if not role.is_empty():
                var goods: Array = GOODS.get(role, CommandLoot.HOUSEHOLD_GOODS)
                var rng := RandomNumberGenerator.new()
                rng.seed = hash([world.seed_value, pos, block])
                arr = CommandLoot.village_slots(rng, goods, block == Ids.CHEST)
        chests[key] = arr
    return chests[key]


## Solta no mundo o conteúdo de um baú que foi quebrado.
func spill_chest(pos: Vector3i, previous: int = -1) -> void:
    var key: String = "%d,%d,%d" % [pos.x, pos.y, pos.z]
    var arr := get_chest_slots(pos, previous)
    inv_ui.storage_removed(arr)
    for s in arr:
        if s != null:
            drops.spawn(Vector3(float(pos.x) + 0.5, float(pos.y) + 0.5, float(pos.z) + 0.5), s.id, s.count, s.durability, Vector3.ZERO, s.protection, s.art, s.sharpness, s.feather_falling, s.runes)
    chests.erase(key)


func get_furnace(pos: Vector3i):
    if not furnaces.has(pos):
        furnaces[pos] = FurnaceScript.new()
        var key := Vector2i(pos.x >> 4, pos.z >> 4)
        if not _furnaces_by_chunk.has(key):
            _furnaces_by_chunk[key] = {}
        _furnaces_by_chunk[key][pos] = true
    return furnaces[pos]


func _set_furnace_activity(key: Vector2i, active: bool) -> void:
    if _furnaces_by_chunk.has(key):
        for pos in _furnaces_by_chunk[key]:
            if active:
                wake_furnace(pos)
            else:
                _active_furnaces.erase(pos)


func wake_furnace(pos: Vector3i) -> void:
    if furnaces.has(pos) and world.is_simulation_active(pos.x, pos.z) and world.get_block(pos.x, pos.y, pos.z) == Ids.FURNACE:
        _active_furnaces[pos] = furnaces[pos]


func _tick_furnaces(delta: float) -> void:
    if _active_furnaces.is_empty():
        return
    _furnace_tick += delta
    if _furnace_tick < 0.20:
        return
    var elapsed: float = _furnace_tick
    _furnace_tick = 0.0
    for pos: Vector3i in _active_furnaces.keys():
        var furnace = _active_furnaces[pos]
        if furnace.advance(elapsed):
            count_event("Itens fundidos")
        elif furnace.fuel_left <= 0.0 and furnace.progress <= 0.0:
            _active_furnaces.erase(pos)
    if inv_ui.visible:
        inv_ui.refresh_furnace()


func _push_transport(at: Vector3, motion: Vector3) -> void:
    if is_instance_valid(railway):
        railway.push(at, motion)
    if is_instance_valid(mobs):
        mobs.push_boats(at, motion)


func _on_furnace_block_changed(pos: Vector3i, previous: int, current: int) -> void:
    if previous != Ids.FURNACE or current == Ids.FURNACE or not furnaces.has(pos):
        return
    for stack in furnaces[pos].slots:
        if stack != null:
            drops.spawn(Vector3(pos) + Vector3.ONE * 0.5, stack.id, stack.count, stack.durability, Vector3.ZERO, stack.protection, stack.art, stack.sharpness, stack.feather_falling, stack.runes)
    _active_furnaces.erase(pos)
    var key := Vector2i(pos.x >> 4, pos.z >> 4)
    _furnaces_by_chunk[key].erase(pos)
    if _furnaces_by_chunk[key].is_empty():
        _furnaces_by_chunk.erase(key)
    furnaces.erase(pos)


func _world_entities_to_dict(restore := {}) -> Dictionary:
    var out: Dictionary = {}
    if is_instance_valid(energy):
        var grid: Dictionary = energy.save_state()
        if not grid.get("nodes", []).is_empty():
            out[ENERGY_ENTITY_KEY] = grid
    if is_instance_valid(brewing):
        var stations: Dictionary = brewing.save_state()
        if not stations.get("cells", []).is_empty():
            out[BREWING_ENTITY_KEY] = stations
    if is_instance_valid(industry):
        var workshop: Dictionary = industry.save_state()
        if not workshop.get("cells", []).is_empty():
            out[INDUSTRIAL_ENTITY_KEY] = workshop
    if is_instance_valid(railway):
        var train_data: Dictionary = railway.save_state()
        if not train_data.rails.is_empty() or not train_data.carts.is_empty():
            out[RAILWAY_ENTITY_KEY] = train_data
    for key in chests:
        var arr: Array = chests[key]
        var packed: Array = []
        for s in arr:
            packed.append(inventory.pack_slot(s))
        if not restore.is_empty() and is_same(restore.slots,arr):
            packed[restore.index] = inventory.pack_slot(restore.stack)
        out[str(key)] = {"type": 3, "slots": packed}
    for pos: Vector3i in furnaces:
        out["%d,%d,%d" % [pos.x, pos.y, pos.z]] = furnaces[pos].serialize(inventory)
    interaction.paintings.save_to(out)
    mobs.apiary.save_to(out)
    var guardians: Array = mobs.saved_guardians()
    for i in range(guardians.size()):
        out["guard-%d" % i] = guardians[i]
    return out


func _restore_world_entities() -> void:
    var ents: Dictionary = SaveManager.load_entities(world_id)
    if not _lan_mode and not hunger_games:
        railway = preload("res://scripts/systems/railway.gd").new()
        railway.name = "Railway"
        add_child(railway)
        var tracks: Variant = ents.get(RAILWAY_ENTITY_KEY, {})
        railway.setup(self, tracks if tracks is Dictionary else {})
        player.transport_push = _push_transport
        var saved_grid: Variant = ents.get(ENERGY_ENTITY_KEY)
        energy = EnergyWorldScript.new()
        energy.name = "EnergyGrid"
        add_child(energy)
        energy.setup(world, saved_grid if saved_grid is Dictionary else {}, weather)
        if world.living:
            lighthouse = preload("res://scripts/living/lighthouse.gd").new()
            add_child(lighthouse)
            lighthouse.setup(self)
        interaction.energy_controls_enabled = true
        interaction.energy_configuration_requested.connect(cycle_energy_module)
        interaction.alchemical_charge_requested.connect(charge_energy_alchemically)
        var saved_brewing: Variant = ents.get(BREWING_ENTITY_KEY)
        brewing = BrewingStationScript.new()
        brewing.name = "BrewingStations"
        add_child(brewing)
        brewing.setup(world, saved_brewing if saved_brewing is Dictionary else {})
        brewing.menu_closed.connect(_on_brewing_menu_closed)
        interaction.brewing_enabled = true
        var saved_workshop: Variant = ents.get(INDUSTRIAL_ENTITY_KEY)
        industry = IndustrialWorldScript.new()
        industry.name = "IndustrialWorkshop"
        add_child(industry)
        industry.setup(self, world, energy, saved_workshop if saved_workshop is Dictionary else {})
        world.water_wash_wire = _water_wash_wire
        industry.menu_closed.connect(_on_brewing_menu_closed)
        interaction.industrial_enabled = true
        player.report_moved_cell = true
        player.moved_cell.connect(_on_industrial_moved)
        player.jumped.connect(func(): industry.actor_moved(player.global_position, false))
        player.landed.connect(func(_distance: float): _on_industrial_moved(player.global_position))
        player.teleported.connect(func(at: Vector3):
            if not command_spectator:
                industry.actor_moved(at, false))
    interaction.paintings.restore(ents)
    for key in ents:
        if key in [ENERGY_ENTITY_KEY, BREWING_ENTITY_KEY, INDUSTRIAL_ENTITY_KEY, RAILWAY_ENTITY_KEY]:
            continue
        var e = ents[key]
        if e is Dictionary and e.get("type",3)==6:
            var coords:=str(key).split(",")
            if coords.size()==3:
                mobs.apiary.restore(Vector3i(int(coords[0]),int(coords[1]),int(coords[2])),e)
        elif e is Dictionary and e.get("type", 3) == 5:
            mobs.restore_guardian(e)
        elif e is Dictionary and e.get("type", 3) == 4:
            var parts: PackedStringArray = str(key).split(",")
            if parts.size() == 3 and parts[0].is_valid_int() and parts[1].is_valid_int() and parts[2].is_valid_int():
                get_furnace(Vector3i(int(parts[0]), int(parts[1]), int(parts[2]))).restore(e, inventory)
        elif e is Dictionary and e.has("slots") and e["slots"] is Array:
            var arr: Array = []
            arr.resize(27)
            var src: Array = e["slots"]
            for i in range(mini(27, src.size())):
                arr[i] = inventory.unpack_slot(src[i])
            chests[str(key)] = arr


## Consulta no passo da água. A troca do voxel emite block_changed, que
## remove o registro do condutor, inclusive da próxima gravação das entidades.
func _water_wash_wire(cell: Vector3i, id: int) -> bool:
    var row: Dictionary = industry.get_row(cell)
    if id == Ids.SLAB:
        return row.get("kind", "") == "cable"
    return id == Ids.ENERGY_MODULE and row.is_empty() and energy.role_at(cell) == EnergyWorldScript.Grid.WIRE


## A interação de uso já limita a ação à mira e à mão ativa.
func cycle_energy_module(cell: Vector3i) -> bool:
    if not started or _leaving or _lan_mode or hunger_games or not is_instance_valid(energy):
        return false
    if lighthouse and lighthouse.operate(cell):
        return true
    var notice: String = energy.cycle(cell)
    if notice.is_empty():
        return false
    hud.add_message(notice)
    return true


## O carvão só é consumido após a bateria aceitar carga. A pedra é catalisador.
func charge_energy_alchemically(cell: Vector3i) -> bool:
    if not started or _leaving or _lan_mode or hunger_games or not is_instance_valid(energy):
        return false
    if not creative and inventory.count_of(Ids.COAL) == 0:
        hud.add_message("A Pedra Filosofal precisa de um carvão para carregar a bateria.")
        return false
    var accepted: int = energy.add_alchemical_charge(cell, ALCHEMICAL_CHARGE)
    if accepted <= 0:
        hud.add_message("Aponte a Pedra Filosofal para uma bateria ativa com espaço para carga.")
        return false
    if not creative:
        inventory.remove_item(Ids.COAL, 1)
    player.swing_arm(1)
    hud.add_message(tr("Bateria carregada por alquimia: +%d.") % accepted)
    return true


func can_place_brewing_station(cell: Vector3i) -> bool:
    if not started or _leaving or not is_instance_valid(brewing):
        return false
    if not brewing.can_register(cell):
        hud.add_message("Esta bancada não pode ser colocada aqui ou o limite de bancadas foi atingido.")
        return false
    return true


func register_brewing_station(cell: Vector3i) -> bool:
    return is_instance_valid(brewing) and brewing.register(cell)


func is_brewing_station(cell: Vector3i) -> bool:
    return is_instance_valid(brewing) and brewing.has_station(cell)


func open_brewing_station(cell: Vector3i) -> bool:
    if not started or _leaving or not player.input_enabled or not is_instance_valid(brewing):
        return false
    if not brewing.open_menu(cell, inventory, creative):
        return false
    set_gameplay(false)
    get_tree().paused = true
    return true


func _on_brewing_menu_closed() -> void:
    get_tree().paused = false
    if started and not _leaving and not stats.dead:
        set_gameplay(true)


func _on_industrial_moved(at: Vector3) -> void:
    if is_instance_valid(industry) and not command_spectator:
        var standing: bool = player.body.on_floor and not player.flying and not player.spectator and not is_instance_valid(player.mount)
        industry.actor_moved(at, standing)


## Consulta pontual de ocupação para colocação e curso dos pistões.
func industrial_actor_blocked(cell: Vector3i) -> bool:
    if is_instance_valid(player) and not player.spectator and player.body.intersects_cell(cell.x, cell.y, cell.z):
        return true
    if is_instance_valid(mobs) and mobs.cell_blocked(cell):
        return true
    return (is_instance_valid(interaction) and is_instance_valid(interaction.paintings)
        and interaction.paintings.occupies_edit_cell(cell))


func can_place_industrial(cell: Vector3i) -> bool:
    if not started or _leaving or not is_instance_valid(industry):
        return false
    if industrial_actor_blocked(cell) or not industry.can_register(cell):
        hud.add_message("Este kit não pode ser instalado aqui ou o limite da oficina foi atingido.")
        return false
    return true


func open_industrial(cell: Vector3i, configure := false) -> bool:
    if not started or _leaving or not player.input_enabled or not is_instance_valid(industry):
        return false
    var kind := Ids.industrial_kind(industry.kit_at(cell))
    if not configure and kind == "dispenser":
        _on_open_ui(inv_ui.MODE_DISPENSER, cell)
        return inv_ui.visible
    if not configure and kind in ["switch", "button"]:
        return industry.manual(cell)
    if not industry.open_menu(cell):
        return false
    set_gameplay(false)
    get_tree().paused = true
    return true


func drink_potion(slot: int) -> bool:
    if not started or _leaving or not player.input_enabled or stats.dead or not is_instance_valid(brewing):
        return false
    var stack = inventory.get_stack(slot)
    if stack == null:
        return false
    var kind: int = stack.id
    match kind:
        Ids.POTION_HEAL:
            if stats.health >= StatsScript.MAX_HEALTH:
                hud.add_message("Você já está com a vida cheia.")
                return false
        Ids.POTION_BREATH:
            if stats.breath_seconds > 0.0:
                hud.add_message("Você ainda está sob o efeito da Poção de fôlego.")
                return false
        Ids.POTION_WARD:
            if stats.ward_seconds > 0.0:
                hud.add_message("Você ainda está sob o efeito da Poção de resistência.")
                return false
        _:
            return false
    if not creative:
        # O último frasco libera o próprio espaço (inclusive na mão secundária).
        # Se ainda sobrar uma pilha, verifique espaço antes de alterar o estado.
        if stack.count == 1:
            inventory.slots[slot] = Stack.new(Ids.GLASS_BOTTLE, 1)
            inventory.changed.emit()
        else:
            if not inventory.can_add(Ids.GLASS_BOTTLE, 1):
                hud.add_message("Abra espaço na mochila para o frasco vazio.")
                return false
            stack.count -= 1
            inventory.add_item(Ids.GLASS_BOTTLE, 1)
    match kind:
        Ids.POTION_HEAL:
            stats.heal(6.0)
            hud.add_message("Poção de cura: até 6 pontos de vida recuperados.")
        Ids.POTION_BREATH:
            stats.breath_seconds = StatsScript.BREATH_DURATION
            stats.air = StatsScript.MAX_AIR
            stats.changed.emit()
            hud.add_message("Poção de fôlego: respiração subaquática por 30 s.")
        Ids.POTION_WARD:
            stats.ward_seconds = StatsScript.WARD_DURATION
            stats.changed.emit()
            hud.add_message("Poção de resistência: 20% menos dano por 20 s.")
    player.swing_arm(2)
    return true


# ------------------------------------------------------------------ salvar / sair

func save_game() -> bool:
    # Salvar manualmente, registrar um evento ou sair não deixa um autosave
    # antigo continuar após publicar o estado novo.
    _cancel_autosave()
    if _lan_mode:
        return save_lan_session_state()
    if world == null or player == null:
        return false
    var restore: Dictionary = inv_ui.storage_return()
    # A manual save/exit during automatic respawn can still checkpoint the
    # dead player until the selected chunks are ready and the reset commits.
    if started or _immediate_respawn_pending:
        var recovery: Array = inv_ui.recovery_stacks(restore.is_empty())
        recovery.append_array(_craft_recovery)
        var p: Vector3 = player.seat_exit if player.seated else player.global_position
        if command_spectator:
            p = _spectator_pos
        meta["player"] = {
            "pos": [p.x, p.y, p.z], "yaw": _spectator_yaw if command_spectator else player.rotation.y,
            "pitch": _spectator_pitch if command_spectator else player.head.rotation.x,
            "health": stats.health, "hunger": stats.hunger, "air": stats.air,
            "flying": _spectator_restore_flight if command_spectator else player.flying, "inventory": inventory.serialize(), "heat": inventory.furnace_heat,
            "selected": interaction.selected, "active_hand": interaction.active_hand, "dead": stats.dead,
            "craft_recovery": recovery,
            "brewing_effects": stats.save_brewing_effects(),
            "command_effects": stats.save_command_effects() if not hunger_games and (not solo_spectator or command_spectator) else {},
        }
        if command_spectator:
            meta["player"]["validate_spectator_anchor"] = true
    if _enchantment_enabled() and (meta.has(EnchantmentQuest.SAVE_KEY) or EnchantmentQuest.is_active(_enchantment_quest)):
        # O estado e o inventário são publicados juntos no manifesto do mundo.
        meta[EnchantmentQuest.SAVE_KEY] = EnchantmentQuest.sanitize(_enchantment_quest)
    meta["spawn"] = [_spawn_xz.x, _spawn_xz.y]
    meta["statistics"] = action_stats
    if experience != null and (experience.level > 0 or experience.points > 0 or meta.has(EXPERIENCE_SAVE_KEY)):
        meta[EXPERIENCE_SAVE_KEY] = experience.save_state()
    if experience != null:
        if stats.command_movement_speed == StatsScript.DEFAULT_MOVEMENT_SPEED:
            meta.erase(CommandAttribute.SAVE_KEY)
        else:
            meta[CommandAttribute.SAVE_KEY] = stats.command_movement_speed
    if _command_world_border != null and _command_world_border.active:
        meta[WorldBorderScript.SAVE_KEY] = _command_world_border.save_state()
    meta["spectator"] = spectator and not command_spectator
    meta["time_of_day"] = sky.time_of_day
    if not hunger_games and (not solo_spectator or command_spectator):
        meta[SkyScript.CALENDAR_SAVE_KEY] = sky.calendar_day
    meta["difficulty"] = difficulty
    meta["difficulty_v2"] = true
    meta["play_time"] = play_time
    if _command_schedule != null:
        if _command_schedule.has_pending():
            meta[CommandSchedule.SAVE_KEY] = _command_schedule.save_state()
        else:
            meta.erase(CommandSchedule.SAVE_KEY)
    if not hunger_games and (not solo_spectator or command_spectator):
        var painted: Array = world.save_biome_columns()
        if painted.is_empty():
            meta.erase(VoxelWorldScript.BIOME_COLUMNS_SAVE_KEY)
        else:
            meta[VoxelWorldScript.BIOME_COLUMNS_SAVE_KEY] = painted
    meta["weather"] = weather.save_state()
    meta["last_played"] = SaveManager.now_unix()
    meta["render_distance"] = Settings.render_distance
    if not SaveManager.save_meta(world_id, meta):
        return false
    world.save_modified_chunks()
    var entities_saved: bool = SaveManager.save_entities(world_id, _world_entities_to_dict(restore))
    return entities_saved and not world.has_unsaved_chunks()


func _leave_to_menu() -> void:
    _try_save_exit(false)


func _leave_quit() -> void:
    _try_save_exit(true)


func _try_save_exit(quitting: bool) -> void:
    if _leaving or is_instance_valid(_save_failure):
        return
    if not quitting and inv_ui.visible:
        inv_ui.close()
    if save_game():
        _finish_exit(quitting)
        return
    var was_paused := get_tree().paused
    var was_enabled: bool = player.input_enabled
    if not _lan_mode:
        get_tree().paused = true
    set_gameplay(false)
    var dialog := ConfirmationDialog.new()
    _save_failure = dialog
    dialog.theme = UI.get_theme()
    dialog.process_mode = Node.PROCESS_MODE_ALWAYS
    dialog.title = tr("Falha ao salvar")
    dialog.dialog_text = tr("O progresso não foi salvo por completo. Libere espaço ou verifique o armazenamento antes de tentar de novo.")
    dialog.ok_button_text = tr("Tentar de novo")
    dialog.cancel_button_text = tr("Voltar")
    dialog.add_button(tr("Sair mesmo assim"), false, "discard")
    var close := func() -> void:
        _save_failure = null
        dialog.queue_free()
        get_tree().paused = was_paused
        set_gameplay(was_enabled)
    dialog.confirmed.connect(func() -> void:
        close.call()
        _try_save_exit(quitting))
    dialog.canceled.connect(close)
    dialog.custom_action.connect(func(action: StringName) -> void:
        if action == &"discard":
            close.call()
            _finish_exit(quitting))
    add_child(dialog)
    dialog.popup_centered()


func _finish_exit(quitting: bool) -> void:
    _leaving = true
    if quitting:
        Game.quit_game()
    else:
        Game.return_to_menu()


func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_CLOSE_REQUEST and world != null:
        _leave_quit()


func debug_text() -> String:
    var p: Vector3 = player.global_position
    var cached: float = distant_surface.cache_mb() if distant_surface != null else 0.0
    var memory: String = distant_surface.memory_label(OS.get_static_memory_usage()) if distant_surface != null else tr("RAM indisponível")
    var drawn: int = distant_surface.draw_count() if distant_surface != null else 0
    var bi: int = clampi(world.get_biome(floori(p.x), floori(p.z)), 0, Ids.BIOME_NAMES.size() - 1)
    var trend: Vector3 = world.chunk_priority.displacement
    var sync := tr("desligado") if DisplayServer.window_get_vsync_mode()==DisplayServer.VSYNC_DISABLED else tr("ligado")
    var hz := DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
    var rate := " · %.0f Hz" % hz if hz>0 else ""
    var calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
    var primitives := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
    var biome_name: String = Ids.BIOME_NAMES[bi]
    if root_grotto != null and not root_grotto.local_name().is_empty():
        biome_name = root_grotto.local_name()
    return "\n".join([
        tr("FPS: %d · VSync %s%s") % [Engine.get_frames_per_second(), sync, rate],
        tr("Renderização: %d chamadas · %d primitivas") % [calls, primitives],
        "XYZ: %.1f / %.1f / %.1f" % [p.x, p.y, p.z],
        "Chunk: %d, %d" % [floori(p.x) >> 4, floori(p.z) >> 4],
        tr("Trajeto (60 s): X %+.0f · Y %+.0f · Z %+.0f") % [trend.x, trend.y, trend.z],
        tr("Bioma: %s") % tr(biome_name),
        tr("Clima: %s") % tr(weather.description()),
        tr("Hora: %s · Luz local %d/9") % [sky.clock_text(), world.local_light(Vector3i(p.floor()))],
        world.debug_counts(),
        tr("Inimigos: %d · Fauna: %d") % [mobs.mobs.size() if mobs != null else 0, mobs.animals.size() if mobs != null else 0],
        tr("Horizonte: %.1f MiB em RAM · %d regiões na GPU") % [cached, drawn] + (" · " + tr("%d chunks") % Settings.horizon_chunks),
        tr("%s / meta 4096 MiB") % memory,
    ]) + ("\n" + tr("Salvamentos periódicos: pausados nesta sessão.") if _periodic_save_paused else "")
