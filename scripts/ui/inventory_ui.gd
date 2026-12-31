extends Control
## Interface de inventário: inventário do jogador, fabricação (mão/bancada), fornalha, baú e paleta criativa.

signal closed

const MODE_INVENTORY := 0
const MODE_WORKBENCH := 1
const MODE_FURNACE := 2
const MODE_CHEST := 3
const MODE_MOUNT := 4
const MODE_DISPENSER := 5

const Ids = preload("res://scripts/core/ids.gd")
const UI = preload("res://scripts/ui/ui_theme.gd")
const AvatarPreview = preload("res://scripts/ui/avatar_preview.gd")
const SlotView = preload("res://scripts/ui/slot_view.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Tools = preload("res://scripts/systems/tool_enchantments.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Crafting = preload("res://scripts/systems/crafting_system.gd")
const CommandRecipe = preload("res://scripts/systems/command_recipe.gd")
const BOOK_PAGE_SIZE := 12
const Ritual = preload("res://scripts/core/odran_ritual_progress.gd")
const PHILOSOPHER_STONE_LOCK := "Pedra Filosofal: colete os seis selos para fabricar."

var game: Node = null
var mode: int = 0
var cursor = null

var _dim: ColorRect = null
var _title: Label = null
var _left: VBoxContainer = null
var _player_profile: HBoxContainer
var _column_divider: VSeparator
var _dispenser_panel: VBoxContainer
var _at_bookcase := false
var _enchant_button: Button
var _enchants: VBoxContainer
var _enchant_title: Label
var _upgrades := {}
var _shelf_button: Button
var _book: VBoxContainer
var _book_list: VBoxContainer
var _book_heading: Label
var _book_marks: Button
var _book_pages: HBoxContainer
var _book_previous: Button
var _book_next: Button
var _book_page_label: Label
var _book_page := 0
var _book_signature: Array = []
var _right: VBoxContainer = null
var _preview := AvatarPreview.new()
var _active_label: Label
var _gear_signature: Array = []
var _views: Array = []
var _extra_views: Array = []
var _cursor_view = null
var _furnace_pos := Vector3i.ZERO
var _furnace = null
var _fuel_progress: ProgressBar
var _cook_progress: ProgressBar
var _craft_width: int = 0
var _craft_slots: Array = []
var _craft_output: Control
var _craft_lock_hint: Label
var _craft_group: VBoxContainer
var _palette_cache: VBoxContainer
var _palette_group: VBoxContainer
var _drag_from: Control
var _drag_start := Vector2.ZERO
var _painted := {}
var _chest_slots: Array = []
var _storage_origin := -1
var _heading_item_id := 0


func setup(g: Node) -> void:
    game = g
    theme = UI.get_theme()
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    visible = false
    _dim = ColorRect.new()
    _dim.color = Color("#130e09a3")
    _dim.gui_input.connect(_on_dim_input)
    add_child(_dim)
    _dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var panel := PanelContainer.new()
    add_child(panel)
    panel.minimum_size_changed.connect(panel.reset_size,CONNECT_DEFERRED)
    panel.resized.connect(_fit_bag.bind(panel))
    resized.connect(_fit_bag.bind(panel))
    visibility_changed.connect(_fit_bag.bind(panel))
    var col := VBoxContainer.new()
    col.add_theme_constant_override("separation", 10)
    panel.add_child(col)
    _title = UI.label("Inventário", 26, UI.AMBER)
    var header := HBoxContainer.new()
    col.add_child(header)
    UI.heading(header,_title,33)
    _shelf_button=UI.button("Receitas",126,38)
    _shelf_button.icon=preload("res://scripts/voxel/texture_atlas.gd").icon(226)
    _shelf_button.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
    _shelf_button.toggle_mode=true
    _shelf_button.tooltip_text = tr("Ver receitas possíveis e marcadas")
    _enchant_button = UI.button("Encantar", 128, 38)
    _enchant_button.toggle_mode = true
    header.add_child(_enchant_button)
    _enchants = VBoxContainer.new()
    col.add_child(_enchants)
    _enchant_title = UI.label("", 17, UI.AMBER)
    _enchants.add_child(_enchant_title)
    var row := HBoxContainer.new()
    _enchants.add_child(row)
    for key in Tools.MAX_LEVEL:
        var upgrade := UI.button("", 212, 40)
        upgrade.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        upgrade.pressed.connect(_upgrade_tool.bind(key))
        row.add_child(upgrade)
        _upgrades[key] = upgrade
    _enchants.hide()
    _enchant_button.toggled.connect(_toggle_enchants)
    header.add_child(_shelf_button)
    _shelf_button.toggled.connect(_show_book)
    game.inventory.changed.connect(_inventory_changed)
    var content := HBoxContainer.new()
    content.add_theme_constant_override("separation", 22)
    col.add_child(content)
    _left = VBoxContainer.new()
    _left.add_theme_constant_override("separation", 6)
    content.add_child(_left)
    _column_divider = VSeparator.new()
    content.add_child(_column_divider)
    _right = VBoxContainer.new()
    _right.add_theme_constant_override("separation", 8)
    _right.custom_minimum_size = Vector2(420.0, 0.0)
    content.add_child(_right)
    _book=VBoxContainer.new()
    _book.custom_minimum_size.x=420
    content.add_child(_book)
    var book_header := HBoxContainer.new()
    _book.add_child(book_header)
    _book_heading = UI.label("Receitas disponíveis",19,UI.MUTED)
    _book_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    book_header.add_child(_book_heading)
    _book_marks = UI.button("Marcadas por /recipe",160,34)
    _book_marks.toggle_mode = true
    _book_marks.toggled.connect(_toggle_bookmarks)
    book_header.add_child(_book_marks)
    _book_pages = HBoxContainer.new()
    _book.add_child(_book_pages)
    _book_previous = UI.button("‹",38,30)
    _book_previous.pressed.connect(_move_book_page.bind(-1))
    _book_pages.add_child(_book_previous)
    _book_page_label = UI.label("",14,UI.MUTED)
    _book_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _book_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _book_pages.add_child(_book_page_label)
    _book_next = UI.button("›",38,30)
    _book_next.pressed.connect(_move_book_page.bind(1))
    _book_pages.add_child(_book_next)
    _book_pages.hide()
    var sc:=ScrollContainer.new()
    sc.custom_minimum_size=Vector2(420,315)
    sc.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
    _book.add_child(sc)
    _book_list=VBoxContainer.new()
    sc.add_child(_book_list)
    _book.hide()
    var hint: Label = UI.label("Shift + clique para transferir · Direito para dividir ou distribuir · 1 a 9 para a barra", 13, UI.MUTED)
    col.add_child(hint)
    _build_player_grid()
    _cursor_view = SlotView.new(44.0)
    _cursor_view.floating = true
    _cursor_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _cursor_view.visible = false
    add_child(_cursor_view)


func _notification(what: int) -> void:
    if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_active_label):
        _refresh_language.call_deferred()


