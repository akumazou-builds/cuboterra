extends SceneTree
## Registro de item e apresentação sem criar um mundo ou gravar saves.
const Ids = preload("res://scripts/core/ids.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Geometry = preload("res://scripts/voxel/voxel_geometry.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Craft = preload("res://scripts/systems/crafting_system.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Pedestal = preload("res://scripts/entities/boss_reward_pedestal.gd")

class MaterialFixture extends Node3D:
    var mat_opaque := StandardMaterial3D.new()

var failures := 0
var checks := 0

func _initialize() -> void:
    _run.call_deferred()

func check(ok: bool, title: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", title)

func _run() -> void:
    var id := Ids.ARDELUME_SEAL
    var tile := Items.icon_tile(id)
    check(id == 394 and Ids.FERRUM_SEAL == 393 and Ids.BARAO_SEAL == 392 and Ids.VITRAL_SEAL == 391
        and Ids.BROTA_SEAL == 390 and Ids.BROCACO_SEAL == 389 and Ids.MILK == 388,
        "selo 394 sem renumerar os seis IDs vizinhos")
    check(Items.is_valid(id) and not Items.is_block(id) and not Blocks.is_valid(id), "material registrado, não pertence à grade de blocos")
    check(Items.raw_item_name(id) == "Selo da Brasa" and Items.max_stack(id) == 1,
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
        "inventário serializa o id 394 no formato existente sem migração")
    var legacy := Inventory.new()
    legacy.deserialize([[Ids.FERRUM_SEAL, 1, 0, 0], [], [Ids.COBBLE, 5, 0, 0]])
    check(legacy.get_stack(0).id == Ids.FERRUM_SEAL and legacy.get_stack(1) == null
        and legacy.get_stack(2).id == Ids.COBBLE and legacy.get_stack(2).count == 5,
        "inventário antigo abre no leitor atual preservando ID, contagem e posição")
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
    check(tile == 317 and tile == Atlas.ARDELUME_SEAL and tile != Items.icon_tile(Ids.BROCACO_SEAL)
        and tile != Items.icon_tile(Ids.BROTA_SEAL) and tile != Items.icon_tile(Ids.VITRAL_SEAL)
        and tile != Items.icon_tile(Ids.BARAO_SEAL) and tile != Items.icon_tile(Ids.FERRUM_SEAL)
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
    var world := MaterialFixture.new()
    root.add_child(world)
    var hero = load("res://scripts/player/player_controller.gd").new()
    hero.world = world
    var first_person := MeshInstance3D.new()
    var third_person := MeshInstance3D.new()
    hero._pose_item(id, first_person, third_person, 1.0)
    var right_first := first_person.rotation
    var right_third := third_person.rotation
    hero._pose_item(id, first_person, third_person, -1.0)
    check(first_person.mesh == mesh and third_person.mesh == mesh
        and first_person.position.z < 0.0 and third_person.position.z < 0.0
        and is_equal_approx(first_person.rotation.y, -right_first.y)
        and is_equal_approx(third_person.rotation.y, -right_third.y),
        "poses reais das duas mãos usam a mesma malha nas duas câmeras")
    var drop = load("res://scripts/systems/dropped_item.gd").new()
    root.add_child(drop)
    drop.set_physics_process(false)
    drop.setup(null, world, null, null, id, 1, 0, Vector3.ZERO, Vector3.ZERO, 0)
    check(drop.item_id == id and drop.count == 1 and drop._mesh.mesh == mesh,
        "montagem real do item no chão mantém ID, pilha e malha")
    var trophy := Pedestal.build(Vector3i(-3, 14, 2), id, "SeloQA", Color.DARK_SLATE_GRAY, Color.CYAN)
    check(trophy.get_child(1).texture == icon and trophy.get_child(2).text.begins_with("Selo da Brasa"),
        "pedestal comum lê o nome e o ícone registrados")
    trophy.free()
    drop.free()
    first_person.free()
    third_person.free()
    hero.free()
    world.free()
    print("Registro do Selo da Brasa: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures != 0))
