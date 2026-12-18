extends SceneTree

const Particle = preload("res://scripts/systems/command_particle.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/")             or DisplayServer.get_name() == "headless":
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var session := root.get_node("Game")
    var id: String = saves.create_world("Particle command QA", 121126, 0, 0, 2)
    if not session.start_world(id):
        quit(2)
        return
    var until := Time.get_ticks_msec() + 35000
    while Time.get_ticks_msec() < until and not (is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.get("started")):
        await process_frame
    if not is_instance_valid(current_scene) or not current_scene.get("started"):
        quit(2)
        return
    var game := current_scene
    # Fixed diagnostic camera isolates marker pixels from head bob and movement.
    var camera := Camera3D.new()
    game.add_child(camera)
    camera.global_position = game.player.global_position + Vector3.UP * 5.0
    camera.rotation.x = .27
    camera.make_current()
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    var point := camera.global_position - camera.global_basis.z * 3.0
    var before := root.get_texture().get_image()
    # Godot projects in logical viewport units; readback uses physical pixels.
    var pixel := Vector2i(camera.unproject_position(point) * Vector2(before.get_size()) / root.get_visible_rect().size)
    var base := _gold_pixels(before, pixel)
    var x := "%.4f" % point.x
    var y := "%.4f" % point.y
    var z := "%.4f" % point.z
    var block: int = game.world.get_block(floori(point.x), floori(point.y), floori(point.z))
    _check(_command(game, ["particle", "minecraft:marker"]).begins_with("Particle unavailable"), "no false Java marker alias")
    _check(_command(game, ["particle", "heart", "~50", "~", "~"]).begins_with("Choose a clear"), "out-of-range position rejected")
    _check(_command(game, ["particle", "marker", x, y, z, "0", "0", "0", "0", "25"]).begins_with("Use spread"), "count cap enforced")
    _check(_command(game, ["particle", "marker", x, y, z, "-1", "0", "0", "0", "1"]).begins_with("Use spread"), "negative spread rejected")
    _check(_command(game, ["particle", "marker", x, y, z, "0", "0", "0", "0", "1", "force"]) == Particle.USAGE, "force/viewer expansion not supported")
    _check(not game.has_node(Particle.NODE_NAME), "invalid effects create no nodes")
    _check(_command(game, ["particle", "cuboterra:marker", x, y, z, "0", "0", "0", "0", "1", "normal"]) == "Particles emitted: 1 (marker).", "marker rendered at exact absolute position")
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    var after := root.get_texture().get_image()
    var marker_pixels := _gold_pixels(after, pixel)
    print("PIXEL_EVIDENCE gold_before=", base, " gold_with_marker=", marker_pixels)
    _check(camera.is_current() and marker_pixels >= base + 6, "actual rendered viewport shows marker pixels")
    var holder := game.get_node(Particle.NODE_NAME)
    var snow_material: StandardMaterial3D = game.weather._material
    var previous := snow_material.albedo_color
    _check(_command(game, ["particle", "minecraft:snowflake", x, y, z]).begins_with("Particles emitted:"), "Java snowflake maps to actual game snowfall mesh")
    var snow = holder.get_child(1).get_child(0)
    _check(snow.mesh == game.weather._snow_mesh and snow.material_override != snow_material and snow_material.albedo_color == previous,
        "snowfall mesh is original and live weather material unchanged")
    _check(_command(game, ["particle", "minecraft:heart", x, y, z]).begins_with("Particles emitted:"), "Java heart maps to existing heart asset")
    _check(holder.get_child(2).get_child(0) is Sprite3D and holder.get_child(2).get_child(0).texture == Atlas.icon(Atlas.HEART_FULL), "heart has project atlas texture")
    var p: Vector3 = game.player.global_position
    _check(_command(game, ["particle", "marker", "~%.4f" % (point.x-p.x), "~%.4f" % (point.y-p.y), "~%.4f" % (point.z-p.z)]).begins_with("Particles emitted:"),
        "relative offsets supported")
    _check(_command(game, ["particle", "marker", x, y, z]).begins_with("There are already 4"), "concurrent burst cap enforced")
    await create_timer(1.65).timeout
    _check(holder.get_child_count() == 0, "all burst visuals cleaned by tween")
    _check(game.world.get_block(floori(point.x), floori(point.y), floori(point.z)) == block, "terrain unchanged")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.2).timeout
    print("PARTICLE failures=", failures)
    quit(int(failures > 0))


func _gold_pixels(image: Image, p: Vector2i) -> int:
    var hits := 0
    for y in range(maxi(0, p.y-16), mini(image.get_height(), p.y+17)):
        for x in range(maxi(0, p.x-16), mini(image.get_width(), p.x+17)):
            var c := image.get_pixel(x,y)
            if c.r > .89 and c.g > .80 and c.g < .93 and c.b > .36 and c.b < .53:
                hits += 1
    return hits


func _command(game: Node, args: PackedStringArray) -> String:
    return game.chat._command(" ".join(args))
