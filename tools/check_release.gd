extends SceneTree

const Ids = preload("res://scripts/core/ids.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Craft = preload("res://scripts/systems/crafting_system.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const _INDUSTRIAL_KINDS := ["piston", "sticky", "bench", "press", "crusher", "hopper", "dispenser",
    "switch", "repeater", "inverter", "plate", "button", "cable", "hoist"]

var failures := 0

func _initialize() -> void:
    _check_release.call_deferred()

func check(ok: bool, label: String) -> void:
    if not ok:
        failures += 1
        printerr(label)

func _check_index_batches() -> void:
    const Job = preload("res://scripts/voxel/distant_surface_job.gd")
    var original := Job.QUAD_INDICES.duplicate()
    check(Job._batch_indices(0).is_empty(),"Lote vazio ganhou triângulos")
    check(Job._batch_indices(Job.INDEX_FACES)==original,"Índices truncados no limite da tabela")
    var extended := Job._batch_indices(Job.INDEX_FACES+3)
    var expected := PackedInt32Array()
    for n in range(Job.INDEX_FACES,Job.INDEX_FACES+3):
        var v := n*4
        expected.append_array(PackedInt32Array([v,v+1,v+2,v,v+2,v+3]))
    check(extended.slice(0,original.size())==original and extended.slice(original.size())==expected,
        "Falha nos índices acima de 65.536 vértices")
    check(Job.QUAD_INDICES==original,"Lote excedente modificou a tabela compartilhada")


func _check_horizon() -> void:
    _check_index_batches()
    var terrain = preload("res://scripts/voxel/terrain_generator.gd").new(121126)
    var result = preload("res://scripts/voxel/chunk_results.gd").new()
    var job = preload("res://scripts/voxel/distant_surface_job.gd").new()
    var spacing: int = load("res://scripts/voxel/distant_surface.gd").spacing_for(2)
    job.build(Vector3i(-2,spacing,2),121126,result)
    var page: Dictionary = result.take_all()[0]
    _compare_sectors(page,page.key,result)
    var forest_key := Vector3i(0,4,-3)
    var forest = preload("res://scripts/voxel/distant_surface_job.gd").new()
    forest.build(forest_key,121126,result)
    _compare_sectors(result.take_all()[0],forest_key,result)
    var relief_key := Vector3i(-1,8,3)
    var relief = preload("res://scripts/voxel/distant_surface_job.gd").new()
    relief.build(relief_key,121126,result)
    _compare_sectors(result.take_all()[0],relief_key,result)
    for step in [16,32]:
        var distant_key := Vector3i(5,step,-2)
        var direct = preload("res://scripts/voxel/distant_surface_job.gd").new()
        var batched = preload("res://scripts/voxel/distant_surface_job.gd").new()
        direct.build(distant_key,121126,result)
        batched.build(distant_key,121126,result,1.0,false,true)
        var pages: Array = result.take_all()
        check(pages[0].indices==pages[1].indices and pages[0].v==pages[1].v and pages[0].bytes==pages[1].bytes,
            "Página sem setores alterada no passo %d" % step)
    var village_key := Vector3i(0,1,0)
    var field = preload("res://scripts/voxel/distant_surface_job.gd").new()
    field.build(village_key,1557406479,result)
    var meadow: Dictionary = result.take_all()[0]
    check(not meadow.flowers.is_empty(),"Faltou a amostra de flores da vila")
    _compare_sectors(meadow,village_key,result,1557406479)
    var tops := PackedFloat32Array()
    tops.resize(65536)
    var trunks := {}
    var first := true
    for i in range(0,page.v.size(),4):
        if page.uv[i].x != 2:
            first = false
            continue
        var a: Vector3 = page.v[i]
        var b: Vector3 = page.v[i+2]
        if first:
            for z in range(int(a.z),int(b.z)):
                for x in range(int(a.x),int(b.x)):
                    tops[x+256*z] = a.y
        elif roundi(page.colors[i].a * 255) in [Atlas.OAK_LOG_SIDE,111,125]:
            trunks[Vector2i(int(a.x),int(a.z))] = Vector2i(int(a.y),roundi(page.colors[i].a*255))
    var mismatch := 0
    var rivers := 0
    var expected := {}
    for z in range(256):
        for x in range(256):
            var col: Vector2i = terrain.column(x-512,z+512)
            var target := float(col.x+1)
            if col.x < terrain.SEA_LEVEL:
                rivers += 1
                target = terrain.SEA_LEVEL + Ids.water_height(Ids.WATER)
            mismatch += int(tops[x+256*z] != target)
            if (x&3)==0 and (z&3)==0:
                var hs: int = terrain._hash3((x-512)>>2,(z+512)>>2,101)
                var point := Vector2i(x+(hs&3),z+((hs>>2)&3))
                var tx := point.x-512
                var tz := point.y+512
                var tree: Vector2i = terrain.column(tx,tz)
                if terrain.tree_allowed(tx,tz,tree,hs):
                    expected[point] = Vector2i(tree.x + 1 + terrain.tree_height(tree.y,hs),Items.icon_tile(terrain.forest_log(tree.y,hs)))
    print("Horizonte · 65536 colunas, ",rivers," com água, ",trunks.size()," troncos, ",mismatch," alturas divergentes")
    check(mismatch == 0 and rivers > 0 and expected == trunks and not trunks.is_empty(), "Geometria distante divergente")


