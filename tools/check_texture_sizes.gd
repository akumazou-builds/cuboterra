extends SceneTree
## Testa os recursos já referenciados pelo mundo e pela interface durante a troca.
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
var failures := 0


func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, label: String) -> void:
    if not ok:
        failures += 1
        printerr("FAIL ", label)


func run() -> void:
    var settings = root.get_node("Settings")
    var texture := Atlas.get_texture()
    var icon := Atlas.icon(Atlas.CHERRY_LEAVES)
    var extension := Atlas.icon(Atlas.MINECART)
    var stairs := Atlas.piece_icon(8, Atlas.PLANKS)
    var logical := Atlas.get_image()
    for size: int in [16,64,32,16,32,64]:
        settings.texture_size = size
        settings.apply_video()
        await process_frame
        check(Atlas.get_texture()==texture and texture.get_size()==Vector2(16*size,32*size),"textura compartilhada")
        check(logical==Atlas.get_image() and logical.get_size()==Vector2i(512,1024),"máscaras e mãos")
        check(icon==Atlas.icon(185) and icon.region==Rect2(9*size,11*size,size,size),"sakura")
        check(stairs==Atlas.piece_icon(8,Atlas.PLANKS) and stairs.get_width()==size,"escada")
        check(extension.region==Rect2(3*size,22*size,size,size),"segunda página")
        var displayed := Atlas._display
        check(displayed.has_mipmaps(),"mipmaps")
        var occupied := 0
        for tile in 512:
            var base := logical.get_region(Rect2i((tile%16)*32,(tile/16)*32,32,32))
            var cell := displayed.get_region(Atlas._region(tile))
            var active := base.get_used_rect().has_area()
            check(active==cell.get_used_rect().has_area(),"célula %d" % tile)
            if active:
                occupied += 1
                if base.detect_alpha()==Image.ALPHA_NONE:
                    check(cell.detect_alpha()==Image.ALPHA_NONE,"opacidade %d" % tile)
        check(occupied==366,"duas páginas completas")
        var seams := {}
        for tile in [10,11,12,13,14,41,42]:
            var face := displayed.get_region(Atlas._region(tile))
            var signature := face.get_data().hex_encode()
            check(not seams.has(signature), "veio repetido %d" % tile)
            seams[signature] = true
        for tile in [61,64,67,70,191,205,206,321,322,323,324,357]:
            var art := displayed.get_region(Atlas._region(tile))
            check(art.detect_alpha()!=Image.ALPHA_NONE and art.get_used_rect().size.y >= size/2,"silhueta %d" % tile)
        print(size," px, ",occupied," células ocupadas")
    Atlas.select_size(48)
    check(Atlas.display_size==32,"valor inválido")
    print("TEXTURES failures=",failures)
    quit(int(failures>0))
