extends SceneTree
## Verifica o tile da Maré, sem mudar nenhum pacote nem abrir um mundo.
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Icon = preload("res://scripts/voxel/barao_seal_icon.gd")
const Brota = preload("res://scripts/voxel/brota_seal_icon.gd")
const Vitral = preload("res://scripts/voxel/vitral_seal_icon.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(pass_test: bool, label: String) -> void:
    print("PASS " if pass_test else "FAIL ", label)
    failures += int(not pass_test)


func _region(tile: int) -> Rect2i:
    return Rect2i((tile & 15) * 32, (tile >> 4) * 32, 32, 32)


func _distance(a: Image, b: Image) -> int:
    var pixels := 0
    for y in 32:
        for x in 32:
            pixels += int(a.get_pixel(x, y).a != b.get_pixel(x, y).a)
    return pixels


func _run() -> void:
    var fixture := Image.create(48, 48, false, Image.FORMAT_RGBA8)
    fixture.fill(Color.MAGENTA)
    var target := Rect2i(7, 9, 32, 32)
    Icon.draw(fixture, target.position)
    var safe := true
    for y in 48:
        for x in 48:
            var p := Vector2i(x, y)
            if not target.has_point(p):
                safe = safe and fixture.get_pixelv(p) == Color.MAGENTA
    _check(safe, "somente a célula reservada é alterada")

    var sprite := fixture.get_region(target)
    var opaque := 0
    var binary := true
    var border := true
    for y in 32:
        for x in 32:
            var a := sprite.get_pixel(x, y).a
            opaque += int(a == 1.0)
            binary = binary and a in [0.0, 1.0]
            if x in [0, 31] or y in [0, 31]:
                border = border and a == 0.0
    _check(sprite.get_size() == Vector2i(32, 32) and opaque > 450 and opaque < 730 and binary and border,
        "32px, %d pixels opacos, alfa binário, borda vazia" % opaque)
    var wheels := sprite.get_pixel(15, 12) == Icon.COPPER_LIGHT and sprite.get_pixel(15, 6) == Icon.COPPER_LIGHT
    var crests := 0
    for x in range(6, 26):
        var top := 0
        var bottom := 0
        for y in range(19, 27):
            var c := sprite.get_pixel(x, y)
            if c in [Icon.FOAM, Icon.WAVE]:
                top += int(y < 23)
                bottom += int(y >= 23)
        crests += int(top > 0 and bottom > 0)
    _check(wheels and crests >= 18 and sprite.get_pixel(10, 3).a == 0.0 and sprite.get_pixel(15, 3).a == 1.0,
        "roda de cobre e duas cristas turquesa legíveis no portão ameado")

    var atlas := Atlas.get_image()
    var tile := Atlas.BARAO_SEAL
    var region := _region(tile)
    var ours := atlas.get_region(region)
    var bell := atlas.get_region(_region(Atlas.BROCACO_SEAL))
    var root_seal := atlas.get_region(_region(Atlas.BROTA_SEAL))
    var prism := atlas.get_region(_region(Atlas.VITRAL_SEAL))
    var icon := Atlas.icon(tile)
    _check(tile == 315 and icon.region == Rect2(region) and ours.get_data() == sprite.get_data(),
        "atlas real entrega tile315 sem redimensionar o desenho")
    var raw := Image.create(32, 32, false, Image.FORMAT_RGBA8)
    Brota.draw(raw, Vector2i.ZERO)
    var root_matched := raw.get_data() == root_seal.get_data()
    Vitral.draw(raw, Vector2i.ZERO)
    _check(root_matched and raw.get_data() == prism.get_data()
        and _distance(sprite, bell) >= 65 and _distance(sprite, root_seal) >= 65 and _distance(sprite, prism) >= 65,
        "os três selos mantêm índices, com silhuetas de alfa distintas da Maré")
    var base := Image.create(512, 512, false, Image.FORMAT_RGBA8)
    base.set_pixel(12, 6, Color.MAGENTA)
    var expanded := Atlas._expanded(base)
    _check(expanded.get_pixel(12, 6) == Color.MAGENTA and expanded.get_region(region).get_data() == sprite.get_data(),
        "expansão mantém o pacote de textura original")
    var args := OS.get_cmdline_user_args()
    if args.size() == 1:
        var preview := sprite.duplicate()
        preview.resize(256, 256, Image.INTERPOLATE_NEAREST)
        _check(preview.save_png(args[0]) == OK, "prévia externa gerada")
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    quit(int(failures != 0))
