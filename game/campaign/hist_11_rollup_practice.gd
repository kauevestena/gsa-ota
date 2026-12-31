extends Control
## Prepared scientific metric rows, not a live report or a settlement.
const Rollup := preload("res://science/hist_11_office_rollup.gd")
const OFFICE := "res://campaign/hist_11_office_practice.tscn"
const INPUTS := "res://campaign/hist_11_rollup_inputs.json"
const TITLES := {"old_center":"Old Center", "port":"Port", "waterfront":"Waterfront", "serra":"Serra"}
const METRICS := {
	"lidar_coverage": ["Cloud coverage", "%.0f%%", 100.0],
	"lidar_density_points_per_m2": ["Mean point density", "%.0f returns/m²", 1.0],
	"plane_to_plane_rmse_m": ["Road-plane RMSE", "%.3f m", 1.0],
	"pavement_coverage": ["Pavement coverage", "%.0f%%", 100.0],
	"pavement_cross_slope_rmse": ["Cross-slope RMSE", "%.2f%%", 100.0],
	"pavement_iri_rmse_m_per_km": ["IRI roughness RMSE", "%.2f m/km", 1.0],
}


func _ready() -> void:
	var back: Button = $Center/Content/Back
	back.pressed.connect(_leave)
	back.grab_focus()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(INPUTS))
	if not data is Dictionary or not data.get("prepared_reports") is Array:
		$Center/Content/Rows.text = "Prepared Office examples are unavailable."
		return
	var report := Rollup.summarize(data.prepared_reports, data.get("upload_metric_failure"),
		data.get("format_metric_failure"))
	var rows := PackedStringArray()
	for row: Array in report.get("metric_rows", []):
		var metric: Array = METRICS.get(row[0], [])
		if metric.is_empty():
			continue
		var status: String = {"passed":"passed", "failed":"failed",
			"insufficient_data":"insufficient data"}.get(row[2], "unavailable")
		var value: String = "—" if row[3] == null else metric[1] % (row[3] * metric[2])
		rows.append("%s: %s   ·   %s (%s)" % [metric[0], value, TITLES[row[1]], status])
	$Center/Content/Rows.text = "\n".join(rows) if not rows.is_empty() else "Prepared Office examples are unavailable."


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(OFFICE)
