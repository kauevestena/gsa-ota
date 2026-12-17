extends Control
## Three prepared gridded views. This is not a cloud upload or a mission result.
const Grid := preload("res://science/viaduct_underside_grid.gd")
const PANELS := "res://campaign/hist_07_viaduct_panel_lesson.tscn"
const CASES := {"Exact":[90, 200], "Sparse":[89, 220], "LowMean":[90, 199]}
@onready var _content: VBoxContainer = $Center/Content


class CoverageStrip extends Control:
	var counts := PackedInt32Array()

	func _draw() -> void:
		if counts.size() != Grid.COLUMNS * Grid.ROWS:
			return
		var spacing := Vector2(size.x / Grid.COLUMNS, size.y / Grid.ROWS)
		for i in counts.size():
			var cell := Vector2(i % Grid.COLUMNS, 1 - floori(float(i) / Grid.COLUMNS))
			var box := Rect2(cell * spacing + Vector2.ONE, spacing - Vector2(2, 2))
			var enough := counts[i] >= Grid.MIN_PER_CELL
			draw_rect(box, Color("#69ac94") if enough else Color("#302b2b"))
			if not enough:
				draw_rect(box, Color("#e7a165"), false, 1.0)
				draw_line(box.position, box.end, Color("#e7a165"), 1.0)


func _ready() -> void:
	var strip := CoverageStrip.new()
	strip.name = "CoverageStrip"
	strip.custom_minimum_size.y = 34.0
	_content.get_node("Grid").add_child(strip)
	for key: String in CASES:
		var example: Button = _content.get_node("Examples/" + key)
		example.pressed.connect(_show_example.bind(key))
	_content.get_node("Back").pressed.connect(_leave)
	_content.get_node("Examples/Exact").grab_focus()
	_show_example("Exact")


func _show_example(key: String) -> void:
	var source: Array = CASES[key]
	var counts := PackedInt32Array()
	counts.resize(Grid.COLUMNS * Grid.ROWS)
	for i in int(source[0]):
		counts[i] = Grid.MIN_PER_CELL
	counts[0] += int(source[1])
	var report := Grid.review_counts(counts)
	var strip: CoverageStrip = _content.get_node("Grid/CoverageStrip")
	strip.counts = counts
	strip.queue_redraw()
	_content.get_node("Coverage").text = "Coverage: %d/100 cells meet the minimum (%s)" % [
		report.covered, "pass" if report.coverage_passed else "fail"]
	_content.get_node("Density").text = "Mean density: %.4f returns/m² (%s) · %d total returns" % [
		report.mean_density, "pass" if report.density_passed else "fail", report.count]
	_content.get_node("Result").text = (
		"Both grid checks pass. The panel and height-form checks are still separate." if key == "Exact"
		else "The total stayed at 2,000, but one fewer cell reaches 20 returns." if key == "Sparse"
		else "Coverage still passes, but one missing return takes the mean below 5 returns/m².")


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(PANELS)
