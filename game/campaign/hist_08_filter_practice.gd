extends Control
## The seven teaching returns from the original shared rain filter fixture.
## This is a fixture view, not access to a save or an actual protected file.
const Filter = preload("res://science/hist08_rain_filter.gd")
const BRIEFING := "res://campaign/hist_08_reference_briefing.tscn"
const RAW := [
	{"id": "A", "position_enu_m": [0.05, 0, 0], "intensity": 0.699999988079071},
	{"id": "B", "position_enu_m": [-0.15, 0, 0], "intensity": 0.15000000596046448},
	{"id": "C", "position_enu_m": [-0.35, 0, 0], "intensity": 0.15000000596046448},
	{"id": "D", "position_enu_m": [1.0, 0, 0], "intensity": 0.699999988079071},
	{"id": "E", "position_enu_m": [1.2, 0, 0], "intensity": 0.699999988079071},
	{"id": "F", "position_enu_m": [1.4, 0, 0], "intensity": 0.23999999463558197},
	{"id": "G", "position_enu_m": [2.4, 0, 0], "intensity": 0.699999988079071},
]
const LOW := [0, -1, -1]
const HIGH := [3, 1, 1]


func _ready() -> void:
	var labels := PackedStringArray()
	for point: Dictionary in RAW:
		labels.append("%s %.2f / %.2f" % [point.id, point.position_enu_m[0], point.intensity])
	$Center/Content/Raw.text = "Raw East (m) / intensity · North and Up are zero\n%s\n%s" % [
		"     ".join(labels.slice(0, 4)), "     ".join(labels.slice(4))]
	$Center/Content/Controls/Off.pressed.connect(_review.bind(false))
	$Center/Content/Controls/On.pressed.connect(_review.bind(true))
	$Center/Content/Controls/Back.pressed.connect(_leave)
	$Center/Content/Controls/Off.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(BRIEFING)


func _review(filtered: bool) -> void:
	# Each pass begins with the same seven entries, never the prior result.
	var report := Filter.review(RAW, LOW, HIGH, filtered)
	if report.is_empty():
		$Center/Content/Result.text = "Practice result unavailable."
		return
	var outside: int = report.retained_ids.size() - report.derived_ids.size()
	$Center/Content/Result.text = "Recipe %s · %d raw · %d removed by recipe · %d outside crop\nRoad point IDs: %s." % [
		"on" if filtered else "off", report.input_count, report.removed_by_recipe, outside, ", ".join(report.derived_ids)]
	$Center/Content/Explanation.text = "A stays: its two dim neighbors support it before the crop. G is bright but isolated. F is exactly at the intensity threshold." if filtered else \
		"Only the crop is applied. B and C are outside the road, so they are not shown in the result."
