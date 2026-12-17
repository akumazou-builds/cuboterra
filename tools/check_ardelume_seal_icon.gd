extends SceneTree
## Verifica o selo da Brasa no atlas real sem mexer no pacote ou em saves.
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Icon = preload("res://scripts/voxel/ardelume_seal_icon.gd")
const Ferrum = preload("res://scripts/voxel/ferrum_seal_icon.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _tile(tile: int) -> Rect2i:
    return Rect2i((tile & 15) * 32, (tile >> 4) * 32, 32, 32)


func _is_coil(c: Color) -> bool:
    return c == Icon.RED or c == Icon.ORANGE or c == Icon.RED_DARK


func _run() -> void:
    var target := Rect2i(8, 7, 32, 32)
    var fixture := Image.create(48, 48, false, Image.FORMAT_RGBA8)
    fixture.fill(Color.MAGENTA)
    Icon.draw(fixture, target.position)
    var moved := false
    for y in 48:
        for x in 48:
            var p := Vector2i(x, y)
            if not target.has_point(p):
                moved = moved or fixture.get_pixelv(p) != Color.MAGENTA
    _check(not moved, "a arte se limita à célula de destino")
    var sprite := fixture.get_region(target)
    var opaque := 0
    var binary := true
    var margin := true
    var suns := 0
    var central := true
    for y in 32:
        for x in 32:
            var c := sprite.get_pixel(x, y)
            opaque += int(c.a == 1.0)
            binary = binary and c.a in [0.0, 1.0]
            if x in [0, 31] or y in [0, 31]:
                margin = margin and c.a == 0.0
            if c == Icon.SUN:
                suns += 1
                central = central and x >= 14 and x <= 17 and y >= 16 and y <= 19
    _check(sprite.get_size() == Vector2i(32, 32) and opaque >= 470 and opaque <= 710 and binary and margin,
        "32px, %d pixels opacos com alfa de contorno limpo" % opaque)
    var reduced: Image = sprite.duplicate()
    reduced.resize(16, 16, Image.INTERPOLATE_NEAREST)
    var bright := 0
    var ruby := 0
    for y in 16:
        for x in 16:
            var c := reduced.get_pixel(x, y)
            bright += int(c in [Icon.SUN, Icon.AMBER])
            ruby += int(c == Icon.RED)
    var curve := _is_coil(sprite.get_pixel(22, 7)) and _is_coil(sprite.get_pixel(8, 15))
    curve = curve and _is_coil(sprite.get_pixel(11, 23)) and _is_coil(sprite.get_pixel(21, 19))
    _check(suns >= 4 and central and bright >= 3 and ruby >= 12 and curve,
        "uma brasa central com cauda de carvão vermelha legível a 16px")

    var atlas := Atlas.get_image()
    var tile := Atlas.ARDELUME_SEAL
    var actual := atlas.get_region(_tile(tile))
    var third := atlas.get_region(_tile(316))
    var previous := Image.create(32, 32, false, Image.FORMAT_RGBA8)
    Ferrum.draw(previous, Vector2i.ZERO)
    var delta := 0
    for y in 32:
        for x in 32:
            delta += int(actual.get_pixel(x, y).a != third.get_pixel(x, y).a)
    var handle := Atlas.icon(tile)
    _check(tile == 317 and handle.region == Rect2(_tile(tile)) and actual.get_data() == sprite.get_data(),
        "interface recebe o tile 317 original, sem remapear pixels")
    _check(Atlas.BROCACO_SEAL == 312 and Atlas.BROTA_SEAL == 313 and Atlas.VITRAL_SEAL == 314
        and Atlas.BARAO_SEAL == 315 and Atlas.FERRUM_SEAL == 316 and delta >= 58 and third.get_data() == previous.get_data(),
        "preserva os cinco índices e distingue a silhueta da Magnetita")
    var pack := Image.create(512, 512, false, Image.FORMAT_RGBA8)
    pack.set_pixel(13, 8, Color.MAGENTA)
    var expanded := Atlas._expanded(pack)
    _check(expanded.get_pixel(13, 8) == Color.MAGENTA and expanded.get_region(_tile(tile)).get_data() == actual.get_data(),
        "expansão preserva a base de 512px")
    var args := OS.get_cmdline_user_args()
    if args.size() == 1:
        var preview := sprite.duplicate()
        preview.resize(256, 256, Image.INTERPOLATE_NEAREST)
        _check(preview.save_png(args[0]) == OK, "prévia gerada fora da árvore de fontes")
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    quit(int(failures != 0))
