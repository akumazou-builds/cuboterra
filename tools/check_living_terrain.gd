extends SceneTree
## Referências do gerador web/src/terrain.js. Para cada amostra, a entrada
## do SHA-256 é blocks (Uint8Array), top, ground e floor (Int32Array LE).
## Após -- pode ser passado o arquivo concatenado para comparar byte a byte.

const Terrain = preload("res://scripts/living/terrain.gd")
const SAMPLES := [
    [-7, -19, 121126, "fd7c4ab581f2ff3ba0acde61918e9e83bdae2e295166c6114570eb33b07d103f"],
    [-7, -18, 121126, "967cddf40ee8ef88296490d037417f6fef45252f55df2dbf57d2a3e728afecde"],
    [-7, -17, 121126, "400cdbc93b339df0d90aa5f883973ce6368577f345090114eb4a38fea5bce27c"],
    [-7, -16, 121126, "8f8094d9ac0890961ff8487e26f3348df962a78f448a105947d90097c4d02ffd"],
    [-7, -15, 121126, "d027c3c2904612cb4bce61dc80f4380c7b96c2aa10fff7281b86cb13fbf56f2b"],
    [-7, -14, 121126, "61706ca0855a912008686a3cffb5b95afecc143c568f864797bbb5522cd96f9c"],
    [-7, -13, 121126, "803d4f16610c7fcf00e0fa4e25b9bcc794916d16abc8c0fb8fa0dae213786253"],
    [-7, -12, 121126, "316faa67ff57317c878730d3cbd6188482aa9a6558fea42a9627e0a26a7f3f35"],
    [-7, -11, 121126, "c7782b2cea00259ae67dd1ba1c4f8c8625b09661730542d28b6a8ef58a931ce5"],
    [-7, -10, 121126, "5837258fbad04a08e8c6a2c5e3ae59ed99a1581129c841b53f377555491b49e1"],
    [-7, -9, 121126, "002ab402905f6d9584d800b1a3ef662628d7efa985a09cc1dafd75517c492ed9"],
    [-7, -8, 121126, "1a694795bfa78d1297ed09a830940ba5108cb67192355fa50afcb99b1760f31d"],
    [-7, -7, 121126, "f78da13615f8ed617c7c7a1c02025d1926342dfcc6a8c45a4bb05edcae256f70"],
    [-7, -6, 121126, "2497b133ba2ae025eb5dee2629933b299cb99f12d27aa755f1c2a2300c82c7b7"],
    [-7, -5, 121126, "349115e4c9a06e195122801f3ec925901af3559ada37ce11ef690b76a7d1542d"],
    [-7, -4, 121126, "4a2e87719174def6a3083e222f98db9be004db598ab85ae2ccb60e08d8408620"],
    [-7, -3, 121126, "fec6895a074d84d528c71d8f671cac90052a028d5fb9a441a019add61c2b8674"],
    [-8, -19, 121126, "efc315fa36cbc5a080068a003511fa182b13a9a0062a541725b3c5f2cf5d9f32"],
    [-8, -18, 121126, "6ba153880126c1f4c09ab1e567da598a8ed5251a9937dea39cb929a0d304a10c"],
    [-8, -17, 121126, "3dd2f9604c966a2836e778060c71e4262293044c2d9be431e4c9a9e32b1de431"],
    [-8, -16, 121126, "0c2d0b33ad8752e0fe72793377f705373ddd225b6f4eb09ceafd051bda85ec1a"],
    [-8, -15, 121126, "18926dac5626b296f474592280fc569d1914a557d37ca05eba46fc494b14c351"],
    [-8, -14, 121126, "1fd985365ffdc6b183447daedcc140b28a86619b51e29f5ad4b7bc8f555255cc"],
    [-8, -13, 121126, "aff81c7c0c62522da427e27cc5a2cac25247beb68fa9b42bdb2f6f6de00c0c8c"],
    [-8, -12, 121126, "d553db20961de64176d1fe23ddf6d83b3a02e4d7efee18f439a8202062053539"],
    [-8, -11, 121126, "00e87adf651999fd595e503d62dbba21f6fd5cccf0548824ccaddf273708f433"],
    [-8, -10, 121126, "bf54116755eacf06b70f9f2913ed304f7aeb047ee352b91c07b092221c838929"],
    [-8, -9, 121126, "867344852dc36fc27c453c87c6a64612b9e1e514c6838c30730d47d2561c83e9"],
    [-8, -8, 121126, "2e8b4177bde53d1594d62289e090ed2a76b97682fab8f4f90460e71beecdc110"],
    [-8, -7, 121126, "0293260f5862e4a95f59009523da0959032856c9b7ef18f8d56721f7c0cc0e96"],
    [-8, -6, 121126, "f940739db00185c8d31d7ad1410940c80c79d412f3385ebf06f8ebadfce3de8e"],
    [-8, -5, 121126, "5e07b1934be90fe70e3d35f717bfdc7cef29e121f6049bcab8233f47ea0368df"],
    [-8, -4, 121126, "8b9a0b98cfe099226aec38bf04cd601e29223e344cc7c61c50217a8dbd423e13"],
    [-8, -3, 121126, "9de6f7feb85609b58f888aa52524b3247d2ca6d2556a0aa2de176a50f5b0baa6"],
    [-8, -2, 121126, "149f9dcb63f97c01b254863f6b5e2b34babec09ce03e43817cd38a582aed7457"],
    [-7, -2, 121126, "1e566ceaacf8433c243585a9e2084f63aa76b3a0ed9f5a552c81aa943a05b7bd"],
    [-7, -1, 121126, "247f657929cbf97e51ea72e813a737787ebf5f51c3dd4d30a9b28057ec9a8181"],
    [-6, -2, 121126, "036594be68c0cf856ba357f2ec2465a0cf1b544212766e1653278d36c602093a"],
    [-6, -1, 121126, "5e6534a3aa41d0312b04233f6622c7bbc703c7a41f05d392ebbb8f04c050db41"],
    [-5, -2, 121126, "5b4826993344bf06851b4197502a8ad9fd681be486980e78c3d1c91d60adc47e"],
    [-5, -1, 121126, "0ac5ec46d81f879fae3e14cd762fff569260a660d176951bcfe00bae387cf936"],
    [0, 2, 121126, "c77a14b74497a1b211f9107c08328cab86bb2922f88dd358eb58e39b56d33bbb"],
    [1, 2, 121126, "94d39e00c96718fd83792f31de238dbc8cba3ed4c96b5d08d185d50d453f4ddc"],
    [0, 0, 121126, "3792e1f8c7e20aa221e3df1d4bcb2903b5286e0b1a950fc3cb7e500999d37370"],
    [0, -1, 121126, "b1fb1342ad32f186760aa9b0534f513dfab9621569aa894148d33a2635388dbe"],
    [1, -1, 121126, "6dfd0c56b2613efb5079a2a2d9841932aed3e923bcb0e5f1984cec8cb1d7c10b"],
    [-4, -1, 121126, "6c9b7d53fd1b02c19ea72efabe5d36a7cd9349c8ca5fbde55b6228219e4049f1"],
    [-4, -2, 121126, "6ea5ca4b629cf50e7ceba2277d5a1f0a1fbaea999fdd1dd0726e7367638774e2"],
    [-3, -1, 121126, "f9ce97b333d2dd1d9e0e50ac2d01ca6564f4af913b3224fd28d43e07931d156f"],
    [-3, -2, 121126, "ad07065e6a6b2ad3bdb70e999ed15f905825c8aa1ff42bd5268f90a561f4ad8e"],
    [0, -2, 121126, "3aa2328540d851ba4c9274f690aeea3ca9d4e220a6a1e5f1bede2447b3d96abd"],
    [2, 0, 121126, "08cfbbb711e3e41d11c35a03625a21304e99d13a159be2b7265db448e3937167"],
    [4, 2, 121126, "b84ae98900e62dbcfeed34dc575af2ca1a1765b89e5c0f4ce3df6d9d3217a455"],
    [5, -2, 121126, "9923472f39cecdf75ba7f9438bdf6783478a7ade9e248ff2460a23b5fbfb4787"],
    [10, 2, 121126, "eab4cc84dc22f436c8794e4d4279d0afddcf11f192cf2422b25a5e8ce33c6634"],
    [-7, 9, 121126, "3f954136e2965b0f2e017c28a68511ccd6af8c24bd49cc44fe3caf9b48adf8b1"],
    [0, 0, 0, "d8a3a060c59296da0af651dd8f279e8ea80b0c4fa6d316dfed686c5d1bc57adb"],
    [-1, 2, -2147483648, "5467134ba1702059404214bfbaca81367d26e165ab6b741d040028aca49d1a2b"],
    [1, 0, 4294967295, "1846ad968432dfb4ee535a7ce15305ad41dafb41ea3e94b78fdc633e1776a6be"],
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
