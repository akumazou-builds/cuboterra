extends SceneTree
## Verificação geométrica sobre chunks reais, não um teste de câmera ou input.
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Plan = preload("res://scripts/voxel/root_grotto_plan.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")
const Ids = preload("res://scripts/core/ids.gd")
const SEED := 1557406479
const REGION := Vector2i(-2, 3)
const MINE_REGION := Vector2i(-2, 2)
const CENTER := Vector3i(-212, 23, 442)
const CENTER_FEET := Vector3i(-212, 14, 442)

var generator = Terrain.new(SEED, 1.0, false, 2)
var chunks := {}
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, message: String) -> void:
    print("PASS " if ok else "FAIL ", message)
    failures += int(not ok)


func _run() -> void:
    var layout := Plan.plan(generator, REGION)
    _check(not layout.is_empty(), "seed principal contém Grutas em salão natural")
    if layout.is_empty():
        quit(1)
        return
    _check(layout.center == CENTER and layout.radius == 10, "coordenadas e alcance da Gruta")
    _check(layout == Plan.plan(generator, REGION), "mesma planta consultada novamente")
    _check(Plan.plan(Terrain.new(SEED, 2.0, false, 2), REGION).get("center") == CENTER, "salão permanece na escala expandida")
    _check(Plan.plan(Terrain.new(SEED, 1.0, false, 0), REGION).is_empty(), "não aparece sem rede subterrânea")
    _check(Plan.plan(generator, MINE_REGION).is_empty(), "não ocupa região da Mina do Sino Partido")
    _check(Plan.plan(generator, Vector2i(-3, 2)).is_empty(), "rejeita terreno raso mesmo sob bioma vegetado")
    var candidates: Array[Vector3i] = layout.candidates
    var seen := {}
    var columns := {}
    var sheltered := true
    for cell in candidates:
        var delta := cell - CENTER
        if delta.x == 0 or delta.z == 0 or delta.y != 2 or delta.length_squared() > 64 or seen.has(cell):
            sheltered = false
        seen[cell] = true
        columns[Vector2i(cell.x >> 4, cell.z >> 4)] = true
        # O jogo valida a âncora/apoio após streaming; o plano só propõe o ar.
        if _block(cell) != Ids.AIR:
            sheltered = false
    _check(candidates.size() == 8 and sheltered and columns.size() <= 4, "candidatos no ar em no máximo quatro chunks")
    _check(_stand(CENTER_FEET), "centro com piso firme e folga real")
    var entrance: Vector3i = Mine.encounter_layout(SEED, MINE_REGION).entry
    var steps := _walk_steps(entrance)
    _check(steps > 0, "rota seca da entrada da Mina à Gruta (%d passos geométricos)" % steps)
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    quit(int(failures > 0))


func _block(cell: Vector3i) -> int:
    var key := Vector2i(cell.x >> 4, cell.z >> 4)
    if not chunks.has(key):
        var chunk := Chunk.new(key.x, key.y)
        generator.generate_chunk(chunk)
        chunks[key] = chunk.blocks
    return chunks[key][(cell.x & 15) + ((cell.z & 15) << 4) + (cell.y << 8)]


func _stand(cell: Vector3i) -> bool:
    return (_block(cell) == Ids.AIR and _block(cell + Vector3i.UP) == Ids.AIR
        and BlockDB.is_solid_block(_block(cell + Vector3i.DOWN)))


func _walk_steps(start: Vector3i) -> int:
    var queue: Array[Vector3i] = [start]
    var steps := {start: 0}
    var head := 0
    # Apenas busca de teste, limitada à vizinhança entre os dois pontos;
    # nenhum A*, varredura de terreno ou atividade recorrente no jogo.
    var lower := Vector3i(mini(start.x, CENTER.x) - 35, 4, mini(start.z, CENTER.z) - 35)
    var upper := Vector3i(maxi(start.x, CENTER.x) + 35, 32, maxi(start.z, CENTER.z) + 35)
    while head < queue.size():
        var cell := queue[head]
        head += 1
        if absi(cell.x - CENTER.x) <= 4 and absi(cell.z - CENTER.z) <= 4:
            return steps[cell]
        for direction: Vector3i in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
            for dy: int in [0, 1, -1]:
                var next := cell + direction + Vector3i.UP * dy
                if (steps.has(next) or next.clamp(lower, upper) != next or not _stand(next)):
                    continue
                if (dy > 0 and _block(cell + Vector3i.UP * 2) != Ids.AIR
                        or dy < 0 and _block(next + Vector3i.UP * 2) != Ids.AIR):
                    continue
                steps[next] = int(steps[cell]) + 1
                queue.append(next)
    return -1
