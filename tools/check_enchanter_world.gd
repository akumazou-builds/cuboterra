extends SceneTree
## Confere geração local e a fonte do horizonte. Não simula missão nem desenha janela.
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Villages = preload("res://scripts/voxel/villages.gd")
const Houses = preload("res://scripts/voxel/enchanter_houses.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Surface = preload("res://scripts/voxel/distant_surface_job.gd")
const Results = preload("res://scripts/voxel/chunk_results.gd")
const Ids = preload("res://scripts/core/ids.gd")
const SEED := 1557406479

# Capturado nos fontes anteriores à flag dos encantadores. Cada SHA cobre
# todos os chunks que tocam a caixa +/-6 do lote 0, em ordem Z, depois X.
const CASES := [
    [Vector2i(-8, 1), "cleric", 0, "15154633fe6f02cf88feef934521876df8a6a633ad9eeb53c19914bc5cb9163b"],
    [Vector2i(4, 4), "cleric", 1, "9be9d1a26716dd34f100ec18c90c295e94224a8a7354f317a1f57265e75bd584"],
    [Vector2i(3, 2), "cleric", 2, "6f000acb0f39e4745c9e63bf5aed250d6843be1a4f5deeb185ee3a3a55d33226"],
    [Vector2i(1, 4), "mage", 0, "589835bf1390ceb4a418dc27064304885d810734b4224ff08ed892fa82d27d7c"],
    [Vector2i(3, 7), "mage", 1, "e2e5b12f8830d5893f157f3209964a789c10587589863482bf56f2d9d063e17d"],
    [Vector2i(-6, 8), "mage", 2, "74fc1eb787582e855073575d9b61bb3fe75e401bf10773fa451ad91c15dbcd42"],
    [Vector2i(10, 12), "witch", -1, "f972d9163876c717f8a10d2a36b50931b4e6771d21c64d970b24f95f011c9192"],
]

var checks := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> bool:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)
    checks += 1
    return ok


func _plot(town: Dictionary, wanted: int) -> Array:
    if not town.has("plots"):
        return []
    for plot: Array in town.plots.values():
        if plot[2] == wanted:
            return plot
    return []


func _chunk_map(generator, anchor: Vector3i) -> Dictionary:
    var table := {}
    for z in range((anchor.z - 6) >> 4, ((anchor.z + 6) >> 4) + 1):
        for x in range((anchor.x - 6) >> 4, ((anchor.x + 6) >> 4) + 1):
            var chunk := Chunk.new(x, z)
            generator.generate_chunk(chunk)
            table[Vector2i(x, z)] = chunk.blocks
    return table


func _digest(table: Dictionary) -> String:
    var ctx := HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    for blocks: PackedByteArray in table.values():
        ctx.update(blocks)
    return ctx.finish().hex_encode()


func _block(chunks: Dictionary, cell: Vector3i) -> int:
    if cell.y < 0 or cell.y >= Chunk.HEIGHT:
        return Ids.AIR
    var data: PackedByteArray = chunks.get(Vector2i(cell.x >> 4, cell.z >> 4), PackedByteArray())
    if data.is_empty():
        return -1
    return data[(cell.x & 15) + ((cell.z & 15) << 4) + (cell.y << 8)]


func _sky_patch(town: Dictionary, origin: Vector2i, anchor: Vector3i) -> Dictionary:
    var distant: Dictionary = Villages.new().skyline(town, origin)
    var patch := {}
    for cell: Vector3i in distant:
        var pos := cell + Vector3i(origin.x, 0, origin.y)
        if (absi(pos.x - anchor.x) <= 5 and absi(pos.z - anchor.z) <= 5
                and pos.y >= anchor.y - 1 and pos.y <= anchor.y + 14):
            patch[pos] = distant[cell]
    return patch


func _style_digest(kind: String, variant: int) -> String:
    var pieces := {}
    var beds: Array = []
    var add := func(x: int, y: int, z: int, id: int) -> void:
        pieces[Vector3i(x, y, z)] = id
    var bed := func(x: int, y: int, z: int, sign_x: int) -> void:
        beds.append([x, y, z, sign_x])
    Houses.build(kind, variant, add, bed)
    _check(pieces.size() > 180 and beds.size() == 3
        and pieces.get(Vector3i(0, 0, 4), -1) == Ids.AIR and pieces.get(Vector3i(0, -1, 4)) == Ids.POLISHED_STONE,
        "%s %d: planta tem três camas e acesso com piso livre" % [kind, variant])
    return (str(pieces) + str(beds)).sha256_text()


