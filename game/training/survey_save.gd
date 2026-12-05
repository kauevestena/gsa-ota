extends RefCounted
## Each practice profile has its own versioned slot. Stage changes beside the
## existing file, so a write failure does not replace it with a partial record.

const Contract := preload("res://science/facade_contract.gd")
const SITE_ID := "survey-depot-v1"


static func load_slot(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"session": Contract.new(), "sequence": 0, "resumed": false}
	var raw := FileAccess.get_file_as_string(path)
	var parser := JSON.new()
	if parser.parse(raw) != OK:
		return {}
	var saved: Variant = parser.data
	if not saved is Dictionary or saved.get("site") != SITE_ID:
		return {}
	var sequence: Variant = saved.get("sequence")
	if not (sequence is float or sequence is int) or not is_finite(float(sequence)) 			or sequence < 0 or sequence > 2147483647 or float(sequence) != floorf(sequence):
		return {}
	if not saved.get("contract") is String:
		return {}
	var session := Contract.new()
	if not session.restore_json(saved.contract):
		return {}
	return {"session": session, "sequence": int(sequence), "resumed": true}


static func write_slot(path: String, session: RefCounted, sequence: int) -> Error:
	var stage := "%s.%d.%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(stage, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"site": SITE_ID, "sequence": sequence,
		"contract": session.save_json()}))
	file.flush()
	var code := file.get_error()
	file.close()
	if code == OK:
		code = DirAccess.rename_absolute(ProjectSettings.globalize_path(stage), ProjectSettings.globalize_path(path))
	if code != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(stage))
	return code
