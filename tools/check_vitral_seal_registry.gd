extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Geometry = preload("res://scripts/voxel/voxel_geometry.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Craft = preload("res://scripts/systems/crafting_system.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
    _run.call_deferred()

func check(ok: bool, title: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", title)

func _run() -> void:
    var id := Ids.VITRAL_SEAL
    var tile := Items.icon_tile(id)
    check(id == 391 and Ids.BROTA_SEAL == 390 and Ids.BROCACO_SEAL == 389 and Ids.MILK == 388, "selo 391 sem renumerar os três IDs vizinhos")
    check(Items.is_valid(id) and not Items.is_block(id) and not Blocks.is_valid(id), "material registrado, não pertence à grade de blocos")
    check(Items.raw_item_name(id) == "Selo do Prisma" and Items.max_stack(id) == 1,
        "nome e pilha unitária corretos")
    check(Items.ITEMS[id].kind == Items.KIND_MATERIAL and not Items.is_tool_item(id)
        and Items.armor_piece(id) < 0 and Items.max_durability(id) == 0
        and Items.food_value(id) == 0.0 and Items.fuel_value(id) == 0.0,
        "registro não introduz arma, armadura, durabilidade, comida ou combustível")
    check(Items.creative_list().count(id) == 1, "lista automática do Criativo tem exatamente um registro")
    var panel := VBoxContainer.new()
    var catalog = load("res://scripts/ui/inventory_ui.gd").new()
    catalog.add_child(panel)
    catalog._build_palette(panel)
    var matches := []
    for slot in panel.find_children("*", "Control", true, false):
        if slot.get_meta("palette_id", -1) == id:
            matches.append(slot)
    check(matches.size() == 1 and matches.front().stack.id == id and matches.front().stack.count == 1
        and matches.front().visible, "paleta real constrói um slot visível com uma unidade")
    catalog._preview.free()
    catalog.free()

    var inventory := Inventory.new()
    check(inventory.add_item(id, 2) == 0 and inventory.count_of(id) == 2
        and inventory.get_stack(0).count == 1 and inventory.get_stack(1).count == 1,
        "duas unidades usam dois espaços em vez de formar pilha")
    var serialized := inventory.serialize()
    var restored := Inventory.new()
    restored.deserialize(JSON.parse_string(JSON.stringify(serialized)))
    check(restored.serialize() == serialized and restored.count_of(id) == 2,
        "inventário serializa o id 391 no formato existente sem migração")
    for i in range(2, Inventory.SIZE):
        restored.slots[i] = Stack.new(Ids.COBBLE, 64)
    check(not restored.can_add(id, 1) and restored.add_item(id, 1) == 1 and restored.count_of(id) == 2,
        "bolsa cheia não absorve outro selo numa pilha existente")

    var defined_recipe := false
    for recipe: Dictionary in Craft.RECIPES:
        if recipe.id == id or id in recipe.get("unordered", []):
            defined_recipe = true
        for row: Array in recipe.get("pattern", []):
            if id in row:
                defined_recipe = true
    check(not defined_recipe, "sem receita de fabricação ou upgrade")
    check(tile == 314 and tile == Atlas.VITRAL_SEAL and tile != Items.icon_tile(Ids.BROCACO_SEAL)
        and tile != Items.icon_tile(Ids.BROTA_SEAL)
        and tile != Items.icon_tile(Ids.MILK), "tile dedicado e distinto dos vizinhos")
    var icon := Atlas.icon(tile)
    var region := Rect2i((tile & 15) * Atlas.TILE_SIZE, (tile >> 4) * Atlas.TILE_SIZE, Atlas.TILE_SIZE, Atlas.TILE_SIZE)
    var artwork := Atlas.get_image().get_region(region)
    check(icon.region == Rect2(region) and artwork.get_size() == Vector2i(32, 32)
        and artwork.get_used_rect().has_area() and artwork.get_pixel(0, 0).a == 0.0,
        "ícone de inventário é arte RGBA 32 px no tile correto")
    var mesh := Geometry.item_mesh(id)
    var uvs: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
    var uv_rect: Rect2 = Geometry.RECTS[tile]
    var uv_matches := uvs.size() == 4
    for uv in uvs:
        uv_matches = uv_matches and uv.x >= uv_rect.position.x and uv.y >= uv_rect.position.y \
            and uv.x <= uv_rect.end.x and uv.y <= uv_rect.end.y
    check(uv_matches, "mão, prévia e item derrubado usam a região do selo pelo caminho voxel genérico")
    print("Registro do Selo do Prisma: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures != 0))
