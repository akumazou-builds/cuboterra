extends SceneTree
## Arte de 32 px, acesso real pelo atlas, alfa binário e isolamento da célula.
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Icon = preload("res://scripts/voxel/brota_seal_icon.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _run() -> void:
    var size := Vector2i(32, 32)
    var dst := Vector2i(7, 9)
    var cell := Rect2i(dst, size)
    var fixture := Image.create(48, 48, false, Image.FORMAT_RGBA8)
    fixture.fill(Color.MAGENTA)
    Icon.draw(fixture, dst)
    var safe := true
    for y in 48:
        for x in 48:
            var pt := Vector2i(x, y)
            if not cell.has_point(pt):
                safe = safe and fixture.get_pixelv(pt) == Color.MAGENTA
    _check(safe, "a arte altera apenas o quadrado reservado")
    var source := fixture.get_region(cell)
    var border := true
    var binary := true
    var used := 0
    var leaf := 0
    var roots := 0
    for y in 32:
        for x in 32:
            var color := source.get_pixel(x, y)
            binary = binary and (color.a == 0.0 or color.a == 1.0)
            used += int(color.a > 0.0)
            if x in [0, 31] or y in [0, 31]:
                border = border and color.a == 0.0
            if y < 18 and color in [Icon.SPROUT[2], Icon.SPROUT[3]]:
                leaf += 1
            if y >= 18 and color in [Icon.ROOT[1], Icon.ROOT[2]]:
                roots += 1
    _check(source.get_size() == size and border and binary and used > 350 and used < 750,
        "32 × 32, %d pixels opacos, alfa binário e margem transparente" % used)
    _check(leaf >= 20 and roots >= 20, "o broto claro e as raízes de bronze são traços distintos")

    var tile := Atlas.BROTA_SEAL
    var offset := Vector2i((tile & 15) * 32, (tile >> 4) * 32)
    var region := Rect2i(offset, size)
    var actual := Atlas.get_image().get_region(region)
    var icon := Atlas.icon(tile)
    _check(tile == 313 and Atlas.BROCACO_SEAL == 312 and icon.region == Rect2(region)
        and actual.get_data() == source.get_data(), "o tile 313 contém os pixels reais e não desloca o Selo do Sino")
    var sample := Image.create(512, 512, false, Image.FORMAT_RGBA8)
    sample.set_pixel(14, 12, Color.MAGENTA)
    var expanded := Atlas._expanded(sample)
    _check(expanded.get_pixel(14, 12) == Color.MAGENTA and expanded.get_region(region).get_data() == actual.get_data(),
        "pacote base de 512 px preservado; selo permanece igual após expansão")
    var args := OS.get_cmdline_user_args()
    if args.size() == 1:
        var preview := source.duplicate()
        preview.resize(256, 256, Image.INTERPOLATE_NEAREST)
        _check(preview.save_png(args[0]) == OK, "prévia aumentada pode ser gravada em disco")
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    quit(int(failures != 0))
