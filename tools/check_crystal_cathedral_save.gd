extends "res://tools/check_rust_gallery_save.gd"
## Fixture de persistência e exclusão da Catedral; não executa o percurso
## das Ferruginosas. Reusa só os utilitários de mundo e de snapshot.
const Crystal = preload("res://scripts/voxel/crystal_cathedral_plan.gd")
const ProgressMine = preload("res://scripts/core/brocaco_progress.gd")
const ProgressBrota = preload("res://scripts/core/dona_brota_progress.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Saves = preload("res://scripts/core/save_manager.gd")
const CRYSTAL_REGION := Vector2i(-4, 3)
const CRYSTAL_FEET := Vector3(-429.5, 9.001, 425.5)
# SHA-256 do gerador layout 2 anterior à Catedral, bffd25b/Godot 4.7.2.
const CRYSTAL_BASELINE := {
    Vector2i(-28, 25): "ff933c4c83460ef955cb9316e65d0a0f9eee9873fc48381a7cf3b06568d7eea0",
    Vector2i(-28, 26): "5a32185b4e2b55759c8a1427fc4b9d210847deedc03951ebd5be4e563f9f3b64",
    Vector2i(-28, 27): "0a40181d9cf5187d064939fea2fbe18d5e93672592062f000e97c262f8d9f8e0",
    Vector2i(-27, 25): "d32b405c476dda0f5c71ef6e15730c0964537f2de484024b5adeef7ff31c8f06",
    Vector2i(-27, 26): "8267cbc2e6e50ba150963c7a2816fe4f7d17601e8476dfdca9d315d5052f20d0",
    Vector2i(-27, 27): "a5df441d12c9d713a513fdb16d43e3b4f3f76fc5d1dd1a26527dc571cc491c3c",
    Vector2i(-26, 25): "080878d3b3db424f8856b2263db493c586c5fe2716b1c72d4d0796ec115f8c15",
    Vector2i(-26, 26): "57a2c013fe9e3a92fe9133eced30a717d6d55bc8944bf6449b12a2b32ef20d3f",
    Vector2i(-26, 27): "4345280a5e6590343f1d7284d088b2d198e7b4a4a97edd84e9ba2d442c58f30f",
}

var original_victories := {}
var original_inventory: Array = []
var retained_support := Vector3i.ZERO


func _stage_cathedral() -> bool:
    var center := Network.center(CRYSTAL_REGION.x, CRYSTAL_REGION.y, SEED)
    var central := _key(center)
    var generator := Terrain.new(SEED, 1.0, false, 2)
    for dx in range(-1, 2):
        for dz in range(-1, 2):
            var k := central + Vector2i(dx, dz)
            var chunk := Chunk.new(k.x, k.y)
            generator.generate_chunk(chunk)
            if _sha(chunk.blocks) != CRYSTAL_BASELINE.get(k):
                return false
            # Só no fixture: impede mudanças alheias de água/gravidade.
            var dry := _dry_fixture(chunk.blocks, dx, dz)
            voxels[k] = dry
            if not Storage.write_chunk(folder, k.x, k.y, dry, Storage.FORMAT_CBT1):
                return false
            var file := FileAccess.get_file_as_bytes(_disk_path(k))
            if file.size() < 4 or file.decode_u32(0) != Storage.MAGIC:
                return false
            hashes[k] = _sha(file)
    var metadata: Dictionary = saves.load_meta(id)
    var inventory := Inventory.new()
    if not ProgressMine.record_victory(metadata, "-2,2")             or not ProgressMine.claim(metadata, "-2,2", inventory, Ids.BROCACO_SEAL)             or not ProgressBrota.record_victory(metadata, ROOT_REGION):
        return false
    metadata["brocaco_keys"] = {"-2,2": true}
    original_victories = _victories(metadata)
    original_inventory = inventory.serialize()
    metadata["player"] = {
        "pos": [CRYSTAL_FEET.x, CRYSTAL_FEET.y, CRYSTAL_FEET.z],
        "flying": true, "inventory": original_inventory.duplicate(true),
    }
    return saves.save_meta(id, metadata)


func _victories(metadata: Dictionary) -> Dictionary:
    return {
        "brocaco": metadata.get(ProgressMine.META_KEY, {}),
        "dona_brota": metadata.get(ProgressBrota.META_KEY, {}),
        "brocaco_keys": metadata.get("brocaco_keys", {}),
    }.duplicate(true)


func _original_state(metadata: Dictionary) -> bool:
    if _victories(metadata) != original_victories or int(metadata.get("version", 0)) != 3             or Saves.chunk_format(metadata) != Storage.FORMAT_CBT1:
        return false
    for key: String in metadata:
        if "crystal" in key.to_lower() or "cristal" in key.to_lower():
            return false
    return true


func _crystal_regions_are_exclusive() -> bool:
    for seed_value: int in [SEED, 121126, 1]:
        var generator := Terrain.new(seed_value, 1.0, false, 2)
        for rx in range(-6, 1):
            for rz in range(1, 6):
                var region := Vector2i(rx, rz)
                if Crystal.plan(generator, region).is_empty():
                    continue
                if (not Roots.plan(generator, region).is_empty() or not Rust.plan(generator, region).is_empty()
                        or Mine.has_mine(rx, rz, seed_value)):
                    return false
    var chosen := Terrain.new(SEED, 1.0, false, 2)
    return (not Crystal.plan(chosen, CRYSTAL_REGION).is_empty()
        and Crystal.plan(chosen, MINE_REGION).is_empty()
        and Crystal.plan(chosen, ROOT_REGION).is_empty()
        and Crystal.plan(chosen, RUST_REGION).is_empty())


func _crystals_have_no_voxels(anchors: Dictionary) -> bool:
    for support: Vector3i in anchors:
        var cell: Vector3i = anchors[support][0]
        if cell != support - Vector3i.UP:
            return false
        if game.world.get_block(cell.x, cell.y, cell.z) != Ids.AIR or game.world.is_solid(cell.x, cell.y, cell.z):
            return false
        if game.world.get_block(support.x, support.y, support.z) != Ids.STONE:
            return false
    return true


func _has_crystal_in_column(anchors: Dictionary, column: Vector3i) -> bool:
    for support: Vector3i in anchors:
        if support.x == column.x and support.z == column.z:
            return true
    return false


func _finish() -> void:
    if is_instance_valid(game) and current_scene == game:
        flow.return_to_menu()
        await scene_changed
    if not id.is_empty():
        if (failures == 0 and retained_support != Vector3i.ZERO
                and "--keep-previous-reader-fixture" in OS.get_cmdline_user_args()):
            print("OLD_CRYSTAL_FIXTURE ", id, " ", retained_support.x, " ", retained_support.y,
                " ", retained_support.z)
        else:
            saves.delete_world(id)
    print("crystal_cathedral_save: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))


func _run() -> void:
    if OS.get_environment("XDG_DATA_HOME").is_empty():
        printerr("Use XDG_DATA_HOME descartável.")
        quit(1)
        return
    saves = root.get_node("SaveManager")
    flow = root.get_node("Game")
    check(_crystal_regions_are_exclusive(), "105 casos de região/seed sem sobreposição da Catedral")
    id = saves.create_world("qa_cristal_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()],
        SEED, Ids.MODE_CREATIVE, 1, 2)
    if not check(not id.is_empty(), "cria mundo v3/CBT1 descartável"):
        await _finish()
        return
    folder = saves.world_path(id)
    if not check(_stage_cathedral(), "nove chunks gerados têm os mesmos SHA do leitor anterior"):
        await _finish()
        return
    if not check(await _start(), "a cena real abre no salão alto"):
        await _finish()
        return
    var anchors := await _stable_snapshot(&"crystal")
    if not check(anchors.size() >= 2, "tema cristal monta agulhas no próprio salão"):
        await _finish()
        return
    check(_crystals_have_no_voxels(anchors) and _has_no_arena(), "arte ocupa ar sem colisão ou arena de outro tema")
    check(_fixture_voxels_unchanged() and not _fixture_dirty(),
        "montagem do visual não muda voxels nem marca chunk sujo")
    check(_original_state(game.meta) and game.inventory.serialize() == original_inventory
        and not game.meta.has("chunk_format"), "Catedral não altera vitórias, chave, selo, versão ou inventário")
    check(game.save_game() and _untouched() and _original_state(saves.load_meta(id)),
        "salvar sem ação não grava cristal, minério ou ID nos chunks")
    var removed := Vector3i.ZERO
    for support: Vector3i in anchors:
        if (hashes.has(_key(support)) and _dry_inside(support)
                and game.world.get_block(support.x, support.y + 1, support.z) == Ids.STONE):
            removed = support
            break
    if not check(removed != Vector3i.ZERO, "escolhe apoio de teto seco com outra pedra logo acima"):
        await _finish()
        return
    var key := _key(removed)
    if not check(game.world.set_block(removed.x, removed.y, removed.z, Ids.AIR), "remove apoio pelo VoxelWorld"):
        await _finish()
        return
    var live := await _stable_snapshot(&"crystal")
    check(not live.is_empty() and not live.has(removed) and _keep_others(anchors, live, removed),
        "quebrar o teto retira a agulha dependente sem reposicionar as outras")
    var edited: PackedByteArray = (voxels[key] as PackedByteArray).duplicate()
    edited[_offset(removed)] = Ids.AIR
    check(game.save_game(), "grava a edição da pedra com o salvamento normal")
    var read := Storage.read_checked(folder, key.x, key.y)
    check(read.error == OK and read.format == Storage.FORMAT_CBT1 and read.blocks == edited and _untouched(key),
        "o único byte de voxel diferente é a pedra removida, sem novos IDs")
    var edited_hash := _sha(FileAccess.get_file_as_bytes(_disk_path(key)))
    game._leave_to_menu()
    await scene_changed
    if not check(await _start(), "reabre o mesmo mundo v3 no salão"):
        await _finish()
        return
    var fresh := await _stable_snapshot(&"crystal")
    check(not fresh.is_empty() and not fresh.has(removed) and _keep_others(anchors, fresh, removed)
        and game.world.get_block(removed.x, removed.y, removed.z) == Ids.AIR,
        "edição persiste sem recuperar a agulha no apoio removido")
    check(game.world.get_block(removed.x, removed.y + 1, removed.z) == Ids.STONE
        and not _has_crystal_in_column(live, removed) and not _has_crystal_in_column(fresh, removed),
        "agulha não sobe na mesma coluna após a remoção ou ao reabrir, mesmo com pedra acima")
    check(game.save_game() and _untouched(key) and _sha(FileAccess.get_file_as_bytes(_disk_path(key))) == edited_hash
        and _original_state(saves.load_meta(id)) and game.inventory.serialize() == original_inventory,
        "reabrir não regrava minério ou vitória e conserva o selo único")
    retained_support = removed
    await _finish()
