extends Control
## The original, prepared Office reference. This scene does not start a job.

const BRIEFING := "res://campaign/hist_10_reference_briefing.tscn"
const DATA := "res://campaign/hist_10_works_inputs.json"
const FIELD_PAD := "res://campaign/hist_10_works_transfer.tscn"
const HEIGHTS := "res://campaign/hist_10_works_height_practice.tscn"
const REGIONAL := "res://campaign/regional_landmark_notes.tscn"
const SIDE_IDS := ["south", "east", "north", "west"]
const EXAMPLES := {
	"Gap": "same-global-count-one-side-short",
	"Even": "at-inclusive-side-boundary",
	"Office": "complete-cloud-office-only",
	"Field": "complete-cloud-field-upload",
}

var _cases := {}

@onready var _page: VBoxContainer = $Center/Content


func _ready() -> void:
	_page.get_node("Footer/Back").pressed.connect(_leave)
	_page.get_node("Footer/BriefingCard").pressed.connect(func() -> void: get_tree().change_scene_to_file(BRIEFING))
	_page.get_node("Footer/FieldCues").pressed.connect(func() -> void: get_tree().change_scene_to_file("res://campaign/hist_10_field_cue_archive.tscn"))
	_page.get_node("HeightChecks").pressed.connect(_open_heights)
	_page.get_node("FieldPad").pressed.connect(func() -> void: get_tree().change_scene_to_file(FIELD_PAD))
	_page.get_node("Footer/Back").grab_focus()
	var file := FileAccess.open(DATA, FileAccess.READ)
	var data: Variant = null if file == null else JSON.parse_string(file.get_as_text())
	if data is Dictionary and data.get("side_order") == SIDE_IDS and data.get("cases") is Array:
		for row: Variant in data.cases:
			if row is Dictionary and row.get("id") is String and not review_prepared(row).is_empty():
				_cases[row.id] = row
	for label: String in EXAMPLES:
		var button: Button = _page.get_node("Examples/" + label)
		button.pressed.connect(_compare.bind(EXAMPLES[label]))
		button.disabled = not _cases.has(EXAMPLES[label])
	if _cases.is_empty():
		_page.get_node("Result").text = "The original Office practice data could not be loaded."


static func _is_count(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= 0 and value <= 1e9 and floor(value) == value


static func review_prepared(row: Dictionary) -> Dictionary:
	var covered: Variant = row.get("covered")
	var total: Variant = row.get("total")
	if not covered is Array or not total is Array or covered.size() != SIDE_IDS.size() or total.size() != SIDE_IDS.size() \
			or not row.get("base_cloud_passed") is bool \
			or not _is_count(row.get("qualifying_field_uploads")) \
			or not _is_count(row.get("protected_batches")) or not _is_count(row.get("eligible_points")):
		return {}
	var short_sides: Array[String] = []
	for i in SIDE_IDS.size():
		if not _is_count(covered[i]) or not _is_count(total[i]) or total[i] == 0 or covered[i] > total[i]:
			return {}
		if 10 * covered[i] < 9 * total[i]:
			short_sides.append(SIDE_IDS[i])
	var cloud: bool = row.base_cloud_passed and short_sides.is_empty()
	var field: bool = row.qualifying_field_uploads > 0
	var format: bool = row.protected_batches > 0 and row.eligible_points > 0
	return {"cloud_passed":cloud, "field_upload_passed":field, "format_valid":format,
		"delivery_passed":cloud and field and format, "short_sides":short_sides}


func _compare(id: String) -> void:
	var row: Dictionary = _cases[id]
	var report := review_prepared(row)
	var covered := 0
	var total := 0
	for i in SIDE_IDS.size():
		covered += int(row.covered[i])
		total += int(row.total[i])
		_page.get_node("Sides/" + SIDE_IDS[i]).text = "%s %d/%d" % [SIDE_IDS[i].capitalize(), row.covered[i], row.total[i]]
	_page.get_node("Totals").text = "Overall coverage: %d/%d  ·  Protected field uploads: %d" % [covered, total, row.qualifying_field_uploads]
	var summary := "Pass in this practice. The sides and field upload both qualify."
	if not report.short_sides.is_empty():
		summary = "Recollect the %s side. Each side must reach 90%%." % ", ".join(report.short_sides)
	elif not report.cloud_passed:
		summary = "The sides have enough coverage, but the underlying point-cloud review did not pass."
	elif not report.field_upload_passed:
		summary = "The cloud passes, but an Office-only batch cannot replace a protected field upload."
	elif not report.format_valid:
		summary = "The review is missing a protected batch or eligible returns."
	_page.get_node("Result").text = summary


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(REGIONAL)


func _open_heights() -> void:
	get_tree().change_scene_to_file(HEIGHTS)
