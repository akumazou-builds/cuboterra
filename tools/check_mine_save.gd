extends SceneTree
## Teste de IO determinístico com mundos descartáveis; não simula queda de energia.

const Saves = preload("res://scripts/core/save_manager.gd")
const Progress = preload("res://scripts/core/brocaco_progress.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Ids = preload("res://scripts/core/ids.gd")
const A := "-2,7"
const B := "4,3"
const SEAL := Ids.BROCACO_SEAL

var failures := 0
var pass_count := 0
var saves := Saves.new()

func _initialize() -> void:
    call_deferred("_run")

func check(label: String, ok: bool) -> void:
    print("PASS " if ok else "FAIL ", label)
    if ok:
        pass_count += 1
    else:
        failures += 1

func snapshot(meta: Dictionary, inventory) -> void:
    meta["player"] = {"inventory": inventory.serialize()}

func seals(meta: Dictionary) -> int:
    var inv = Inventory.new()
    var player: Dictionary = meta.get("player", {})
    inv.deserialize(player.get("inventory", []))
    return inv.count_of(SEAL)

func _run() -> void:
    var id: String = saves.create_world("qa_mine_" + str(Time.get_ticks_usec()), 42, 0, 1, 8)
    check("criação do mundo descartável", not id.is_empty())
    if id.is_empty():
        saves.free()
        quit(1)
        return
    var path: String = saves.world_path(id) + "/world.json"
    var meta: Dictionary = saves.load_meta(id)
    check("mundo novo: versão atual e minas habilitadas", int(meta.get("version", 0)) == Saves.DEFAULT_SAVE_VERSION and int(meta.get("brocaco_layout", 0)) == 1)

    # V1 não ativa minas novas e regrava sem migração.
    var legacy := {"version": 1, "seed": 42}
    check("grava fixture legado", saves.save_meta(id, legacy))
    var legacy_read: Dictionary = saves.load_meta(id)
    check("lê v1 sem layout das minas", int(legacy_read.get("version", 0)) == 1 and not legacy_read.has("brocaco_layout"))
    check("regrava v1 sem atualização implícita", saves.save_meta(id, legacy_read) and int(saves.load_meta(id).get("version", 0)) == 1)

    var inv = Inventory.new()
    check("mochila cheia com 36 pilhas", inv.add_item(Ids.DIRT, 36 * 64) == 0)
    check("duas vitórias independentes", Progress.record_victory(meta, A) and Progress.record_victory(meta, B))
    check("mochila cheia não entrega selos", not Progress.claim(meta, A, inv, SEAL) and not Progress.claim(meta, B, inv, SEAL))
    snapshot(meta, inv)
    check("grava duas vitórias pendentes", saves.save_meta(id, meta))
    meta = saves.load_meta(id)
    inv = Inventory.new()
    inv.deserialize(meta["player"]["inventory"])
    check("reabre duas vitórias pendentes sem selo", Progress.is_pending(meta, A) and Progress.is_pending(meta, B) and inv.count_of(SEAL) == 0)
    check("abre espaço e recebe só a mina A", inv.remove_item(Ids.DIRT, 64) and Progress.claim(meta, A, inv, SEAL) and Progress.is_pending(meta, B))
    snapshot(meta, inv)
    var before := FileAccess.get_file_as_bytes(path)

    # Bloqueia abertura do temporário, sem depender de disco cheio, ACLs ou SO.
    check("injeta falha de escrita no temporário", DirAccess.make_dir_absolute(path + ".tmp") == OK)
    check("falha de escrita não reporta sucesso", not saves.save_meta(id, meta))
    check("escrita falha mantém primário byte a byte", FileAccess.get_file_as_bytes(path) == before)
    check("remove bloqueio de escrita", DirAccess.remove_absolute(path + ".tmp") == OK)
    # Falha efetiva de rename com destino válido e origem inexistente.
    check("rename falho não reporta sucesso", not Storage.replace_file(path + ".origem-ausente", path))
    check("rename falho mantém último snapshot", FileAccess.get_file_as_bytes(path) == before)
    var unchanged: Dictionary = saves.load_meta(id)
    check("disco após falha ainda tem ambas pendentes", Progress.is_pending(unchanged, A) and Progress.is_pending(unchanged, B) and seals(unchanged) == 0)
    check("retry na mesma execução não concede duas vezes", not Progress.claim(meta, A, inv, SEAL) and inv.count_of(SEAL) == 1)
    check("regrava o mesmo snapshot pendente de IO", saves.save_meta(id, meta))
    var claimed: Dictionary = saves.load_meta(id)
    check("reabre A paga e B pendente", Progress.is_defeated(claimed, A) and not Progress.is_pending(claimed, A) and Progress.is_pending(claimed, B) and seals(claimed) == 1)
    inv = Inventory.new()
    inv.deserialize(claimed["player"]["inventory"])
    check("B continua pendente sem outro slot", not Progress.claim(claimed, B, inv, SEAL) and Progress.is_pending(claimed, B))
    check("libera outro slot para o segundo selo", inv.remove_item(Ids.DIRT, 64))
    check("reabertura permite só entregar B", not Progress.claim(claimed, A, inv, SEAL) and Progress.claim(claimed, B, inv, SEAL) and inv.count_of(SEAL) == 2)
    snapshot(claimed, inv)
    check("grava as duas recompensas juntas", saves.save_meta(id, claimed))
    var paid: Dictionary = saves.load_meta(id)
    check("reabre duas recompensas sem pendências", seals(paid) == 2 and not Progress.is_pending(paid, A) and not Progress.is_pending(paid, B))

    # Deixa as duas recompensas também no backup, corrompe o primário e testa
    # o caminho crítico: falhar ao salvar não pode estragar a única cópia boa.
    check("repete gravação para preparar backup válido", saves.save_meta(id, claimed))
    var f := FileAccess.open(path, FileAccess.WRITE)
    check("injeta primário truncado", f != null)
    if f != null:
        f.store_string("{")
        f.close()
        check("recupera recompensas pelo backup", seals(saves.load_meta(id)) == 2)
        check("reinjeta falha de escrita", DirAccess.make_dir_absolute(path + ".tmp") == OK)
        check("regravação não reporta sucesso", not saves.save_meta(id, claimed))
        check("falha preserva a única cópia válida", seals(saves.load_meta(id)) == 2)
        check("remove segundo bloqueio", DirAccess.remove_absolute(path + ".tmp") == OK)

    check("repara primário após liberar IO", saves.save_meta(id, claimed))
    var primary := FileAccess.get_file_as_bytes(path)
    var backup := FileAccess.get_file_as_bytes(path + ".bak")
    check("bloqueia temporário do backup", DirAccess.make_dir_absolute(path + ".bak.tmp") == OK)
    check("falha de backup bloqueia rotação", not saves.save_meta(id, claimed))
    check("falha de backup mantém ambos os snapshots", FileAccess.get_file_as_bytes(path) == primary and FileAccess.get_file_as_bytes(path + ".bak") == backup)
    check("libera temporário do backup", DirAccess.remove_absolute(path + ".bak.tmp") == OK)

    # Um arquivo de versão futura consciente não é corrupção: não aceitar
    # o backup antigo evita abrir e depois sobrescrever esse mundo.
    var future := JSON.stringify({"seed": 42, "version": Saves.SAVE_VERSION + 1}).to_utf8_buffer()
    check("injeta primário de versão futura", Storage.atomic_write_bytes(path, future))
    check("versão futura bloqueia fallback ao backup antigo", saves.load_meta(id).is_empty())
    check("versão futura bloqueia gravação de metadata antiga", not saves.save_meta(id, claimed))
    check("versão futura e backup imutáveis", FileAccess.get_file_as_bytes(path) == future and FileAccess.get_file_as_bytes(path + ".bak") == backup)

    saves.delete_world(id)
    saves.free()
    print("mine_save: %d OK, %d falhas" % [pass_count, failures])
    quit(0 if failures == 0 else 1)
