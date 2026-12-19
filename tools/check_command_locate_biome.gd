extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Locate = preload("res://scripts/systems/command_locate_biome.gd")
var failures := 0


class CountingBiomes extends RefCounted:
    var count := 0
    var matches := {}

    func get_biome(x: int, z: int) -> int:
        count += 1
        return Ids.BIOME_SWAMP if matches.has(Vector2i(x, z)) else Ids.BIOME_PLAINS


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _submit(game: Node, input: String) -> String:
    game.chat.open(input)
    game.chat.input.text_submitted.emit(game.chat.input.text)
    var result: String = game.chat._entries.back()
    print("CHAT ", result)
    if game.chat.visible:
        game.chat.close()
    return result


func _coords(output: String) -> Vector2i:
    var re := RegEx.create_from_string("X (-?[0-9]+), Z (-?[0-9]+)")
    var m := re.search(output)
    if m == null:
        return Locate.NO_MATCH
    return Vector2i(int(m.get_string(1)), int(m.get_string(2)))


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA locate biome", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var until := Time.get_ticks_msec() + 45000
    while Time.get_ticks_msec() < until and (not is_instance_valid(current_scene) or not current_scene.get("started")):
        await process_frame
    var game := current_scene
    if game == null or not game.get("started"):
        quit(2)
        return
    var world = game.world
    var pos: Vector3 = game.player.global_position
    var center := Vector2i(floori(pos.x), floori(pos.z))
    var native: int = world.get_biome(center.x, center.y)
    var local_id: String = Locate.CUBOTERRA.find_key(native)
    _check("lavender_fields" in _submit(game, "/help locate"), "ajuda apresenta IDs de biome nativos")
    var local := _coords(_submit(game, "/locate biome cuboterra:" + local_id))
    _check(local == center, "quando já está no bioma retorna a coluna atual carregada")
    var origin := Vector2i(-3040, -2950)
    game.player.teleport(Vector3(origin.x + .2, 112, origin.y + .2))
    var chunks_before: Array = world.chunks.keys()
    var jobs_before: Array = world._pending_gen.duplicate()
    var biome_id: int = Ids.BIOME_CHERRY
    var requested := "/locate biome minecraft:cherry_grove"
    var biome_here: int = world.get_biome(origin.x, origin.y)
    if biome_here == biome_id:
        biome_id = Ids.BIOME_PLAINS
        requested = "/locate biome minecraft:plains"
    var found := _coords(_submit(game, requested))
    _check(found != Locate.NO_MATCH and found.x < 0 and found.y < 0 and world.generator.column(found.x, found.y).y == biome_id,
        "alias oficial encontra amostra do gerador em coordenadas negativas não carregadas")
    var distance := (found - origin).length_squared()
    var closer_exists := false
    for dz in range(-24, 25):
        for dx in range(-24, 25):
            var off := Vector2i(dx * 64, dz * 64)
            if off.length_squared() < distance and off.length_squared() <= 1536 * 1536 and world.generator.column(origin.x + off.x, origin.y + off.y).y == biome_id:
                closer_exists = true
    _check(found != Locate.NO_MATCH and distance <= 1536 * 1536 and not closer_exists, "não ignora outra amostra do mesmo grid mais próxima")
    var t0 := Time.get_ticks_usec()
    var absent := _coords(_submit(game, "/locate biome cuboterra:snowy_region"))
    print("WORST LIVE QUERY us=", Time.get_ticks_usec() - t0)
    _check(absent == Locate.NO_MATCH, "bioma nativo sem amostra não recebe posição inventada")
    _check(_coords(_submit(game, "/locate biome minecraft:deep_dark")) == Locate.NO_MATCH, "nome Java não suportado não inventa equivalência")
    _check(world.chunks.keys() == chunks_before and world._pending_gen == jobs_before
        and game.player.global_position.is_equal_approx(Vector3(origin.x + .2, 112, origin.y + .2)), "consultas não geram chunks, não disparam jobs e não teleportam")
    _check(_submit(game, "/locate structure minecraft:village") == _submit(game, "/village"), "consulta de vila mantém o caminho nativo anterior")
    var fake := CountingBiomes.new()
    _check(Locate.find_sample(fake, origin, Ids.BIOME_SWAMP) == Locate.NO_MATCH and fake.count == 1793, "ring máximo é exatamente 1.793 sondagens")
    fake.count = 0
    fake.matches[origin + Vector2i(64, 64)] = true
    fake.matches[origin + Vector2i(0, 64)] = true
    _check(Locate.find_sample(fake, origin, Ids.BIOME_SWAMP) == origin + Vector2i(0, 64), "distância euclidiana tem prioridade sobre ordem de linha")
    game._lan_mode = true
    _check(_coords(_submit(game, requested)) == Locate.NO_MATCH, "consulta não muda a regra de acesso de LAN")
    game._lan_mode = false
    print("LOCATE BIOME RESULT failures=", failures)
    quit(int(failures > 0))
