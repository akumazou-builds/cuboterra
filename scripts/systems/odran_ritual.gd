extends Node3D
## Ritual de um único Jardim por mundo. Usa registros de coleta, não
## remove itens e não cria combate nem modifica o terreno.
signal ritual_opened(region: Vector2i)

const Site = preload("res://scripts/voxel/odran_ritual_site.gd")
const Progress = preload("res://scripts/core/odran_ritual_progress.gd")
const Victory = preload("res://scripts/core/odran_progress.gd")
const Visual = preload("res://scripts/entities/odran_ritual_visual.gd")
const SEAL_NAMES := ["Sino Partido", "Raiz Desperta", "Prisma", "Maré", "Magnetita", "Brasa"]
const TIDE_BIT := 1 << 3

var game: Node3D
var world: Node3D
var pedestal: Node3D
var current_region := Vector2i.ZERO
var current_mask := 0
var armed := false
var _garden := {}
var _site := {}
var _inscription: Label3D
var _save_failed := false


func setup(owner_game: Node3D) -> void:
    game = owner_game
    world = game.world
    game.root_grotto.garden_entered.connect(_on_enter)
    game.root_grotto.garden_exited.connect(_on_leave)
    world.simulation_activated.connect(_on_chunk)
    world.simulation_deactivated.connect(_on_chunk_off)
    world.block_changed.connect(_on_block)


func _on_enter(region: Vector2i, garden: Dictionary) -> void:
    current_region = region
    _garden = garden
    _refresh()


func _on_leave() -> void:
    _garden = {}
    _site = {}
    _remove_pedestal()
    current_mask = 0
    armed = false


func _on_chunk(key: Vector2i) -> void:
    if _garden.is_empty() or is_instance_valid(pedestal):
        return
    var center: Vector3i = _garden.center
    var middle := Vector2i(center.x >> 4, center.z >> 4)
    if absi(key.x - middle.x) <= 1 and absi(key.y - middle.y) <= 1:
        _refresh()


func _on_chunk_off(key: Vector2i) -> void:
    if not is_instance_valid(pedestal):
        return
    for kind: String in ["cell", "approach"]:
        var at: Vector3i = _site[kind]
        if key == Vector2i(at.x >> 4, at.z >> 4):
            _remove_pedestal()
            return


func _on_block(cell: Vector3i, old_id: int, new_id: int) -> void:
    if _garden.is_empty() or old_id == new_id:
        return
    var watch: AABB = _site.get("watch", AABB())
    if watch.has_point(Vector3(cell) + Vector3.ONE * 0.5):
        _refresh()


func _refresh() -> void:
    if _garden.is_empty():
        return
    var next := Site.resolve(_garden, world.get_block, world.is_simulation_active)
    if next == _site and is_instance_valid(pedestal):
        return
    _remove_pedestal()
    _site = next
    if not next.has("cell"):
        return
    var point := Vector3(next.cell) + Vector3(0.5, 0.0, 0.5)
    var direction := Vector3(next.approach) + Vector3(0.5, 0.0, 0.5) - point
    direction.y = 0.0
    pedestal = Visual.new()
    pedestal.name = "RitualDeOdran"
    pedestal.position = point
    add_child(pedestal)
    if not direction.is_zero_approx():
        pedestal.look_at(pedestal.global_position + direction)
    _inscription = Label3D.new()
    _inscription.position.y = 2.24
    _inscription.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    _inscription.font = preload("res://scripts/ui/ui_theme.gd").get_theme().default_font
    _inscription.font_size = 36
    _inscription.pixel_size = 0.008
    _inscription.modulate = Color("#efe4c6")
    pedestal.add_child(_inscription)
    _refresh_state()


func _refresh_state() -> void:
    current_mask = Progress.mask(game.meta)
    armed = Progress.is_armed(game.meta, current_region)
    if not is_instance_valid(pedestal):
        return
    pedestal.set_ritual(current_mask, armed)
    var count := 0
    for i in SEAL_NAMES.size():
        if (current_mask & (1 << i)) != 0:
            count += 1
    if Victory.is_defeated(game.meta, current_region):
        _inscription.text = tr("Odran derrotado\nPalácio restaurado")
    elif armed:
        _inscription.text = tr("Ritual de Odran aberto")
    else:
        _inscription.text = tr("Ritual de Odran\n%d/6 selos registrados · botão direito") % count


func use_in_view(origin: Vector3, direction: Vector3, reach: float, target: Dictionary) -> bool:
    if _garden.is_empty() or game.stats.dead or not is_instance_valid(pedestal):
        return false
    var limit := minf(reach, float(target.get("dist", reach)))
    var point := pedestal.global_position
    var box := AABB(point - Vector3(0.50, 0.0, 0.50), Vector3(1.0, 2.12, 1.0))
    if limit <= 0.0 or box.intersects_segment(origin, origin + direction * limit) == null:
        return false
    var verified := Site.resolve(_garden, world.get_block, world.is_simulation_active)
    if not verified.has("cell") or verified.cell != _site.cell:
        _refresh()
        game.hud.add_message("O apoio do ritual mudou. Procure o altar no Jardim.")
        return true
    _refresh_state()
    if armed:
        if _save_failed:
            _persist()
        if Victory.is_defeated(game.meta, current_region):
            game.hud.add_message("Odran já foi derrotado. O Palácio continua restaurado.")
        else:
            game.hud.add_message("O ritual já foi aberto neste Jardim. Procure o altar na ala leste.")
        return true
    var opened := Progress.armed_region(game.meta)
    if not opened.is_empty():
        game.hud.add_message(tr("O ritual já foi aberto na região %s.") % opened)
        return true
    if not Progress.is_ready(game.meta):
        var missing: PackedStringArray = []
        for i in SEAL_NAMES.size():
            if (current_mask & (1 << i)) == 0:
                missing.append(tr(SEAL_NAMES[i]))
        if (current_mask & TIDE_BIT) == 0 and not world.living and world.generator.silent_lakes_layout != 1:
            game.hud.add_message("Falta o Selo da Maré. Este mundo foi criado sem os Lagos; a jornada completa requer um mundo novo.")
        else:
            game.hud.add_message(tr("Selos ainda não registrados: %s.") % ", ".join(missing))
        return true
    if Progress.arm(game.meta, current_region):
        var opened_here := current_region
        _refresh_state()
        _persist()
        game.hud.add_message("Os seis selos abriram o ritual, sem consumir troféus. O altar de Odran fica na ala leste.")
        ritual_opened.emit(opened_here)
    return true


func refresh_after_victory(region: Vector2i) -> void:
    if region == current_region and not _garden.is_empty():
        _refresh_state()


func _persist() -> void:
    _save_failed = not game.save_game()
    if _save_failed:
        game.hud.add_message("Não foi possível gravar o ritual. Tente salvar novamente.")


func _remove_pedestal() -> void:
    if is_instance_valid(pedestal):
        pedestal.hide()
        pedestal.queue_free()
    pedestal = null
    _inscription = null
