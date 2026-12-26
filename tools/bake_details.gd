extends SceneTree
## Moldes auxiliares usados também por pacotes de 32 px importados pelo jogador.
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")


func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    var image := Image.load_from_file(args[0])
    if image == null or image.get_size() != Vector2i(512, 512):
        quit(1)
        return
    image.convert(Image.FORMAT_RGBA8)
    Atlas._icons_013(image, true)
    var expanded := Atlas._expanded(image)
    quit(int(expanded.save_png(args[1]) != OK))
