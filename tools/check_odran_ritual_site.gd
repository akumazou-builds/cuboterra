extends "res://tools/check_silent_lake_water.gd"
## Chão, aproximação e observação por evento em voxels reais sem abrir saves.
const Site = preload("res://scripts/voxel/odran_ritual_site.gd")
const Garden = preload("res://scripts/voxel/petrified_garden_plan.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")

const ROOM := Vector2i(0, 1)
const ALTAR := Vector3i(42, 15, 202)
const WEST_ENTRY := Vector3i(41, 15, 202)
const WEST_EXIT := Vector3i(40, 15, 202)
const BACKUP := Vector3i(42, 15, 200)
const BACKUP_ENTRY := Vector3i(41, 15, 200)

var world: Node
var reads: Array[Vector3i] = []
var active_columns := 0
var mock := {}


func _read(x: int, y: int, z: int) -> int:
    reads.append(Vector3i(x, y, z))
    return world.get_block(x, y, z)


func _active(x: int, z: int) -> bool:
    active_columns += 1
    return world.is_simulation_active(x, z)


func query(plan: Dictionary) -> Dictionary:
    reads.clear()
    active_columns = 0
    return Site.resolve(plan, _read, _active)


func _put(at: Vector3i, id: int) -> bool:
    return world.set_block(at.x, at.y, at.z, id)


func _hash() -> PackedByteArray:
    var context := HashingContext.new()
    context.start(HashingContext.HASH_SHA256)
    for ch: RefCounted in world.chunks.values():
        context.update(ch.blocks)
        context.update(ch.top_hard)
        context.update(ch.top_soft)
        context.update(ch.top_occupied)
    return context.finish()


func _reaches_on_foot(cells: Array[Vector3i]) -> bool:
    var body := Body.new()
    var offset := Vector3(0.5, 0.002, 0.5)
    body.pos = Vector3(cells[0]) + offset
    var y := body.pos.y
    for cell in cells:
        var target := Vector3(cell) + offset
        var arrived := false
        for _i in 60:
            var shift := target - body.pos
            shift.y = 0.0
            body.move(world, shift.limit_length(0.058) + Vector3.DOWN * 0.12)
            if absf(body.pos.y - y) > 0.04 or body.overlaps(world, body.pos):
                return false
            if shift.length() < 0.025 and body.on_floor:
                arrived = true
                break
        if not arrived:
            return false
    return true


func mock_read(x: int, y: int, z: int) -> int:
    reads.append(Vector3i(x, y, z))
    return mock.get(Vector3i(x, y, z), Ids.STONE)


func fill(cell: Vector3i, footing: int = Ids.STONE) -> void:
    mock[cell + Vector3i.DOWN] = footing
    mock[cell] = Ids.AIR
    mock[cell + Vector3i.UP] = Ids.AIR


func mock_cases() -> void:
    var seam := Vector3i(32, 12, -16)
    var entry := seam + Vector3i.LEFT
    var outside := entry + Vector3i.LEFT
    var plan := {"ritual_sites": [seam]}
    var always_active := func(_x: int, _z: int) -> bool: return true
    fill(seam)
    mock[seam + Vector3i.UP * 2] = Ids.AIR
    fill(entry)
    fill(outside)
    var good := Site.resolve(plan, mock_read, always_active)
    check(good.get("cell") == seam and good.get("approach") == entry,
        "aproximação atravessa divisa só quando ambos os chunks estão ativos")
    var watch: AABB = good.watch
    reads.clear()
    var only_east := func(x: int, _z: int) -> bool: return x >= seam.x
    check(Site.resolve(plan, mock_read, only_east) == {"watch": watch}
        and reads.all(func(cell: Vector3i) -> bool: return cell.x >= seam.x),
        "não consulta voxels através da divisa enquanto a chegada estiver inativa")
    mock[outside] = Ids.STONE
    check(Site.resolve(plan, mock_read, always_active) == {"watch": watch},
        "espaço para altar e um só vizinho não cria um caminho de ingresso")
    fill(outside)
    var rejects := true
    for unsafe in [Ids.WATER, Ids.FLOW_FALLING, Ids.STONE, Ids.TORCH, -1]:
        mock[seam + Vector3i.UP * 2] = unsafe
        rejects = rejects and Site.resolve(plan, mock_read, always_active) == {"watch": watch}
    check(rejects, "a terceira célula precisa estar livre e seca no altar")
    mock[seam + Vector3i.UP * 2] = Ids.AIR
    rejects = true
    for unsafe in [Ids.GRAVEL, Ids.SAND, Ids.PLANKS, Ids.WATER, Ids.AIR, -1]:
        mock[seam + Vector3i.DOWN] = unsafe
        rejects = rejects and Site.resolve(plan, mock_read, always_active) == {"watch": watch}
    check(rejects, "solo solto, chão alterado, água e cova não viram apoio")
    fill(seam)
    check(Site.resolve(plan, mock_read, always_active) == good
        and watch.has_point(Vector3(outside + Vector3i.DOWN) + Vector3.ONE * 0.5)
        and watch.has_point(Vector3(seam + Vector3i.UP * 2) + Vector3.ONE * 0.5),
        "piso restaurado recupera exatamente o mesmo ponto e watch cobre toda a dependência")
    reads.clear()
    check(Site.resolve({"ritual_sites": [null, Vector3i(32, Chunk.HEIGHT - 2, 0), "inválido"]},
        mock_read, always_active).is_empty() and reads.is_empty(), "entradas inválidas não sondam terreno")