func _refresh_language() -> void:
    _refresh_enchants()
    _shelf_button.tooltip_text = tr("Ver receitas possíveis e marcadas")
    _active_label.text = "Mão ativa · esquerda" if game.interaction.active_hand == 1 else "Mão ativa · direita"
    _active_label.tooltip_text = tr("Shift + %s para alternar sem mover itens em jogo") % Settings.key_label("switch_hand")
    if _heading_item_id != 0:
        _title.text = ItemDB.item_name(_heading_item_id)
    if is_instance_valid(_fuel_progress):
        _fuel_progress.tooltip_text = tr("Combustível restante")
    if is_instance_valid(_cook_progress):
        _cook_progress.tooltip_text = tr("Progresso da fundição")
    if is_instance_valid(_query):
        _refresh_catalog_language()
    if is_instance_valid(_book) and _book.visible:
        _refresh_book()


func _show_book(on: bool) -> void:
    if _at_bookcase:
        _shelf_button.text = "Conteúdo" if on else "Receitas"
    _right.visible=not on
    _book.visible=on
    if on:
        _refresh_book()

func _toggle_enchants(on: bool) -> void:
    _enchants.visible = on
    _refresh_enchants()


func _refresh_enchants() -> void:
    if not _enchants.visible:
        return
    var stack = game.inventory.get_stack(game.interaction.active_slot())
    var copper: int = game.inventory.count_of(Ids.COPPER_INGOT)
    var ready: bool = stack != null and Tools.accepts(stack.id, "efficiency") and stack.durability > 0
    _enchant_title.text = tr("Equipe uma picareta, um machado ou uma pá na mão ativa.")
    if ready:
        _enchant_title.text = ItemDB.item_name(stack.id) + "   ·   " + (tr("Criativo") if game.creative else tr("Lingotes de cobre na mochila · %d") % copper)
    for key in _upgrades:
        var button: Button = _upgrades[key]
        button.visible = ready and Tools.accepts(stack.id, key)
        if not button.visible:
            continue
        var next: int = stack.runes.get(key, 0) + 1
        var maximum: int = Tools.MAX_LEVEL[key]
        button.text = Tools.label(key, mini(next, maximum))
        if next > maximum:
            button.text += "  ✓"
        elif not game.creative:
            button.text += "  ·  " + tr("%d cobre") % next
        button.tooltip_text = tr(Tools.HINTS[key])
        button.disabled = cursor != null or next > maximum or (not game.creative and copper < next)


func _upgrade_tool(key: String) -> void:
    if not visible or not _enchants.visible or not _enchant_button.visible or cursor != null:
        return
    var stack = game.inventory.get_stack(game.interaction.active_slot())
    if stack == null or stack.count != 1 or stack.durability <= 0 or not Tools.accepts(stack.id, key):
        return
    var next: int = stack.runes.get(key, 0) + 1
    if next > Tools.MAX_LEVEL[key] or (not game.creative and not game.inventory.remove_item(Ids.COPPER_INGOT, next)):
        return
    stack.runes[key] = next
    game.inventory.changed.emit()
    Sfx.play("craft", -4.0)


func _inventory_changed() -> void:
    if visible:
        refresh()

func _toggle_bookmarks(_on: bool) -> void:
    _book_page = 0
    _refresh_book()


func _move_book_page(step: int) -> void:
    _book_page += step
    _refresh_book()


func refresh_recipe_bookmarks() -> void:
    if is_instance_valid(_book_marks) and visible and _book.visible and _book_marks.button_pressed:
        _refresh_book()


func _refresh_book() -> void:
    if not _book.visible:
        return
    _book_marks.visible = CommandRecipe.can_use(game)
    var only_marked := _book_marks.visible and _book_marks.button_pressed
    _book_heading.text = "Receitas marcadas" if only_marked else "Receitas disponíveis"
    var recipes: Array = []
    var locked_stone := false
    _book_pages.hide()
    if only_marked:
        var all_forms := CommandRecipe.forms(CommandRecipe.bookmarks(game.meta))
        var pages := maxi(1, ceili(float(all_forms.size()) / BOOK_PAGE_SIZE))
        _book_page = clampi(_book_page, 0, pages - 1)
        _book_pages.visible = pages > 1
        _book_previous.disabled = _book_page == 0
        _book_next.disabled = _book_page + 1 >= pages
        _book_page_label.text = tr("Página %d de %d") % [_book_page + 1, pages]
        recipes = all_forms.slice(_book_page * BOOK_PAGE_SIZE, (_book_page + 1) * BOOK_PAGE_SIZE)
    else:
        for recipe: Dictionary in Crafting.available_recipes(game.inventory.slots):
            if _craft_recipe_allowed(recipe):
                recipes.append(recipe)
            else:
                locked_stone = true
    var signature := [recipes, locked_stone, only_marked, TranslationServer.get_locale()]
    if _book_signature == signature and _book_list.get_child_count() > 0:
        return
    _book_signature = signature
    for child in _book_list.get_children():
        _book_list.remove_child(child)
        child.queue_free()
    if locked_stone:
        _book_list.add_child(UI.label(PHILOSOPHER_STONE_LOCK, 14, UI.MUTED))
    elif recipes.is_empty():
        var empty_text := "Nenhuma receita marcada. Use /recipe give @s <id>." if only_marked \
            else "A mochila ainda não tem ingredientes para uma receita."
        var empty_label := UI.label(empty_text, 14, UI.MUTED)
        empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        _book_list.add_child(empty_label)
    for r: Dictionary in recipes:
        var line:=HBoxContainer.new()
        line.add_theme_constant_override("separation",10)
        _book_list.add_child(line)
        var grid:=GridContainer.new()
        var rows: Array = r.pattern if r.has("pattern") else [r.unordered]
        grid.columns=rows[0].size()
        grid.add_theme_constant_override("h_separation",1)
        grid.add_theme_constant_override("v_separation",1)
        var pattern_frame:=CenterContainer.new()
        pattern_frame.custom_minimum_size=Vector2(62,55)
        line.add_child(pattern_frame)
        pattern_frame.add_child(grid)
        for row in rows:
            for id: int in row:
                var cell:=ColorRect.new()
                cell.custom_minimum_size=Vector2(16,16)
                cell.color=Color("#433526")
                grid.add_child(cell)
                if id!=0:
                    var icon:=TextureRect.new()
                    icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
                    icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
                    icon.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
                    icon.texture=preload("res://scripts/voxel/texture_atlas.gd").icon(ItemDB.icon_tile(id))
                    icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
                    cell.add_child(icon)
                    icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
                    cell.tooltip_text=ItemDB.item_name(id)
                    if id == int(r.get("catalyst", -1)):
                        cell.tooltip_text += "\n" + tr("Catalisador: não é consumido nesta receita.")
        var info:=VBoxContainer.new()
        info.size_flags_vertical=Control.SIZE_SHRINK_CENTER
        line.add_child(info)
        var label: String = ItemDB.item_name(r.id)
        if r.n>1: label+=" ×%d"%r.n
        if only_marked:
            label += " · #%d" % int(r.id)
        var protection := SlotView.protection_label(int(r.get("protection", 0)))
        if not protection.is_empty():
            label += " · " + protection
        info.add_child(UI.label(label,15,UI.TEXT))
        var feather := SlotView.feather_falling_label(int(r.get("feather_falling", 0)))
        if not feather.is_empty():
            info.add_child(UI.label(feather, 12, UI.MUTED))
        var station := "Mochila 2 × 2"
        var transmutation := bool(r.get("transmutation", false))
        if transmutation:
            station = "Bancada 3 × 3 · qualquer ordem"
        elif r.get("bench",false):
            station="Bancada 3 × 3"
        elif r.has("unordered"):
            station="Mochila · qualquer ordem"
        info.add_child(UI.label(station,12,UI.MUTED))
        if transmutation:
            info.add_child(UI.label("A Pedra Filosofal não é consumida.", 12, UI.MUTED))


