extends SceneTree
## Compara o recorte e a grade lógica dos ovos novos com os ovos legados.
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const Geo = preload("res://scripts/voxel/voxel_geometry.gd")
const Ids = preload("res://scripts/core/ids.gd")


func _initialize() -> void:
    _run.call_deferred()


static func _tile(atlas: Image, index: int) -> Image:
    return atlas.get_region(Rect2i((index & 15) * 32, (index >> 4) * 32, 32, 32))


func _run() -> void:
    var source := Atlas.get_image()
    # O original é referência mesmo se o jogador instalou um atlas personalizado.
    var legacy := _tile(Atlas._original, 173)
    var unique := {}
    var failures := 0
    var sheet := Image.create(7 * 40, 80, false, Image.FORMAT_RGBA8)
    sheet.fill(Color("#1c292c"))  # Fundo da barra rápida.
    for i in Ids.BOSS_EGG_NAMES.size():
        var id := Ids.BOSS_EGG_FIRST + i
        var tile := Items.icon_tile(id)
        var egg := _tile(source, tile)
        var mask_ok := true
        var squares_ok := true
        var outline_ok := true
        var contrast := 0.0
        for y in range(32):
            for x in range(32):
                var c := egg.get_pixel(x, y)
                var old := legacy.get_pixel(x, y)
                mask_ok = mask_ok and (c.a == old.a)
                squares_ok = squares_ok and c == egg.get_pixel(x & ~1, y & ~1)
                if old.is_equal_approx(Atlas.EGG_OUTLINE):
                    # A referência também tem pontos do contorno no miolo; só
                    # as bordas do ovo são as mesmas entre todos os temas.
                    var row: int = (y >> 1) - 1
                    if row >= 0 and row < Atlas.EGG_ROWS.size():
                        var width: int = Atlas.EGG_ROWS[row]
                        if row in [0, 13] or (x >> 1) in [8 - width, 7 + width]:
                            outline_ok = outline_ok and c.is_equal_approx(Atlas.EGG_OUTLINE)
                if c.a > .5:
                    contrast = maxf(contrast, c.get_luminance())
        var digest := egg.get_data()
        var icon: AtlasTexture = Atlas.icon(tile)
        var mesh := Geo.hand_mesh(id)
        var good := mask_ok and squares_ok and outline_ok and contrast > .45 and not unique.has(digest) \
            and icon.region.size == Vector2(32, 32) and mesh.get_surface_count() == 1
        if not good:
            failures += 1
        print("PASS " if good else "FAIL ", Items.item_name(id), " recorte=", mask_ok,
            " 2px=", squares_ok, " contorno=", outline_ok, " contraste=", contrast)
        unique[digest] = true
        var dst := Vector2i(i * 40 + 4, 4)
        sheet.blend_rect(_tile(source, 173 + i), Rect2i(0, 0, 32, 32), dst)
        sheet.blend_rect(egg, Rect2i(0, 0, 32, 32), dst + Vector2i(0, 40))
    var args := OS.get_cmdline_user_args()
    if args.size() == 2 and args[0] == "--preview":
        sheet.resize(sheet.get_width() * 3, sheet.get_height() * 3, Image.INTERPOLATE_NEAREST)
        if sheet.save_png(args[1]) != OK:
            failures += 1
    print("ESTILO DOS OVOS: %d/%d" % [Ids.BOSS_EGG_NAMES.size() - failures, Ids.BOSS_EGG_NAMES.size()])
    quit(int(failures != 0))