func verify_world(plan: Dictionary) -> void:
    var undisturbed := _hash()
    var original := query(plan)
    if not check(original.get("cell") == ALTAR and original.get("approach") == WEST_ENTRY,
            "piso natural assentado seleciona a primeira opção oeste no Jardim de referência"):
        print("Odran site observado: ", original, " consultas=", reads)
        return
    var watch: AABB = original.watch
    check(reads.size() == 10 and active_columns == 3 and reads.all(
        func(pos: Vector3i) -> bool: return watch.has_point(Vector3(pos) + Vector3.ONE * 0.5)),
        "sucesso usa dez leituras em três colunas, todas dentro do watch")
    check(_hash() == undisturbed, "a resolução não altera blocos nem índices de altura")
    check(_reaches_on_foot([WEST_EXIT, WEST_ENTRY, WEST_EXIT]),
        "VoxelBody real entra e sai da aproximação sem salto, voo ou sobreposição")

    var support := ALTAR + Vector3i.DOWN
    var observed := []
    var changed := func(pos: Vector3i, old: int, id: int) -> void:
        if watch.has_point(Vector3(pos) + Vector3.ONE * 0.5):
            observed.append([pos, old, id, query(plan)])
    world.block_changed.connect(changed)
    check(_put(support, Ids.AIR) and observed.size() == 1 and observed.front()[0] == support,
        "minerar exatamente o apoio emite evento contido no watch")
    var alternate := query(plan)
    check(alternate.get("cell") == BACKUP and alternate.get("approach") == BACKUP_ENTRY
        and alternate.get("watch") == watch and observed.front()[3] == alternate,
        "o ritual usa o segundo apoio no mesmo nível sem teleportar para a cova")
    check(_reaches_on_foot([BACKUP_ENTRY + Vector3i.LEFT, BACKUP_ENTRY, BACKUP_ENTRY + Vector3i.LEFT]),
        "a segunda aproximação mantém passagem reversível em piso natural")
    check(_put(support, Ids.STONE) and query(plan) == original,
        "a restauração do apoio recupera a primeira posição pelo mesmo evento")

    world.block_changed.disconnect(changed)
    check(_put(ALTAR + Vector3i.UP * 2, Ids.GRAVEL) and drain(world).x >= 0
        and world.get_block(ALTAR.x, ALTAR.y, ALTAR.z) == Ids.GRAVEL
        and query(plan).get("cell") == BACKUP,
        "cascalho cai sob física real e a sonda não sobrepõe o altar ao novo obstáculo")
    check(_put(ALTAR, Ids.AIR) and drain(world).x >= 0 and query(plan) == original
        and _hash() == undisturbed, "restaurar a coluna após a queda deixa os chunks byte por byte intactos")
    var chunk: RefCounted = world.chunks[key_of(ALTAR.x, ALTAR.z)]
    chunk.simulating = false
    check(query(plan) == {"watch": watch} and reads.is_empty(),
        "desativação do chunk entrega só watch sem leitura de blocos")
    chunk.simulating = true
    check(query(plan) == original, "recarga do chunk devolve o altar sem cópia nem alteração")


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use perfis XDG descartáveis em /tmp.")
        quit(1)
        return
    mock_cases()
    var generator := Terrain.new(SEED, 1.0, false, 2, 1)
    var garden := Garden.plan(generator, ROOM)
    var candidates: Array = garden.get("ritual_sites", [])
    if check(garden.get("center") == Vector3i(49, 21, 201) and candidates.size() >= 3
            and candidates.size() <= Site.MAX_SITES and candidates[0] == ALTAR and candidates[1] == BACKUP,
            "seed 1557406479, região (0,1), preserva duas primeiras opções previstas no Jardim Petrificado"):
        center = garden.center
        var middle := key_of(center.x, center.z)
        for z in range(middle.y - 1, middle.y + 2):
            for x in range(middle.x - 1, middle.x + 2):
                var key := Vector2i(x, z)
                var ch := Chunk.new(x, z)
                generator.generate_chunk(ch)
                enabled_chunks[key] = ch
                all_keys.append(key)
        world = world_for_stream()
        for key in all_keys:
            install(world, key, false)
        var settled := drain(world)
        check(settled.x >= 0 and settled.z > 0, "chunks reais ativam e filas de água e gravidade assentam")
        verify_world(garden)
        world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("odran_ritual_site: %d/%d checks" % [checks - failures, checks])
    quit(int(failures > 0))
