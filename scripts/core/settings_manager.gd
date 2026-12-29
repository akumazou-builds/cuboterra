extends Node
## Configurações persistentes (user://settings.cfg): vídeo, controles, áudio e jogabilidade.
## Autoload "Settings". Também registra as ações de entrada (com teclas configuráveis).

signal changed
signal language_changed

const Layout = preload("res://scripts/core/window_layout.gd")
var _screen_origin: Variant = null

const Localization = preload("res://scripts/core/localization.gd")

var locale: String = Localization.DEFAULT_LOCALE

const PATH := "user://settings.cfg"
const RESOLUTIONS: Array = [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]

const DEFAULT_KEYS: Dictionary = {
    "move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A, "move_right": KEY_D,
    "jump": KEY_SPACE, "sprint": KEY_CTRL, "crouch": KEY_SHIFT, "interact": KEY_E,
    "drop_item": KEY_Q, "pause": KEY_ESCAPE, "toggle_hud": KEY_F1, "debug_info": KEY_F3, "camera_view": KEY_F5, "command_chat": KEY_T, "switch_hand": KEY_K,
}
const ACTION_LABELS: Dictionary = {
    "move_forward": "Andar para frente", "move_back": "Andar para trás",
    "move_left": "Andar para a esquerda", "move_right": "Andar para a direita",
    "jump": "Pular / subir no voo", "sprint": "Correr", "crouch": "Agachar / descer / desmontar",
    "interact": "Inventário pessoal e montaria",
    "drop_item": "Soltar item", "pause": "Pausar", "toggle_hud": "HUD", "debug_info": "Informações de depuração", "camera_view": "Alternar câmera", "command_chat": "Abrir chat", "switch_hand": "Alternar mão ativa",
}

var preferred_hand: int = 0
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
var texture_size := Atlas.TILE_SIZE
var shader_quality: int = 1
var ray_tracing := false
const EFFECT_DEFAULTS := {
    "coast_animals": true,
    "sky_lanterns": true,
    "mill_sails": true,
    "transparent_leaves": false,
    "leaf_wind": true,
    "canopy_light": true,
    "birds_pollen": true,
    "living_particles": true,
    "detailed_horizon": true,
    "show_clouds": true,
    "weather_particles": true,
    "animate_water": true,
    "water_reflections": true,
    "animate_hands": true,
    "animate_animals": true,
    "animate_drops": true,
}
## Perfis novos começam com todos os detalhes. Padrão fecha o recorte das folhas.
var coast_animals: bool = EFFECT_DEFAULTS.coast_animals
var sky_lanterns: bool = EFFECT_DEFAULTS.sky_lanterns
var mill_sails: bool = EFFECT_DEFAULTS.mill_sails
var transparent_leaves := true
var leaf_wind: bool = EFFECT_DEFAULTS.leaf_wind
var canopy_light: bool = EFFECT_DEFAULTS.canopy_light
var birds_pollen: bool = EFFECT_DEFAULTS.birds_pollen
var living_particles: bool = EFFECT_DEFAULTS.living_particles
var detailed_horizon: bool = EFFECT_DEFAULTS.detailed_horizon
var show_clouds: bool = EFFECT_DEFAULTS.show_clouds
var weather_particles: bool = EFFECT_DEFAULTS.weather_particles
var animate_water: bool = EFFECT_DEFAULTS.animate_water
var water_reflections: bool = EFFECT_DEFAULTS.water_reflections
var animate_hands: bool = EFFECT_DEFAULTS.animate_hands
var animate_animals: bool = EFFECT_DEFAULTS.animate_animals
var animate_drops: bool = EFFECT_DEFAULTS.animate_drops
var resolution: Vector2i = Vector2i(1280, 720)
var fullscreen: bool = false
var borderless: bool = false
var vsync: bool = true
const FPS_LIMITS := [0, 30, 45, 60, 90, 120, 144]
const BACKGROUND_FPS := 15
var fps_limit := 0
var limit_background_fps := false
var _window_focused := true
const MIN_HORIZON := 32
const MAX_HORIZON := 256
var horizon_chunks := MIN_HORIZON:
    set(value):
        horizon_chunks = clampi(value,MIN_HORIZON,MAX_HORIZON)
