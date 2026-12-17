extends Control
## Standalone Office practice. Edits exist only on this screen.

const Review := preload("res://science/viaduct_height_form.gd")
const REGIONAL := "res://campaign/regional_landmark_notes.tscn"

var _fields: Dictionary = {}
@onready var _page: VBoxContainer = $Center/Content


func _ready() -> void:
	var grid: GridContainer = _page.get_node("HeightFields")
	for heading in ["Control", "Given h (m)", "Given N_g (m)", "Report h (m)", "Report H (m)"]:
		_cell(grid, heading)
	for id: String in Review.PUBLISHED:
		var control: Dictionary = Review.PUBLISHED[id]
		_cell(grid, id)
		_cell(grid, "%.2f" % control.h_m)
		_cell(grid, "%.4f" % control.n_g_m)
		_fields[id] = [_entry(grid, id + "h"), _entry(grid, id + "Orthometric")]
	var check: Button = _page.get_node("Check")
	var back: Button = _page.get_node("Back")
	check.pressed.connect(_check)
	back.pressed.connect(_leave)
	back.grab_focus()


func _cell(grid: GridContainer, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(label)


func _entry(grid: GridContainer, entry_name: String) -> LineEdit:
	var field := LineEdit.new()
	field.name = entry_name
	field.custom_minimum_size.x = 106
	field.max_length = 24
	grid.add_child(field)
	field.text_changed.connect(_clear_feedback)
	return field


func _clear_feedback(_text: String) -> void:
	_page.get_node("Result").text = "Check the form when all six values are ready."


func _check() -> void:
	var rows: Array = []
	var result: Label = _page.get_node("Result")
	for id: String in _fields:
		var entries: Array = _fields[id]
		var h: Variant = _metres(entries[0].text)
		var upper_h: Variant = _metres(entries[1].text)
		if h == null or upper_h == null:
			result.text = "Enter a finite height in both fields for %s." % id
			return
		rows.append({"id":id, "bound_control":id, "reported_h_m":h, "reported_orthometric_m":upper_h})
	var outcome := Review.review(rows)
	match outcome.reason_key:
		Review.VALID:
			result.text = "Height form passes. The separate cloud is not graded in this practice."
		Review.SWAPPED:
			result.text = "h and H are swapped on a row. Correct the form using the same upload."
		Review.OUTSIDE:
			result.text = "At least one field differs by more than 0.02 m. Recheck the form, not the survey."
		_:
			result.text = "The form is incomplete."


func _metres(text: String) -> Variant:
	var normalized := text.strip_edges().replace(",", ".")
	if not normalized.is_valid_float():
		return null
	var parsed := normalized.to_float()
	return parsed if is_finite(parsed) else null


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(REGIONAL)
