extends Control
## Prepared offsets from the original pad, not an engine map position.
## Original FinalCityPavementSurvey.UploadAt uses an inclusive 5 m radius.
const BRIEF := "res://campaign/hist_11_reference_briefing.tscn"
const RADIUS_SQUARED_M := 25.0
const OLD_CENTER := &"final_sector_old_center"
const PORT := &"final_sector_port"
@onready var _page: VBoxContainer = $Center/Content


func _ready() -> void:
	_page.get_node("Examples/AtLimit").pressed.connect(_show_example.bind(4.0))
	_page.get_node("Examples/Beyond").pressed.connect(_show_example.bind(4.001))
	_page.get_node("Sectors/OtherPad").pressed.connect(_show_sector.bind(PORT))
	_page.get_node("Sectors/MatchingPad").pressed.connect(_show_sector.bind(OLD_CENTER))
	_page.get_node("Back").pressed.connect(_leave)
	_page.get_node("Back").grab_focus()


static func within_pad(east: float, north: float, up: float) -> bool:
	# Keep offset arithmetic in binary64. A float32 Vector3 in a
	# projected coordinate system can erase the millimetre difference.
	return is_finite(east) and is_finite(north) and is_finite(up) and (
		east * east + north * north + up * up <= RADIUS_SQUARED_M)


func _show_example(up: float) -> void:
	var distance := sqrt(9.0 + up * up)
	_page.get_node("Distance").text = "Same 3 m map offset. Distance in 3D: %.5f m." % distance
	_page.get_node("Result").text = ("Within the 5 m radius, including the boundary."
		if within_pad(3.0, 0.0, up) else "Outside the 5 m radius. The vertical offset counts.")


static func pad_matches_pending(pending_sector: StringName, pad_sector: StringName) -> bool:
	# The original selector reads the first pending LiDAR slice. Position,
	# speed and the contract are fixed in the exercise; it cannot offload.
	return not pending_sector.is_empty() and pending_sector == pad_sector


func _show_sector(pad_sector: StringName) -> void:
	var name_for_pad := "Old Center" if pad_sector == OLD_CENTER else "Port"
	_page.get_node("Distance").text = "12 pending Old Center returns. At the %s pad center at 0.50 m/s." % name_for_pad
	_page.get_node("Result").text = ("Matching pad: these returns qualify to request offload."
		if pad_matches_pending(OLD_CENTER, pad_sector) else
		"Wrong sector: Port cannot relabel Old Center returns. Return to Old Center.")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(BRIEF)