var horizon_end: float:
    get:
        return float(horizon_chunks*16)
var render_distance: int = 6
var render_pace: int = 1
const MAX_CACHE_MIB := 4096
var surface_cache_mb: int = MAX_CACHE_MIB
## 0 = baixa, 1 = média, 2 = alta
var quality: int = 1
var ui_scale: float = 1.0
var mouse_sens: float = 0.12
var view_motion: float = 70.0
var fov: float = 75.0
var invert_y: bool = false
var auto_jump: bool = true
var keep_sprint := true
var output_device: String = "Default"
var master_volume: float = 0.8
var music_volume: float = 0.5
var sfx_volume: float = 0.8
var day_length_min: float = 12.0
var bindings: Dictionary = {}


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    Localization.register_catalog()
    load_settings()
    TranslationServer.set_locale(locale)
    register_inputs()
    if DisplayServer.get_name()!="headless":
        Layout.place(Layout.remembered(_screen_origin),resolution,fullscreen,borderless)
        _screen_origin = DisplayServer.screen_get_position(Layout.current())
    apply_video()
    changed.emit()


func load_settings() -> void:
    bindings = DEFAULT_KEYS.duplicate()
    var cf := ConfigFile.new()
    var err: int = cf.load(PATH)
    locale = Localization.normalize_locale(cf.get_value("interface", "locale", Localization.DEFAULT_LOCALE)) if err == OK else Localization.DEFAULT_LOCALE
    if err != OK:
        return
    var pixels: Variant = cf.get_value("visual","texture_size",Atlas.TILE_SIZE)
    texture_size = pixels if pixels is int and pixels in Atlas.SIZES else Atlas.TILE_SIZE
    shader_quality = clampi(int(cf.get_value("visual", "shader", 1)),0,2)
    ray_tracing = cf.get_value("visual","ray_tracing",false) == true
    for effect in EFFECT_DEFAULTS:
        var value: Variant = cf.get_value("visual", effect, EFFECT_DEFAULTS[effect])
        set(effect, value if value is bool else EFFECT_DEFAULTS[effect])
    preferred_hand = clampi(int(cf.get_value("interface", "preferred_hand", 0)), 0, 1)
    resolution = Vector2i(int(cf.get_value("video", "res_x", 1280)), int(cf.get_value("video", "res_y", 720)))
    _screen_origin = cf.get_value("video","screen_origin") if cf.has_section_key("video","screen_origin") else null
    fullscreen = bool(cf.get_value("video", "fullscreen", false))
    borderless = bool(cf.get_value("video", "borderless", false))
    vsync = bool(cf.get_value("video", "vsync", true))
    var requested_limit: Variant = cf.get_value("video", "fps_limit", 0)
    fps_limit = requested_limit if requested_limit is int and requested_limit in FPS_LIMITS else 0
    var background: Variant = cf.get_value("video", "limit_background_fps", false)
    limit_background_fps = background is bool and background
    var version := int(cf.get_value("video", "surface_cache_version", 0))
    surface_cache_mb = clampi(int(cf.get_value("video", "surface_cache_mb", MAX_CACHE_MIB)), 24, MAX_CACHE_MIB)
    if (version == 0 and surface_cache_mb == 96) or (version < 2 and surface_cache_mb == 192):
        surface_cache_mb = MAX_CACHE_MIB
    render_pace = clampi(int(cf.get_value("video", "render_pace", 1)), 0, 2)
    var previous := 64 if cf.get_value("video","extended_horizon",false)==true else MIN_HORIZON
    var saved_range: Variant = cf.get_value("video","horizon_chunks",previous)
    horizon_chunks = int(saved_range) if typeof(saved_range) in [TYPE_INT,TYPE_FLOAT] else previous
    render_distance = clampi(int(cf.get_value("video", "render_distance", 6)), 2, 16)
    quality = clampi(int(cf.get_value("video", "quality", 1)), 0, 2)
    ui_scale = clampf(float(cf.get_value("video", "ui_scale", 1.0)), 0.75, 1.5)
    mouse_sens = clampf(float(cf.get_value("controls", "mouse_sens", 0.12)), 0.02, 0.5)
    view_motion = clampf(float(cf.get_value("controls", "view_motion", 70.0)), 0.0, 100.0)
    fov = clampf(float(cf.get_value("controls", "fov", 75.0)), 50.0, 110.0)
    invert_y = bool(cf.get_value("controls", "invert_y", false))
    auto_jump = bool(cf.get_value("controls", "auto_jump", true))
    keep_sprint = cf.get_value("controls","sprint_until_stop",true) == true
    output_device = str(cf.get_value("audio", "device", "Default"))
    master_volume = clampf(float(cf.get_value("audio", "master", 0.8)), 0.0, 1.0)
    music_volume = clampf(float(cf.get_value("audio", "music", 0.5)), 0.0, 1.0)
    sfx_volume = clampf(float(cf.get_value("audio", "sfx", 0.8)), 0.0, 1.0)
    day_length_min = clampf(float(cf.get_value("game", "day_length_min", 12.0)), 2.0, 60.0)
    var saved = cf.get_value("controls", "bindings", {})
    if saved is Dictionary:
        for k in saved:
            if DEFAULT_KEYS.has(k):
                bindings[k] = int(saved[k])
    if saved is Dictionary and not saved.has("toggle_hud"):
        for action in saved:
            if DEFAULT_KEYS.has(action) and int(saved[action]) == KEY_F1:
                bindings["toggle_hud"] = 0
                break
    if int(cf.get_value("controls", "binding_version", 0)) == 0:
        if bindings["sprint"] == KEY_SHIFT and bindings["crouch"] == KEY_CTRL:
            bindings["sprint"] = KEY_CTRL
            bindings["crouch"] = KEY_SHIFT


