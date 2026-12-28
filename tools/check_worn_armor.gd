extends SceneTree

const Ids = preload("res://scripts/core/ids.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Preview = preload("res://scripts/ui/avatar_preview.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
    _run.call_deferred()

func _check(ok: bool, label: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)

func _id(family: int, piece: int) -> int:
    return (Ids.TULAMEENITE_TRANSMUTED_FIRST if family == 6 else Ids.ARMOR_FIRST + family * 4) + piece

func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var key: String = root.get_node("SaveManager").create_world("QA armaduras", 121126, Ids.MODE_CREATIVE, 0, 3)
    if not root.get_node("Game").start_world(key):
        quit(2)
        return
    var end := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < end and (not is_instance_valid(current_scene) or not current_scene.get("started")):
        await process_frame
    if not is_instance_valid(current_scene) or not current_scene.get("started"):
        quit(2)
        return
    var game: Node = current_scene
    var player: Node = game.player
    var inv: Inventory = game.inventory
    var preview := Preview.new()
    root.add_child(preview)
    var gallery := Node3D.new()
    gallery.name = "CuboterraWornArmor"
    var materials := {}
    for family in range(7):
        for piece in range(4):
            var id := _id(family, piece)
            inv.slots[Inventory.ARMOR_START + piece] = Stack.new(id, 1, ItemDB.max_durability(id))
        inv.changed.emit()
        preview.sync(player)
        var index := 0
        var multi_piece := true
        for piece in range(4):
            var id := _id(family, piece)
            var part: MeshInstance3D = player._armor[piece][0]
            var material: StandardMaterial3D = part.material_override
            var pixels := material.albedo_texture.get_image()
            materials[hash(pixels.get_data())] = true
            var uv: PackedVector2Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
            _check(pixels.get_size() == Vector2i(192, 32) and pixels.get_format() == Image.FORMAT_RGB8
                and material.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST and uv.size() >= 24 * 6 and uv.size() % 24 == 0
                and uv[0].x < .17 and uv[23].x > .8
                and ItemDB.is_valid(id), "material %d peça %d com seis faces de 32px" % [family, piece])
            for component: MeshInstance3D in player._armor[piece]:
                multi_piece = multi_piece and component.visible and component.material_override == material
                multi_piece = multi_piece and preview._armor[index].visible and preview._armor[index].material_override == material and preview._armor[index].mesh == component.mesh
                index += 1
        _check(multi_piece, "prévia e avatar usam as mesmas peças da família %d" % family)
        if OS.get_cmdline_user_args().has("gallery"):
            var avatar: Node3D = preview.model.duplicate(0)
            avatar.position = Vector3(float(family - 3) * 1.15, 0.0, 0.0)
            avatar.rotation.y = PI - .30
            avatar.name = "Family%d" % family
            gallery.add_child(avatar)
            for part: MeshInstance3D in avatar.find_children("*", "MeshInstance3D", true, false):
                if not part.visible or part.mesh == null:
                    part.free()
    _check(materials.size() == 28, "28 conjuntos de pixels distintos")
    inv.clear()
    preview.sync(player)
    for part in preview._armor:
        _check(not part.visible, "remove cobertura no retrato ao desequipar")
    if OS.get_cmdline_user_args().has("gallery"):
        var document := GLTFDocument.new()
        var state := GLTFState.new()
        root.add_child(gallery)
        var ok := document.append_from_scene(gallery, state)
        if ok == OK:
            ok = document.write_to_filesystem(state, "user://armor-preview.glb")
        _check(ok == OK, "exporta geometria real do retrato para prévia externa")
        root.remove_child(gallery)
    gallery.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(.25).timeout
    print("ARMADURA %d/%d" % [checks - failures, checks])
    quit(int(failures > 0))
