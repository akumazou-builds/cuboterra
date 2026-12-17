extends SceneTree
## Compara serialização de chunks na CPU. Sem I/O de chunks ou saves reais.
## Godot 4.7.2 headless: --headless -s tools/bench_cbt2.gd
const Codec = preload("res://scripts/voxel/chunk_codec.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Ids = preload("res://scripts/core/ids.gd")
const SEED := 1557406479
const NEUTRAL := Vector2i(-1, 2)
const MINE_REGION := Vector2i(-2, 2)
const PASSES := 5
const SIZE := 64
const CHANGED_PER_CHUNK := 8
var failures := 0


func _initialize() -> void:
    call_deferred("_run")


func _run() -> void:
    if Mine.has_mine(NEUTRAL.x, NEUTRAL.y, SEED) or not Mine.has_mine(MINE_REGION.x, MINE_REGION.y, SEED):
        push_error("Regiões de referência divergentes da fixture")
        quit(1)
        return
    var terrain := Terrain.new(SEED, 1.0, false, 2)
    var neutral := _terrain_samples(terrain, NEUTRAL)
    var mine := _terrain_samples(terrain, MINE_REGION)
    var edited: Array[PackedByteArray] = []
    var rng := RandomNumberGenerator.new()
    rng.seed = SEED
    for blocks in mine:
        var modified := blocks.duplicate()
        var mask := {}
        while mask.size() < CHANGED_PER_CHUNK:
            var i := rng.randi_range(16 << 8, (40 << 8) - 1)
            if mask.has(i):
                continue
            mask[i] = true
            modified[i] = Ids.COBBLE if blocks[i] != Ids.COBBLE else Ids.AIR
        edited.append(modified)
    print("CBT_BENCH seed=", SEED, " layout=2 repetitions=", PASSES,
        " neutral_region=", NEUTRAL, " mine_region=", MINE_REGION,
        " cell_changes_per_chunk=", CHANGED_PER_CHUNK)
    _compare("neutral", neutral)
    _compare("mine", mine)
    _compare("mine_sparse", edited)
    _capacity_case()
    print("CBT_END status=", "PASS" if failures == 0 else "FAIL", " failures=", failures)
    quit(int(failures != 0))


func _terrain_samples(terrain: RefCounted, region: Vector2i) -> Array[PackedByteArray]:
    var chunks: Array[PackedByteArray] = []
    for i in SIZE:
        var key := region * 8 + Vector2i(i & 7, i >> 3)
        var chunk := Chunk.new(key.x, key.y)
        terrain.generate_chunk(chunk)
        chunks.append(chunk.blocks)
    return chunks


## Espelha o envelope CBT1 de ChunkStorage sem FileAccess nem operação de rename.
func _encode_v1(blocks: PackedByteArray) -> PackedByteArray:
    var payload := blocks.compress(FileAccess.COMPRESSION_DEFLATE)
    if payload.is_empty() or payload.size() > Storage.MAX_COMPRESSED:
        return PackedByteArray()
    var data := PackedByteArray()
    data.resize(Storage.HEADER)
    data.encode_u32(0, Storage.MAGIC)
    data.encode_u32(4, Storage.VOLUME)
    data.encode_u32(8, payload.size())
    data.append_array(payload)
    return data


func _decode_v1(data: PackedByteArray) -> PackedByteArray:
    if data.size() <= Storage.HEADER or data.size() > Storage.HEADER + Storage.MAX_COMPRESSED:
        return PackedByteArray()
    if (data.decode_u32(0) != Storage.MAGIC or data.decode_u32(4) != Storage.VOLUME
            or data.decode_u32(8) != data.size() - Storage.HEADER):
        return PackedByteArray()
    var blocks := data.slice(Storage.HEADER).decompress(Storage.VOLUME, FileAccess.COMPRESSION_DEFLATE)
    return blocks if blocks.size() == Storage.VOLUME else PackedByteArray()


func _widen(blocks: PackedByteArray) -> PackedInt32Array:
    var wide := PackedInt32Array()
    wide.resize(blocks.size())
    for i in blocks.size():
        wide[i] = blocks[i]
    return wide


## Adaptador anterior para o runtime de bytes; nenhuma perda de ID é permitida.
func _narrow(blocks: PackedInt32Array) -> PackedByteArray:
    if blocks.size() != Codec.VOLUME:
        return PackedByteArray()
    var narrow := PackedByteArray()
    narrow.resize(Codec.VOLUME)
    for i in Codec.VOLUME:
        var id := blocks[i]
        if id < 0 or id > 255:
            return PackedByteArray()
        narrow[i] = id
    return narrow


func _compare(label: String, sample: Array[PackedByteArray]) -> void:
    var wide: Array[PackedInt32Array] = []
    var widen_us: Array[int] = []
    var narrow_us: Array[int] = []
    var bridge_enc_us: Array[int] = []
    var bridge_dec_us: Array[int] = []
    var pack_us: Array[Array] = [[], [], []]
    var read_us: Array[Array] = [[], [], []]
    var sizes: Array[Array] = [[], [], []]
    var v2_files: Array[PackedByteArray] = []
    var byte_files: Array[PackedByteArray] = []
    v2_files.resize(sample.size())
    byte_files.resize(sample.size())
    var encode_bytes := Callable(Codec, "encode_bytes")
    var decode_bytes := Callable(Codec, "decode_bytes")
    var formats := 3 if encode_bytes.is_valid() and decode_bytes.is_valid() else 2
    var palettes: Array[int] = []
    var deltas: Array[int] = []
    var wins := 0
    var losses := 0
    var draws := 0
    var valid := true
    for blocks in sample:
        wide.append(_widen(blocks))
    for pass_number in range(PASSES + 1):
        for i in sample.size():
            for order in formats:
                var format := (pass_number + order + i) % formats
                var start := Time.get_ticks_usec()
                var pack_start := start
                var data: PackedByteArray
                if format == 0:
                    data = _encode_v1(sample[i])
                elif format == 1:
                    var ids := _widen(sample[i])
                    pack_start = Time.get_ticks_usec()
                    data = Codec.encode(ids)
                else:
                    data = encode_bytes.call(sample[i])
                var after_pack := Time.get_ticks_usec()
                var decoded: Variant
                if format == 0:
                    decoded = _decode_v1(data)
                elif format == 1:
                    decoded = Codec.decode(data)
                else:
                    decoded = decode_bytes.call(data)
                var after_read := Time.get_ticks_usec()
                if format == 1:
                    var narrowed := _narrow(decoded)
                    var after_narrow := Time.get_ticks_usec()
                    if pass_number > 0:
                        widen_us.append(pack_start - start)
                        narrow_us.append(after_narrow - after_read)
                        bridge_enc_us.append(after_pack - start)
                        bridge_dec_us.append(after_narrow - after_pack)
                    valid = valid and narrowed == sample[i]
                if pass_number > 0:
                    pack_us[format].append(after_pack - pack_start)
                    read_us[format].append(after_read - after_pack)
                if format == 2:
                    valid = valid and not data.is_empty() and decoded.error == OK and decoded.blocks == sample[i]
                else:
                    valid = valid and not data.is_empty() and decoded == (sample[i] if format == 0 else wide[i])
                if pass_number == 0:
                    sizes[format].append(data.size())
                    if format == 1:
                        palettes.append(data.decode_u32(4) if data.size() >= Codec.HEADER else -1)
                        v2_files[i] = data
                    elif format == 2:
                        byte_files[i] = data
    var byte_same := formats == 2 or v2_files == byte_files
    valid = valid and byte_same
    var totals: Array[int] = [0, 0]
    for i in sample.size():
        var delta: int = sizes[1][i] - sizes[0][i]
        deltas.append(delta)
        totals[0] += sizes[0][i]
        totals[1] += sizes[1][i]
        wins += int(delta < 0)
        losses += int(delta > 0)
        draws += int(delta == 0)
    var v1_op := [pack_us[0].size(), read_us[0].size()]
    var v2_op := [pack_us[1].size(), read_us[1].size()]
    print("CBT_CASE label=", label, " chunks=", sample.size(), " roundtrip=", valid,
        " v2_smaller=", wins, " v2_equal=", draws, " v2_larger=", losses,
        " bytes_delta_p50_p95=", _percentiles(deltas), " palette_p50_p95=", _percentiles(palettes),
        " direct_count=", palettes.count(0))
    print("CBT_FORMAT label=", label, " format=CBT1 bytes_total=", totals[0],
        " bytes_p50_p95=", _percentiles(sizes[0]), " max_file_bytes=", sizes[0].max(),
        " enc_dec_ops=", v1_op, " enc_p50_p95_us=", _percentiles(pack_us[0]),
        " dec_p50_p95_us=", _percentiles(read_us[0]))
    print("CBT_FORMAT label=", label, " format=CBT2 bytes_total=", totals[1],
        " bytes_p50_p95=", _percentiles(sizes[1]), " max_file_bytes=", sizes[1].max(),
        " enc_dec_ops=", v2_op, " enc_p50_p95_us=", _percentiles(pack_us[1]),
        " dec_p50_p95_us=", _percentiles(read_us[1]), " widen_p50_p95_us=", _percentiles(widen_us),
        " narrow_p50_p95_us=", _percentiles(narrow_us),
        " with_bridge_enc_p50_p95_us=", _percentiles(bridge_enc_us),
        " with_bridge_dec_p50_p95_us=", _percentiles(bridge_dec_us))
    if formats == 3:
        print("CBT_FORMAT label=", label, " format=CBT2-byte bytes_total=", totals[1],
            " bytes_p50_p95=", _percentiles(sizes[2]), " max_file_bytes=", sizes[2].max(),
            " enc_dec_ops=", [pack_us[2].size(), read_us[2].size()],
            " enc_p50_p95_us=", _percentiles(pack_us[2]), " dec_p50_p95_us=", _percentiles(read_us[2]),
            " identical_envelope=", byte_same)
    failures += int(not valid)


func _capacity_case() -> void:
    var rng := RandomNumberGenerator.new()
    rng.seed = SEED
    var all_bytes := PackedByteArray()
    all_bytes.resize(Codec.VOLUME)
    for i in Codec.VOLUME:
        all_bytes[i] = i if i < 256 else rng.randi() & 255
    # Todos os IDs antigos, incluindo alguns estados de bloco não jogáveis:
    # teste de capacidade e entropia, não amostra de terreno.
    var legacy_wide := _widen(all_bytes)
    var v1 := _encode_v1(all_bytes)
    var p := Codec.encode(legacy_wide)
    var d := Codec.encode(legacy_wide, true)
    for data: PackedByteArray in [p, d]:
        failures += int(data.is_empty() or data.size() > Codec.MAX_FILE or Codec.decode(data) != legacy_wide)
    print("CBT_LIMIT ids=256 v1_bytes=", v1.size(), " palette_bytes=", p.size(),
        " forced_u16_bytes=", d.size(), " palette_count=", p.decode_u32(4) if not p.is_empty() else -1)
    var encode_bytes := Callable(Codec, "encode_bytes")
    var decode_bytes := Callable(Codec, "decode_bytes")
    var byte_available := encode_bytes.is_valid() and decode_bytes.is_valid()
    if byte_available:
        var b: PackedByteArray = encode_bytes.call(all_bytes)
        var decoded_palette: Dictionary = decode_bytes.call(p)
        var decoded_direct: Dictionary = decode_bytes.call(d)
        failures += int(b != p or decoded_palette.error != OK or decoded_palette.blocks != all_bytes
            or decoded_direct.error != OK or decoded_direct.blocks != all_bytes)
    legacy_wide[256] = 4096
    var overflow := Codec.encode(legacy_wide)
    failures += int(overflow.is_empty() or overflow.size() > Codec.MAX_FILE
        or overflow.decode_u32(4) != 0 or Codec.decode(overflow) != legacy_wide)
    print("CBT_LIMIT ids=257 v1_bytes=NA direct_bytes=", overflow.size(),
        " palette_count=", overflow.decode_u32(4) if not overflow.is_empty() else -1)
    if byte_available:
        var rejected: Dictionary = decode_bytes.call(overflow)
        failures += int(rejected.error == OK or not rejected.blocks.is_empty())
    # IDs u16 pseudoaleatórios do domínio permitido: pressão no tamanho DEFLATE,
    # sem alegar que dados de jogo chegam ao teto de formato observado.
    for i in Codec.VOLUME:
        legacy_wide[i] = 4096 + (rng.randi() % (65536 - 4096))
    var high_entropy := Codec.encode(legacy_wide)
    failures += int(high_entropy.is_empty() or high_entropy.size() > Codec.MAX_FILE or Codec.decode(high_entropy) != legacy_wide)
    print("CBT_LIMIT random_u16_bytes=", high_entropy.size(), " max_v1_file_bytes=", Storage.HEADER + Storage.MAX_COMPRESSED,
        " max_v2_file_bytes=", Codec.MAX_FILE, " v2_palette_raw_max_bytes=", Codec.VOLUME + 2 * 256,
        " v2_direct_raw_max_bytes=", Codec.VOLUME * 2, " v2_decoder_output_bytes=", Codec.VOLUME * 4)


func _percentiles(values: Array) -> Array:
    var sorted := values.duplicate()
    sorted.sort()
    var n := sorted.size()
    return [sorted[ceili(n * 0.5) - 1], sorted[ceili(n * 0.95) - 1]]