func save_settings() -> void:
    var cf := ConfigFile.new()
    cf.set_value("interface", "preferred_hand", preferred_hand)
    cf.set_value("interface", "locale", locale)
    cf.set_value("visual","texture_size",texture_size)
    cf.set_value("visual", "shader", shader_quality)
    cf.set_value("visual","ray_tracing",ray_tracing)
    for effect in EFFECT_DEFAULTS:
        cf.set_value("visual", effect, get(effect))
    if DisplayServer.get_name()!="headless" and DisplayServer.window_get_mode()!=DisplayServer.WINDOW_MODE_MINIMIZED:
        _screen_origin = DisplayServer.screen_get_position(Layout.current())
    if _screen_origin is Vector2i:
        cf.set_value("video","screen_origin",_screen_origin)
    cf.set_value("video", "res_x", resolution.x)
    cf.set_value("video", "res_y", resolution.y)
    cf.set_value("video", "fullscreen", fullscreen)
    cf.set_value("video", "borderless", borderless)
    cf.set_value("video", "vsync", vsync)
    cf.set_value("video", "fps_limit", fps_limit)
    cf.set_value("video", "limit_background_fps", limit_background_fps)
    cf.set_value("video", "horizon_chunks", horizon_chunks)
    cf.set_value("video", "render_distance", render_distance)
    cf.set_value("video", "render_pace", render_pace)
    cf.set_value("video", "surface_cache_mb", surface_cache_mb)
    cf.set_value("video", "surface_cache_version", 2)
    cf.set_value("video", "quality", quality)
    cf.set_value("video", "ui_scale", ui_scale)
    cf.set_value("controls", "mouse_sens", mouse_sens)
    cf.set_value("controls", "view_motion", view_motion)
    cf.set_value("controls", "fov", fov)
    cf.set_value("controls", "invert_y", invert_y)
    cf.set_value("controls", "auto_jump", auto_jump)
    cf.set_value("controls","sprint_until_stop",keep_sprint)
    cf.set_value("controls", "binding_version", 1)
    cf.set_value("controls", "bindings", bindings)
    cf.set_value("audio", "device", output_device)
    cf.set_value("audio", "master", master_volume)
    cf.set_value("audio", "music", music_volume)
    cf.set_value("audio", "sfx", sfx_volume)
    cf.set_value("game", "day_length_min", day_length_min)
    var err: int = cf.save(PATH)
    if err != OK:
        push_error("Não foi possível salvar as configurações (erro %d)." % err)


