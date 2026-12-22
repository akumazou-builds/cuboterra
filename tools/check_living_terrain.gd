extends SceneTree
## Referências do gerador web/src/terrain.js. Para cada amostra, a entrada
## do SHA-256 é blocks (Uint8Array), top, ground e floor (Int32Array LE).
## Após -- pode ser passado o arquivo concatenado para comparar byte a byte.

const Terrain = preload("res://scripts/living/terrain.gd")
const SAMPLES := [
    [0, 2, 121126, "c77a14b74497a1b211f9107c08328cab86bb2922f88dd358eb58e39b56d33bbb"],
    [1, 2, 121126, "23f51e430ba78f5a26e6e0eedc6351e827c8bea93c71881615c148b4beb365db"],
    [0, 0, 121126, "3792e1f8c7e20aa221e3df1d4bcb2903b5286e0b1a950fc3cb7e500999d37370"],
    [0, -1, 121126, "e0601b252ca9f8d31884ca2470d4293e31dafb406052525b17a3545becc676c7"],
    [1, -1, 121126, "083deee55818991754fc2b55c097666aee5062fcd6e4aa7b25d407af93733caf"],
    [-4, -1, 121126, "465475f679d662ac7c0ce2ad0d0c4beed78525c7f296fa27a41a1af21c39d3f9"],
    [-4, -2, 121126, "c943fd81a6e1e635d639758400fb6d66e1dc471a55c0e5b5d06226114b48a2bb"],
    [-3, -1, 121126, "16674e496644884f0f97866b9fa048704adc0d3d07fe92797662a88a507a1009"],
    [-3, -2, 121126, "2d445a4c3d2f99389714fdcc6d688db53a7d437f1d0c22782978d1c0df8eaca3"],
    [0, -2, 121126, "13c8b591574aa5a54f845d0fe1276aa74a4fdbc23c9aa221322a32d189bde516"],
    [2, 0, 121126, "c225dbf5fbe5dc7ac9d39f55605873c69ea5ef2e59c3c34d275f0d6d50e77c51"],
    [4, 2, 121126, "d67eabba6da0b78bfaf6f8ae2ad73f6238dbf36a7db87476122df86c333ab4ce"],
    [5, -2, 121126, "642d9bb60cb854165ef8dd820b2eb14cab93c7e86d54c397ef90257943f6cce5"],
    [10, 2, 121126, "eab4cc84dc22f436c8794e4d4279d0afddcf11f192cf2422b25a5e8ce33c6634"],
    [-7, 9, 121126, "3f954136e2965b0f2e017c28a68511ccd6af8c24bd49cc44fe3caf9b48adf8b1"],
    [0, 0, 0, "d8a3a060c59296da0af651dd8f279e8ea80b0c4fa6d316dfed686c5d1bc57adb"],
    [-1, 2, -2147483648, "f17059563203e853fc42b55fff32ec16957860feab60aee9568dcb94553ac6d1"],
    [1, 0, 4294967295, "c3a095f674f92ee4a4b3150536a9b3994fe3fe952eec88bb9236a45a4a26967c"],
]


func _initialize() -> void:
    var terrain := Terrain.new()
    var args := OS.get_cmdline_user_args()
    var reference: FileAccess
    if not args.is_empty():
        reference = FileAccess.open(args[0], FileAccess.READ)
        if not reference:
            push_error("Não foi possível abrir a referência do Node.")
            quit(1)
            return
    var total := 0
    var failures := 0
    for sample: Array in SAMPLES:
        var start := Time.get_ticks_usec()
        var data := terrain.generate(sample[0], sample[1], sample[2])
        total += Time.get_ticks_usec() - start
        var bytes: PackedByteArray = data.blocks.duplicate()
        for key in ["top", "ground", "floor"]:
            bytes.append_array(data[key].to_byte_array())
        var checksum := HashingContext.new()
        checksum.start(HashingContext.HASH_SHA256)
        checksum.update(bytes)
        var digest := checksum.finish().hex_encode()
        if digest != sample[3]:
            failures += 1
            push_error("Diferença em %s, obtido %s" % [sample.slice(0, 3), digest])
        if reference:
            var expected := reference.get_buffer(bytes.size())
            if expected != bytes:
                failures += 1
                for i in mini(expected.size(), bytes.size()):
                    if expected[i] != bytes[i]:
                        push_error("Primeiro byte diferente em %d, Godot %d, Node %d" % [i, bytes[i], expected[i]])
                        break
    print("Mundo Vivo | %d amostras | %.3f ms/chunk | %d diferenças" % [SAMPLES.size(), total / (1000.0 * SAMPLES.size()), failures])
    quit(1 if failures else 0)
