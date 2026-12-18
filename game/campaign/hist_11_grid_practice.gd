extends Control
## Prepared boundary examples from the ordinary Great Survey cloud-grid fixture.
const Grid := preload("res://science/hist_11_cloud_grid.gd")
const OFFICE := "res://campaign/hist_11_office_practice.tscn"
const FOOTPRINT := [120.0, -87.25, 184.0, -84.75]

var _sparse: Array[Vector2i] = []
@onready var _page: VBoxContainer = $Center/Content
@onready var _map: Control = $Center/Content/GridPreview


func _ready() -> void:
	_page.get_node("Examples/Missing").pressed.connect(_show_case.bind(false))
	_page.get_node("Examples/Thin").pressed.connect(_show_case.bind(true))
	_page.get_node("Back").pressed.connect(_leave)
	_map.draw.connect(_draw_grid)
	_page.get_node("Back").grab_focus()
	_show_case(false)


func _show_case(thin: bool) -> void:
	var axes := Grid.grid(FOOTPRINT, 2.0)
	var counts := {}
	for x in 32:
		counts[Vector2i(x, 0)] = 80
		counts[Vector2i(x, 1)] = 20
	for x in (6 if thin else 7):
		counts[Vector2i(x, 0 if thin else 1)] = 0
	counts[Vector2i(31, 0)] = 559 if thin else 220
	var result := Grid.summarize(axes, counts, 20.0, 0.90)
	_sparse = result.sparse_cells
	_page.get_node("Coverage").text = "Coverage: %d/%d useful cells at target (%s; need 90%%)." % [
		result.covered, result.total, "pass" if result.coverage_pass else "fail"]
	_page.get_node("Density").text = "Mean density: %d returns / 160 m² = %.5f returns/m² (%s; need 20)." % [
		result.points, result.mean_density, "pass" if result.density_pass else "fail"]
	_map.queue_redraw()


func _draw_grid() -> void:
	var width := _map.size.x / 32.0
	# The north row is 0.5 m deep, the south 2 m. Enlarge both
	# vertically in the same ratio to keep the cell colors readable.
	for y in 2:
		var start_y := 13.0 if y == 0 else 0.0
		var height := 52.0 if y == 0 else 13.0
		for x in 32:
			var color := Color("#ae7046") if Vector2i(x, y) in _sparse else Color("#65937a")
			_map.draw_rect(Rect2(x * width, start_y, width - 1, height - 1), color)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(OFFICE)
