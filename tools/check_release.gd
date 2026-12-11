extends SceneTree

const Ids = preload("res://scripts/core/ids.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Craft = preload("res://scripts/systems/crafting_system.gd")
const Stack = preload("res://scripts/player/item_stack.gd")

var failures := 0

func _initialize() -> void:
    _check_release.call_deferred()

func check(ok: bool, label: String) -> void:
    if not ok:
        failures += 1
        printerr(label)

func _check_release() -> void:
    var catalog: Array = Items.creative_list()
    var image: Image = Atlas.get_image()
    check(Ids.BEDROCK in catalog, "Bedrock ausente do Criativo")
    for id in range(Ids.SNOW_LAYER_FIRST, Ids.SNOW_LAYER_LAST + 1):
        check(id in catalog, "Camada de neve ausente do Criativo: %d" % id)
    for id in Items.ITEMS.keys():
        check(id in catalog, "Item ausente do Criativo: %d" % id)
    for id in catalog:
        var tile: int = Items.icon_tile(id)
        var rect := Rect2i((tile & 15) * 32, (tile >> 4) * 32, 32, 32)
        check(tile >= 0 and image.get_region(rect).get_used_rect().has_area(),
            "Ícone vazio: %s (%d)" % [Items.item_name(id), id])
    for id in [Ids.COPPER_ORE, Ids.PLATINUM_ORE]:
        var result: Dictionary = Craft.match_grid([Stack.new(id,1),null,Stack.new(id,1),null],2)
        check(result.get("id") == (Ids.COPPER_INGOT if id == Ids.COPPER_ORE else Ids.PLATINUM_INGOT),
            "Receita vertical ausente")
    var alloy := Craft.match_grid([Stack.new(Ids.IRON_INGOT,1),Stack.new(Ids.PLATINUM_INGOT,1),
        null,Stack.new(Ids.COPPER_INGOT,1)],2)
    check(alloy.get("id") == Ids.TULAMEENITE_INGOT, "Receita de tulameenita ausente")
    var deborite := Craft.match_grid([Stack.new(Ids.DEBORITE,1),Stack.new(Ids.PLATINUM_INGOT,1),null,null],2)
    check(deborite.get("id") == Ids.DEBORITE_INGOT, "Receita de deborita ausente")
    var chestplate: int = Ids.ARMOR_FIRST + 5 * Ids.ARMOR_PIECES + 1
    var bonus := Craft.match_grid([Stack.new(chestplate,1,45,2),Stack.new(Ids.PROTECTION_RUNE,1),null,null],2)
    check(bonus.get("protection") == 3 and bonus.get("durability") == 45
        and is_equal_approx(Items.enchantability(chestplate),1.30), "Proteção de tulameenita incorreta")
    print("Cuboterra · %d entradas no Criativo · %d falhas" % [catalog.size(), failures])
    quit(1 if failures else 0)
