extends Control
## Optional original Office calculation lesson; no save, rank or mission hooks.
const Boundary = preload("res://science/hist09_boundary_pair.gd")
const REGIONAL := "res://campaign/regional_landmark_notes.tscn"


func _ready() -> void:
	var content := $Center/Content
	content.get_node("Actions/Agree").pressed.connect(_compare.bind(0.02))
	content.get_node("Actions/Recheck").pressed.connect(_compare.bind(0.05))
	content.get_node("Actions/Back").pressed.connect(_leave)
	content.get_node("Actions/Agree").grab_focus()


func _compare(height: float) -> void:
	var result := Boundary.review([0, 0, 0], [
		{"station": "A", "tick": 1, "point_enu_m": [2, 0, height]},
		{"station": "B", "tick": 2, "point_enu_m": [2, 0, -height]},
	])
	var verdict := "Confirmed in this exercise; the published coordinate stays unchanged." \
		if result.displaced else "Repeat check failed. Reoccupy the stations before reporting movement."
	$Center/Content/Review.text = "3D repeat: %.2f m  ·  Horizontal offset: %.2f m\n%s" % [
		result.repeat_3d_m, result.horizontal_offset_m, verdict]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(REGIONAL)
