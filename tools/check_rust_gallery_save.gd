extends SceneTree
## Independência temática e persistência da camada Ferruginosa na cena real.
## Use um XDG_DATA_HOME descartável; não usa o perfil nem os saves do jogador.
const Ids = preload("res://scripts/core/ids.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Network = preload("res://scripts/voxel/cave_network.gd")
const Roots = preload("res://scripts/voxel/root_grotto_plan.gd")
const Rust = preload("res://scripts/voxel/rust_gallery_plan.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const SEED := 1557406479
const ROOT_REGION := Vector2i(-2, 3)
const RUST_REGION := Vector2i(-2, 4)
const MINE_REGION := Vector2i(-2, 2)
const ROOT_FEET := Vector3(-211.5, 15.001, 442.5)
const RUST_FEET := Vector3(-194.5, 10.001, 568.5)
const ROOT_SUPPORTS := [
    Vector3i(-208, 32, 437), Vector3i(-206, 32, 440), Vector3i(-207, 32, 446), Vector3i(-210, 32, 448),
    Vector3i(-216, 32, 447), Vector3i(-218, 32, 444), Vector3i(-217, 32, 438), Vector3i(-214, 32, 436),
]
const FAR_POS := Vector3(-664.5, 100.01, 856.5)
# SHA-256 dos 18 chunks gerados por 7940a02 em layout 2, Godot 4.7.2.
const BASELINE := {
    Vector2i(-15, 26): "ff26a6c93c4be3f29269e19dd319b47f7f62ad80a2d8d7f107a5e0a2ff17fdb1",
    Vector2i(-15, 27): "c47c6288200f4eded541d1e7a799c7cf87266fee44729a862301b60114f1bd7f",
    Vector2i(-15, 28): "15350bb5078387c131ecb433b89324c952ccb66f8fffd6a33793ffd271046c6d",
    Vector2i(-14, 26): "e2da5affd9d7661e8615fb9ce246bcc3e67c468ae94c2895f19ab9ac12cccaf4",
    Vector2i(-14, 27): "2849c9698cde90099aef0dfae024d28c662f0beec684e44703dc31a8d18e2837",
    Vector2i(-14, 28): "7cff4c9c25c21c9486f5138d2bd2a3afa2d3cf90ca4293d1df24b4cff144cdd4",
    Vector2i(-13, 26): "7910910716e3023a31017755ae6aec5248161528004bfeb3fd71b580a63cf84f",
    Vector2i(-13, 27): "c24a3f5fcc01540d47fd07f35200824c29a09e1dacbffe7e18b1fac8eefa2ffe",
    Vector2i(-13, 28): "8a0a3de4f2a7976afa80d652b48333a609a88df78d75fb49de451024b52993a1",
    Vector2i(-14, 34): "262f83624f98c538814d98701e5f0b56968c829aed0042bd3dfc2e0471a1aaeb",
    Vector2i(-14, 35): "6b529f660f67952f2889d5b5eb8573b23d0bc6fdcb6d879bf19de2a9a15216eb",
    Vector2i(-14, 36): "57842d0ff29b5d5980d06c73d44212eaa8d81f01c243ea4ad0a1d3afa6599b05",
    Vector2i(-13, 34): "ca8a0a569084fcc98580d562ba659ac33f80807c37fcfa0438e3a87515363c74",
    Vector2i(-13, 35): "d527d23f35579de0798b1bf4fecc52463aa1d01384fd0aa37b17876c247e4e53",
    Vector2i(-13, 36): "8e320ab3db8a6a0ade5ef93eb67822957693162aeb03f68011a3caa2890307a7",
    Vector2i(-12, 34): "1527a2ed9694be7baedb31d1fb19c18b4f28d056aa7380cc9c8423856b8e7438",
    Vector2i(-12, 35): "e795ddcef2a6f80b9e28dcca5f21f5dc8fc6ded88beed1841b66256b13138202",
    Vector2i(-12, 36): "269c0f8e2b6a5ef37b5df6e8f5b4b6dd821c7227cc1f60eb9a5e5158d9f39522",
}
const DIRS := [Vector3i.UP, Vector3i.DOWN, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]

var failures := 0
var passed := 0
var game
var saves
var flow
var id := ""
var folder := ""
var voxels := {}
var hashes := {}


func _initialize() -> void:
    _run.call_deferred()


func check(ok: bool, title: String) -> bool:
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)
    passed += int(ok)
    return ok


func _key(cell: Vector3i) -> Vector2i:
    return Vector2i(cell.x >> 4, cell.z >> 4)


func _offset(cell: Vector3i) -> int:
    return (cell.x & 15) + ((cell.z & 15) << 4) + (cell.y << 8)


func _disk_path(key: Vector2i) -> String:
    return Storage.chunk_path(folder, key.x, key.y)


func _sha(bytes: PackedByteArray) -> String:
    var hash := HashingContext.new()
    hash.start(HashingContext.HASH_SHA256)
    hash.update(bytes)
    return hash.finish().hex_encode()


func _stage_region(region: Vector2i) -> bool:
    var center := Network.center(region.x, region.y, SEED)
    var central := _key(center)
    var generator := Terrain.new(SEED, 1.0, false, 2)
    for dx in range(-1, 2):
        for dz in range(-1, 2):
            var k := central + Vector2i(dx, dz)
            var chunk := Chunk.new(k.x, k.y)
            generator.generate_chunk(chunk)
            if _sha(chunk.blocks) != BASELINE.get(k):
                return false
            # No perfil de teste, estabiliza água e areia antes da gravação;
            # a camada de raízes recebe o terreno real ao redor do salão.
            var dry := _dry_fixture(chunk.blocks, dx, dz)
            voxels[k] = dry
            if not Storage.write_chunk(folder, k.x, k.y, dry, Storage.FORMAT_CBT1):
                return false
            var file := FileAccess.get_file_as_bytes(_disk_path(k))
            if file.size() < 4 or file.decode_u32(0) != Storage.MAGIC:
                return false
            hashes[k] = _sha(file)
    return true


func _stage_spawn() -> bool:
    var metadata: Dictionary = saves.load_meta(id)
    metadata["player"] = {"pos": [ROOT_FEET.x, ROOT_FEET.y, ROOT_FEET.z], "flying": true}
    return saves.save_meta(id, metadata)

func _dry_fixture(blocks: PackedByteArray, dx: int, dz: int) -> PackedByteArray:
    var dry := blocks.duplicate()
    for i in range(256, dry.size()):
        var x := i & 15
        var z := (i >> 4) & 15
        var outer := (dx == -1 and x == 0) or (dx == 1 and x == 15) or (dz == -1 and z == 0) or (dz == 1 and z == 15)
        # Somente o perímetro do fixture isola fluxos externos. A água dentro é
        # estabilizada como pedra, e blocos que cairiam mantêm suporte sólido.
        if outer or Ids.is_water(dry[i]) or Chunk.falls(dry[i]):
            dry[i] = Ids.STONE
    return dry


func _fixture_dirty() -> bool:
    for k: Vector2i in voxels:
        var chunk = game.world.chunks.get(k)
        if chunk != null and chunk.modified:
            return true
    return false


func _fixture_voxels_unchanged() -> bool:
    for k: Vector2i in voxels:
        var chunk = game.world.chunks.get(k)
        if chunk != null and chunk.state == 1 and chunk.blocks != voxels[k]:
            return false
    return true


func _start() -> bool:
    if not flow.start_world(id):
        return false
    await scene_changed
    game = current_scene
    for _frame in 1800:
        if game.started:
            return true
        await physics_frame
    return false


func _evict(key: Vector2i) -> bool:
    for _frame in 1800:
        if not game.world.chunks.has(key):
            return true
        await physics_frame
    return false


func _untouched(except_key: Variant = null) -> bool:
    for k: Vector2i in hashes:
        if k != except_key and _sha(FileAccess.get_file_as_bytes(_disk_path(k))) != hashes[k]:
            return false
    return true


func _dry_inside(cell: Vector3i) -> bool:
    var local_x := cell.x & 15
    var local_z := cell.z & 15
    if local_x <= 0 or local_x >= 15 or local_z <= 0 or local_z >= 15:
        return false
    for direction: Vector3i in DIRS:
        var near := cell + direction
        var block: int = game.world.get_block(near.x, near.y, near.z)
        if block < 0 or Ids.is_water(block):
            return false
    return true


func _finish() -> void:
    if is_instance_valid(game) and current_scene == game:
        flow.return_to_menu()
        await scene_changed
    if not id.is_empty():
        saves.delete_world(id)
    print("rust_gallery_save: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))


## Só pontos que realmente produziram MeshInstance visível no controlador.
## Nesta amostra o suporte identifica a âncora sem colisões.
func _snapshot() -> Dictionary:
    var result := {}
    var roots: Node3D = game.root_grotto
    if roots == null:
        return result
    for k: Vector2i in roots.views:
        var view: MeshInstance3D = roots.views[k]
        if not is_instance_valid(view) or not view.visible or view.mesh == null or view.mesh.get_surface_count() == 0:
            continue
        var origin := Vector3i(k.x << 4, 0, k.y << 4)
        for site: Dictionary in roots.sites_by_chunk[k]:
            result[site.support_cell] = [origin + Vector3i(site.cell), int(site.variant), site.support]
    return result


func _stable_snapshot(theme: StringName) -> Dictionary:
    var previous := {}
    var stable := 0
    for _frame in 900:
        var current := _snapshot() if game.root_grotto.theme == theme else {}
        if not current.is_empty() and current == previous:
            stable += 1
            if stable >= 12:
                return current
        else:
            stable = 0
        previous = current
        await physics_frame
    return {}


func _keep_others(before: Dictionary, after: Dictionary, removed: Vector3i) -> bool:
    for support: Vector3i in before:
        if support != removed and before[support] != after.get(support):
            return false
    return true



func _regions_are_exclusive() -> bool:
    for seed_value: int in [SEED, 121126, 1]:
        var generator := Terrain.new(seed_value, 1.0, false, 2)
        for rx in range(-5, 1):
            for rz in range(1, 6):
                var region := Vector2i(rx, rz)
                var roots := Roots.plan(generator, region)
                var rust := Rust.plan(generator, region)
                if not rust.is_empty() and (not roots.is_empty() or Mine.has_mine(rx, rz, seed_value)):
                    return false
    var featured := Terrain.new(SEED, 1.0, false, 2)
    return (not Rust.plan(featured, RUST_REGION).is_empty()
        and Rust.plan(featured, ROOT_REGION).is_empty()
        and Rust.plan(featured, MINE_REGION).is_empty())


func _unchanged_root_sites(sites: Dictionary) -> bool:
    if sites.size() != ROOT_SUPPORTS.size():
        return false
    for support: Vector3i in ROOT_SUPPORTS:
        if not sites.has(support) or sites[support][0] != support + Vector3i.DOWN:
            return false
    return true


func _unchanged_arena() -> bool:
    var encounter: Node3D = game.dona_brota_encounter
    return is_instance_valid(encounter) and is_instance_valid(encounter.marker) and encounter.arena == {
        "boss": Vector3i(-214, 15, 442),
        "start": Vector3i(-209, 15, 438),
        "pedestal": Vector3i(-212, 15, 446),
        "bounds": AABB(Vector3(-216.0, 13.75, 438.0), Vector3(9.0, 4.75, 9.0)),
    }


func _has_no_arena() -> bool:
    var encounter: Node3D = game.dona_brota_encounter
    return is_instance_valid(encounter) and encounter.arena.is_empty() and not is_instance_valid(encounter.marker)         and not is_instance_valid(encounter.boss)


func _gallery_in_air(sites: Dictionary) -> bool:
    for support: Vector3i in sites:
        var cell: Vector3i = sites[support][0]
        var side := support - cell
        if side.y != 0 or absi(side.x) + absi(side.z) != 1:
            return false
        if game.world.get_block(cell.x, cell.y, cell.z) != Ids.AIR or game.world.is_solid(cell.x, cell.y, cell.z):
            return false
    return true


func _run() -> void:
    if OS.get_environment("XDG_DATA_HOME").is_empty():
        printerr("Use XDG_DATA_HOME descartável.")
        quit(1)
        return
    saves = root.get_node("SaveManager")
    flow = root.get_node("Game")
    check(_regions_are_exclusive(), "90 regiões do planejador sem sobreposição entre Raízes, Minas e Ferruginosas")
    var name := "QA Ferrugem %d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
    id = saves.create_world(name, SEED, Ids.MODE_CREATIVE, 1, 2)
    if not check(not id.is_empty(), "cria mundo CBT1 descartável"):
        await _finish()
        return
    folder = saves.world_path(id)
    if not check(_stage_region(ROOT_REGION) and _stage_region(RUST_REGION) and _stage_spawn(),
        "dois ambientes reproduzem os 18 SHA do gerador anterior"):
        await _finish()
        return
    if not check(await _start(), "abre cena real nas Raízes"):
        await _finish()
        return
    var roots := await _stable_snapshot(&"roots")
    check(_unchanged_root_sites(roots) and _unchanged_arena(), "Raízes e arena da Dona mantêm posições da base")
    game.player.teleport(RUST_FEET)
    var initial := await _stable_snapshot(&"rust")
    if not check(initial.size() >= 2, "Ferruginosas produz âncoras no salão de referência"):
        await _finish()
        return
    check(_gallery_in_air(initial) and _has_no_arena(), "Ferrugem é visual em ar seco e não leva arena da Dona")
    check(_fixture_voxels_unchanged() and not _fixture_dirty(), "montagem não escreve voxel nem torna chunk sujo")
    check(game.save_game() and _untouched(), "visitar os dois ambientes não altera nenhum dos 18 .chk")
    var target := Vector3i.ZERO
    for support: Vector3i in initial:
        if hashes.has(_key(support)) and _dry_inside(support):
            target = support
            break
    if not check(target != Vector3i.ZERO, "seleciona apoio seco de parede dentro da amostra"):
        await _finish()
        return
    var key := _key(target)
    game.player.teleport(FAR_POS)
    check(await _evict(key), "streaming real descarrega a parede")
    check(not game.root_grotto.views.has(key) and not game.root_grotto.sites_by_chunk.has(key)
        and _untouched() and not _fixture_dirty(), "descarregar decoração não altera arquivos")
    game.player.teleport(RUST_FEET)
    var returned := await _stable_snapshot(&"rust")
    check(returned == initial and _fixture_voxels_unchanged(), "voltar ao salão remonta as mesmas âncoras")
    if not check(game.world.set_block(target.x, target.y, target.z, Ids.AIR), "remove o apoio via VoxelWorld"):
        await _finish()
        return
    check(_fixture_dirty(), "só a edição do jogador torna o chunk sujo")
    var changed := await _stable_snapshot(&"rust")
    check(not changed.is_empty() and not changed.has(target) and _keep_others(initial, changed, target),
        "apoio removido derruba a âncora, preservando as outras")
    var data: PackedByteArray = (voxels[key] as PackedByteArray).duplicate()
    data[_offset(target)] = Ids.AIR
    check(game.save_game(), "grava edição pela cena real")
    var persisted := Storage.read_checked(folder, key.x, key.y)
    check(persisted.error == OK and persisted.format == Storage.FORMAT_CBT1 and persisted.blocks == data,
        "CBT1 guardou um único voxel editado, sem decoração")
    check(_untouched(key) and not _fixture_dirty(), "outros chunks conservam seus SHA")
    var edited_hash := _sha(FileAccess.get_file_as_bytes(_disk_path(key)))
    game._leave_to_menu()
    await scene_changed
    if not check(await _start(), "reabre o mesmo mundo Ferruginoso"):
        await _finish()
        return
    var reopened := await _stable_snapshot(&"rust")
    check(not reopened.is_empty() and not reopened.has(target) and _keep_others(initial, reopened, target)
        and _has_no_arena(), "reabertura mantém edição, outras âncoras e exclusão da Dona")
    var chunk = game.world.chunks.get(key)
    check(chunk != null and chunk.blocks == data and game.world.get_block(target.x, target.y, target.z) == Ids.AIR
        and game.save_game() and _untouched(key) and _sha(FileAccess.get_file_as_bytes(_disk_path(key))) == edited_hash,
        "reabertura preserva bytes sem nova edição")
    if not reopened.is_empty():
        # Último caso, depois dos hashes: água pode escoar normalmente.
        var flooded: Vector3i = reopened.values().front()[0]
        check(game.world.set_block(flooded.x, flooded.y, flooded.z, Ids.WATER), "alaga uma âncora previamente seca")
        var dry_after := true
        for site: Array in _snapshot().values():
            dry_after = dry_after and site[0] != flooded
        check(dry_after and game.world.get_block(flooded.x, flooded.y, flooded.z) == Ids.WATER,
            "a camada retira a decoração submersa no evento local")
    await _finish()
