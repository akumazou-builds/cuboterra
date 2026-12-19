extends SceneTree

const Consent = preload("res://scripts/ui/lan_transfer_consent.gd")
const Invite = preload("res://scripts/network/lan_tls.gd")
var _accepted := 0
var _declined := 0
var _matching := false
var _failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    _failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/cuboterra-transfer-consent.") \
            or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var issued := Invite.issue()
    if issued.is_empty():
        quit(2)
        return
    var test_invite: String = Invite.mint_invite(issued["public_pem"])["invite"]
    var panel := Consent.new()
    root.add_child(panel)
    await process_frame
    var game := root.get_node("Game")
    panel.consent_granted.connect(func(address: String, port: int, invite: String) -> void:
        _accepted += 1
        _matching = address == "127.0.0.1" and port == 25565 and invite == test_invite \
            and not panel.visible and panel._invite.text.is_empty()
    )
    panel.consent_declined.connect(func() -> void: _declined += 1)
    _check(not panel.visible and panel._invite.secret and panel.get_ok_button().disabled,
        "panel starts inert with a masked invitation")
    _check(panel.present("bad.invalid", 25565) == ERR_INVALID_PARAMETER and not panel.visible,
        "invalid prefilled address does not open the panel")
    _check(panel.present("127.0.0.1", 25565) == OK and panel.get_ok_button().disabled
        and panel.present("127.0.0.2", 25566) == ERR_BUSY and panel._address.text == "127.0.0.1",
        "valid prefill stays pending and cannot be replaced")
    await process_frame
    _check(panel.get_cancel_button().has_focus(), "Cancel has initial focus")
    panel._invite.text = "wrong"
    panel._invite.text_changed.emit(panel._invite.text)
    panel.get_ok_button().pressed.emit()
    _check(_accepted == 0 and panel.visible and panel._feedback.visible and not game.lan_active(),
        "bad invite does not close or cause a network action")
    panel._invite.text = test_invite
    panel._invite.text_changed.emit(panel._invite.text)
    _check(_accepted == 0 and not panel.get_ok_button().disabled and not game.lan_active(),
        "typing a valid invite does not give consent or contact destination")
    panel.get_cancel_button().pressed.emit()
    _check(_accepted == 0 and _declined == 1 and not panel.visible \
        and panel._address.text.is_empty() and panel._port.text.is_empty() and panel._invite.text.is_empty(),
        "native Cancel clears address, port and invite before departure")
    _check(panel.present() == OK and panel._invite.text.is_empty(), "reopening starts without prior invite")
    panel._address.text = "127.0.0.1"
    panel._port.text = "02556"
    panel._invite.text = test_invite
    panel._invite.text_changed.emit(panel._invite.text)
    panel.get_ok_button().pressed.emit()
    _check(_accepted == 0 and panel.visible and panel._feedback.visible,
        "noncanonical port is rejected after explicit confirm")
    panel._port.text = "25565"
    panel._port.text_changed.emit(panel._port.text)
    panel.get_ok_button().pressed.emit()
    panel.get_ok_button().pressed.emit()
    _check(_accepted == 1 and _matching and not game.lan_active(),
        "native Confirm hands exact destination and invite once, then nothing connects")
    _check(panel.present("127.0.0.1", 25565) == OK, "can open a new request")
    panel.hide()
    _check(_accepted == 1 and _declined == 2 and not panel._active and panel._invite.text.is_empty(),
        "hiding a pending offer revokes it")
    print("TRANSFER CONSENT failures=", _failures)
    quit(int(_failures > 0))