func _make_slot(arr: Array, i: int) -> Control:
    var sv = SlotView.new(46.0)
    sv.container = arr
    sv.index = i
    sv.slot_pressed.connect(_on_slot_pressed)
    return sv


func _fit_bag(panel: Control) -> void:
    if panel.size.x<=0 or panel.size.y<=0 or not is_visible_in_tree():
        return
    var available := size-Vector2(20,20)
    var ratio := minf(1.0,minf(available.x/panel.size.x,available.y/panel.size.y))
    panel.position = ((size-panel.size)*.5).round()
    panel.pivot_offset = panel.size*.5
    panel.scale = Vector2.ONE*maxf(.25,ratio)


func _build_player_grid() -> void:
    var profile := HBoxContainer.new()
    _player_profile = profile
    profile.add_theme_constant_override("separation", 16)
    _left.add_child(profile)
    var portrait := PanelContainer.new()
    portrait.add_theme_stylebox_override("panel", UI.box(Color("#363823"), Color("#937347"), 2, 4))
    portrait.add_child(_preview)
    profile.add_child(portrait)
    var gear := VBoxContainer.new()
    gear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    gear.add_theme_constant_override("separation", 8)
    profile.add_child(gear)
    _active_label = UI.label("", 16, UI.AMBER)
    gear.add_child(_active_label)
    _left.add_child(UI.label("Mochila", 17, UI.MOSS))
    var grid := GridContainer.new()
    grid.columns = 9
    grid.add_theme_constant_override("h_separation", 3)
    grid.add_theme_constant_override("v_separation", 3)
    _left.add_child(grid)
    for i in range(9, 36):
        var sv: Control = _make_slot(game.inventory.slots, i)
        grid.add_child(sv)
        _views.append(sv)
    _left.add_child(UI.spacer(6.0))
    _left.add_child(UI.label("Barra rápida", 17, UI.MOSS))
    var hot := GridContainer.new()
    hot.columns = 9
    hot.add_theme_constant_override("h_separation", 3)
    _left.add_child(hot)
    var equipment := GridContainer.new()
    equipment.columns = 3
    equipment.add_theme_constant_override("h_separation", 14)
    gear.add_child(equipment)
    var labels: Array[String] = ["Mão esq.", "Cabeça", "Peitoral", "Pernas", "Botas"]
    for i in range(labels.size()):
        var column := VBoxContainer.new()
        equipment.add_child(column)
        column.add_child(UI.label(labels[i], 13, UI.MUTED))
        var slot: Control = _make_slot(game.inventory.slots, game.inventory.OFF_HAND + i)
        column.add_child(slot)
        _views.append(slot)
    for i in range(9):
        var sv2: Control = _make_slot(game.inventory.slots, i)
        hot.add_child(sv2)
        _views.append(sv2)


func _update_portrait() -> void:
    var signature: Array = [game.player._held_item_id, game.player._left_id,game.player.right_art,game.player.left_art]
    for i in range(4):
        var stack = game.inventory.get_stack(game.inventory.ARMOR_START + i)
        signature.append(stack.id if stack != null else 0)
    if signature != _gear_signature:
        _gear_signature = signature
        _preview.sync(game.player)


# ------------------------------------------------------------------ abrir / fechar

func open(kind: int, pos: Vector3i = Vector3i.ZERO) -> void:
    _at_bookcase = false
    _shelf_button.text = "Receitas"
    _shelf_button.set_pressed_no_signal(false)
    _book_marks.set_pressed_no_signal(false)
    _book_page = 0
    _show_book(false)
    mode = kind
    _enchant_button.visible = kind == MODE_INVENTORY and not Game.lan_active() and not game.hunger_games and not game.solo_spectator
    _enchant_button.set_pressed_no_signal(false)
    _enchants.hide()
    _heading_item_id = 0
    _storage_origin = -1
    cursor = null
    _clear_right()
    var dispenser := kind == MODE_DISPENSER
    _player_profile.visible = not dispenser
    _column_divider.visible = not dispenser
    _right.visible = not dispenser
    _shelf_button.visible = not dispenser
    if dispenser:
        _title.text = "Dispensador"
        _build_dispenser(game.industry.dispenser_slots(pos))
    elif kind == MODE_WORKBENCH:
        _title.text = "Bancada de trabalho"
        _build_craft_grid(3, _right)
    elif kind == MODE_FURNACE:
        _title.text = "Fornalha"
        _build_furnace(pos)
    elif kind == MODE_CHEST:
        var block: int = game.world.get_block(pos.x,pos.y,pos.z)
        _heading_item_id = block
        _title.text = ItemDB.item_name(block)
        _build_storage(game.get_chest_slots(pos), "Conteúdo")
        if block == Ids.BOOKCASE:
            _at_bookcase = true
            _shelf_button.set_pressed_no_signal(true)
            _show_book(true)
    elif kind == MODE_MOUNT:
        var mount = game.player.mount
        _title.text = "Inventário e montaria"
        _build_storage(mount.cargo, "Alforjes do pônei" if mount.dwarf else "Alforjes do cavalo")
        _right.add_child(UI.label("Sela equipada", 16, UI.AMBER))
        _right.add_child(UI.label(tr("Vida %.0f   •   Velocidade %.1f   •   Salto %.1f") % [
            mount.hp, 16.5 if mount.dwarf else mount.run_speed, 2.2 if mount.dwarf else mount.jump_height], 15, UI.MUTED))
        mount.died.connect(_mount_lost, CONNECT_ONE_SHOT)
    else:
        _title.text = "Inventário"
        if game.creative:
            _build_creative_tabs()
        else:
            _build_craft_grid(2, _right)
    visible = true
    _refresh_language()
    _gear_signature.clear()
    refresh()