# Contrato de IDs públicos, independente das tabelas que geram a paleta.
# Novos itens entram aqui junto da definição. Estados de mundo ficam fora.
func _audit_palette(catalog: Array) -> void:
    var expected := range(1,34) + range(42,54) + range(55,61) + range(62,86) + [91] + range(107,149) + range(176,214) + [214,222,224,232,234,242,244,252,254] + range(256,440)
    expected.erase(Ids.PROTECTION_RUNE)
    check([Ids.WATER, Ids.FLOW_FIRST, Ids.FLOW_LAST, Ids.FLOW_FALLING] == [23, 34, 40, 41], "IDs da fonte ou dos fluxos alterados")
    check([Ids.CABINET,Ids.BOOKCASE,Ids.BUCKET,Ids.WATER_BUCKET] == [107,108,372,373], "IDs novos alterados")
    var trophy_ids := [Ids.BROCACO_SEAL, Ids.BROTA_SEAL, Ids.VITRAL_SEAL, Ids.BARAO_SEAL,
        Ids.FERRUM_SEAL, Ids.ARDELUME_SEAL]
    check(Ids.MILK == 388 and trophy_ids == [389, 390, 391, 392, 393, 394],
        "IDs do leite ou dos seis selos alterados")
    var assigned := {}
    var constants: Dictionary = (Ids as Script).get_script_constant_map()
    for name in constants:
        var value = constants[name]
        if typeof(value) != TYPE_INT or value < 256:
            continue
        check(not assigned.has(value),"Constantes duplicadas para %d" % value)
        assigned[value] = name
        check(value in expected or value == Ids.PROTECTION_RUNE, "Atualize o contrato para o item %s" % name)
    check([Ids.ZOMBIE_EGG,Ids.SKELETON_EGG,Ids.SQUIRREL_EGG,Ids.NUT] == [363,364,365,366],"IDs de ovos ou noz alterados")
    var ui = load("res://scripts/ui/inventory_ui.gd").new()
    var panel := VBoxContainer.new()
    ui.add_child(panel)
    ui._build_palette(panel)
    var slots := []
    for node in panel.find_children("*","Control",true,false):
        if node.has_meta("palette_id"):
            var id: int = node.get_meta("palette_id")
            check(node.stack != null and node.stack.id == id and node.stack.count == Items.max_stack(id) and node.visible,"Slot inválido %d" % id)
            slots.append(id)
    slots.sort()
    ui._choose_catalog(8)
    var creatures := 0
    for slot in ui._catalog_grid.get_children():
        if slot.visible:
            creatures += 1
            check(ui.catalog_of(slot.stack.id) == 8,"Categoria de criaturas")
    check(creatures == 25,"18 ovos regulares e 7 chefes")
    ui._choose_catalog(0)
    ui._query.text = str(Ids.MILK)
    ui._filter_catalog()
    var matches := 0
    for slot in ui._catalog_grid.get_children():
        if slot.visible:
            matches += 1
            check(slot.stack.id == Ids.MILK,"Busca por ID exato")
    check(matches == 1 and Items.icon_tile(Ids.MILK) != Items.icon_tile(Ids.BROCACO_SEAL),"Frasco de leite separado do selo")
    ui._query.clear()
    ui._filter_catalog()
    check(slots == expected and catalog == expected,"IDs ausentes, internos ou duplicados na paleta")
    check(slots.count(Ids.BROTA_SEAL) == 1 and catalog.count(Ids.BROTA_SEAL) == 1
        and Items.max_stack(Ids.BROTA_SEAL) == 1 and not Items.is_block(Ids.BROTA_SEAL),
        "Selo da Raiz Desperta precisa de exatamente um slot Criativo e não pode virar bloco")
    check(slots.count(Ids.VITRAL_SEAL) == 1 and catalog.count(Ids.VITRAL_SEAL) == 1
        and Items.max_stack(Ids.VITRAL_SEAL) == 1 and not Items.is_block(Ids.VITRAL_SEAL),
        "Selo do Prisma precisa de exatamente um slot Criativo e não pode virar bloco")
    check(slots.count(Ids.BARAO_SEAL) == 1 and catalog.count(Ids.BARAO_SEAL) == 1
        and Items.max_stack(Ids.BARAO_SEAL) == 1 and not Items.is_block(Ids.BARAO_SEAL),
        "Selo da Maré precisa de exatamente um slot Criativo e não pode virar bloco")
    check(slots.count(Ids.FERRUM_SEAL) == 1 and catalog.count(Ids.FERRUM_SEAL) == 1
        and Items.max_stack(Ids.FERRUM_SEAL) == 1 and not Items.is_block(Ids.FERRUM_SEAL),
        "Selo da Magnetita precisa de exatamente um slot Criativo e não pode virar bloco")
    check(slots.count(Ids.ARDELUME_SEAL) == 1 and catalog.count(Ids.ARDELUME_SEAL) == 1
        and Items.max_stack(Ids.ARDELUME_SEAL) == 1 and not Items.is_block(Ids.ARDELUME_SEAL),
        "Selo da Brasa precisa de exatamente um slot Criativo e não pode virar bloco")
    check(catalog.size() == 348 and Ids.POWERED_TRACK == 431 and 431 in catalog and 438 in catalog and catalog.count(Ids.WINDMILL) == 1 and not Items.is_valid(440) and Items.is_valid(Ids.PROTECTION_RUNE)
        and Ids.PROTECTION_RUNE not in catalog, "348 itens; runa só carrega saves antigos")
    for index in Ids.BOSS_EGG_NAMES.size():
        var id := Ids.BOSS_EGG_FIRST + index
        check(Ids.boss_egg(id) and Items.raw_item_name(id) == "Ovo de " + Ids.BOSS_EGG_NAMES[index]
            and slots.count(id) == 1 and catalog.count(id) == 1 and not Items.is_block(id)
            and Items.icon_tile(id) == Atlas.BOSS_EGG_FIRST + index,
            "Ovo de chefe ausente, duplicado ou sem ícone: %s" % Ids.BOSS_EGG_NAMES[index])
    check(Ids.INDUSTRIAL_PISTON == 408 and Ids.INDUSTRIAL_HOIST == 421
        and Items.max_stack(Ids.INDUSTRIAL_HOIST) == 4, "Kits industriais preservam os limites do catálogo")
    for i in _INDUSTRIAL_KINDS.size():
        var id := 408 + i
        check(Ids.industrial_kind(id) == _INDUSTRIAL_KINDS[i] and slots.count(id) == 1
            and catalog.count(id) == 1 and not Items.is_block(id),
            "Kit industrial ausente, duplicado ou com kind inválido: %d" % id)
    check(Ids.industrial_kind(407).is_empty() and Ids.industrial_kind(422).is_empty(),
        "IDs fora dos kits não podem ser instalados como máquinas")
    check(Ids.ENERGY_MODULE == 254 and Ids.ENERGY_LIT == 255 and catalog.count(Ids.ENERGY_MODULE) == 1
        and slots.count(Ids.ENERGY_MODULE) == 1 and not Items.is_valid(Ids.ENERGY_LIT),
        "Módulo de energia precisa de um único item e estado aceso só no terreno")
    var inventory := preload("res://scripts/player/inventory.gd").new()
    for id: int in expected:
        var original := Stack.new(id, Items.max_stack(id))
        var packed: Variant = inventory.pack_slot(original)
        var restored = inventory.unpack_slot(packed)
        check(restored != null and inventory.pack_slot(restored) == packed, "Pilha alterada ao reabrir %d" % id)
        check(Items.is_valid(id) and Items.item_name(id).strip_edges() not in ["","?"] and Items.max_stack(id) > 0 and id in slots,"Item sem registro ou slot %d" % id)
    print("Auditoria do Criativo · ",expected.size()," IDs previstos · ",slots.size()," slots")
    ui._preview.free()
    ui.free()


