extends Control
## Prepared offsets from the original pad, not an engine map position.
## Original FinalCityPavementSurvey.UploadAt uses an inclusive 5 m radius.
const BRIEF := "res://campaign/hist_11_reference_briefing.tscn"
const RADIUS_SQUARED_M := 25.0
@onready var _page: VBoxContainer = $Center/Content


func _ready() -> void:
	_page.get_node("Examples/AtLimit").pressed.connect(_show_example.bind(4.0))
	_page.get_node("Examples/Beyond").pressed.connect(_show_example.bind(4.001))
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


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(BRIEF)