func _mount_lost(_animal: Node) -> void:
    if visible and mode == MODE_MOUNT:
        close()


func close() -> void:
    var mount = game.player.mount
    if mode == MODE_MOUNT and is_instance_valid(mount) and mount.died.is_connected(_mount_lost):
        mount.died.disconnect(_mount_lost)
    for stack in _craft_slots:
        _return_stack(stack)
    _craft_slots.fill(null)
    var restore := storage_return()
    if restore.is_empty():
        _return_stack(cursor)
    else:
        _chest_slots[restore.index] = restore.stack
    cursor = null
    _drag_from = null
    _painted.clear()
    visible = false
    _preview.reset_pose()
    if is_instance_valid(_preview.viewport):
        _preview.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
    closed.emit()


func storage_removed(slots: Array) -> void:
    if visible and mode in [MODE_CHEST, MODE_DISPENSER] and is_same(_chest_slots,slots):
        close()


func storage_changed(slots: Array) -> void:
    if visible and mode == MODE_DISPENSER and is_same(_chest_slots, slots):
        refresh()


# Uma pilha retirada do móvel pode ficar no cursor mesmo com a mochila cheia.
# Calcular a devolução sem alterar a grade durante um salvamento automático.
func storage_return() -> Dictionary:
    if not visible or mode != MODE_CHEST or cursor == null or _storage_origin < 0:
        return {}
    if game.inventory.can_add(cursor.id,cursor.count):
        return {}
    # Tentar primeiro a origem. O barril pode ter recebido produção durante o arraste.
    for offset in _chest_slots.size():
        var i := (_storage_origin + offset) % _chest_slots.size()
        var other = _chest_slots[i]
        if other == null:
            return {"slots":_chest_slots,"index":i,"stack":cursor}
        if (other.id == cursor.id and other.durability == cursor.durability and other.protection == cursor.protection
                and other.art == cursor.art and other.count + cursor.count <= cursor.max_count()):
            var merged = cursor.clone()
            merged.count += other.count
            return {"slots":_chest_slots,"index":i,"stack":merged}
    return {}


func recovery_stacks(include_cursor := true) -> Array:
    var packed: Array = []
    for stack in _craft_slots:
        if stack != null:
            packed.append(game.inventory.pack_slot(stack))
    if include_cursor and cursor != null:
        packed.append(game.inventory.pack_slot(cursor))
    return packed


func _return_stack(stack) -> void:
    if stack == null:
        return
    var left: int = game.inventory.add_item(stack.id, stack.count, stack.durability, stack.protection, stack.art, stack.sharpness, stack.feather_falling, stack.runes)
    if left > 0:
        _drop_stack(stack, left)


func _drop_stack(stack, n: int) -> void:
    var p = game.player
    var dir: Vector3 = -p.head.global_transform.basis.z
    game.drops.spawn(p.eye_position() + dir * 0.5, stack.id, n, stack.durability, dir * 4.0 + Vector3(0.0, 2.0, 0.0), stack.protection, stack.art, stack.sharpness, stack.feather_falling, stack.runes)


func _on_dim_input(event: InputEvent) -> void:
    var mb := event as InputEventMouseButton
    if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and cursor != null:
        _drop_stack(cursor, cursor.count)
        cursor = null
        refresh()


func _clear_right() -> void:
    if is_instance_valid(_dispenser_panel):
        _left.remove_child(_dispenser_panel)
        _dispenser_panel.queue_free()
        _dispenser_panel = null
    if _palette_cache != null and _palette_cache.get_parent() == _right:
        _palette_cache.reparent(self)
        _palette_cache.hide()
    for c in _right.get_children():
        _right.remove_child(c)
        c.queue_free()
    _extra_views.clear()
    _furnace = null
    _fuel_progress = null
    _cook_progress = null
    _craft_width = 0
    _craft_slots = []
    _craft_output = null
    _craft_lock_hint = null
    _craft_group = null
    _palette_group = null
    _drag_from = null


# ------------------------------------------------------------------ interação com espaços

# Completa pilhas existentes antes de usar espaços vazios.
# Uma transferência parcial deixa o restante no mesmo espaço.
func _move_stack(source: Array, index: int, target: Array, indices: Array) -> bool:
    var stack = source[index]
    if stack == null:
        return false
    var before: int = stack.count
    var empty := -1
    for i: int in indices:
        var other = target[i]
        if other == null:
            if empty < 0:
                empty = i
        elif stack.can_merge(other):
            var moved := mini(stack.count,maxi(0,other.max_count()-other.count))
            other.count += moved
            stack.count -= moved
            if stack.count == 0:
                source[index] = null
                return true
    if empty >= 0:
        target[empty] = stack
        source[index] = null
        return true
    return stack.count < before


func _shift_stack(index: int) -> bool:
    var inv = game.inventory
    if index < 0 or index >= inv.SIZE:
        return false
    var targets := range(inv.HOTBAR,inv.SIZE) if index < inv.HOTBAR else range(inv.HOTBAR)
    return _move_stack(inv.slots,index,inv.slots,targets)


func _shift_slot(view) -> bool:
    var inv = game.inventory
    var source: Array = view.container
    var i: int = view.index
    if i < 0 or i >= source.size() or source[i] == null:
        return false
    if not is_same(source,inv.slots) or i >= inv.SIZE:
        return _move_stack(source,i,inv.slots,range(inv.SIZE))
    if mode in [MODE_CHEST,MODE_MOUNT,MODE_DISPENSER]:
        return _move_stack(source,i,_chest_slots,range(_chest_slots.size()))
    if _furnace != null:
        var targets := []
        if Crafting.smelt_result(source[i].id) > 0:
            targets.append(0)
        if ItemDB.fuel_value(source[i].id) > 0:
            targets.append(1)
        return _move_stack(source,i,_furnace.slots,targets)
    return _shift_stack(i)


func _on_slot_pressed(view, button: int) -> void:
    if not SlotView.is_item_click(button):
        return
    _drag_from = null
    _painted.clear()
    if button == MOUSE_BUTTON_LEFT and cursor == null and (view.shift_click or Input.is_key_pressed(KEY_SHIFT)):
        if _shift_slot(view):
            game.inventory.changed.emit()
        return
    var starting_drag: bool = button == MOUSE_BUTTON_LEFT and cursor == null
    _click(view.container, view.index, button)
    if starting_drag and cursor != null:
        _drag_from = view
        _drag_start = get_global_mouse_position()
    elif button == MOUSE_BUTTON_RIGHT and cursor != null:
        _painted[view] = true
    game.inventory.changed.emit()


func _paint_slot(point: Vector2) -> void:
    for view in _views + _extra_views:
        if not view.is_visible_in_tree() or not view.get_global_rect().has_point(point):
            continue
        if not view.output_only and not _painted.has(view):
            _painted[view] = true
            _click(view.container,view.index,MOUSE_BUTTON_RIGHT)
            game.inventory.changed.emit()
        return


