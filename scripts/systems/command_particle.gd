extends RefCounted
## Small, game-local, decorative effects. No gameplay state or save data.
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Ids = preload("res://scripts/core/ids.gd")
const USAGE := "/particle <marker|heart|snowflake> [<x> <y> <z> [<dx> <dy> <dz> <speed> <count> [normal]]]"
const CUBOTERRA_IDS := ["marker", "heart", "snowflake"]
const NODE_NAME := "CommandParticles"
const MAX_BURSTS := 4
const MAX_COUNT := 24
const MAX_SPREAD := 2.0
const MAX_SPEED := 1.0
const MAX_DISTANCE := 32.0
const LIFETIME := 1.4
const FADE_START := 0.82


static func apply(game: Node, args: PackedStringArray) -> String:
    if game._lan_mode:
        return _tr("Comandos de mundo só funcionam no modo solo.")
    if game.solo_spectator or game.hunger_games or not game.started:
        return _tr("Comando indisponível. Use /help.")
    if args.size() not in [2, 5, 10, 11] or (args.size() == 11 and args[10] != "normal"):
        return USAGE
    var id := args[1].to_lower()
    if id.begins_with("minecraft:"):
        id = id.trim_prefix("minecraft:")
        if id not in ["heart", "snowflake"]:
            return _tr("Partícula indisponível. Use: %s.") % ", ".join(CUBOTERRA_IDS)
    else:
        id = id.trim_prefix("cuboterra:")
    if id not in CUBOTERRA_IDS:
        return _tr("Partícula indisponível. Use: %s.") % ", ".join(CUBOTERRA_IDS)

    var camera: Camera3D = game.player.camera
    var player_origin: Vector3 = game.player.global_position
    var point := camera.global_position - camera.global_basis.z * 3.0
    if args.size() >= 5:
        point = Vector3(_coordinate(args[2], player_origin.x), _coordinate(args[3], player_origin.y),
            _coordinate(args[4], player_origin.z))
    var spread := Vector3(0.18, 0.18, 0.18)
    var speed := 0.3
    var count := 8
    if args.size() >= 10:
        for i in range(5, 9):
            if not args[i].is_valid_float() or not is_finite(float(args[i])):
                return _tr("Use dispersão de 0 a 2, velocidade de 0 a 1 e quantidade de 1 a 24.")
        if not args[9].is_valid_int():
            return _tr("Use dispersão de 0 a 2, velocidade de 0 a 1 e quantidade de 1 a 24.")
        spread = Vector3(float(args[5]), float(args[6]), float(args[7]))
        speed = float(args[8])
        count = int(args[9])
        if spread != spread.clamp(Vector3.ZERO, Vector3.ONE * MAX_SPREAD)                 or speed < 0.0 or speed > MAX_SPEED or count < 1 or count > MAX_COUNT:
            return _tr("Use dispersão de 0 a 2, velocidade de 0 a 1 e quantidade de 1 a 24.")

    # Include the full initial cloud and possible drift in the loaded-area check.
    var extent := spread + Vector3(0.3, 0.8, 0.3) * speed
    if not _valid_area(game.world, player_origin, point, extent)             or game.world.is_solid(floori(point.x), floori(point.y), floori(point.z)):
        return _tr("Escolha um ponto livre e carregado, a até 32 blocos de você.")

    var holder := game.get_node_or_null(NODE_NAME) as Node3D
    if holder != null and holder.get_child_count() >= MAX_BURSTS:
        return _tr("Já há %d efeitos de partículas ativos. Aguarde alguns instantes.") % MAX_BURSTS
    if holder == null:
        holder = Node3D.new()
        holder.name = NODE_NAME
        game.add_child(holder)
    _spawn(holder, id, point, spread, speed, count, game.weather)
    return _tr("Partículas emitidas: %d (%s).") % [count, id]


static func _valid_area(world: Node, player: Vector3, point: Vector3, extent: Vector3) -> bool:
    if not point.is_finite() or player.distance_to(point) + extent.length() > MAX_DISTANCE:
        return false
    if point.y - extent.y < 1.0 or point.y + extent.y >= 127.0:
        return false
    var a := Vector3i((point - extent).floor())
    var b := Vector3i((point + extent).floor())
    for x in range(a.x >> 4, (b.x >> 4) + 1):
        for z in range(a.z >> 4, (b.z >> 4) + 1):
            if world.get_block(x << 4, 1, z << 4) < 0:
                return false
    return true


static func _coordinate(token: String, origin: float) -> float:
    if token == "~":
        return origin
    if token.begins_with("~"):
        var offset := token.substr(1)
        return origin + float(offset) if offset.is_valid_float() else NAN
    return float(token) if token.is_valid_float() else NAN


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))


static func _spawn(holder: Node3D, id: String, point: Vector3, spread: Vector3, speed: float, count: int, weather: Node) -> void:
    var burst := Node3D.new()
    holder.add_child(burst)
    burst.global_position = point
    var rng := RandomNumberGenerator.new()
    rng.randomize()
    var motion := burst.create_tween().set_parallel(true)

    # Each burst shares one mesh and one private, unshaded material. Changing
    # opacity does not touch existing weather, and singleton atlas stays read-only.
    var mesh: BoxMesh
    var material: StandardMaterial3D
    if id == "snowflake":
        mesh = weather._snow_mesh
        material = weather._material.duplicate() as StandardMaterial3D
        material.albedo_color = Color("#d9eafe")
    elif id == "marker":
        mesh = BoxMesh.new()
        mesh.size = Vector3(0.14, 0.14, 0.14)
        material = StandardMaterial3D.new()
        material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        material.albedo_color = Color("#f8e074")
    if material != null:
        motion.tween_property(material, "albedo_color:a", 0.0, LIFETIME - FADE_START).set_delay(FADE_START)
    for i in count:
        var particle: GeometryInstance3D
        if id == "heart":
            var heart := Sprite3D.new()
            heart.texture = Atlas.icon(Atlas.HEART_FULL)
            heart.billboard = BaseMaterial3D.BILLBOARD_ENABLED
            heart.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
            heart.pixel_size = 0.014
            particle = heart
        else:
            var cube := MeshInstance3D.new()
            cube.mesh = mesh
            cube.material_override = material
            particle = cube
        particle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        burst.add_child(particle)
        particle.position = Vector3(rng.randf_range(-spread.x, spread.x),
            rng.randf_range(-spread.y, spread.y), rng.randf_range(-spread.z, spread.z))
        var drift_y := -0.65 if id == "snowflake" else 0.72
        var drift := Vector3(rng.randf_range(-0.25, 0.25), drift_y, rng.randf_range(-0.25, 0.25)) * speed
        motion.tween_property(particle, "position", particle.position + drift, LIFETIME)
        if particle is Sprite3D:
            motion.tween_property(particle, "modulate:a", 0.0, LIFETIME - FADE_START).set_delay(FADE_START)
    motion.chain().tween_callback(burst.queue_free)
