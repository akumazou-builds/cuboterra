extends "res://tools/check_rust_gallery_save.gd"
## Abre e salva a cena real, sem serializar a arte derivada das Fornalhas.
## O teste não gera novo bloco: remove um único apoio subterrâneo já existente.
## Round-trip opcional, com o mesmo XDG descartável:
##   Código pré-Fornalhas: -- --prime-previous-settled, anote PRIMED_FURNACE_FIXTURE.
##   Código novo: -- --use-previous-settled ID --keep-previous-reader-fixture.
##   Código pré-Fornalhas: -- --check-previous-reader ID X Y Z (saída da etapa anterior).
const ProgressMine = preload("res://scripts/core/brocaco_progress.gd")
const ProgressBrota = preload("res://scripts/core/dona_brota_progress.gd")
const ProgressVitral = preload("res://scripts/core/vitral_progress.gd")
const ProgressBarao = preload("res://scripts/core/barao_progress.gd")
const ProgressFerrum = preload("res://scripts/core/ferrum_progress.gd")
const BrotaReward = preload("res://scripts/core/dona_brota_reward.gd")
const VitralReward = preload("res://scripts/core/vitral_reward.gd")
const BaraoReward = preload("res://scripts/core/barao_reward.gd")
const FerrumReward = preload("res://scripts/core/ferrum_reward.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Saves = preload("res://scripts/core/save_manager.gd")
const FIXTURE_SEED := 1557406479
const FURNACE_FEET := Vector3(-85.5, 13.001, 560.5)
const FURNACE_CHUNK := Vector2i(-6, 35)
# Raw SHA-256 da base pré-Fornalhas (Godot 4.7.2), sem editar terreno.
const FURNACE_BASELINE := {
    Vector2i(-7, 34): "60e6a0947dc3d480bb3a27373ba19a9b8a6a5210096b56e1ad168ef09111663b",
    Vector2i(-7, 35): "3eae2a5ba22cadfc5ee3bfbb4513741543dbf9a44540ba54653cfaf614519404",
    Vector2i(-7, 36): "59c484290d983fcb8a9092cbaae48b04508acae50ba391922a682de5f07916fa",
    Vector2i(-6, 34): "7d58130c914f1c403297cfec184831eb139ef3c367e8292c29da652ce31fce1f",
    Vector2i(-6, 35): "7bf321cd7283274ed107b3aa9a3904c63ae1b03da11f9866d89bee14d15b20ed",
    Vector2i(-6, 36): "fe9b3c05d8b07fb83b64b75d43f622737761b4eb441810e7cad7084303440957",
    Vector2i(-5, 34): "0461c097fb8dac32c591b635093b97b8251c443d165fb978c1957d33ccaeba53",
    Vector2i(-5, 35): "2320412360d46ae624c265f5a93332dc2f80d7932c9cf17169c3eadedc03fb21",
    Vector2i(-5, 36): "72310e2a5d8621101d8b0a7e7eb6e3d57868b25cf5a3a8b6bde5cd5026911fb1",
}
const BROCACO_ID := "-2,2"
const CRYSTAL_REGION := Vector2i(-4, 3)
const LAKE_REGION := Vector2i(6, -1)
const SEAL_IDS := [Ids.BROCACO_SEAL, Ids.BROTA_SEAL, Ids.VITRAL_SEAL, Ids.BARAO_SEAL, Ids.FERRUM_SEAL]
const PROGRESS_FIELDS := [ProgressMine.META_KEY, ProgressBrota.META_KEY, ProgressVitral.META_KEY,
    ProgressBarao.META_KEY, ProgressFerrum.META_KEY, BrotaReward.META_KEY, VitralReward.META_KEY,
    BaraoReward.META_KEY, FerrumReward.META_KEY, "brocaco_keys"]

var original_progress := {}
var original_inventory: Array = []
var retained_support := Vector3i.ZERO
var preserve_primed := false


func _progress(meta: Dictionary) -> Dictionary:
    var out := {}
    for field: String in PROGRESS_FIELDS:
        out[field] = meta.get(field)
    return out.duplicate(true)


func _all_seals(inventory: Inventory) -> bool:
    for seal: int in SEAL_IDS:
        if inventory.count_of(seal) != 1:
            return false
    return true


func _same_metadata(meta: Dictionary) -> bool:
    if _progress(meta) != original_progress or int(meta.get("version", 0)) != 3 \
            or Saves.chunk_format(meta) != Storage.FORMAT_CBT1 or meta.has("chunk_format"):
        return false
    for key: String in meta:
        var lower := key.to_lower()
        if "fornalh" in lower or "furnace_layout" in lower or "furnace_theme" in lower or "forge" in lower or "lava" in lower:
            return false
    var saved_inventory := Inventory.new()
    saved_inventory.deserialize(meta.get("player", {}).get("inventory", []))
    return _all_seals(saved_inventory) and saved_inventory.serialize() == original_inventory


func _stage(dry_test_fixture: bool = true) -> bool:
    var metadata: Dictionary = saves.load_meta(id)
    var generator := Terrain.new(FIXTURE_SEED, 1.0, false, 2,
        int(metadata.get("silent_lakes_layout", 0)))
    for key: Vector2i in FURNACE_BASELINE:
        var chunk := Chunk.new(key.x, key.y)
        generator.generate_chunk(chunk)
        if _sha(chunk.blocks) != FURNACE_BASELINE[key]:
            return false
        # Somente na fixture autocontida: o perfil seco impede que o fluxo
        # e a gravidade independentes da decoração interfiram no SHA em disco.
        var offset := key - FURNACE_CHUNK
        var blocks := _dry_fixture(chunk.blocks, offset.x, offset.y) if dry_test_fixture else chunk.blocks
        voxels[key] = blocks
        if not Storage.write_chunk(folder, key.x, key.y, blocks):
            return false
        var file := FileAccess.get_file_as_bytes(_disk_path(key))
        if file.size() < 4 or file.decode_u32(0) != Storage.MAGIC:
            return false
        hashes[key] = _sha(file)
    var inventory := Inventory.new()
    if (not ProgressMine.record_victory(metadata, BROCACO_ID)
            or not ProgressMine.claim(metadata, BROCACO_ID, inventory, Ids.BROCACO_SEAL)
            or not ProgressBrota.record_victory(metadata, ROOT_REGION)
            or not BrotaReward.claim(metadata, ROOT_REGION, inventory)
            or not ProgressVitral.record_victory(metadata, CRYSTAL_REGION)
            or not VitralReward.claim(metadata, CRYSTAL_REGION, inventory)
            or not ProgressBarao.record_victory(metadata, LAKE_REGION)
            or not BaraoReward.claim(metadata, LAKE_REGION, inventory)
            or not ProgressFerrum.record_victory(metadata, RUST_REGION)
            or not FerrumReward.claim(metadata, RUST_REGION, inventory)):
        return false
    metadata["brocaco_keys"] = {BROCACO_ID: true}
    inventory.add_item(Ids.STONE, 5)
    original_progress = _progress(metadata)
    original_inventory = inventory.serialize()
    metadata["player"] = {
        "pos": [FURNACE_FEET.x, FURNACE_FEET.y, FURNACE_FEET.z],
        "flying": false, "inventory": original_inventory.duplicate(true),
    }
    return saves.save_meta(id, metadata)


func _load_settled_fixture() -> bool:
    # Para o round-trip com a revisão anterior: ela mesma já carregou e
    # regravou o terreno cru até assentar, sem alterar água/cascalho à mão.
    var meta: Dictionary = saves.load_meta(id)
    var inventory := Inventory.new()
    inventory.deserialize(meta.get("player", {}).get("inventory", []))
    if not _all_seals(inventory) or Saves.chunk_format(meta) != Storage.FORMAT_CBT1:
        return false
    original_progress = _progress(meta)
    original_inventory = inventory.serialize()
    for key: Vector2i in FURNACE_BASELINE:
        var read := Storage.read_checked(folder, key.x, key.y)
        if read.error != OK or read.format != Storage.FORMAT_CBT1:
            return false
        voxels[key] = read.blocks
        hashes[key] = _sha(FileAccess.get_file_as_bytes(_disk_path(key)))
    return true

func _visual_is_not_terrain(anchors: Dictionary) -> bool:
    for support: Vector3i in anchors:
        var cell: Vector3i = anchors[support][0]
        if game.world.get_block(cell.x, cell.y, cell.z) != Ids.AIR or game.world.is_solid(cell.x, cell.y, cell.z):
            return false
        if not game.world.is_solid(support.x, support.y, support.z):
            return false
    return true


func _absent_from_column(anchors: Dictionary, removed: Vector3i) -> bool:
    for support: Vector3i in anchors:
        if support.x == removed.x and support.z == removed.z:
            return false
    return true


func _is_settled_fixture_id(world_id: String) -> bool:
    return world_id.begins_with("qa_fornalha_primed_") and world_id == world_id.validate_filename()


func _prime_previous() -> void:
    id = saves.create_world("qa_fornalha_primed_%d" % OS.get_process_id(), FIXTURE_SEED, Ids.MODE_SURVIVAL, 0, 2)
    if not check(not id.is_empty(), "cria fixture no executável anterior"):
        await _finish()
        return
    folder = saves.world_path(id)
    if not check(_stage(false) and await _start(), "pré-Fornalhas abre os nove chunks crus sem edição"):
        await _finish()
        return
    if not check(game.root_grotto.theme != &"furnace", "o leitor de referência ainda não tem a ambientação"):
        await _finish()
        return
    var steady := 0
    for _frame in 900:
        if not game.world._resume_jobs.is_empty() or not game.world._water_pending.is_empty() or not game.world._falling_blocks.is_empty():
            steady = 0
        else:
            steady += 1
            if steady >= 60:
                break
        await physics_frame
    preserve_primed = check(steady >= 60 and game.save_game(),
        "a simulação normal assenta e grava o terreno sem preparar água ou superfície")
    await _finish()


func _check_previous_reader(point: Vector3i) -> void:
    if not check(_load_settled_fixture() and _same_metadata(saves.load_meta(id)),
            "pré-Fornalhas lê o mundo v3/CBT1 e os cinco selos no manifesto"):
        await _finish()
        return
    var before_keys: Array = saves.load_meta(id).keys()
    before_keys.sort()
    var key := _key(point)
    if not check(voxels.has(key) and point.y > 0 and point.y < Chunk.HEIGHT
            and voxels[key][_offset(point)] == Ids.AIR, "o leitor anterior interpreta o mesmo voxel removido"):
        await _finish()
        return
    if not check(await _start(), "cena anterior reabre o mesmo disco"):
        await _finish()
        return
    check(game.root_grotto.theme != &"furnace"
        and game.world.get_block(point.x, point.y, point.z) == Ids.AIR
        and _same_metadata(game.meta) and game.inventory.serialize() == original_inventory,
        "sem ambientação nova, a cena anterior mantém edição, vitórias e mochila")
    check(game.save_game(), "cena anterior regrava normalmente o mundo após Fornalhas")
    var saved: Dictionary = saves.load_meta(id)
    var saved_keys := saved.keys()
    saved_keys.sort()
    check(_untouched() and _same_metadata(saved) and saved_keys == before_keys,
        "regravação anterior preserva os nove arquivos byte por byte e o mesmo esquema JSON")
    await _finish()


func _finish() -> void:
    if is_instance_valid(game) and current_scene == game:
        flow.return_to_menu()
        await scene_changed
    if not id.is_empty():
        if failures == 0 and preserve_primed:
            print("PRIMED_FURNACE_FIXTURE ", id)
        elif (failures == 0 and retained_support != Vector3i.ZERO
                and "--keep-previous-reader-fixture" in OS.get_cmdline_user_args()):
            print("OLD_FURNACE_FIXTURE ", id, " ", retained_support.x, " ", retained_support.y,
                " ", retained_support.z)
        else:
            saves.delete_world(id)
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("fornalhas_save: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))


func _run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        printerr("Use perfis XDG descartáveis em /tmp.")
        quit(1)
        return
    saves = root.get_node("SaveManager")
    flow = root.get_node("Game")
    var args := OS.get_cmdline_user_args()
    if "--prime-previous-settled" in args:
        await _prime_previous()
        return
    var previous_reader := args.find("--check-previous-reader")
    if previous_reader >= 0:
        if previous_reader + 4 >= args.size() or not _is_settled_fixture_id(args[previous_reader + 1]):
            printerr("Passe o ID e as três coordenadas emitidas pela fixture integrada.")
            quit(1)
            return
        id = args[previous_reader + 1]
        folder = saves.world_path(id)
        await _check_previous_reader(Vector3i(int(args[previous_reader + 2]), int(args[previous_reader + 3]),
            int(args[previous_reader + 4])))
        return
    var load_settled := args.find("--use-previous-settled")
    if load_settled >= 0:
        if load_settled + 1 >= args.size() or not _is_settled_fixture_id(args[load_settled + 1]):
            printerr("Passe só o ID da fixture descartável gerada pelo leitor anterior.")
            quit(1)
            return
        id = args[load_settled + 1]
    else:
        id = saves.create_world("qa_fornalha_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()],
            FIXTURE_SEED, Ids.MODE_SURVIVAL, 0, 2)
    if not check(not id.is_empty(), "usa mundo descartável v3/CBT1 sem flag de Fornalhas"):
        await _finish()
        return
    folder = saves.world_path(id)
    var staged := _load_settled_fixture() if load_settled >= 0 else _stage()
    if not check(staged, ("lê o snapshot assentado e regravado no leitor anterior" if load_settled >= 0
            else "chunks crus têm o mesmo SHA da revisão pré-Fornalhas antes de isolar a simulação do fixture")):
        await _finish()
        return
    if not check(await _start(), "abre a cena real diretamente no salão subterrâneo seco"):
        await _finish()
        return
    var anchors := await _stable_snapshot(&"furnace")
    if not check(anchors.size() >= 2 and game.root_grotto.local_name() == "Fornalhas da Terra",
            "o salão monta pelo menos duas âncoras renderizáveis"):
        await _finish()
        return
    check(_visual_is_not_terrain(anchors) and _has_no_arena() and game.mobs.encounter_actor == null, "chaminés e crostas ocupam ar sem colisão ou arena de outro tema")
    check(_fixture_voxels_unchanged() and not _fixture_dirty(),
        "a montagem do tema não modifica voxels, não injeta lava e não suja chunks")
    check(_same_metadata(game.meta) and _all_seals(game.inventory), "entrada conserva o progresso dos cinco chefes e selos")
    check(game.save_game() and _untouched() and _same_metadata(saves.load_meta(id)),
        "salvar sem edição não grava decoração, flag, lava ou novo ID")

    var removed := Vector3i.ZERO
    for support: Vector3i in anchors:
        if (hashes.has(_key(support)) and _dry_inside(support)
                and game.world.get_block(support.x, support.y, support.z) == Ids.STONE
                and support.y + 10 <= game.world.generator.height_at(support.x, support.z)
                and Vector2(support.x - FURNACE_FEET.x, support.z - FURNACE_FEET.z).length() >= 2.0):
            removed = support
            break
    if not check(removed != Vector3i.ZERO, "escolhe apoio seco de pedra longe da superfície e dos pés do jogador"):
        await _finish()
        return
    var key := _key(removed)
    if not check(game.world.set_block(removed.x, removed.y, removed.z, Ids.AIR), "retira só a pedra do apoio, sem editar água ou superfície"):
        await _finish()
        return
    var live := await _stable_snapshot(&"furnace")
    check(not live.is_empty() and _absent_from_column(live, removed) and _keep_others(anchors, live, removed),
        "editar o apoio retira só a decoração dependente e não a faz migrar")
    var edited: PackedByteArray = (voxels[key] as PackedByteArray).duplicate()
    edited[_offset(removed)] = Ids.AIR
    check(game.save_game(), "grava a edição de apoio pelo fluxo normal")
    var read := Storage.read_checked(folder, key.x, key.y)
    check(read.error == OK and read.format == Storage.FORMAT_CBT1 and read.blocks == edited and _untouched(key),
        "o único byte diferente é a pedra removida; demais chunks permanecem idênticos")
    var edited_hash := _sha(FileAccess.get_file_as_bytes(_disk_path(key)))
    game._leave_to_menu()
    await scene_changed
    if not check(await _start(), "reabre o mesmo mundo v3 com o apoio editado"):
        await _finish()
        return
    var fresh := await _stable_snapshot(&"furnace")
    check(not fresh.is_empty() and _absent_from_column(fresh, removed) and _keep_others(anchors, fresh, removed)
        and game.world.get_block(removed.x, removed.y, removed.z) == Ids.AIR,
        "após reabrir, a intervenção persiste e as demais âncoras permanecem determinísticas")
    check(game.save_game() and _untouched(key) and _sha(FileAccess.get_file_as_bytes(_disk_path(key))) == edited_hash
        and _same_metadata(saves.load_meta(id)) and game.inventory.serialize() == original_inventory,
        "regravar mantém todos os bytes esperados e os cinco selos/progressos; nenhum novo campo")
    retained_support = removed
    await _finish()
