extends Control
## Optional original Office calculation lesson; no save, rank or mission hooks.
const Boundary = preload("res://science/hist09_boundary_pair.gd")
const Layout = preload("res://campaign/hist_09_serra_layout.gd")
const REGIONAL := "res://campaign/regional_landmark_notes.tscn"


var _layout_index := -1


func _ready() -> void:
	var content := $Center/Content
	content.get_node("Actions/Agree").pressed.connect(_compare.bind(0.02))
	content.get_node("Actions/Recheck").pressed.connect(_compare.bind(0.05))
	content.get_node("Actions/Shot").pressed.connect(_reduce_shot)
	content.get_node("Actions/Back").pressed.connect(_leave)
	content.get_node("Reference/Next").pressed.connect(_browse_layout)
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


func _reduce_shot() -> void:
	var point: Array = Boundary.reduce_shot("demo", [[100, 200, 50], [108, 200, 51]], {
		"monument_id": "demo", "station_index": 0, "physics_tick": 1, "timestamp_s": 0,
		"slope_m": 6, "azimuth_rad": 0, "elevation_rad": 0,
	})
	$Center/Content/Review.text = "Station A (100, 200, 50) m: a horizontal 6 m shot at azimuth zero points east.\n" + \
		"With the 1.45 m instrument height, ENU = (%.2f, %.2f, %.2f) m. One reading cannot confirm movement." % point


func _browse_layout() -> void:
	_layout_index = (_layout_index + 1) % (Layout.SITES.size() + 1)
	if _layout_index == Layout.SITES.size():
		$Center/Content/Review.text = "Original upload pads (ground, E/N/U metres)\n" + \
			"West: %s   East: %s\nUploads are not observations or evidence of movement." % [
				_enu(Layout.UPLOAD_PAD_GROUND[0]), _enu(Layout.UPLOAD_PAD_GROUND[1])]
		return
	var site: Array = Layout.SITES[_layout_index]
	$Center/Content/Review.text = "Original mark %02d · historical reference only (E/N/U metres)\n" % (_layout_index + 1) + \
		"Published prism: %s\nA ground: %s   B ground: %s\nAdd 1.45 m to occupied ground for instrument elevation." % [
			_enu(site[0]), _enu(site[1]), _enu(site[2])]


func _enu(point: Array) -> String:
	return "%.0f / %.0f / %.3f" % point


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(REGIONAL)