func _audit_industrial_icons(image: Image) -> void:
    var unique_icons: Array[PackedByteArray] = []
    for i in _INDUSTRIAL_KINDS.size():
        var id := 408 + i
        var tile := Items.icon_tile(id)
        var rect := Rect2i((tile & 15) * 32, (tile >> 4) * 32, 32, 32)
        var fits := Rect2i(Vector2i.ZERO, image.get_size()).encloses(rect)
        check(tile == 333 + i and fits, "Tile de kit industrial não registrado: %d" % id)
        if not fits:
            continue
        var icon := image.get_region(rect)
        var pixels := icon.get_data()
        check(icon.get_used_rect().has_area() and not unique_icons.has(pixels),
            "Ícone 32px de kit industrial vazio ou repetido: %d" % id)
        unique_icons.append(pixels)


func _check_occlusion() -> void:
    const Mesher = preload("res://scripts/voxel/chunk_mesher.gd")
    # O autoload Settings só existe depois de iniciar a árvore de teste.
    var world_script: GDScript = load("res://scripts/voxel/voxel_world.gd")
    var pad := PackedByteArray()
    pad.resize(130 * Mesher.PLANE)
    var column := 3 * Mesher.PLANE + 3 * Mesher.ROW + 3
    pad[column] = Ids.STONE
    pad[column+2] = Ids.GLASS
    pad[column+4] = Ids.FLOWER_RED
    pad[column+6] = Ids.WATER
    pad[column+8] = Ids.LEAVES
    var heights := PackedByteArray()
    heights.resize(Mesher.PLANE)
    var mesher := Mesher.new()
    var build := func() -> Dictionary:
        return mesher.mesh_chunk(pad, heights, heights, heights, PackedInt32Array(), 0, 0, 1, 2, true)[0]
    var original: Dictionary = build.call()
    mesher.occluder_tiles = Atlas.opaque_tiles()
    var solid: Dictionary = build.call()
    check(original.o == solid.o and original.t == solid.t, "A oclusão modificou a geometria visível")
    check(solid.occlusion.size() == 36 and solid.occlusion == solid.o[3].slice(0,36),
        "Somente as seis faces da pedra podem ocultar objetos")
    var section = world_script.TerrainSection.new()
    section.update_occlusion(solid.o, solid.occlusion)
    check(section.blocker != null, "Faltou o oclusor da pedra")
    mesher.occluder_tiles[Atlas.STONE] = 0
    var cutout: Dictionary = build.call()
    check(cutout.occlusion.is_empty(), "Textura com transparência ocultou objetos")
    mesher.occluder_tiles[Atlas.STONE] = 1
    pad[column] = Ids.AIR
    var open: Dictionary = build.call()
    section.update_occlusion(open.o, open.occlusion)
    check(section.blocker == null, "Pedra removida manteve o oclusor")
    section.free()
    pad[column+7] = Ids.STONE
    var closed: Dictionary = build.call()
    mesher.transparent_leaves = true
    var porous: Dictionary = build.call()
    check(porous.o[3].size() == closed.o[3].size() + 6, "A face da pedra deve aparecer atrás das folhas recortadas")
    check(porous.t == closed.t, "Recorte de folhas alterou água ou vidro")
    var world = world_script.new()
    world.render_distance = 16
    world._last_focus_chunk = Vector2i.ZERO
    var eye := Transform3D(Basis.IDENTITY, Vector3(8,64,8))
    check(world._within_view_margin(eye.translated(Vector3.RIGHT),eye,3.0), "Passo curto descartou a margem de envio")
    check(not world._within_view_margin(eye.translated(Vector3.UP * 3),eye,3.0), "Deslocamento vertical reutilizou planos antigos")
    check(not world._within_view_margin(eye.rotated_local(Vector3.UP, 0.02),eye,3.0), "Giro revelou terreno sem renovar os planos")
    world.free()