func set_language(value: String) -> void:
    var next := Localization.normalize_locale(value)
    if locale == next:
        return
    locale = next
    TranslationServer.set_locale(locale)
    save_settings()
    language_changed.emit()


func _ensure_action(action: String) -> void:
    if not InputMap.has_action(action):
        InputMap.add_action(action)
    InputMap.action_erase_events(action)


func _bind_key(action: String, code: int) -> void:
    _ensure_action(action)
    if code == 0:
        return
    var ev := InputEventKey.new()
    ev.physical_keycode = code as Key
    InputMap.action_add_event(action, ev)


func _bind_mouse(action: String, button: int) -> void:
    _ensure_action(action)
    var ev := InputEventMouseButton.new()
    ev.button_index = button as MouseButton
    InputMap.action_add_event(action, ev)


func register_inputs() -> void:
    for action in DEFAULT_KEYS:
        _bind_key(action, int(bindings.get(action, DEFAULT_KEYS[action])))
    if not bindings.values().has(KEY_V):
        var alternate := InputEventKey.new()
        alternate.physical_keycode = KEY_V
        InputMap.action_add_event("camera_view", alternate)
    if not bindings.values().has(KEY_F):
        _bind_key("swap_offhand_java", KEY_F)
    else:
        _ensure_action("swap_offhand_java")
    _bind_mouse("attack", MOUSE_BUTTON_LEFT)
    _bind_mouse("use", MOUSE_BUTTON_RIGHT)
    for i in range(1, 10):
        _bind_key("slot_%d" % i, KEY_1 + i - 1)


func rebind(action: String, code: int) -> void:
    bindings[action] = code
    register_inputs()
    save_settings()
    changed.emit()


func reset_bindings() -> void:
    bindings = DEFAULT_KEYS.duplicate()
    register_inputs()
    save_settings()
    changed.emit()


func key_label(action: String) -> String:
    var code: int = int(bindings.get(action, DEFAULT_KEYS.get(action, 0)))
    return OS.get_keycode_string(code as Key)


func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
        _window_focused = what == NOTIFICATION_APPLICATION_FOCUS_IN
        if is_node_ready():
            _apply_fps_limit()


func _apply_fps_limit() -> void:
    var cap := fps_limit if fps_limit in FPS_LIMITS else 0
    if limit_background_fps and not _window_focused:
        cap = BACKGROUND_FPS if cap <= 0 else mini(cap, BACKGROUND_FPS)
    Engine.max_fps = cap


func _exit_tree() -> void:
    if DisplayServer.get_name()!="headless" and DisplayServer.window_get_mode()!=DisplayServer.WINDOW_MODE_MINIMIZED \
            and DisplayServer.screen_get_position(Layout.current())!=_screen_origin:
        save_settings()


func apply_window(screen: int) -> void:
    Layout.place(screen,resolution,fullscreen,borderless)
    save_settings()
    changed.emit()


func apply_video() -> void:
    Atlas.select_size(texture_size)
    _apply_fps_limit()
    if DisplayServer.get_name() == "headless":
        return
    var sync := DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
    if DisplayServer.window_get_vsync_mode()!=sync:
        DisplayServer.window_set_vsync_mode(sync)
    if not is_equal_approx(get_window().content_scale_factor,ui_scale):
        get_window().content_scale_factor = ui_scale
    var vp: Viewport = get_viewport()
    if quality == 0:
        vp.msaa_3d = Viewport.MSAA_DISABLED
    elif quality == 1:
        vp.msaa_3d = Viewport.MSAA_2X
    else:
        vp.msaa_3d = Viewport.MSAA_4X


## Aplica e persiste (chamado pelos controles da tela de configurações).
func apply_and_save() -> void:
    apply_video()
    save_settings()
    changed.emit()