func _input(event: InputEvent) -> void:
    if visible and event is InputEventMouseMotion and not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
        _preview.follow(event.position)
    if visible and cursor != null and event is InputEventMouseMotion:
        _cursor_view.position = event.position + Vector2(4,4)
        if event.button_mask & MOUSE_BUTTON_MASK_RIGHT and not _painted.is_empty():
            _paint_slot(event.position)
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
        _painted.clear()
    if visible and event is InputEventKey and searching():
        if event.is_action_pressed("pause"):
            _query.release_focus()
            get_viewport().set_input_as_handled()
        return
    if visible and event is InputEventKey and event.pressed and not event.echo:
        var number: int = event.keycode - KEY_1
        if number >= 0 and number < 9:
            var view := get_viewport().gui_get_hovered_control()
            while view != null and not view is SlotView:
                view = view.get_parent_control()
            if view != null and quick_transfer(view,number):
                _drag_from = null
                game.inventory.changed.emit()
            get_viewport().set_input_as_handled()
            return
    var mouse := event as InputEventMouseButton
    if not visible or _drag_from == null or mouse == null or mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
        return
    var source: Control = _drag_from
    _drag_from = null
    var point: Vector2 = mouse.position
    if cursor == null or point.distance_squared_to(_drag_start) < 64.0:
        return
    for view in _views + _extra_views:
        if view != source and view.is_visible_in_tree() and view.get_global_rect().has_point(point):
            _click(view.container, view.index, MOUSE_BUTTON_LEFT)
            game.inventory.changed.emit()
            get_viewport().set_input_as_handled()
            return


func quick_transfer(view, target: int) -> bool:
    if target < 0 or target >= 9:
        return false
    var hot: Array = game.inventory.slots
    var old = hot[target]
    if view == _craft_output:
        var made = _take_craft_result(old)
        if made == null:
            return false
        hot[target] = made
        game.count_event("Itens fabricados",1)
        Sfx.play("craft",-4.0)
        return true
    if view.has_meta("palette_id"):
        var id: int = view.get_meta("palette_id")
        if old != null and (old.id != id or old.sharpness > 0 or old.feather_falling > 0 or not old.runes.is_empty()):
            var empty: int = game.inventory._first_empty()
            if empty < 0:
                return false
            hot[empty] = old
        hot[target] = Stack.new(id,ItemDB.max_stack(id))
        return true
    var arr: Array = view.container
    var i: int = view.index
    if i < 0 or i >= arr.size():
        return false
    if arr[i] == null and (old == null or view.output_only):
        return false
    if is_same(arr,hot) and (i == target or (old != null and not game.inventory.accepts_slot(i,old.id))):
        return false
    if _furnace != null and is_same(arr,_furnace.slots) and old != null:
        if i == 2 or (i == 1 and ItemDB.fuel_value(old.id) <= 0) or (i == 0 and Crafting.smelt_result(old.id) == 0):
            return false
    hot[target] = arr[i]
    arr[i] = old
    return true


func _click(arr: Array, i: int, button: int) -> void:
    if button != MOUSE_BUTTON_LEFT and button != MOUSE_BUTTON_RIGHT:
        return
    var s = arr[i]
    if cursor != null and is_same(arr, game.inventory.slots) and not game.inventory.accepts_slot(i, cursor.id):
        return
    if _furnace != null and is_same(arr, _furnace.slots) and cursor != null:
        if i == 2:
            if cursor.can_merge(s):
                var take: int = mini(s.count, ItemDB.max_stack(s.id) - cursor.count)
                if button == MOUSE_BUTTON_RIGHT:
                    take = mini(1, take)
                cursor.count += take
                s.count -= take
                if s.count == 0:
                    arr[i] = null
            return
        if i == 1 and ItemDB.fuel_value(cursor.id) <= 0.0:
            return
        if i == 0 and Crafting.smelt_result(cursor.id) == 0:
            return
    var previous = cursor
    if button == MOUSE_BUTTON_LEFT:
        if cursor == null:
            if s != null:
                cursor = s
                arr[i] = null
        elif s == null:
            arr[i] = cursor
            cursor = null
        elif cursor.can_merge(s):
            var n: int = mini(ItemDB.max_stack(s.id) - s.count, cursor.count)
            s.count += n
            cursor.count -= n
            if cursor.count <= 0:
                cursor = null
        else:
            arr[i] = cursor
            cursor = s
    elif button == MOUSE_BUTTON_RIGHT:
        if cursor == null:
            if s != null:
                var take: int = (s.count + 1) >> 1
                cursor = s.clone()
                cursor.count = take
                s.count -= take
                if s.count <= 0:
                    arr[i] = null
        else:
            if s == null:
                arr[i] = cursor.clone()
                arr[i].count = 1
                cursor.count -= 1
            elif cursor.can_merge(s) and s.count < s.max_count():
                s.count += 1
                cursor.count -= 1
            if cursor != null and cursor.count <= 0:
                cursor = null
    if cursor != previous:
        _storage_origin = i if mode == MODE_CHEST and is_same(arr,_chest_slots) else -1


func refresh() -> void:
    if not visible:
        return
    _refresh_book()
    _refresh_enchants()
    if mode != MODE_DISPENSER:
        _update_portrait()
    for v in _views:
        v.set_selected(v.index == game.interaction.active_slot())
        v.set_stack(v.container[v.index])
    for v2 in _extra_views:
        v2.set_stack(v2.container[v2.index])
    _cursor_view.visible = cursor != null
    if cursor != null:
        _cursor_view.position = get_local_mouse_position() + Vector2(4,4)
    _cursor_view.set_stack(cursor)
    if _furnace != null:
        game.wake_furnace(_furnace_pos)
    refresh_furnace()
    _refresh_craft_output()


# ------------------------------------------------------------------ baú

func _build_dispenser(slots: Array) -> void:
    _chest_slots = slots
    _dispenser_panel = VBoxContainer.new()
    _left.add_child(_dispenser_panel)
    _left.move_child(_dispenser_panel, 0)
    var grid := GridContainer.new()
    grid.name = "DispenserGrid"
    grid.columns = 3
    grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    grid.add_theme_constant_override("h_separation", 3)
    grid.add_theme_constant_override("v_separation", 3)
    _dispenser_panel.add_child(grid)
    for i in slots.size():
        var view := _make_slot(slots, i)
        grid.add_child(view)
        _extra_views.append(view)
    _dispenser_panel.add_child(UI.label("Agache e clique no bloco para configurar a direção.", 13, UI.MUTED))


func _build_storage(slots: Array, heading: String) -> void:
    _chest_slots = slots
    _right.add_child(UI.label(heading, 16, UI.MUTED))
    var grid := GridContainer.new()
    grid.columns = 9
    grid.add_theme_constant_override("h_separation", 3)
    grid.add_theme_constant_override("v_separation", 3)
    _right.add_child(grid)
    for i in range(_chest_slots.size()):
        var sv: Control = _make_slot(_chest_slots, i)
        grid.add_child(sv)
        _extra_views.append(sv)
    _right.custom_minimum_size = Vector2(440.0, 0.0)


