extends AudioStreamPlayer
## Uma camada por mundo, ligada ao barramento de efeitos e à pausa da partida.
const Ids = preload("res://scripts/core/ids.gd")
const BANK := preload("res://assets/audio/brisa/water.wav")
var game: Node
var _sample := 0.0
var _level := 0.0
var _under := false


func setup(session: Node) -> void:
    game = session
    bus = "SFX"
    volume_db = -60
    var loop: AudioStreamWAV = BANK.duplicate()
    loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
    loop.loop_end = roundi(loop.get_length()*loop.mix_rate)
    stream = loop


func _shore(p: Vector3i) -> float:
    for distance in [1, 3, 6]:
        for dir in [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.FORWARD, Vector3i.BACK, Vector3i.ZERO]:
            if dir == Vector3i.ZERO and distance != 1:
                continue
            var at: Vector3i = p + dir * distance
            for y in range(p.y, p.y-4, -1):
                if Ids.is_water(game.world.get_block(at.x,y,at.z)):
                    return .20 if distance == 1 else .13 if distance == 3 else .07
    return 0.0


func _process(dt: float) -> void:
    if not game.started:
        return
    var player = game.player
    if _under != player.head_in_water:
        _under = player.head_in_water
        if _under:
            Sfx.play("dive",-6.0)
        _sample = 0
    _sample -= dt
    if _sample <= 0:
        _sample = .35
        _level = .035 if _under else .24 if player.in_water else _shore(Vector3i(player.global_position.floor()))
    if not playing and _level == 0:
        return
    var volume := move_toward(db_to_linear(volume_db),_level,dt*.34)
    if volume <= .001 and _level == 0:
        stop()
        return
    volume_db = linear_to_db(maxf(.001,volume))
    if not playing:
        play()
