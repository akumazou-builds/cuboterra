extends SceneTree
## Referências do gerador web/src/terrain.js. Para cada amostra, a entrada
## do SHA-256 é blocks (Uint8Array), top, ground e floor (Int32Array LE).
## Após -- pode ser passado o arquivo concatenado para comparar byte a byte.

const Terrain = preload("res://scripts/living/terrain.gd")
const SAMPLES := [
    [0, 2, 121126, "c77a14b74497a1b211f9107c08328cab86bb2922f88dd358eb58e39b56d33bbb"],
    [1, 2, 121126, "94d39e00c96718fd83792f31de238dbc8cba3ed4c96b5d08d185d50d453f4ddc"],
    [0, 0, 121126, "3792e1f8c7e20aa221e3df1d4bcb2903b5286e0b1a950fc3cb7e500999d37370"],
    [0, -1, 121126, "e0601b252ca9f8d31884ca2470d4293e31dafb406052525b17a3545becc676c7"],
    [1, -1, 121126, "083deee55818991754fc2b55c097666aee5062fcd6e4aa7b25d407af93733caf"],
    [-4, -1, 121126, "465475f679d662ac7c0ce2ad0d0c4beed78525c7f296fa27a41a1af21c39d3f9"],
    [-4, -2, 121126, "622dde1543c889bc559a100050088a1de05cf374a2a92671cb0d261809fe3c17"],
    [-3, -1, 121126, "4902d905ba0a7868ca17537c2f5b2d03d9ef335b83dda6548f4298234fe6f08b"],
    [-3, -2, 121126, "58fa99a1ff1988317021de8dff87aee28b1c2f3bd0819419b0f59e16fe66943e"],
    [0, -2, 121126, "13c8b591574aa5a54f845d0fe1276aa74a4fdbc23c9aa221322a32d189bde516"],
    [2, 0, 121126, "c225dbf5fbe5dc7ac9d39f55605873c69ea5ef2e59c3c34d275f0d6d50e77c51"],
    [4, 2, 121126, "b84ae98900e62dbcfeed34dc575af2ca1a1765b89e5c0f4ce3df6d9d3217a455"],
    [5, -2, 121126, "642d9bb60cb854165ef8dd820b2eb14cab93c7e86d54c397ef90257943f6cce5"],
    [10, 2, 121126, "eab4cc84dc22f436c8794e4d4279d0afddcf11f192cf2422b25a5e8ce33c6634"],
    [-7, 9, 121126, "3f954136e2965b0f2e017c28a68511ccd6af8c24bd49cc44fe3caf9b48adf8b1"],
    [0, 0, 0, "d8a3a060c59296da0af651dd8f279e8ea80b0c4fa6d316dfed686c5d1bc57adb"],
    [-1, 2, -2147483648, "5467134ba1702059404214bfbaca81367d26e165ab6b741d040028aca49d1a2b"],
    [1, 0, 4294967295, "c3a095f674f92ee4a4b3150536a9b3994fe3fe952eec88bb9236a45a4a26967c"],
    [-1, 1, 121126, "7569c0593ce4db38c823d6a7c6ea1c648c589ba6b6792c322c94583efe6f95da"],
    [-2, 1, 121126, "07f2fed9867c354eceac26c638b205a36b2126ca30a929c49f8682e5da94084b"],
    [2, 2, 121126, "4d2f1e4c293c599e521e8fc542a9f6a43238140caec8a094338228a07a2f3f28"],
    [3, 2, 121126, "db24af088b55dca6f822392d0a00de80c24227af1d976eeaaa908ab3db8ad593"],
    [5, 2, 121126, "f646399bd9bf1535e06abce8f7883bf04109235220e15b9642cef9edf1b56a92"],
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
