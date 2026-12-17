extends SceneTree
## Verifica o tile real e a cruz rasterizada, sem mexer em pacote ou save.
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Icon = preload("res://scripts/voxel/vitral_seal_icon.gd")
const ROOT_ICON = preload("res://scripts/voxel/brota_seal_icon.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _region(tile: int) -> Rect2i:
    return Rect2i(Vector2i((tile & 15) * 32, (tile >> 4) * 32), Vector2i(32, 32))


func _run() -> void:
    var target := Rect2i(7, 9, 32, 32)
    var fixture := Image.create(48, 48, false, Image.FORMAT_RGBA8)
    fixture.fill(Color.MAGENTA)
    Icon.draw(fixture, target.position)
    var isolated := true
    for y in 48:
        for x in 48:
            var p := Vector2i(x, y)
            if not target.has_point(p):
                isolated = isolated and fixture.get_pixelv(p) == Color.MAGENTA
    _check(isolated, "a arte altera somente a célula reservada")
    var sprite := fixture.get_region(target)
    var border := true
    var alpha_binary := true
    var total := 0
    var silver := 0
    for y in 32:
        for x in 32:
            var c := sprite.get_pixel(x, y)
            alpha_binary = alpha_binary and (c.a == 0.0 or c.a == 1.0)
            total += int(c.a == 1.0)
            silver += int(c in [Icon.SILVER_DARK, Icon.SILVER, Icon.SILVER_LIGHT])
            if x in [0, 31] or y in [0, 31]:
                border = border and c.a == 0.0
    _check(sprite.get_size() == Vector2i(32, 32) and border and alpha_binary and total >= 350 and total <= 675,
        "32px com %d pontos opacos, alfa binário e borda transparente" % total)
    var four_tips := true
    for p: Vector2i in [Vector2i(6, 15), Vector2i(25, 15), Vector2i(15, 6), Vector2i(15, 25)]:
        four_tips = four_tips and sprite.get_pixelv(p) == Icon.WHITE
    _check(four_tips and sprite.get_pixel(15, 15) == Icon.WHITE and sprite.get_pixel(9, 9) != Icon.WHITE
        and sprite.get_pixel(10, 15) == Icon.LIGHT_BLUE and sprite.get_pixel(15, 10) == Icon.LIGHT_LILAC
        and silver >= 70, "cruz azul/lilás de quatro pontas e friso prateado independentes")

    var tile := Atlas.VITRAL_SEAL
    var region := _region(tile)
    var atlas := Atlas.get_image()
    var actual := atlas.get_region(region)
    var neighbor := atlas.get_region(_region(313))
    var icon := Atlas.icon(tile)
    _check(tile == 314 and Atlas.BROCACO_SEAL == 312 and Atlas.BROTA_SEAL == 313
        and icon.region == Rect2(region) and actual.get_data() == sprite.get_data(),
        "atlas usado pela UI contém o selo 314 e preserva os dois índices anteriores")
    var root_sprite := Image.create(32, 32, false, Image.FORMAT_RGBA8)
    ROOT_ICON.draw(root_sprite, Vector2i.ZERO)
    var silhouette_delta := 0
    for y in 32:
        for x in 32:
            silhouette_delta += int(sprite.get_pixel(x, y).a != root_sprite.get_pixel(x, y).a)
    _check(neighbor.get_data() == root_sprite.get_data()
        and silhouette_delta >= 40, "o vizinho 313 segue intacto e com silhueta distinta")
    var package_base := Image.create(512, 512, false, Image.FORMAT_RGBA8)
    package_base.set_pixel(6, 12, Color.MAGENTA)
    var expanded := Atlas._expanded(package_base)
    _check(expanded.get_pixel(6, 12) == Color.MAGENTA and expanded.get_region(region).get_data() == actual.get_data(),
        "expansão do pacote personalizado não substitui pixels existentes")

    var args := OS.get_cmdline_user_args()
    if args.size() == 1:
        var preview := sprite.duplicate()
        preview.resize(256, 256, Image.INTERPOLATE_NEAREST)
        _check(preview.save_png(args[0]) == OK, "prévia aumentada foi gravada em disco")
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    quit(int(failures != 0))
