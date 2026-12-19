extends Node
## Only present while the host opts in. One nearest deadline, no _process.
const MINUTES_MAX := 120
const MINUTE_US := 60_000_000
const POSITION_EPS_SQ := .08 * .08
const YAW_EPS := .04
const MAX_PER_WAKE := 2
var timeout_usec := 0
var _timer: Timer
var _armed_due := -1
var _entries: Dictionary[int, Dictionary] = {}
var _disconnect: Callable
var _feedback: Callable


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    _timer = Timer.new()
    _timer.one_shot = true
    _timer.ignore_time_scale = true
    _timer.timeout.connect(_on_timeout)
    add_child(_timer)


func configure(minutes: int, disconnect: Callable, feedback: Callable) -> void:
    stop()
    timeout_usec = minutes * MINUTE_US
    _disconnect = disconnect
    _feedback = feedback


func stop() -> void:
    _timer.stop()
    _armed_due = -1
    _entries.clear()
    timeout_usec = 0
    _disconnect = Callable()
    _feedback = Callable()


func admit(id: int, at: Vector3, yaw: float) -> void:
    if timeout_usec <= 0:
        return
    var now := Time.get_ticks_usec()
    _entries[id] = {"last": now, "pos": at, "yaw": yaw, "suspended": false}
    _arm_earlier(now + timeout_usec, now)


func remove(id: int) -> void:
    _entries.erase(id)
    if _entries.is_empty():
        _timer.stop()
        _armed_due = -1


func accepted_pose(id: int, at: Vector3, yaw: float) -> void:
    var row: Dictionary = _entries.get(id, {})
    if row.is_empty():
        return
    var anchor: Vector3 = row["pos"]
    var reference_yaw: float = row["yaw"]
    if not anchor.is_finite() or not is_finite(reference_yaw):
        # First heartbeat establishes the reference, not extra activity.
        row["pos"] = at
        row["yaw"] = yaw
        return
    if anchor.distance_squared_to(at) < POSITION_EPS_SQ and absf(wrapf(yaw - reference_yaw, -PI, PI)) < YAW_EPS:
        return
    row["pos"] = at
    row["yaw"] = yaw
    _touch(row)


func confirmed_gameplay(id: int) -> void:
    var row: Dictionary = _entries.get(id, {})
    if not row.is_empty():
        _touch(row)


func _touch(row: Dictionary) -> void:
    var now := Time.get_ticks_usec()
    row["last"] = now
    row["suspended"] = false
    # Extending a deadline can leave one harmless early wake. Do not scan
    # all guests or restart the timer for every accepted packet.
    _arm_earlier(now + timeout_usec, now)


func _arm_earlier(due: int, now: int) -> void:
    if _armed_due < 0 or due < _armed_due:
        _armed_due = due
        _timer.start(maxf(.15, float(due - now) / 1_000_000.0))


func _rearm() -> void:
    var nearest := -1
    for row: Dictionary in _entries.values():
        if not row["suspended"]:
            var due: int = row["last"] + timeout_usec
            if nearest < 0 or due < nearest:
                nearest = due
    _timer.stop()
    _armed_due = -1
    if nearest >= 0:
        _arm_earlier(nearest, Time.get_ticks_usec())


func _on_timeout() -> void:
    _armed_due = -1
    if timeout_usec <= 0 or not _disconnect.is_valid():
        return
    var now := Time.get_ticks_usec()
    var attempts := 0
    for id: int in _entries.keys():
        if attempts >= MAX_PER_WAKE or timeout_usec <= 0:
            break
        var row: Dictionary = _entries.get(id, {})
        if row.is_empty() or row["suspended"] or now < int(row["last"]) + timeout_usec:
            continue
        attempts += 1
        var result: int = _disconnect.call(id)
        if result == OK or result == ERR_DOES_NOT_EXIST:
            _entries.erase(id)
        elif _entries.has(id):
            # Never retry a failed checkpoint until meaningful activity or
            # an explicit new configuration rearms this admitted peer.
            row["suspended"] = true
        if _feedback.is_valid() and result in [OK, ERR_CANT_CREATE]:
            _feedback.call(id, result)
    _rearm()
