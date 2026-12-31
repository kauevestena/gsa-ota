extends Control
## Choose a prepared evidence case, independently of the height form.
const Review := preload("res://science/viaduct_underside_panels.gd")
const FORM := "res://campaign/regional_landmark_notes.tscn"
const CASES := {"Bias":"shared-bias", "Opposite":"relative-only-fail", "Missing":"middle-four"}
const NOTES := {
	"shared-bias":"All three readings are 0.15 m high. The common bias cancels when you subtract adjacent heights.",
	"relative-only-fail":"Each panel is off by just 0.12 m. Opposite offsets make each adjacent height difference wrong by 0.24 m.",
	"middle-four":"Four exact returns can pass the middle panel’s absolute check. Five distinct IDs are needed for its relative estimate.",
}
var _cases := {}
@onready var _panel: VBoxContainer = $Center/Content


func _ready() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(Review.DATA))
	if data is Dictionary and data.get("suite") == Review.SUITE and data.get("cases") is Array:
		for item: Variant in data.cases:
			if item is Dictionary and NOTES.has(item.get("id")):
				_cases[item.id] = item
	for name_key: String in CASES:
		var button: Button = _panel.get_node("Examples/" + name_key)
		button.disabled = not _cases.has(CASES[name_key])
		button.pressed.connect(_show_case.bind(CASES[name_key]))
	_panel.get_node("Grid").pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://campaign/hist_07_viaduct_grid_lesson.tscn"))
	_panel.get_node("Back").pressed.connect(_leave)
	_panel.get_node("Back").grab_focus()


func _show_case(case_id: String) -> void:
	var rows := Review.prepared_rows(_cases[case_id])
	var result := Review.review(rows) if not rows.is_empty() else {}
	if result.is_empty():
		_panel.get_node("Result").text = "This prepared example could not be reviewed."
		return
	_panel.get_node("Absolute").text = "Absolute heights (0.20 m per panel): " + ("Pass" if result.absolute == "passed" else "Fail")
	var relative := "Not enough evidence"
	if result.relative_rmse_m != null:
		relative = "%s · %.3f m RMSE" % ["Pass" if result.relative == "passed" else "Fail", result.relative_rmse_m]
	_panel.get_node("Relative").text = "Adjacent differences (0.10 m RMSE): " + relative
	_panel.get_node("Counts").text = "Absolute returns: west %d · middle %d · east %d" % result.plane_counts
	_panel.get_node("Result").text = NOTES[case_id]


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(FORM)
