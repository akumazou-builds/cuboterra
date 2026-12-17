extends RefCounted
## Asserções somente de leitura para o percurso integrado da fase 5.
## O driver controla o mundo descartável, o movimento, a gravação e a reabertura.
const Brocaco = preload("res://scripts/core/brocaco_progress.gd")
const Brota = preload("res://scripts/core/dona_brota_progress.gd")
const BrotaArena = preload("res://scripts/voxel/dona_brota_arena.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Saves = preload("res://scripts/core/save_manager.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Ids = preload("res://scripts/core/ids.gd")


static func _region_id(region: Vector2i) -> String:
    return "%d,%d" % [region.x, region.y]


static func _mine_key(meta: Dictionary, region: Vector2i) -> bool:
    var keys: Variant = meta.get("brocaco_keys")
    if not keys is Dictionary:
        return false
    var found: Variant = keys.get(_region_id(region))
    return typeof(found) == TYPE_BOOL and found


static func _progress_snapshot(meta: Dictionary, mine_region: Vector2i, brota_region: Vector2i) -> Array[String]:
    var errors: Array[String] = []
    var mine_id := _region_id(mine_region)
    if not Brocaco.is_defeated(meta, mine_id):
        errors.append("A vitória do Brocaço falta na região %s." % mine_id)
    elif Brocaco.is_pending(meta, mine_id):
        errors.append("O selo do Brocaço continua pendente.")
    if not _mine_key(meta, mine_region):
        errors.append("A chave da Mina do Sino Partido não está registrada.")
    if not Brota.is_defeated(meta, brota_region):
        errors.append("A vitória da Dona Brota falta na região %s." % _region_id(brota_region))
    if int(meta.get("version", 0)) != 3 or Saves.chunk_format(meta) != Storage.FORMAT_CBT1:
        errors.append("O manifesto da jornada não está em v3/CBT1 padrão.")
    if int(meta.get("cave_layout", 0)) != 2 or int(meta.get("brocaco_layout", 0)) != 1:
        errors.append("A jornada não preservou o layout padrão de cavernas e da mina.")
    return errors


static func progress_errors(game, mine_region: Vector2i, brota_region: Vector2i) -> Array[String]:
    if not is_instance_valid(game) or not is_instance_valid(game.world) or game.inventory == null:
        return ["Cena ou inventário da jornada indisponível."]
    var errors := _progress_snapshot(game.meta, mine_region, brota_region)
    var seals: int = game.inventory.count_of(Ids.BROCACO_SEAL)
    if seals != 1:
        errors.append("O inventário deve conter um único selo do Brocaço; contém %d." % seals)
    if game.world._chunk_format != Storage.FORMAT_CBT1:
        errors.append("O mundo da jornada não selecionou o armazenamento CBT1.")
    return errors


## expected_position opcional, capturada pelo driver ao salvar; a posição
## flutuante pode variar uma pequena fração de bloco antes da gravação.
static func disk_errors(saves, world_id: String, mine_region: Vector2i, brota_region: Vector2i,
        expected_position: Vector3 = Vector3.INF) -> Array[String]:
    if OS.get_environment("XDG_DATA_HOME").is_empty() or not is_instance_valid(saves) or world_id.is_empty():
        return ["É necessário um mundo em XDG_DATA_HOME descartável."]
    var folder: String = saves.world_path(world_id)
    if folder.is_empty():
        return ["Pasta de mundo da jornada indisponível."]
    var primary: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("world.json")))
    if not primary is Dictionary:
        return ["A gravação da jornada não deixou um world.json primário legível."]
    var errors := _progress_snapshot(primary, mine_region, brota_region)
    if saves.load_meta(world_id) != primary:
        errors.append("O leitor real não recuperou o mesmo manifesto primário.")
    var player: Variant = primary.get("player")
    if not player is Dictionary or not player.get("inventory") is Array:
        errors.append("O inventário não foi gravado no manifesto.")
    else:
        var inventory := Inventory.new()
        inventory.deserialize(player.inventory)
        var seals := inventory.count_of(Ids.BROCACO_SEAL)
        if seals != 1:
            errors.append("O inventário gravado deve conter um único selo; contém %d." % seals)
    if expected_position.is_finite():
        var position: Variant = player.get("pos") if player is Dictionary else null
        if not position is Array or position.size() != 3:
            errors.append("A posição do jogador não foi gravada.")
        else:
            var numbers := true
            for value: Variant in position:
                numbers = numbers and typeof(value) in [TYPE_INT, TYPE_FLOAT]
            var actual := Vector3(float(position[0]), float(position[1]), float(position[2])) if numbers else Vector3.INF
            if not actual.is_finite() or actual.distance_to(expected_position) > 0.25:
                errors.append("O manifesto não guardou a mesma posição da jornada.")
    var chunks := folder.path_join("chunks")
    for file: String in DirAccess.get_files_at(chunks):
        if not file.ends_with(".chk"):
            continue
        var handle := FileAccess.open(chunks.path_join(file), FileAccess.READ)
        if handle == null or handle.get_length() < 4 or handle.get_32() != Storage.MAGIC:
            errors.append("O chunk %s não tem cabeçalho CBT1." % file)
        if handle != null:
            handle.close()
    return errors


