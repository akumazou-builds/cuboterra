extends "res://tools/check_ardelume_reward.gd"
## Verifica as seis concessões, a região única e snapshots reais sem simular encontros.
const Ritual = preload("res://scripts/core/odran_ritual_progress.gd")
const ALTAR := Vector2i(-7, 11)
const OTHER_ALTAR := Vector2i(9, -3)
const CLAIM_SEALS := [Ids.BROCACO_SEAL, Ids.BROTA_SEAL, Ids.VITRAL_SEAL, Ids.BARAO_SEAL, Ids.FERRUM_SEAL, Ids.ARDELUME_SEAL]
const WORLD_FLAGS := [BrotaReward.META_KEY, VitralReward.META_KEY, BaraoReward.META_KEY, FerrumReward.META_KEY, Reward.META_KEY]


func _seed_wins(meta: Dictionary, with_lakes: bool) -> bool:
    return (Brocaco.record_victory(meta, MINE) and Brota.record_victory(meta, ROOTS)
        and Vitral.record_victory(meta, CRYSTAL) and Ferrum.record_victory(meta, GALLERY)
        and Ardelume.record_victory(meta, FORNALHA) and (not with_lakes or Barao.record_victory(meta, A)))


func _take(meta: Dictionary, bag: Inventory, bit: int) -> bool:
    match bit:
        0: return Brocaco.claim(meta, MINE, bag, Ids.BROCACO_SEAL)
        1: return BrotaReward.claim(meta, ROOTS, bag)
        2: return VitralReward.claim(meta, CRYSTAL, bag)
        3: return BaraoReward.claim(meta, A, bag)
        4: return FerrumReward.claim(meta, GALLERY, bag)
        5: return Reward.claim(meta, FORNALHA, bag)
    return false


func _check_book() -> void:
    var meta := {}
    var bag := Inventory.new()
    for seal: int in CLAIM_SEALS:
        bag.add_item(seal, 1)
    meta["player"] = {"inventory": bag.serialize()}
    var without_claims := meta.duplicate(true)
    _check(Ritual.mask(meta) == 0 and not Ritual.is_ready(meta) and not Ritual.arm(meta, ALTAR)
        and Ritual.armed_region(meta).is_empty() and meta == without_claims,
        "seis itens sem concessões não ligam nenhum bit e não armam o altar")
    _check(_seed_wins(meta, true) and Ritual.mask(meta) == 0 and not Ritual.arm(meta, ALTAR),
        "seis vitórias sem coleta não concedem acesso; Brocaço 'pending' não conta")
    var forged := {Brocaco.META_KEY: {"-2,2": true, "-02,2": "claimed", "fora": "claimed", "-1,7": "pending"}}
    for field: String in WORLD_FLAGS:
        forged[field] = "true"
    _check(Ritual.mask(forged) == 0 and not Ritual.arm(forged, ALTAR),
        "chaves não regionais e texto 'true' não se passam por concessões")
    forged[Brocaco.META_KEY] = [Brocaco.CLAIMED]
    for field: String in WORLD_FLAGS:
        forged[field] = 1
    _check(Ritual.mask(forged) == 0, "lista de Brocaço e inteiros nos outros campos também são rejeitados")
    var multiple := {Brocaco.META_KEY: {"-2,2": "pending", "-3,7": "claimed", "0,0": "claimed"}}
    _check(Ritual.mask(multiple) == 1, "um ou mais claims canônicos de Brocaço valem só o bit zero")


func _check_order(order: Array) -> void:
    var meta := {}
    var bag := Inventory.new()
    if not _check(_seed_wins(meta, true), "prepara seis vitórias independentes"):
        return
    var expected := 0
    for bit: int in order:
        expected |= 1 << bit
        _check(_take(meta, bag, bit) and Ritual.mask(meta) == expected
            and Ritual.is_ready(meta) == (expected == 63), "concessão %d produz máscara exata %d" % [bit + 1, expected])
        if expected < 63:
            var before := meta.duplicate(true)
            _check(not Ritual.arm(meta, ALTAR) and Ritual.armed_region(meta).is_empty() and meta == before,
                "máscara incompleta %d não arma, nem deixa registro parcial" % expected)

    var vanished := true
    for seal: int in CLAIM_SEALS:
        vanished = bag.remove_item(seal, 1) and vanished
    meta["player"] = {"inventory": bag.serialize()}
    _check(vanished and Ritual.mask(meta) == 63 and Ritual.is_ready(meta),
        "guardar ou perder os seis selos não impede o ritual após as concessões")
    var all := meta.duplicate(true)
    for bit in range(6):
        var missing := all.duplicate(true)
        if bit == 0:
            missing[Brocaco.META_KEY][MINE] = Brocaco.PENDING
        else:
            missing.erase(WORLD_FLAGS[bit - 1])
        _check(Ritual.mask(missing) == (63 ^ (1 << bit)) and not Ritual.arm(missing, ALTAR),
            "mesmo com os outros cinco, a falta da concessão %d impede o altar" % [bit + 1])
    _check(Ritual.arm(meta, ALTAR) and Ritual.armed_region(meta) == "-7,11" and Ritual.is_armed(meta, ALTAR)
        and not Ritual.is_armed(meta, OTHER_ALTAR) and not Ritual.arm(meta, ALTAR) and not Ritual.arm(meta, OTHER_ALTAR),
        "armar grava uma única região canônica e repetir não relocaliza o ritual")
    var once := meta.duplicate(true)
    once.erase(Ritual.META_KEY)
    _check(once == all and Ritual.mask(meta) == 63, "ritual não edita inventário, nem consome as seis evidências")
    var weakened := meta.duplicate(true)
    weakened.erase(BaraoReward.META_KEY)
    _check(Ritual.armed_region(weakened) == "-7,11" and not Ritual.is_armed(weakened, ALTAR)
        and not Ritual.arm(weakened, OTHER_ALTAR), "registro sem evidência completa não entrega acesso nem muda de região")
    var all_invalid := true
    for field: Variant in [null, 1, true, "", "-07,11", "-7, 11", "-7,11 ", "-7,11,0", "2147483648,0", {"region": "-7,11"}]:
        var broken := all.duplicate(true)
        broken[Ritual.META_KEY] = field
        all_invalid = all_invalid and Ritual.armed_region(broken).is_empty() and not Ritual.is_armed(broken, ALTAR)
    _check(all_invalid, "campo regional inválido não é interpretado como ritual armado")
    var repaired := all.duplicate(true)
    repaired[Ritual.META_KEY] = "malformado"
    _check(Ritual.arm(repaired, Vector2i(-2147483648, 2147483647))
        and Ritual.armed_region(repaired) == "-2147483648,2147483647",
        "com evidências válidas, repara campo malformado pela primeira vez")