func _all_cases() -> void:
    var existing := Terrain.new(SEED, 1.0, false, 0, 0)
    var generated := Terrain.new(SEED, 1.0, false, 0, 0, 1)
    var old_style := Terrain.new(SEED, 1.0, true, 0, 0, 1)
    _check(not Villages.plan(generated, Vector2i.ZERO).has("enchanter_kind")
        and old_style.enchanter_layout == 0, "vila inicial não muda; biomas legados não ativam casas")
    var unique := {}
    var crossed := 0
    var compared := 0
    for entry: Array in CASES:
        var region: Vector2i = entry[0]
        var kind: String = entry[1]
        var variant: int = entry[2]
        var original: Dictionary = Villages.plan(existing, region)
        var next: Dictionary = Villages.plan(generated, region)
        if not _check(next.get("enchanter_kind") == kind and int(next.get("enchanter_lot", -1)) == 0
                and (kind == "witch" or int(next.get("enchanter_variant", -1)) == variant),
                "%s %d aparece em região fixa %s com o lote esperado" % [kind, variant, str(region)]):
            continue
        var same := next.duplicate()
        for key in ["enchanter_kind", "enchanter_lot", "enchanter_variant"]:
            same.erase(key)
        _check(same == original and original.roles[0] == "Casa", "lotes, população e layout base não se deslocam em " + str(region))
        var plot := _plot(next, 0)
        if not _check(plot.size() == 4, "lote 0 localizável sem pesquisa do terreno"):
            continue
        var anchor: Vector3i = plot[0]
        var older_chunks := _chunk_map(existing, anchor)
        _check(_digest(older_chunks) == entry[3], "chunks sem flag seguem byte a byte o baseline em " + str(region))
        var marked_chunks := _chunk_map(generated, anchor)
        if kind == "witch":
            _check(int(next.biome) == Ids.BIOME_SWAMP and _digest(marked_chunks) == _digest(older_chunks),
                "bruxa aparece só em pântano nesta sondagem e conserva casa comum")
            continue
        var origin := region * Villages.REGION
        var skyline := _sky_patch(next, origin, anchor)
        var before := _sky_patch(original, origin, anchor)
        var wrong := 0
        var keys := {}
        for pos: Vector3i in skyline:
            if _block(marked_chunks, pos) != skyline[pos]:
                wrong += 1
            keys[Vector2i(pos.x >> 4, pos.z >> 4)] = true
        compared += skyline.size()
        crossed += int(keys.size() > 1)
        _check(skyline.size() > 160 and wrong == 0,
            "%s %d: %d blocos de skyline conferem com chunks locais, %d divergentes" %
                [kind, variant, skyline.size(), wrong])
        _check(skyline != before and _digest(marked_chunks) != _digest(older_chunks),
            "%s %d: só com flag o lote ganha a casa de especialista" % [kind, variant])
        unique[_style_digest(kind, variant)] = true
    _check(unique.size() == 6 and compared > 1200 and crossed > 0,
        "seis plantas distintas verificadas; %d blocos comparados, %d casas entre chunks" % [compared, crossed])


func _distant_mesh() -> void:
    # Um recorte de passo 4 é suficiente para exercitar o repasse da flag
    # ao construtor real de vértices, sem inferir cores/fidelidade em tela.
    var region: Vector2i = CASES[0][0]
    var old := Results.new()
    var marked := Results.new()
    var key := Vector3i(region.x, 4, region.y)
    Surface.new().build(key, SEED, old, 1.0, false, false, 0)
    Surface.new().build(key, SEED, marked, 1.0, false, false, 1)
    var a: Array = old.take_all()
    var b: Array = marked.take_all()
    _check(a.size() == 1 and b.size() == 1 and a[0]["v"].size() > 0 and b[0]["v"].size() > 0
        and a[0]["v"] != b[0]["v"], "job real de horizonte aplica flag na malha de passo 4")


func _metadata() -> void:
    var folder := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var userdata := ProjectSettings.globalize_path("user://").simplify_path()
    if not folder.begins_with("/tmp/") or not userdata.begins_with(folder + "/"):
        _check(false, "use XDG_DATA_HOME descartável em /tmp para testar saves")
        return
    var saves: Node = root.get_node("SaveManager")
    var id: String = saves.create_world("QA Casas Encantadores", SEED, Ids.MODE_SURVIVAL, 0, 3)
    var fresh: Dictionary = saves.load_meta(id)
    _check(not id.is_empty() and int(fresh.get("enchanter_layout", 0)) == 1,
        "save novo solo recebe a flag sem migrar formato")
    fresh.erase("enchanter_layout")
    _check(saves.save_meta(id, fresh) and not saves.load_meta(id).has("enchanter_layout"),
        "regravar o save compatível não inventa flag retroativa")
    var trial: String = saves.create_cbt2_trial_world("QA trial legado casas", SEED, Ids.MODE_SURVIVAL, 0, 3)
    _check(not trial.is_empty() and not saves.load_meta(trial).has("enchanter_layout"),
        "trial CBT2 continua excluído da geração nova")


func _run() -> void:
    _all_cases()
    _distant_mesh()
    _metadata()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.35, true, false, true).timeout
    print("Casas de encantadores: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures > 0))