## Chamar depois de realmente voltar ao raio de invocação da Mina reaberta.
static func mine_reopen_errors(game, mine_region: Vector2i) -> Array[String]:
    var errors: Array[String] = []
    if not is_instance_valid(game) or not is_instance_valid(game.mine_encounter) or not game.started:
        return ["A Mina reaberta não está em execução."]
    var encounter: Node3D = game.mine_encounter
    var layout: Dictionary = encounter.layouts.get(mine_region, {})
    if layout.is_empty():
        return ["A região %s da Mina não foi carregada para o reteste." % _region_id(mine_region)]
    var center: Vector3i = layout.arena
    var here: Vector3 = game.player.global_position - (Vector3(center) + Vector3(0.5, 0.0, 0.5))
    if absf(here.x) >= 5.5 or absf(here.z) >= 5.5 or absf(here.y) >= 3.5:
        errors.append("O reteste não voltou ao raio de invocação do Brocaço.")
    if (not game.world.is_simulation_active(center.x, center.z)
            or game.world.get_block(center.x, center.y - 1, center.z) != Ids.POLISHED_STONE
            or game.world.get_block(center.x, center.y, center.z) != Ids.AIR
            or game.world.get_block(center.x, center.y + 1, center.z) != Ids.AIR):
        errors.append("O centro da arena não está pronto, portanto a ausência do Brocaço não é conclusiva.")
    if is_instance_valid(encounter.boss):
        errors.append("O Brocaço reapareceu na Mina reaberta.")
    if not _mine_key(game.meta, mine_region) or not Brocaco.is_defeated(game.meta, _region_id(mine_region)):
        errors.append("A Mina reaberta não conservou chave e vitória.")
    # Recebimento se prova nos metadados; passagem aberta se prova na colisão.
    for name: String in ["gate", "seal", "shortcut"]:
        var cells: Array = layout.get(name, [])
        if cells.is_empty():
            errors.append("O plano da passagem %s não existe." % name)
            continue
        for cell: Vector3i in cells:
            if (not game.world.is_simulation_active(cell.x, cell.z) or game.world.mine_barriers.has(cell)
                    or game.world.is_solid(cell.x, cell.y, cell.z)):
                errors.append("A passagem %s da Mina não está aberta e simulada em %s." % [name, str(cell)])
                break
    return errors


## Chamar na própria Gruta reaberta, não só ao ler o manifesto.
static func brota_reopen_errors(game, brota_region: Vector2i) -> Array[String]:
    var errors: Array[String] = []
    if not is_instance_valid(game) or not is_instance_valid(game.root_grotto) or not is_instance_valid(game.dona_brota_encounter):
        return ["A Gruta reaberta ou o controlador da Dona Brota não existe."]
    var encounter: Node3D = game.dona_brota_encounter
    if game.root_grotto.theme != &"roots" or encounter._region != brota_region or encounter._grotto_plan.is_empty():
        errors.append("O reteste não entrou no interior das Raízes da região %s." % _region_id(brota_region))
    elif BrotaArena.plan(encounter._grotto_plan, game.world.get_block, game.world.is_simulation_active).is_empty():
        errors.append("O salão não satisfaz a arena seca, portanto a ausência do desafio não é conclusiva.")
    if not Brota.is_defeated(game.meta, brota_region):
        errors.append("A Gruta reaberta não conservou a vitória da Dona Brota.")
    if is_instance_valid(encounter.boss) or is_instance_valid(encounter.marker) or not encounter.arena.is_empty():
        errors.append("O desafio da Dona Brota reapareceu na Gruta reaberta.")
    return errors
