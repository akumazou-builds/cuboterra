extends SceneTree
## Persistência da camada das Grutas das Raízes no mundo real.
## Use um XDG_DATA_HOME descartável; não usa o perfil nem os saves do jogador.
const Ids = preload("res://scripts/core/ids.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Network = preload("res://scripts/voxel/cave_network.gd")
const SEED := 1557406479
const REGION := Vector2i(-2, 3)
const FAR_POS := Vector3(-664.5, 100.01, 856.5)
# SHA-256 dos 9 chunks gerados por 1b46472 em layout 2, Godot 4.7.2.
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
}
const DIRS := [Vector3i.UP, Vector3i.DOWN, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]

var failures := 0
var passed := 0
var game
var saves
var flow
var id := ""
var folder := ""
var spawn := Vector3.ZERO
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


func _stage_fixture() -> bool:
    var center := Network.center(REGION.x, REGION.y, SEED)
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
    var raw: PackedByteArray = voxels[central]
    for y in range(center.y, 4, -1):
        var i := _offset(Vector3i(center.x, y, center.z))
        if raw[i] == Ids.AIR and raw[i + 256] == Ids.AIR and Blocks.is_solid_block(raw[i - 256]):
            spawn = Vector3(center.x + 0.5, y + 0.001, center.z + 0.5)
            break
    if spawn == Vector3.ZERO:
        return false
    var metadata: Dictionary = saves.load_meta(id)
    metadata["player"] = {"pos": [spawn.x, spawn.y, spawn.z], "flying": true}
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
    print("root_grotto_save: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))


## Só os pontos que realmente produziram um MeshInstance no controlador.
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
            result[site.support_cell] = [origin + Vector3i(site.cell), int(site.variant)]
    return result


func _stable_snapshot() -> Dictionary:
    var previous := {}
    var stable := 0
    for _frame in 900:
        var current := _snapshot()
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


func _run() -> void:
    if OS.get_environment("XDG_DATA_HOME").is_empty():
        printerr("Use XDG_DATA_HOME descartável.")
        quit(1)
        return
    saves = root.get_node("SaveManager")
    flow = root.get_node("Game")
    var name := "QA Raizes %d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
    id = saves.create_world(name, SEED, Ids.MODE_CREATIVE, 1, 2)
    if not check(not id.is_empty(), "cria mundo CBT1 descartável"):
        await _finish()
        return
    folder = saves.world_path(id)
    if not check(_stage_fixture(), "gerador reproduz os 9 hashes anteriores e grava a amostra CBT1"):
        await _finish()
        return
    if not check(await _start(), "abre mundo pela cena real dentro da gruta"):
        await _finish()
        return
    var initial := await _stable_snapshot()
    if not check(initial.size() >= 2, "camada criou raízes visíveis e âncoras testáveis"):
        await _finish()
        return
    var open_air := true
    for support: Vector3i in initial:
        var cell: Vector3i = initial[support][0]
        open_air = open_air and game.world.get_block(cell.x, cell.y, cell.z) == Ids.AIR
        open_air = open_air and not game.world.is_solid(cell.x, cell.y, cell.z)
    check(open_air, "raízes não viram bloco nem colisão")
    check(not _fixture_dirty() and _fixture_voxels_unchanged(), "criar camada não altera voxels em memória nem marca chunk sujo")
    check(game.save_game() and _untouched(), "salvar sem edição preserva SHA dos 9 arquivos")
    var target := Vector3i.ZERO
    for support: Vector3i in initial:
        if hashes.has(_key(support)) and _dry_inside(support):
            target = support
            break
    if not check(target != Vector3i.ZERO, "seleciona apoio seco na amostra"):
        await _finish()
        return
    var key := _key(target)
    game.player.teleport(FAR_POS)
    check(await _evict(key), "streaming real descarrega o chunk observado")
    check(not game.root_grotto.views.has(key) and not game.root_grotto.sites_by_chunk.has(key),
        "descarte retira a malha e os pontos da área")
    check(_untouched() and not _fixture_dirty(), "descarte sem ação não toca os arquivos")
    game.player.teleport(spawn)
    var returned := await _stable_snapshot()
    check(returned == initial and _untouched() and _fixture_voxels_unchanged(), "recarregar malha e âncoras sem mudar a mesma seed")
    if not check(game.world.set_block(target.x, target.y, target.z, Ids.AIR), "edita uma única célula de apoio pelo VoxelWorld"):
        await _finish()
        return
    check(_fixture_dirty(), "somente a edição de voxel marca o terreno sujo")
    var changed := await _stable_snapshot()
    check(not changed.is_empty() and not changed.has(target) and _keep_others(initial, changed, target),
        "apoio removido apaga só a raiz afetada")
    var data: PackedByteArray = (voxels[key] as PackedByteArray).duplicate()
    data[_offset(target)] = Ids.AIR
    check(game.save_game(), "grava edição na cena real")
    var persisted := Storage.read_checked(folder, key.x, key.y)
    check(persisted.error == OK and persisted.format == Storage.FORMAT_CBT1 and persisted.blocks == data,
        "chunk gravado continua CBT1 e só difere no voxel editado")
    check(_untouched(key) and not _fixture_dirty(), "outros chunks preservam seus SHA")
    var edited_hash := _sha(FileAccess.get_file_as_bytes(_disk_path(key)))
    game._leave_to_menu()
    await scene_changed
    if not check(await _start(), "reabre a mesma seed e os chunks salvos"):
        await _finish()
        return
    var reopened := await _stable_snapshot()
    check(not reopened.is_empty() and not reopened.has(target) and _keep_others(initial, reopened, target),
        "reabertura mantém as âncoras não editadas e não usa o apoio removido")
    var chunk = game.world.chunks.get(key)
    check(chunk != null and chunk.blocks == data and game.world.get_block(target.x, target.y, target.z) == Ids.AIR,
        "edição do jogador persiste byte a byte no chunk reaberto")
    check(game.save_game() and _untouched(key) and _sha(FileAccess.get_file_as_bytes(_disk_path(key))) == edited_hash,
        "reabrir não serializa decorações nem altera arquivos sem nova edição")
    await _finish()
