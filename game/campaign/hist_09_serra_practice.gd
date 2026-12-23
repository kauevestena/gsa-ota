extends Control
## Optional original Office calculation lesson; no save, rank or mission hooks.
const Boundary = preload("res://science/hist09_boundary_pair.gd")
const Layout = preload("res://campaign/hist_09_serra_layout.gd")
const REGIONAL := "res://campaign/regional_landmark_notes.tscn"


var _layout_index := -1
var _office_index := -1


func _ready() -> void:
	var content := $Center/Content
	content.get_node("Actions/Agree").pressed.connect(_compare.bind(0.02))
	content.get_node("Actions/Recheck").pressed.connect(_compare.bind(0.05))
	content.get_node("Actions/Shot").pressed.connect(_reduce_shot)
	content.get_node("Actions/Back").pressed.connect(_leave)
	content.get_node("Reference/Next").pressed.connect(_browse_layout)
	content.get_node("Reference/Office").pressed.connect(_raw_to_office)
	content.get_node("Reference/FieldCues").pressed.connect(_open_field_cues)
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


func _raw_to_office() -> void:
	_office_index = (_office_index + 1) % 4
	var site: Array = Layout.SITES[0]
	var prism: Array = site[0]
	var stations: Array = [site[1], site[2]]
	var offset := 1.4 if _office_index == 2 else 2.0
	var height := 0.05 if _office_index == 1 else 0.02
	var shots: Array = []
	for station in (1 if _office_index == 3 else 2):
		var ground: Array = stations[station]
		var east: float = prism[0] + offset - ground[0]
		var north: float = prism[1] - ground[1]
		var up: float = prism[2] + (height if station == 0 else -height) - (ground[2] + 1.45)
		var horizontal := sqrt(east * east + north * north)
		shots.append({"monument_id": "serra_divisa_marco_01", "station_index": station,
			"physics_tick": station + 1, "timestamp_s": (station + 1) / 60.0,
			"slope_m": sqrt(horizontal * horizontal + up * up),
			"azimuth_rad": atan2(north, east), "elevation_rad": atan2(up, horizontal)})
	var result := Boundary.review_raw("serra_divisa_marco_01", prism, stations, shots)
	var title := "Readings to Office %d/4 · synthetic shots at original mark 01" % (_office_index + 1)
	var report := "Station B is missing. One station cannot confirm movement."
	if result.mean_enu_m != null:
		var verdict := "Horizontal displacement confirmed in this exercise." if result.displaced else \
			("Repeat passed; offset is below 1.50 m." if result.resolved else "Repeat failed. Reoccupy the stations.")
		report = "3D repeat: %.2f m · Horizontal offset: %.2f m\n%s" % [
			result.repeat_3d_m, result.horizontal_offset_m, verdict]
	$Center/Content/Review.text = "%s\n%s\nThe published prism stays at %s m ENU." % [title, report, _enu(prism)]


func _enu(point: Array) -> String:
	return "%.0f / %.0f / %.3f" % point


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _open_field_cues() -> void:
	get_tree().change_scene_to_file("res://campaign/hist_09_field_cue_archive.tscn")


func _leave() -> void:
	get_tree().change_scene_to_file(REGIONAL)
