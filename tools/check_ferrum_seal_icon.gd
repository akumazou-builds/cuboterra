extends SceneTree
## Valida o tile da Magnetita sem abrir mundo nem substituir o pacote.
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Icon = preload("res://scripts/voxel/ferrum_seal_icon.gd")
const Brota = preload("res://scripts/voxel/brota_seal_icon.gd")
const Vitral = preload("res://scripts/voxel/vitral_seal_icon.gd")
const Barao = preload("res://scripts/voxel/barao_seal_icon.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _region(tile: int) -> Rect2i:
    return Rect2i((tile & 15) * 32, (tile >> 4) * 32, 32, 32)


func _mask_distance(a: Image, b: Image) -> int:
    var total := 0
    for y in 32:
        for x in 32:
            total += int(a.get_pixel(x, y).a != b.get_pixel(x, y).a)
    return total


func _run() -> void:
    var target := Rect2i(6, 7, 32, 32)
    var fixture := Image.create(48, 48, false, Image.FORMAT_RGBA8)
    fixture.fill(Color.MAGENTA)
    Icon.draw(fixture, target.position)
    var clipped := true
    for y in 48:
        for x in 48:
            var p := Vector2i(x, y)
            if not target.has_point(p):
                clipped = clipped and fixture.get_pixelv(p) == Color.MAGENTA
    _check(clipped, "desenha apenas na célula autorizada")
    var sprite := fixture.get_region(target)
    var binary := true
    var border := true
    var skin := 0
    for y in 32:
        for x in 32:
            var c := sprite.get_pixel(x, y)
            binary = binary and c.a in [0.0, 1.0]
            skin += int(c.a == 1.0)
            if x in [0, 31] or y in [0, 31]:
                border = border and c.a == 0.0
    _check(sprite.get_size() == Vector2i(32, 32) and binary and border and skin > 400 and skin < 650,
        "32px, %d pixels opacos e margem alfa" % skin)

    var points := PackedVector2Array()
    for y in 32:
        for x in 32:
            if sprite.get_pixel(x, y) == Icon.HIT:
                points.append(Vector2(x, y))
    var points_are_three := points.size() == 3
    var small := sprite.duplicate()
    small.resize(16, 16, Image.INTERPOLATE_NEAREST)
    for p: Vector2i in Icon.CENTERS:
        points_are_three = points_are_three and Vector2(p) in points
        # Uma área por marca retém contraste mesmo amostrando metade dos pixels.
        var highlight := false
        var at := p / 2
        for h in range(-1, 2):
            for w in range(-1, 2):
                var c: Color = small.get_pixelv(at + Vector2i(w, h))
                highlight = highlight or c == Icon.HIT or c == Icon.BRONZE
        points_are_three = points_are_three and highlight
    _check(points_are_three, "três marcas de impacto independentes conservam contraste a 16px")

    var atlas := Atlas.get_image()
    var tile := Atlas.FERRUM_SEAL
    var actual := atlas.get_region(_region(tile))
    var neighbors := [atlas.get_region(_region(312)), atlas.get_region(_region(313)),
        atlas.get_region(_region(314)), atlas.get_region(_region(315))]
    var baseline := Image.create(32, 32, false, Image.FORMAT_RGBA8)
    var unchanged := true
    for i in range(1, 4):
        var draw: GDScript = [Brota, Vitral, Barao][i - 1]
        draw.draw(baseline, Vector2i.ZERO)
        unchanged = unchanged and neighbors[i].get_data() == baseline.get_data()
    var dissimilar := true
    for adjacent: Image in neighbors:
        dissimilar = dissimilar and _mask_distance(sprite, adjacent) >= 62
    var view := Atlas.icon(tile)
    _check(tile == 316 and view.region == Rect2(_region(tile)) and sprite.get_data() == actual.get_data(),
        "o atlas entrega o tile 316 com os pixels esperados")
    _check(unchanged and dissimilar and Atlas.BROCACO_SEAL == 312 and Atlas.BROTA_SEAL == 313
        and Atlas.VITRAL_SEAL == 314 and Atlas.BARAO_SEAL == 315,
        "contorno distingue Magnetita dos quatro selos e os tiles anteriores permanecem")
    var pack := Image.create(512, 512, false, Image.FORMAT_RGBA8)
    pack.set_pixel(23, 12, Color.MAGENTA)
    var expanded := Atlas._expanded(pack)
    _check(expanded.get_pixel(23, 12) == Color.MAGENTA and expanded.get_region(_region(tile)).get_data() == actual.get_data(),
        "a expansão preserva o pacote fonte de 512px")
    var args := OS.get_cmdline_user_args()
    if args.size() == 1:
        var preview := sprite.duplicate()
        preview.resize(256, 256, Image.INTERPOLATE_NEAREST)
        _check(preview.save_png(args[0]) == OK, "prévia fora do repositório gerada")
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    quit(int(failures != 0))
