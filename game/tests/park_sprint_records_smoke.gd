extends SceneTree


const Records = preload("res://campaign/park_sprint_records.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_environment("GSA_OTA_PARK_RECORDS_TEST_DIR")
	if folder.is_empty() or not folder.is_absolute_path() or not FileAccess.file_exists(folder.path_join(".park-record-test")):
		_fail("Use a private disposable record directory")
		return
	var store := Records.new(folder.path_join("records"))
	var first := _result(23.875)
	var slower := _result(26.25)
	var faster := _result(19.999988888888887)
	var miss := _result(17.01)
	miss.state = "missed_gate"
	var bad := _result(17.01)
	bad.stable = 94
	if store.submit("bicycle", miss).saved or store.submit("bicycle", bad).saved:
		_fail("Unqualified time was persisted")
		return
	if store.submit("bicycle", first) != {"improved": true, "saved": true, "best": first.seconds}:
		_fail("Initial record wasn't persisted")
		return
	var independent := Records.new(folder.path_join("records"))
	if independent.best("bicycle") != first.seconds or independent.submit("bicycle", slower).saved \
			or independent.submit("bicycle", first).saved:
		_fail("Reload, slower or tied result didn't preserve the initial record")
		return
	var other := _result(52.25)
	if not independent.submit("handcart", other).saved:
		_fail("The second platform didn't accept a separate record")
		return
	# Put a malformed complete receipt and an unpromoted faster file on disk.
	var bogus := folder.path_join("records/bicycle/attempt-incomplete")
	DirAccess.make_dir_recursive_absolute(bogus)
	var file := FileAccess.open(bogus.path_join("pending.json"), FileAccess.WRITE)
	file.store_string('{"version":1,"platform":"bicycle","seconds":1}')
	file.close()
	var corrupt := folder.path_join("records/bicycle/attempt-corrupt")
	DirAccess.make_dir_recursive_absolute(corrupt)
	file = FileAccess.open(corrupt.path_join("best.json"), FileAccess.WRITE)
	file.store_string('{"version":1,"platform":"handcart","seconds":1}')
	file.close()
	if independent.best("bicycle") != first.seconds or not independent.submit("bicycle", faster).saved:
		_fail("Scratch file interfered with a new qualifying record")
		return
	if store.best("bicycle") != faster.seconds or store.best("handcart") != other.seconds:
		_fail("Cross-instance or per-platform record was lost")
		return
	var blocked := folder.path_join("blocked-by-file")
	file = FileAccess.open(blocked, FileAccess.WRITE)
	file.store_string("block")
	file.close()
	var fallback := Records.new(blocked).submit("bicycle", first)
	if fallback != {"improved": true, "saved": false, "best": first.seconds}:
		_fail("Absent disk incorrectly reported a persistent best")
		return
	print("GSA_OTA_PARK_SPRINT_RECORD_STORAGE_PASS")
	quit()


func _result(seconds: float) -> Dictionary:
	return {"state": "finished", "medal": "gold", "gate": 5, "stable": 95, "samples": 100, "seconds": seconds}


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
