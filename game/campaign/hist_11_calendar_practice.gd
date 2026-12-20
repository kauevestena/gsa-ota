extends Control
## Prepared examples only. No campaign calendar, capture, or settlement access.
const OFFICE := "res://campaign/hist_11_office_practice.tscn"
const ACCEPTED := 72000.0
const INPUTS := [86400.0, 88200.0, 108000.0, 108001.0]
const TITLES := ["24 h exactly", "24 h 30 min", "30 h exactly", "30 h and 1 s"]
@onready var _result: Label = $Center/Content/Result
@onready var _options: OptionButton = $Center/Content/Choices


static func calendar_window(accepted_s: float, office_s: float) -> Dictionary:
	if not is_finite(accepted_s) or not is_finite(office_s) or accepted_s < 0.0 or office_s < accepted_s:
		return {}
	if office_s > accepted_s + 108000.0:
		return {"window": "expired", "late_coords_fraction": null}
	var late_hours := maxf(0.0, (office_s - (accepted_s + 86400.0)) / 3600.0)
	return {"window": "late" if late_hours > 0.0 else "on_time",
		"late_coords_fraction": minf(0.5, late_hours * 0.05)}


func _ready() -> void:
	for title: String in TITLES:
		_options.add_item(title)
	_options.item_selected.connect(_show_example)
	_options.grab_focus()
	_show_example(0)
	$Center/Content/Back.pressed.connect(_leave)


func _show_example(index: int) -> void:
	var report := calendar_window(ACCEPTED, ACCEPTED + INPUTS[index])
	match report.window:
		"expired":
			_result.text = "%s since acceptance: expired. The Office attempt is outside the calendar window." % TITLES[index]
		"late":
			_result.text = "%s since acceptance: still in the window. %.1f%% late reduction in Coords, not XP." % [
				TITLES[index], report.late_coords_fraction * 100.0]
		_:
			_result.text = "%s since acceptance: on time. No late reduction in Coords." % TITLES[index]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(OFFICE)