# ------------------------------------------------------------------ fabricação

func _craft_recipe_allowed(recipe: Dictionary) -> bool:
    return int(recipe.get("id", -1)) != Ids.PHILOSOPHER_STONE or game.creative or Ritual.is_ready(game.meta)


func _refresh_craft_output() -> void:
    if _craft_output == null:
        return
    var recipe: Dictionary = Crafting.match_grid(_craft_slots, _craft_width)
    var locked := not _craft_recipe_allowed(recipe)
    _craft_lock_hint.visible = locked
    if recipe.is_empty() or locked:
        _craft_output.set_stack(null)
    else:
        _craft_output.set_stack(Stack.new(recipe["id"], recipe["n"], recipe.get("durability", -1),
            recipe.get("protection", 0), "", 0, recipe.get("feather_falling", 0)))


func _take_craft_result(existing):
    var recipe: Dictionary = Crafting.match_grid(_craft_slots, _craft_width)
    if not _craft_recipe_allowed(recipe):
        _refresh_craft_output()
        return null
    if recipe.is_empty() or (existing != null and existing.protection != int(recipe.get("protection", 0))):
        return null
    return Crafting.take_grid(_craft_slots, _craft_width, existing)


func _build_craft_grid(width: int, parent: VBoxContainer) -> void:
    _craft_width = width
    _craft_slots.resize(width * width)
    parent.add_child(UI.label("Fabricação 3 × 3" if width == 3 else "Fabricação 2 × 2", 18, UI.AMBER))
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 18)
    parent.add_child(row)
    var grid := GridContainer.new()
    grid.columns = width
    grid.add_theme_constant_override("h_separation", 4)
    grid.add_theme_constant_override("v_separation", 4)
    row.add_child(grid)
    for i in range(_craft_slots.size()):
        var slot: Control = _make_slot(_craft_slots, i)
        grid.add_child(slot)
        _extra_views.append(slot)
    var arrow: Label = UI.label("→", 24, UI.AMBER)
    arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    row.add_child(arrow)
    var result := VBoxContainer.new()
    result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    row.add_child(result)
    result.add_child(UI.label("Resultado", 13, UI.MUTED))
    _craft_output = SlotView.new(52.0)
    _craft_output.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
    _craft_output.output_only = true
    _craft_output.slot_pressed.connect(_on_craft_output)
    result.add_child(_craft_output)
    _craft_lock_hint = UI.label(PHILOSOPHER_STONE_LOCK, 14, UI.AMBER)
    _craft_lock_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _craft_lock_hint.hide()
    parent.add_child(_craft_lock_hint)
    var hint: Label = UI.label("Arraste os ingredientes até a grade e retire o resultado. Use o botão direito para colocar uma unidade por vez.", 14, UI.MUTED)
    hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    parent.add_child(hint)
    var example: String = "3 materiais em cima e 2 gravetos no centro formam uma picareta." if width == 3 else "1 tronco rende 4 tábuas. 2 tábuas em coluna rendem gravetos."
    var example_label: Label = UI.label(example, 14, UI.MUTED)
    example_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    parent.add_child(example_label)


func _craft_to_bag() -> void:
    var inv = game.inventory
    var made := 0
    var recipe: Dictionary = Crafting.match_grid(_craft_slots,_craft_width)
    if recipe.is_empty() or not _craft_recipe_allowed(recipe):
        return
    var product: int = recipe.id
    # Um lote completo precisa caber antes de consumir qualquer ingrediente.
    for batch in 64:
        if recipe.get("id",-1) != product:
            break
        var sample := Stack.new(product,recipe.n,recipe.get("durability",-1),recipe.get("protection",0),
            "",0,recipe.get("feather_falling",0))
        var room := 0
        for i in inv.SIZE:
            var item = inv.slots[i]
            if item == null:
                room += sample.max_count()
            elif sample.can_merge(item):
                room += item.max_count()-item.count
            if room >= sample.count:
                break
        if room < sample.count:
            break
        var result = Crafting.take_grid(_craft_slots,_craft_width,null)
        if result == null:
            break
        _move_stack([result],0,inv.slots,range(inv.SIZE))
        made += 1
        recipe = Crafting.match_grid(_craft_slots,_craft_width)
    if made > 0:
        game.count_event("Itens fabricados",made)
        Sfx.play("craft",-4.0)
        inv.changed.emit()


func _on_craft_output(view, button: int) -> void:
    if button != MOUSE_BUTTON_LEFT and button != MOUSE_BUTTON_RIGHT:
        return
    var was_empty: bool = cursor == null
    if was_empty and button == MOUSE_BUTTON_LEFT and (view.shift_click or Input.is_key_pressed(KEY_SHIFT)):
        _drag_from = null
        _craft_to_bag()
        return
    var taken = _take_craft_result(cursor)
    if taken == null:
        return
    cursor = taken
    game.count_event("Itens fabricados", 1)
    if was_empty and button == MOUSE_BUTTON_LEFT:
        _drag_from = _craft_output
        _drag_start = get_global_mouse_position()
    Sfx.play("craft", -4.0)
    refresh()


func _build_furnace(pos: Vector3i) -> void:
    _furnace_pos = pos
    _furnace = game.get_furnace(pos)
    _right.add_child(UI.label("Fundição", 18, UI.AMBER))
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 18)
    _right.add_child(row)
    var source := VBoxContainer.new()
    row.add_child(source)
    source.add_child(UI.label("Entrada", 14, UI.MUTED))
    var input_slot: Control = _make_slot(_furnace.slots, 0)
    source.add_child(input_slot)
    _extra_views.append(input_slot)
    _fuel_progress = _furnace_bar(source, 60.0, "Combustível restante")
    source.add_child(UI.label("Combustível", 14, UI.MUTED))
    var fuel_slot: Control = _make_slot(_furnace.slots, 1)
    source.add_child(fuel_slot)
    _extra_views.append(fuel_slot)
    var middle := VBoxContainer.new()
    middle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    row.add_child(middle)
    middle.add_child(UI.label("→", 24, UI.AMBER))
    _cook_progress = _furnace_bar(middle, 74.0, "Progresso da fundição")
    var result := VBoxContainer.new()
    result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    row.add_child(result)
    result.add_child(UI.label("Saída", 14, UI.MUTED))
    var output_slot = _make_slot(_furnace.slots, 2)
    output_slot.output_only = true
    result.add_child(output_slot)
    _extra_views.append(output_slot)
    var hint: Label = UI.label("A fornalha continua trabalhando com o painel fechado enquanto o chunk estiver carregado.", 14, UI.MUTED)
    hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _right.add_child(hint)
    refresh_furnace()