func _disk_ritual(saves, id: String, with_lakes: bool) -> void:
    var folder: String = saves.world_path(id)
    var path := folder.path_join("world.json")
    var meta: Dictionary = saves.load_meta(id)
    if not with_lakes:
        meta.erase("silent_lakes_layout")
    var bag := Inventory.new()
    var collected := _seed_wins(meta, with_lakes)
    for bit: int in [4, 0, 5, 1, 3, 2]:
        if bit != 3 or with_lakes:
            collected = _take(meta, bag, bit) and collected
    bag.clear()
    meta["player"] = {"inventory": bag.serialize()}
    if not _check(collected and saves.save_meta(id, meta) and saves.save_meta(id, meta),
            "grava v3/CBT1 descartável com as concessões e mochila vazia"):
        return
    var previous: Dictionary = saves.load_meta(id)
    var snapshot := previous.duplicate(true)
    if not with_lakes:
        _check(Ritual.mask(previous) == (63 ^ 8) and not Ritual.is_ready(previous) and not Ritual.arm(previous, ALTAR)
            and previous == snapshot and not previous.has("silent_lakes_layout") and not previous.has(BaraoReward.META_KEY)
            and not previous.has(Barao.META_KEY), "v3 pré-Lagos conserva cinco bits e não cria Maré/Barão ou opt-in")
        _check(saves.save_meta(id, previous) and DirAccess.remove_absolute(path) == OK
            and saves.load_meta(id) == snapshot and not Ritual.is_ready(saves.load_meta(id)),
            "recuperar backup pré-Lagos não inventa a sexta concessão")
        return

    _check(Ritual.is_ready(previous) and Ritual.armed_region(previous).is_empty()
        and int(previous.get("version", 0)) == 3 and Saves.chunk_format(previous) == Storage.FORMAT_CBT1,
        "reabre v3/CBT1 sem os itens mas pronto para armar")
    _check(Ritual.arm(previous, ALTAR) and Ritual.is_armed(previous, ALTAR), "arma na sessão antes de gravar o manifesto")
    if not _check(DirAccess.make_dir_absolute(path + ".tmp") == OK and not saves.save_meta(id, previous),
            "simula falha de escrita sem publicar a região no disco"):
        return
    _check(saves.load_meta(id) == snapshot and Ritual.is_ready(saves.load_meta(id))
        and Ritual.armed_region(saves.load_meta(id)).is_empty()
        and Ritual.is_armed(previous, ALTAR) and not Ritual.arm(previous, OTHER_ALTAR),
        "falha mantém snapshot anterior no disco e a mesma região na sessão")
    if not _check(DirAccess.remove_absolute(path + ".tmp") == OK and saves.save_meta(id, previous),
            "retentativa grava a região original com as seis evidências"):
        return
    var reopened: Dictionary = saves.load_meta(id)
    _check(Ritual.is_armed(reopened, ALTAR) and not Ritual.arm(reopened, OTHER_ALTAR)
        and saves.save_meta(id, reopened) and DirAccess.remove_absolute(path) == OK,
        "reabrir não relocaliza; simula recuperação de backup com ritual armado")
    var recovered: Dictionary = saves.load_meta(id)
    _check(Ritual.is_armed(recovered, ALTAR) and Ritual.mask(recovered) == 63
        and not Ritual.is_armed(recovered, OTHER_ALTAR) and saves.save_meta(id, recovered),
        "backup recupera a região e os seis bits sem conteúdo novo")
    recovered.erase(Ritual.META_KEY)
    _check(recovered == snapshot, "única mudança persistida é a chave regional do ritual")


func _run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        printerr("Use perfis XDG descartáveis em /tmp.")
        quit(1)
        return
    _check_book()
    _check_order([0, 1, 2, 3, 4, 5])
    _check_order([5, 2, 4, 0, 3, 1])
    var saves := root.get_node("SaveManager")
    for with_lakes: bool in [true, false]:
        var id: String = saves.create_world("qa_odran_ritual_%d_%d" % [OS.get_process_id(), int(with_lakes)],
            SEED, Ids.MODE_SURVIVAL, 0, 2)
        if _check(not id.is_empty(), "cria mundo isolado para testar snapshots"):
            _disk_ritual(saves, id, with_lakes)
            saves.delete_world(id)
    print("odran_ritual_progress: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))
