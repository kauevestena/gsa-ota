extends SceneTree
const Album = preload("res://science/blooper_album.gd")
const FIXTURE := "res://campaign/blooper_album_cases.json"


func _initialize() -> void:
	var suite: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	if not suite is Dictionary or suite.schema_version != "0.1.0" \
			or suite.scope != "original_prepared_blooper_album_membership" or suite.capacity != 30 \
			or suite.original_revision != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4" or suite.steps.size() != 11:
		_fail("Missing prepared original album cases")
		return
	var rows: Array = Album.restore(suite.initial)
	for event: Dictionary in suite.steps:
		var before := rows.duplicate()
		var result: Dictionary
		if event.op == "restore":
			result = {"entries": Album.restore(JSON.parse_string(JSON.stringify(rows)))}
		else:
			var request := event.duplicate()
			request.prepared_masked = event.op == "add"
			result = Album.apply(rows, request)
		var entries: Array = result.get("entries", [])
		if entries.is_empty() or rows != before:
			_fail(event.id + " changed the caller or lost entries")
			return
		result.merge({"count":entries.size(), "first":entries.front(), "last":entries.back(), "position_12":entries[11]})
		if result.size() != event.expected.size():
			_fail(event.id + " returned the wrong receipt fields")
			return
		for key: String in event.expected:
			if not result.has(key) or result[key] != event.expected[key]:
				_fail(event.id + " changed " + key)
				return
		rows = entries
	if Album.restore(["same", "same"]) != null or Album.restore([null]) != null \
			or not Album.apply(rows, {"op":"add", "entry_id":"unmasked", "prepared_masked":false}).is_empty() \
			or not Album.apply(rows, {"op":"add", "entry_id":"  ", "prepared_masked":true}).is_empty():
		_fail("Invalid scope inputs were admitted")
		return
	print("GSA_OTA_ORIGINAL_BLOOPER_ALBUM_PASS 11")
	quit()


func _fail(description: String) -> void:
	push_error(description)
	quit(1)
