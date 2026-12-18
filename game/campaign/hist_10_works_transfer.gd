extends Control
## Original field-transfer rules, read-only examples. No job state or storage.

const WORKS := "res://campaign/hist_10_works_practice.tscn"
const FOUR_SECONDS := 4.0
const STOP_SPEED_MPS := 0.5
const ORIGINAL_TOLERANCE := 0.000001
const START_STATES := ["accepted", "collecting", "rework"]

@onready var _page: VBoxContainer = $Center/Content


func _ready() -> void:
	_page.get_node("Examples/Transfer").pressed.connect(_show_example.bind(false))
	_page.get_node("Examples/Moved").pressed.connect(_show_example.bind(true))
	_page.get_node("Back").pressed.connect(_leave)
	_page.get_node("Back").grab_focus()


static func advance(state: Dictionary, obs: Dictionary) -> Dictionary:
	var operation: String = obs.op
	if operation == "begin" and not state.is_empty():
		return {"state": state, "event": "already_running"}
	if operation == "tick" and state.is_empty():
		return {"state": {}, "event": "idle"}
	var raw_pad: Variant = obs.pad
	var pad := -1
	if raw_pad is int or raw_pad is float:
		var index := float(raw_pad)
		if index == 0.0 or index == 1.0:
			pad = int(index)
	var stopped: bool = obs.mms_mode and absf(obs.speed_mps) <= STOP_SPEED_MPS
	if operation == "begin":
		if pad < 0:
			return {"state": {}, "event": "not_at_pad"}
		if obs.pending == 0:
			return {"state": {}, "event": "nothing_pending"}
		if not stopped:
			return {"state": {}, "event": "stop_required"}
		if obs.contract_state == "expired":
			return {"state": {}, "event": "expired"}
		if obs.contract_state not in START_STATES:
			return {"state": {}, "event": "invalid_state"}
		return {"state": {"pad": pad, "seconds": FOUR_SECONDS}, "event": "started"}
	if pad != state.pad or not stopped or obs.pending == 0 or not obs.active_snapshot \
			or obs.now_s > obs.expires_s:
		return {"state": {}, "event": "interrupted"}
	var remaining: float = state.seconds - obs.dt_s
	if remaining <= ORIGINAL_TOLERANCE:
		return {"state": {}, "event": "request_commit:%d" % state.pad}
	return {"state": {"pad": state.pad, "seconds": remaining}, "event": "running"}


func _show_example(moved: bool) -> void:
	var context := {"pad": 0, "mms_mode": true, "pending": 12,
		"contract_state": "collecting", "active_snapshot": true, "expires_s": 104.0}
	var start := advance({}, context.merged({"op": "begin", "speed_mps": 0.5, "now_s": 100.0}))
	var middle := advance(start.state,
		context.merged({"op": "tick", "speed_mps": 0.5, "dt_s": 2.0, "now_s": 102.0}))
	var end := advance(middle.state,
		context.merged({"op": "tick", "speed_mps": 0.51 if moved else 0.5, "dt_s": 2.0, "now_s": 104.0}))
	_page.get_node("Elapsed").text = "At 2 seconds: %.0f seconds remain at the first field pad." % middle.state.seconds
	_page.get_node("Result").text = (
		"The countdown requests a commit. It does not protect the batch or pass Office review."
		if end.event.begins_with("request_commit:") else
		"At 0.51 m/s, the attempt is interrupted. The returns stay pending. Restart for all four seconds.")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(WORKS)