func _check_release() -> void:
    _check_occlusion()
    _check_horizon()
    _check_walls()
    var sample := Image.create(512, 512, false, Image.FORMAT_RGBA8)
    sample.fill(Color.BLUE)
    sample.fill_rect(Rect2i(32, 0, 32, 32), Color.RED)
    Atlas._filtered(sample)
    var offset := sample.get_mipmap_offset(5)
    var data := sample.get_data()
    check(data[offset + 2] == 255 and data[offset + 4] == 255 and data[offset + 6] == 0,
        "Último nível de textura isolado por bloco")
    var source := Atlas.get_image().get_data()
    var texture := Atlas.get_texture()
    check(Atlas.get_image().has_mipmaps() and Atlas.get_texture() == texture
        and Atlas.get_image().get_data().slice(0, source.size()) == source, "Atlas compartilhado e nível original intacto")
    var catalog: Array = Items.creative_list()
    _audit_palette(catalog)
    var image: Image = Atlas.get_image()
    _audit_industrial_icons(image)
    for block: int in preload("res://scripts/voxel/block_database.gd").DEFS:
        if block == Ids.ENERGY_MODULE:
            check(block in catalog and Items.is_block(block), "Módulo de energia deve ser colocável")
            continue
        if block == Ids.ENERGY_LIT:
            check(block not in catalog and not Items.is_valid(block), "Estado aceso não é item")
            continue
        if block >= Ids.BLOCK_COUNT and block != 91 and not (block >= 107 and block <= 148) and not Ids.decor_item(block):
            check(block not in catalog and not Items.is_valid(block), "Estado interno disponível %d" % block)
            continue
        if block not in [Ids.AIR,Ids.LONG_GRASS_TOP,Ids.FULL_HIVE] and not Ids.is_flowing_water(block):
            check(block in catalog,"Bloco ausente do Criativo %d"%block)
    check(Ids.FULL_HIVE not in catalog,"Estado interno de mel exposto")
    var required := [Ids.CABINET, Ids.BOOKCASE, Ids.BUCKET, Ids.ENERGY_MODULE, Ids.PHILOSOPHER_STONE] + range(109,149) + range(176,206) + range(210,214) + [214,222,224,232,234,242,244,252] + range(374,388)
    var seal_recipes := 0
    var prism_recipes := 0
    var tide_recipes := 0
    var ferrum_recipes := 0
    var brasa_recipes := 0
    var brasa_ingredients := 0
    var energy_recipes := 0
    var alchemy_recipes := 0
    var brewing_recipes := 0
    var industrial_counts := {}
    for recipe: Dictionary in Craft.RECIPES:
        if recipe.id >= 408 and recipe.id <= 421:
            industrial_counts[recipe.id] = int(industrial_counts.get(recipe.id, 0)) + 1
            check(recipe.get("bench", false) and recipe.n == (2 if recipe.id == Ids.INDUSTRIAL_CABLE else 1),
                "Kit industrial deve sair na quantidade prevista pela bancada: %d" % recipe.id)
        if recipe.id == Ids.INDUSTRIAL_HOIST:
            check(recipe.get("pattern") == [
                [Ids.IRON_INGOT, Ids.THREAD, Ids.IRON_INGOT],
                [Ids.PLANKS, Ids.INDUSTRIAL_STICKY, Ids.PLANKS], [0, Ids.THREAD, 0]],
                "Guincho exige ferro, linha, madeira e pistão aderente")
        seal_recipes += int(recipe.id == Ids.BROTA_SEAL)
        prism_recipes += int(recipe.id == Ids.VITRAL_SEAL)
        tide_recipes += int(recipe.id == Ids.BARAO_SEAL)
        ferrum_recipes += int(recipe.id == Ids.FERRUM_SEAL)
        brasa_recipes += int(recipe.id == Ids.ARDELUME_SEAL)
        if recipe.id == Ids.ENERGY_MODULE:
            energy_recipes += 1
            check(recipe.get("bench", false) and recipe.n == 2
                and recipe.get("pattern") == [[Ids.COPPER_INGOT], [Ids.GLASS], [Ids.IRON_INGOT]],
                "Uma receita de bancada usa cobre, vidro e ferro para dois módulos")
        if recipe.id == Ids.PHILOSOPHER_STONE:
            alchemy_recipes += 1
            check(recipe.get("bench", false) and recipe.n == 1 and recipe.get("pattern") == [
                [0, Ids.GOLD_INGOT, 0], [Ids.GLASS, Ids.DEBORITE_INGOT, Ids.GLASS], [0, Ids.GOLD_INGOT, 0]],
                "Pedra Filosofal: ouro, vidro e deborita em um padrão de bancada")
        if recipe.id == Ids.BREWING_STAND:
            brewing_recipes += 1
            check(recipe.get("bench", false), "A bancada de poções é feita na bancada maior")
        check(recipe.id != Ids.ENERGY_LIT, "Estado aceso interno não pode ter receita")
        required.erase(recipe.id)
        check(Items.is_valid(recipe.id), "Resultado sem registro %d" % recipe.id)
        var grid: Array=[]
        var width:=3 if recipe.get("bench",false) else 2
        grid.resize(width*width)
        if recipe.has("unordered"):
            brasa_ingredients += recipe.unordered.count(Ids.ARDELUME_SEAL)
            for i in recipe.unordered.size():
                grid[i]=Stack.new(recipe.unordered[i],1)
        else:
            for y in recipe.pattern.size():
                for x in recipe.pattern[y].size():
                    var ingredient: int=recipe.pattern[y][x]
                    brasa_ingredients += int(ingredient == Ids.ARDELUME_SEAL)
                    if ingredient!=0: grid[y*width+x]=Stack.new(ingredient,1)
        var output=Craft.take_grid(grid,width,null)
        check(output!=null and output.id==recipe.id and output.count==recipe.n and grid.count(null)==grid.size(),"Receita inválida %d"%recipe.id)
    check(required.is_empty(), "Receitas da fase 3 ausentes")
    for id in range(408, 422):
        check(industrial_counts.get(id, 0) == 1, "Kit industrial sem exatamente uma receita: %d" % id)
    for input_id: int in catalog:
        seal_recipes += int(Craft.smelt_result(input_id) == Ids.BROTA_SEAL)
        prism_recipes += int(Craft.smelt_result(input_id) == Ids.VITRAL_SEAL)
        tide_recipes += int(Craft.smelt_result(input_id) == Ids.BARAO_SEAL)
        ferrum_recipes += int(Craft.smelt_result(input_id) == Ids.FERRUM_SEAL)
        brasa_recipes += int(Craft.smelt_result(input_id) == Ids.ARDELUME_SEAL)
    check(seal_recipes == 0, "Troféu da Dona Brota não pode ter receita ou fundição")
    check(prism_recipes == 0, "Selo do Prisma não pode ter receita ou fundição")
    check(tide_recipes == 0, "Selo da Maré não pode ter receita ou fundição")
    check(ferrum_recipes == 0, "Selo da Magnetita não pode ter receita ou fundição")
    check(brasa_recipes == 0 and brasa_ingredients == 0 and Craft.smelt_result(Ids.ARDELUME_SEAL) == 0
        and Items.fuel_value(Ids.ARDELUME_SEAL) == 0.0, "Selo da Brasa sem receita ou fundição")
    check(energy_recipes == 1 and alchemy_recipes == 1 and brewing_recipes == 1 and Craft.RECIPES.size() == 231,
        "231 receitas estáticas; grimórios não são fabricados")
    var brota_icon := Items.icon_tile(Ids.BROTA_SEAL)
    var brocaco_icon := Items.icon_tile(Ids.BROCACO_SEAL)
    var brota_rect := Rect2i((brota_icon & 15) * 32, (brota_icon >> 4) * 32, 32, 32)
    var brocaco_rect := Rect2i((brocaco_icon & 15) * 32, (brocaco_icon >> 4) * 32, 32, 32)
    check(brota_icon == Atlas.BROTA_SEAL and brota_icon != brocaco_icon and Rect2i(Vector2i.ZERO, image.get_size()).encloses(brota_rect)
        and image.get_region(brota_rect).get_used_rect().has_area()
        and image.get_region(brota_rect).get_data() != image.get_region(brocaco_rect).get_data(),
        "Textura 32px dedicada e não vazia para o Selo da Raiz Desperta")
    var prism_icon := Items.icon_tile(Ids.VITRAL_SEAL)
    var prism_rect := Rect2i((prism_icon & 15) * 32, (prism_icon >> 4) * 32, 32, 32)
    check(prism_icon == Atlas.VITRAL_SEAL and prism_icon == 314 and prism_icon not in [brota_icon, brocaco_icon]
        and Rect2i(Vector2i.ZERO, image.get_size()).encloses(prism_rect)
        and image.get_region(prism_rect).get_used_rect().has_area()
        and image.get_region(prism_rect).get_data() != image.get_region(brota_rect).get_data()
        and image.get_region(prism_rect).get_data() != image.get_region(brocaco_rect).get_data(),
        "Textura 32px do Prisma (tile 314) dedicada, visível e distinta dos dois selos antigos")
    var tide_icon := Items.icon_tile(Ids.BARAO_SEAL)
    var tide_rect := Rect2i((tide_icon & 15) * 32, (tide_icon >> 4) * 32, 32, 32)
    var dedicated := tide_icon == Atlas.BARAO_SEAL and tide_icon == 315
    dedicated = dedicated and tide_icon not in [brota_icon, brocaco_icon, prism_icon]
    dedicated = dedicated and Rect2i(Vector2i.ZERO, image.get_size()).encloses(tide_rect)
    if dedicated:
        var tide_image := image.get_region(tide_rect)
        dedicated = tide_image.get_used_rect().has_area()
        var payload := tide_image.get_data()
        for old_rect: Rect2i in [brota_rect, brocaco_rect, prism_rect]:
            dedicated = dedicated and payload != image.get_region(old_rect).get_data()
    check(dedicated, "Textura 32px da Maré (tile 315) dedicada, visível e distinta dos três selos antigos")
    var magnet_icon := Items.icon_tile(Ids.FERRUM_SEAL)
    var magnet_rect := Rect2i((magnet_icon & 15) * 32, (magnet_icon >> 4) * 32, 32, 32)
    var magnet_dedicated := magnet_icon == Atlas.FERRUM_SEAL and magnet_icon == 316
    magnet_dedicated = magnet_dedicated and magnet_icon not in [brota_icon, brocaco_icon, prism_icon, tide_icon]
    magnet_dedicated = magnet_dedicated and Rect2i(Vector2i.ZERO, image.get_size()).encloses(magnet_rect)
    if magnet_dedicated:
        var magnet_image := image.get_region(magnet_rect)
        magnet_dedicated = magnet_image.get_used_rect().has_area()
        var payload := magnet_image.get_data()
        for old_rect: Rect2i in [brota_rect, brocaco_rect, prism_rect, tide_rect]:
            magnet_dedicated = magnet_dedicated and payload != image.get_region(old_rect).get_data()
    check(magnet_dedicated, "Textura 32px da Magnetita (tile 316) distinta dos quatro selos antigos")
    var brasa_icon := Items.icon_tile(Ids.ARDELUME_SEAL)
    var brasa_rect := Rect2i((brasa_icon & 15) * 32, (brasa_icon >> 4) * 32, 32, 32)
    var brasa_dedicated := brasa_icon == Atlas.ARDELUME_SEAL and brasa_icon == 317
    brasa_dedicated = brasa_dedicated and brasa_icon not in [brota_icon, brocaco_icon, prism_icon, tide_icon, magnet_icon]
    brasa_dedicated = brasa_dedicated and Rect2i(Vector2i.ZERO, image.get_size()).encloses(brasa_rect)
    if brasa_dedicated:
        var brasa_image := image.get_region(brasa_rect)
        brasa_dedicated = brasa_image.get_used_rect().has_area()
        var payload := brasa_image.get_data()
        for old_rect: Rect2i in [brota_rect, brocaco_rect, prism_rect, tide_rect, magnet_rect]:
            brasa_dedicated = brasa_dedicated and payload != image.get_region(old_rect).get_data()
    check(brasa_dedicated, "Textura 32px da Brasa (tile 317) distinta dos cinco selos antigos")
    print("Receitas estáticas testadas ",Craft.RECIPES.size())
    check(Ids.BEDROCK in catalog, "Bedrock ausente do Criativo")
    for id in range(Ids.SNOW_LAYER_FIRST, Ids.SNOW_LAYER_LAST + 1):
        check(id in catalog, "Camada de neve ausente do Criativo: %d" % id)
    for id in Items.ITEMS.keys():
        check(id in catalog or id == Ids.PROTECTION_RUNE, "Item ausente do Criativo: %d" % id)
    for id in catalog:
        var tile: int = Items.icon_tile(id)
        var rect := Rect2i((tile & 15) * 32, (tile >> 4) * 32, 32, 32)
        check(tile >= 0 and tile < 512 and image.get_region(rect).get_used_rect().has_area(),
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
    var bonus := Craft.match_grid([Stack.new(chestplate,1,45,2),Stack.new(Ids.ENCHANT_PROTECTION_BOOK,1),null,null],2)
    check(bonus.get("protection") == 3 and bonus.get("durability") == 45
        and is_equal_approx(Items.enchantability(chestplate),1.30), "Proteção de tulameenita incorreta")
    print("Cuboterra · %d entradas no Criativo · %d falhas" % [catalog.size(), failures])
    root.get_node("Sfx").stop_playback()
    await create_timer(0.25).timeout
    quit(1 if failures else 0)


func _compare_sectors(page: Dictionary, key: Vector3i, result, world_seed := 121126) -> void:
    var job = preload("res://scripts/voxel/distant_surface_job.gd").new()
    var width := 4 if key.y==1 else (2 if key.y==4 else 1)
    var count := width*width
    var size := 256.0/width
    job.eye = Vector2(key.x*256+88,key.z*256+120) if width>1 else Vector2(24,8)
    job.build(key,world_seed,result,1.0,false,true)
    var split: Dictionary = result.take_all()[0]
    check(split.sectors.size()==count and split.bytes==page.bytes and split.flowers.is_empty(),"Setores alteraram a quantidade de dados")
    var cursor := PackedInt32Array()
    cursor.resize(3*count)
    for i in range(0,page.flowers.size(),16):
        var slot := (int(page.flowers[i+3])>>6)+4*(int(page.flowers[i+11])>>6)
        var plants: PackedFloat32Array = split.sectors[slot].flowers
        var at := cursor[slot]
        if page.flowers.slice(i,i+16)!=plants.slice(at,at+16):
            check(false,"Flor perdida ou alterada no horizonte")
            return
        cursor[slot] += 16
    for slot in count:
        check(cursor[slot]==split.sectors[slot].flowers.size(),"Flor duplicada no horizonte")
    cursor.fill(0)
    for i in range(0,page.v.size(),4):
        var center: Vector3 = (page.v[i]+page.v[i+2])*.5
        var slot := clampi(floori(center.x/size),0,width-1)+width*clampi(floori(center.z/size),0,width-1)
        var part = split.sectors[slot]
        var a: Vector3 = page.v[i]
        var normal: Vector3 = (page.v[i+2]-a).cross(page.v[i+1]-a)
        if normal.x*part.side.x+normal.z*part.side.y < 0:
            part = part.back
            slot += count
        elif normal.y < 0:
            part = part.bottom
            slot += 2*count
        var at := cursor[slot]
        for n in range(4):
            if at+n>=part.v.size() or page.v[i+n]!=part.v[at+n] or page.colors[i+n]!=part.colors[at+n] or page.uv[i+n]!=part.uv[at+n]:
                check(false,"Face perdida ou alterada no horizonte")
                return
        for n in range(6):
            if page.indices[(i>>2)*6+n]-i != part.indices[(at>>2)*6+n]-at:
                check(false,"Triângulo alterado no horizonte")
                return
        cursor[slot] += 4
    for slot in count:
        check(cursor[slot]==split.sectors[slot].v.size() and cursor[slot+count]==split.sectors[slot].back.v.size()
            and cursor[slot+2*count]==split.sectors[slot].bottom.v.size(),"Face duplicada no horizonte")
    print("Setores · ",page.v.size()>>2," faces e ",page.flowers.size()>>4," flores idênticas, inclusive cor, UV e índices")

# Expandir só durante o teste. Conferir posição, sentido, cor, UV e repetições
# das paredes antes e depois de unir faces vizinhas.
func _wall_cells(job, spacing: int) -> Dictionary:
    var cells := {}
    for i in range(0,job._vertices.size(),4):
        var start: Vector3 = job._vertices[i]
        var end: Vector3 = job._vertices[i+3]
        var delta := end-start
        var step := delta.sign()*spacing
        for n in roundi(delta.length()/spacing):
            var record := var_to_bytes([start+step*n,step,job._vertices[i+1].y,job._colors[i],job._uv[i]])
            cells[record] = cells.get(record,0)+1
    return cells


func _check_walls() -> void:
    var results = preload("res://scripts/voxel/chunk_results.gd").new()
    for spacing in [1,4,8,16,32]:
        var grid := int(128.0/spacing)
        var h := PackedInt32Array()
        var b := PackedByteArray()
        for z in range(-1,grid+1):
            for x in range(-1,grid+1):
                h.append(48 + 7*((x>>2)&1) - 2*((z>>3)&1))
                b.append([0,3,5,8,10][((x>>3)+(z>>2))%5])
        var direct = preload("res://scripts/voxel/distant_surface_job.gd").new()
        direct._mesh_walls(grid,spacing,h,b,results,false)
        var merged = preload("res://scripts/voxel/distant_surface_job.gd").new()
        merged._mesh_walls(grid,spacing,h,b,results)
        check(_wall_cells(direct,spacing)==_wall_cells(merged,spacing),"Parede divergente com passo %s" % spacing)
        check(merged._vertices.size()<direct._vertices.size(),"Nenhuma parede unida com passo %s" % spacing)
    print("Paredes · passo 1, 4, 8, 16 e 32")
