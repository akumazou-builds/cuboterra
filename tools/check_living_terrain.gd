extends SceneTree
## Referências do gerador web/src/terrain.js. Para cada amostra, a entrada
## do SHA-256 é blocks (Uint8Array), top, ground e floor (Int32Array LE).
## Após -- pode ser passado o arquivo concatenado para comparar byte a byte.

const Terrain = preload("res://scripts/living/terrain.gd")
const SAMPLES := [
    [0, 2, 121126, "c77a14b74497a1b211f9107c08328cab86bb2922f88dd358eb58e39b56d33bbb"],
    [1, 2, 121126, "94d39e00c96718fd83792f31de238dbc8cba3ed4c96b5d08d185d50d453f4ddc"],
    [0, 0, 121126, "3792e1f8c7e20aa221e3df1d4bcb2903b5286e0b1a950fc3cb7e500999d37370"],
    [0, -1, 121126, "c047e4a3cbf8e23917290ba3ef128c3a407fea992c2030b523c6dd465092b122"],
    [1, -1, 121126, "c571406eaa25f2f0482d31ce1b4c3eb66bca3a944f2e51bc17c483edd9af14ab"],
    [-4, -1, 121126, "f656c03c41af52912ae98c470a5181b68c5818b201d592f82117f5988b2443c8"],
    [-4, -2, 121126, "50ce0a5d7b4a19d77bb5183e778b338258e6273314913d47215cfb32447176e1"],
    [-3, -1, 121126, "2a3472b47d89afcdf5804962406fbbc058fd76aff24981e9d95c53ea344a539a"],
    [-3, -2, 121126, "1432afe40156787ef8cf9834d10cc6f4fdbeceafb418ad68f9f05ea09e28ab75"],
    [0, -2, 121126, "3aa2328540d851ba4c9274f690aeea3ca9d4e220a6a1e5f1bede2447b3d96abd"],
    [2, 0, 121126, "d8ee6e825829691d8c90bddcff7527bdb89131f4f3b7ebdacb2aaa9e95434583"],
    [4, 2, 121126, "b84ae98900e62dbcfeed34dc575af2ca1a1765b89e5c0f4ce3df6d9d3217a455"],
    [5, -2, 121126, "9923472f39cecdf75ba7f9438bdf6783478a7ade9e248ff2460a23b5fbfb4787"],
    [10, 2, 121126, "eab4cc84dc22f436c8794e4d4279d0afddcf11f192cf2422b25a5e8ce33c6634"],
    [-7, 9, 121126, "3f954136e2965b0f2e017c28a68511ccd6af8c24bd49cc44fe3caf9b48adf8b1"],
    [0, 0, 0, "d8a3a060c59296da0af651dd8f279e8ea80b0c4fa6d316dfed686c5d1bc57adb"],
    [-1, 2, -2147483648, "5467134ba1702059404214bfbaca81367d26e165ab6b741d040028aca49d1a2b"],
    [1, 0, 4294967295, "95a4f3347fc434adea9eeb15fa35ff9aeea3626bf325f815a60b427816c4f9af"],
    [-1, 1, 121126, "7569c0593ce4db38c823d6a7c6ea1c648c589ba6b6792c322c94583efe6f95da"],
    [-2, 1, 121126, "07f2fed9867c354eceac26c638b205a36b2126ca30a929c49f8682e5da94084b"],
    [2, 2, 121126, "1c2af911ff61e9b0a8cdfe425be0b7462967a007b84f29c2379ea1a936bf9693"],
    [3, 2, 121126, "fa92efa65903360d79ce24306e960f5bcab4e12db0164e846b7f8d4ba29756c2"],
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
