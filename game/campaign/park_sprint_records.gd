extends RefCounted
## Independent best qualifying times for Park Sprint, never career data.
## Keep completed improvements as independent receipts: two simultaneous
## processes cannot overwrite each other's faster record.

const MODES := ["bicycle", "handcart"]
const RECORD := "best.json"
const PENDING := "pending.json"
const ROOT := "user://park-sprint-records/0.1.0"
const MAX_TIME_S := 922337203685.0 # Strictly below the original TimeSpan ceiling.
const ELIGIBLE := ["gold", "silver", "bronze"]

var _folder: String
var _session: Dictionary = {}
var _slot_rng := RandomNumberGenerator.new()


func _init(folder := ROOT) -> void:
	_folder = folder
	_slot_rng.randomize()


static func _valid_seconds(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value > 0 and value < MAX_TIME_S


static func _qualifies(receipt: Dictionary) -> bool:
	if receipt.get("state") != "finished" or receipt.get("medal") not in ELIGIBLE \
			or receipt.get("gate") != 5 or not _valid_seconds(receipt.get("seconds")):
		return false
	var stable: Variant = receipt.get("stable")
	var count: Variant = receipt.get("samples")
	return count is int and stable is int and count > 0 and stable >= 0 and stable <= count \
		and float(stable) / count >= 0.95


func _read(path: String, mode: String) -> float:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 256:
		return INF
	var data: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not data is Dictionary or data.size() != 3 or data.get("version") != 1 \
			or data.get("platform") != mode or not _valid_seconds(data.get("seconds")):
		return INF
	return data.seconds


func _best_on_disk(mode: String) -> float:
	var root := _folder.path_join(mode)
	var best := INF
	var directory := DirAccess.open(root)
	if directory == null:
		return best
	for slot in directory.get_directories():
		if not slot.begins_with("attempt-") or directory.is_link(slot):
			continue
		var receipt_dir := DirAccess.open(root.path_join(slot))
		if receipt_dir != null and not receipt_dir.is_link(RECORD):
			best = minf(best, _read(root.path_join(slot).path_join(RECORD), mode))
	return best


func best(mode: String) -> float:
	if mode not in MODES:
		return INF
	return minf(_session.get(mode, INF), _best_on_disk(mode))


func _commit(mode: String, seconds: float) -> bool:
	var folder := _folder.path_join(mode)
	if FileAccess.file_exists(_folder) or FileAccess.file_exists(folder):
		return false
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return false
	var dir := ""
	for i in 8:
		var suffix := "%d-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec(), _slot_rng.randi()]
		var slot := folder.path_join("attempt-" + suffix)
		if DirAccess.make_dir_absolute(slot) == OK:
			dir = slot
			break
	if dir.is_empty():
		return false
	var path := dir.path_join(PENDING)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		DirAccess.remove_absolute(dir)
		return false
	f.store_string(JSON.stringify({"version": 1, "platform": mode, "seconds": seconds}, "", true, true))
	f.flush()
	var output := f.get_error()
	f.close()
	if output != OK or DirAccess.rename_absolute(path, dir.path_join(RECORD)) != OK:
		DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(dir)
		return false
	return _read(dir.path_join(RECORD), mode) == seconds


func submit(mode: String, receipt: Dictionary) -> Dictionary:
	if mode not in MODES or not _qualifies(receipt):
		return {"improved": false, "saved": false, "best": best(mode)}
	var seconds: float = receipt.seconds
	if seconds >= best(mode):
		return {"improved": false, "saved": false, "best": best(mode)}
	_session[mode] = seconds
	var saved := _commit(mode, seconds)
	var winner := best(mode)
	return {"improved": winner == seconds, "saved": saved and winner == seconds, "best": winner}
