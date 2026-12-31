extends Control
## Four prepared gridded views. This is not a cloud upload or a mission result.
const Grid := preload("res://science/viaduct_underside_grid.gd")
const PANELS := "res://campaign/hist_07_viaduct_panel_lesson.tscn"
const CASES := ["Exact", "Sparse", "WestGap", "LowMean"]
@onready var _content: VBoxContainer = $Center/Content


class CoverageStrip extends Control:
	var counts := PackedInt32Array()
	var sections: Array[Vector2i] = []

	func _draw() -> void:
		if counts.size() != Grid.COLUMNS * Grid.ROWS:
			return
		var spacing := Vector2(size.x / Grid.COLUMNS, (size.y - 6.0) / Grid.ROWS)
		for i in counts.size():
			var cell := Vector2(i % Grid.COLUMNS, 1 - floori(float(i) / Grid.COLUMNS))
			var box := Rect2(cell * spacing + Vector2.ONE, spacing - Vector2(2, 2))
			var enough := counts[i] >= Grid.MIN_PER_CELL
			draw_rect(box, Color("#69ac94") if enough else Color("#302b2b"))
			if not enough:
				draw_rect(box, Color("#e7a165"), false, 1.0)
				draw_line(box.position, box.end, Color("#e7a165"), 1.0)
		for span: Vector2i in sections:
			var map_width := Grid.EAST - Grid.WEST
			var left := size.x * span.x / map_width
			var right := size.x * span.y / map_width
			draw_rect(Rect2(left + 1.0, size.y - 4.0, right - left - 2.0, 3.0), Color("#e7a165"))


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
	var counts := PackedInt32Array()
	counts.resize(Grid.COLUMNS * Grid.ROWS)
	if key == "Sparse" or key == "WestGap":
		counts.fill(Grid.MIN_PER_CELL)
		# Same 11 missing cells and 2,000 returns, but opposite sections.
		# Match the west/east witnesses in the shared HIST-07 #70 fixture.
		var west := key == "WestGap"
		for x in range(0, 6) if west else range(44, 50):
			counts[x] = 0
		for x in range(0, 5) if west else range(45, 50):
			counts[Grid.COLUMNS + x] = 0
		counts[6 if west else 0] += 220
	else:
		for i in 90:
			counts[i] = Grid.MIN_PER_CELL
		counts[0] += 200 if key == "Exact" else 199
	var report := Grid.review_counts(counts)
	var strip: CoverageStrip = _content.get_node("Grid/CoverageStrip")
	strip.counts = counts
	# In this exercise only the grid is evaluated; panel and form checks
	# are taught elsewhere. Highlight the actual sparse sections here.
	strip.sections = Grid.recollection_sections(report.gaps, report.coverage_passed and report.density_passed)
	strip.queue_redraw()
	_content.get_node("Coverage").text = "Coverage: %d/100 cells meet the minimum (%s)" % [
		report.covered, "pass" if report.coverage_passed else "fail"]
	_content.get_node("Density").text = "Mean density: %.4f returns/m² (%s) · %d total returns" % [
		report.mean_density, "pass" if report.density_passed else "fail", report.count]
	var result: Label = _content.get_node("Result")
	if key == "Exact":
		result.text = "Both grid checks pass. The panel and height-form checks are still separate."
		return
	var spans := PackedStringArray()
	for span: Vector2i in strip.sections:
		spans.append("%d–%d m" % [span.x, span.y])
	var detail := "The same 2,000 returns cover only 89 cells." if key != "LowMean" \
		else "Coverage passes, but the mean is below 5 returns/m²."
	result.text = detail + "\nRecollect %s from the west edge." % ", ".join(spans)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(PANELS)