func _furnace_bar(parent: Control, width: float, hint: String) -> ProgressBar:
    var bar := ProgressBar.new()
    bar.max_value = 1.0
    bar.custom_minimum_size = Vector2(width, 9)
    bar.show_percentage = false
    bar.tooltip_text = tr(hint)
    parent.add_child(bar)
    return bar


func refresh_furnace() -> void:
    if _furnace == null or _fuel_progress == null:
        return
    _fuel_progress.value = _furnace.fuel_left / maxf(_furnace.fuel_total, 0.001)
    _cook_progress.value = _furnace.progress / _furnace.COOK_TIME
    for view in _extra_views:
        view.set_stack(_furnace.slots[view.index])


# ------------------------------------------------------------------ paleta criativa

const CatalogArt = preload("res://scripts/voxel/texture_atlas.gd")
const QUICK_TILES := {0:33,1:238,2:79,3:185,4:51,5:61,6:132,7:55,8:179,9:241}
var _catalog_shortcuts: Dictionary = {}
var _catalog_caption: Label
var _catalog_tabs: Array[Button] = []


func _build_creative_tabs() -> void:
    var tabs := HBoxContainer.new()
    _right.add_child(tabs)
    _catalog_tabs.clear()
    var group := ButtonGroup.new()
    for tab: Array in [["Itens criativos",33],["Fabricação",29]]:
        var button := UI.button(tab[0],150,38)
        button.icon = CatalogArt.icon(tab[1])
        button.add_theme_constant_override("icon_max_width",25)
        button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
        button.toggle_mode = true
        button.button_group = group
        button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        button.pressed.connect(_show_craft_tab.bind(tab[1]==29))
        button.add_theme_color_override("font_pressed_color",UI.AMBER)
        button.add_theme_stylebox_override("pressed",UI.box(Color("#544022"),UI.COPPER,2,5))
        tabs.add_child(button)
        _catalog_tabs.append(button)
    var clear := UI.button("Limpar",88,38)
    clear.tooltip_text = "Limpar mochila, equipamento e fabricação"
    clear.pressed.connect(_clear_creative.bind(clear))
    tabs.add_child(clear)
    _craft_group = VBoxContainer.new()
    if _palette_cache == null:
        _palette_cache = VBoxContainer.new()
        _build_palette(_palette_cache)
    elif _palette_cache.get_parent() == self:
        remove_child(_palette_cache)
    _palette_group = _palette_cache
    _right.add_child(_craft_group)
    _right.add_child(_palette_group)
    _build_craft_grid(2, _craft_group)
    _show_craft_tab(false)


func _clear_creative(button: Button) -> void:
    if not visible or mode != MODE_INVENTORY or not game.creative:
        return
    var now := Time.get_ticks_msec()
    if int(button.get_meta("until",0)) < now:
        button.set_meta("until",now+3000)
        button.text = "Confirmar"
        get_tree().create_timer(3.0).timeout.connect(func():
            if is_instance_valid(button) and int(button.get_meta("until",0)) <= Time.get_ticks_msec():
                button.text = "Limpar")
        return
    button.set_meta("until",0)
    button.text = "Limpar"
    cursor = null
    _craft_slots.fill(null)
    game.inventory.slots.fill(null)
    game.inventory.changed.emit()
    refresh()


func _show_craft_tab(show_crafting: bool) -> void:
    _catalog_tabs[int(show_crafting)].set_pressed_no_signal(true)
    _craft_group.visible = show_crafting
    _palette_group.visible = not show_crafting


func _choose_catalog(category: int) -> void:
    _category.select(category)
    _filter_catalog()


func _describe_catalog_item(id: int) -> void:
    _catalog_caption.text = ItemDB.item_name(id) + "   ·   #" + str(id) if id else tr(CATALOGS[_category.selected])


const CATALOGS := ["Todos", "Construção", "Mobiliário", "Natureza", "Recursos", "Ferramentas", "Combate", "Alimentos", "Criaturas", "Utilidades", "Cores e tintas", "Madeiras", "Vidros", "Lãs", "Escadas e lajes", "Pisos e pilares"]
var _category: OptionButton
var _query: LineEdit
var _catalog_count: Label
var _catalog_scroll: ScrollContainer
var _catalog_grid: GridContainer
var _catalog_locale := ""


static func catalog_of(id: int) -> int:
    if (id >= Ids.DYE and id < Ids.DYE+10) or (id >= Ids.COLOR_STONE and id < Ids.BIRCH):
        return 10
    if id == Ids.WOOL or (id >= Ids.COLOR_WOOL and id < Ids.COLOR_GLASS):
        return 13
    if id == Ids.GLASS or (id >= Ids.COLOR_GLASS and id < Ids.COLOR_STONE):
        return 12
    if id in [Ids.BLUE_FLOWER,Ids.WHITE_FLOWER]:
        return 3
    if Ids.boat_item(id):
        return 9
    if id in [Ids.LOG_OAK,Ids.LOG_PINE,Ids.CHERRY_LOG,Ids.PLANKS,Ids.WOOD_BLOCK,Ids.TIMBER] or (id >= Ids.BIRCH and id < 256):
        return 11
    if Ids.is_slab(id) or Ids.is_stair(id):
        return 14
    if (id >= Ids.PILLARS and id < Ids.RAILS) or (id >= Ids.FLOORS and id < Ids.TURNED):
        return 15
    if id in [Ids.CHEST,Ids.BARREL,Ids.CRATE,Ids.TABLE,Ids.CHAIR,Ids.BED,Ids.SIGN,Ids.POT,Ids.BENCH,Ids.CABINET,Ids.BOOKCASE,Ids.PAINTING,Ids.LANTERN]:
        return 2
    if id in [Ids.MINE_TRACK,Ids.POWERED_TRACK,Ids.MINECART,Ids.ENERGY_MODULE,Ids.WIND_GENERATOR,Ids.WINDMILL,Ids.HYDRO_GENERATOR,Ids.ELECTRIC_LAMP,Ids.TORCH,Ids.WORKBENCH,Ids.FURNACE,Ids.HIVE,Ids.NATURAL_HIVE,Ids.BOAT,Ids.SADDLE,Ids.HG_BOOK,Ids.GLASS_BOTTLE,Ids.BUCKET,Ids.WATER_BUCKET]:
        return 9
    if id < 256:
        if id in [8,9,10,11,12,46,47,Ids.WHEAT]:
            return 4
        if id in [Ids.STONE,Ids.PLANKS,Ids.POLISHED_STONE,Ids.BRICKS,Ids.GLASS,Ids.WOOD_BLOCK,Ids.SAND_BLOCK] or (id >= Ids.CEMENT and id <= Ids.BENCH) or id >= Ids.SLABS:
            return 1
        return 3
    if (id >= Ids.EGG_FIRST and id < Ids.EGG_FIRST+Ids.EGG_COUNT) or Ids.boss_egg(id) or (id >= Ids.WATER_EGG_FIRST and id < Ids.GAS_BALLOON) or id in [Ids.ZOMBIE_EGG,Ids.SKELETON_EGG,Ids.SQUIRREL_EGG]:
        return 8
    if ItemDB.food_value(id) > 0:
        return 7
    if ItemDB.armor_piece(id) >= 0 or id in [Ids.BOW,Ids.ARROW,Ids.SHIELD,Ids.PROTECTION_RUNE] or (id >= Ids.SWORD_WOOD and id <= Ids.SWORD_IRON) or (id >= Ids.EXTRA_TOOL_FIRST and id < Ids.DEBORITE_INGOT and (id-Ids.EXTRA_TOOL_FIRST)%4 == 3):
        return 6
    if ItemDB.is_tool_item(id) or id in [Ids.SHEARS,Ids.BRUSH]:
        return 5
    return 4


