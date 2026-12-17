extends Control
## An optional Office lesson using prepared measurements, not a mission.

const Review := preload("res://science/port_works_office_panels.gd")
const DATA := "res://campaign/hist_10_works_height_inputs.json"
const OFFICE := "res://campaign/hist_10_works_practice.tscn"
const CASES := {"Bias":"common-up-bias", "Missing":"missing-north-id"}
const COPY := {
	"common-up-bias":"Every panel is 0.21 m too high. The height differences still agree because the same error cancels when one height is subtracted from another.",
	"missing-north-id":"The north panel’s four returns agree with its benchmark. Relative review still needs five distinct returns at each panel, so it cannot check the remaining differences.",
}

var _examples := {}
@onready var _page: VBoxContainer = $Center/Content


func _ready() -> void:
	_page.get_node("Back").pressed.connect(_leave)
	_page.get_node("Back").grab_focus()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if data is Dictionary and data.get("suite") == "hist-10-works-office-panels/0.1.0" and data.get("cases") is Array:
		for row: Variant in data.cases:
			if row is Dictionary and COPY.has(row.get("id")) and row.get("residuals_m") is Array and row.residuals_m.size() == 4:
				_examples[row.id] = row
	for label: String in CASES:
		var button: Button = _page.get_node("Examples/" + label)
		button.disabled = not _examples.has(CASES[label])
		button.pressed.connect(_show_case.bind(CASES[label]))
	if _examples.is_empty():
		_page.get_node("Explanation").text = "The original height examples could not be loaded."


func _show_case(id: String) -> void:
	var row: Dictionary = _examples[id]
	var points: Array[Dictionary] = []
	for i in Review.PANELS.size():
		var panel: Array = Review.PANELS[i]
		for epoch in 4 if i == 2 and row.get("omit_north_last", false) else 5:
			points.append({"id":5 * i + epoch, "east":panel[0], "north":panel[1],
				"up":panel[2] + row.residuals_m[i], "time_s":epoch * .01, "return_number":1})
	var out := Review.review(points)
	if out.is_empty():
		_page.get_node("Explanation").text = "This height example could not be reviewed."
		return
	var absolute := "Pass" if out.absolute == "passed" else "Fail"
	var relative := "Not enough evidence"
	if out.relative_rmse_m != null:
		relative = "%s · %.3f m RMSE" % ["Pass" if out.relative == "passed" else "Fail", out.relative_rmse_m]
	_page.get_node("Absolute").text = "Absolute panel heights (limit 0.20 m): " + absolute
	_page.get_node("Relative").text = "Adjacent height differences (limit 0.10 m): " + relative
	_page.get_node("Counts").text = "Returns per panel: South %d · East %d · North %d · West %d" % out.plane_counts
	_page.get_node("Explanation").text = COPY[id]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(OFFICE)