static func _normalize(text: String) -> String:
    var result := text.to_lower().strip_edges()
    for pair in ["áa","àa","âa","ãa","ée","êe","íi","óo","ôo","õo","úu","çc"]:
        result = result.replace(pair[0],pair[1])
    return result


func searching() -> bool:
    return is_instance_valid(_query) and _query.has_focus()


func _catalog_search_text(id: int) -> String:
    return _normalize(ItemDB.item_name(id) + " " + ItemDB.raw_item_name(id) + " " + str(id))


func _refresh_catalog_language() -> void:
    var locale := TranslationServer.get_locale()
    if _catalog_locale == locale:
        return
    _catalog_locale = locale
    _query.placeholder_text = tr("Buscar por nome ou ID")
    for i in CATALOGS.size():
        _category.set_item_text(i, tr(CATALOGS[i]))
    for slot in _catalog_grid.get_children():
        var id: int = slot.get_meta("palette_id")
        slot.set_meta("search", _catalog_search_text(id))
    _filter_catalog()


func _filter_catalog() -> void:
    var term := _normalize(_query.text)
    # Um ID completo deve distinguir, por exemplo, 1 de 10 e 101.
    var by_id := term.is_valid_int()
    var requested_id := term.to_int() if by_id else 0
    var count := 0
    for slot in _catalog_grid.get_children():
        var group: int = slot.get_meta("category")
        var matches: bool = _category.selected == 0 or group == _category.selected or (_category.selected == 1 and group in [11,12,13,14,15])
        var found: bool = slot.get_meta("palette_id") == requested_id if by_id else (term.is_empty() or term in slot.get_meta("search"))
        slot.visible = matches and found
        count += int(slot.visible)
    _catalog_count.text = tr("Nenhum resultado") if count == 0 else tr("%d item" if count == 1 else "%d itens") % count
    _catalog_scroll.scroll_vertical = 0
    _describe_catalog_item(0)
    for k: int in _catalog_shortcuts:
        var shortcut: Button = _catalog_shortcuts[k]
        shortcut.tooltip_text = tr(CATALOGS[k])
        shortcut.set_pressed_no_signal(k == _category.selected)


func _build_palette(parent: VBoxContainer) -> void:
    parent.add_theme_constant_override("separation",7)
    var shortcuts := HBoxContainer.new()
    shortcuts.add_theme_constant_override("separation",4)
    parent.add_child(shortcuts)
    for k: int in QUICK_TILES:
        var shortcut := UI.button("",41,39)
        shortcut.icon = CatalogArt.icon(QUICK_TILES[k])
        shortcut.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
        shortcut.add_theme_constant_override("icon_max_width",28)
        shortcut.toggle_mode = true
        shortcut.expand_icon = true
        shortcut.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
        shortcut.add_theme_stylebox_override("normal",UI.box(Color("#382a20"),Color("#745339"),1,4))
        shortcut.add_theme_stylebox_override("pressed",UI.box(Color("#425030"),UI.MOSS,2,4))
        shortcut.add_theme_stylebox_override("hover",UI.box(Color("#634321"),UI.AMBER,1,4))
        shortcut.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        shortcut.pressed.connect(_choose_catalog.bind(k))
        shortcuts.add_child(shortcut)
        _catalog_shortcuts[k] = shortcut
    var bar := HBoxContainer.new()
    parent.add_child(bar)
    _category = OptionButton.new()
    for title in CATALOGS:
        _category.add_item(tr(title))
    _category.custom_minimum_size.x = 165
    bar.add_child(_category)
    _query = LineEdit.new()
    _query.placeholder_text = tr("Buscar por nome ou ID")
    _query.clear_button_enabled = true
    _query.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    bar.add_child(_query)
    _category.item_selected.connect(func(_i): _filter_catalog())
    _query.text_changed.connect(func(_t): _filter_catalog())
    _query.text_submitted.connect(func(_t): _query.release_focus())
    _catalog_count = UI.label("",14,UI.AMBER)
    var info := HBoxContainer.new()
    _catalog_caption = UI.label("",16,UI.CREAM)
    _catalog_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _catalog_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    info.add_child(_catalog_caption)
    info.add_child(_catalog_count)
    parent.add_child(info)
    var hint: Label = UI.label("Clique para adicionar uma pilha ao inventário. Clique direito para uma unidade. Use 1 a 9 para enviar à barra.", 14, UI.MUTED)
    hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    hint.custom_minimum_size.x = 420.0
    hint.add_theme_font_size_override("font_size",13)
    var sc := ScrollContainer.new()
    _catalog_scroll = sc
    sc.custom_minimum_size = Vector2(450.0, 270.0)
    sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    parent.add_child(sc)
    parent.add_child(hint)
    var grid := GridContainer.new()
    grid.columns = 8
    grid.add_theme_constant_override("h_separation", 3)
    grid.add_theme_constant_override("v_separation", 3)
    sc.add_child(grid)
    _catalog_grid = grid
    for id in ItemDB.creative_list():
        var item_id: int = id
        var sv = SlotView.new(51.0)
        sv.set_meta("palette_id", item_id)
        sv.set_meta("category", catalog_of(item_id))
        sv.set_meta("search", _catalog_search_text(item_id))
        sv.output_only = true
        sv.set_stack(Stack.new(item_id, ItemDB.max_stack(item_id)))
        sv.mouse_entered.connect(_describe_catalog_item.bind(item_id))
        sv.mouse_exited.connect(_describe_catalog_item.bind(0))
        sv.slot_pressed.connect(_on_palette_pressed.bind(item_id))
        grid.add_child(sv)
    _catalog_locale = TranslationServer.get_locale()
    _filter_catalog()


func _on_palette_pressed(_view, button: int, item_id: int) -> void:
    if not SlotView.is_item_click(button):
        return
    var n: int = ItemDB.max_stack(item_id) if button == MOUSE_BUTTON_LEFT else 1
    var remaining: int = game.inventory.add_item(item_id, n)
    if remaining > 0:
        game.hud.add_message(tr("Inventário cheio"))
    refresh()
