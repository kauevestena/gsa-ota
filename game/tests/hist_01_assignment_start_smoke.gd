extends SceneTree

const Start := preload("res://campaign/hist_01_assignment_start.gd")
const V1 := preload("res://campaign/hist_01.gd")
const WORKERS := 4

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 3 and args[0] == "--race-worker":
		await _worker(args[1], args[2])
		return
	# Godot makes a unique temporary directory and cleans only that directory.
	var isolated := DirAccess.create_temp("ota-start-invariant")
	if args.size() != 0 or isolated == null:
		push_error("Could not open isolated assignment test directory")
		quit(1)
		return
	var root := isolated.get_current_dir()
	_test_start(root)
	_test_legacy(root)
	_test_fail_closed(root)
	await _race(root)
	if _failures.is_empty():
		print("GSA_OTA_HIST01_ASSIGNMENT_START_PASS")
	for failure in _failures:
		push_error(failure)
	quit(0 if _failures.is_empty() else 1)


func _test_start(root: String) -> void:
	var path := root.path_join("ordinary")
	var one := Start.open_slot(path, "ordinary")
	var stale := Start.open_slot(path, "ordinary")
	_check(one.inspect() == {"outcome": "available", "state": "available"}, "fresh slot was not available")
	_check(stale.inspect().outcome == "available", "second handle not initially fresh")
	var first: Dictionary = one.start()
	var image := _record(path)
	_check(first.get("outcome") == "started" and first.get("event") == "contract_accepted" \
		and first.get("state") == "active" and first.get("assignment") == image, "first result not a committed acceptance")
	_check(image.get("mission") == "HIST-01" and image.get("contract") == "contract_hist_01" \
		and image.get("variant") == "ordinary" and image.get("state") == "active" \
		and image.get("schema") == Start.SCHEMA and Start._valid_id(image.get("assignment_id")) \
		and image.size() == 6, "record is not the exact active projection")
	var committed := FileAccess.get_file_as_string(path.path_join(Start.COMMITTED))
	for handle in [one, stale, Start.open_slot(path, "ordinary")]:
		_check(handle.inspect() == {"outcome": "active", "state": "active", "assignment": image}, "inspect changed or repeated acceptance")
		_check(handle.start() == {"outcome": "already_started", "state": "active", "assignment": image}, "duplicate replaced or emitted acceptance")
	_check(committed == FileAccess.get_file_as_string(path.path_join(Start.COMMITTED)), "duplicate rewrote record")
	_check(Start.open_slot(path, "calm").start() == {"outcome": "invalid_slot"}, "wrong variant opened an assignment")
	_check(Start.open_slot(path, "wrong") == null, "unknown variant accepted")
	var same_variant: Dictionary = Start.open_slot(root.path_join("second"), "ordinary").start()
	var calm: Dictionary = Start.open_slot(root.path_join("calm"), "calm").start()
	_check(same_variant.get("assignment", {}).get("assignment_id") != image.get("assignment_id") \
		and same_variant.get("outcome") == "started" and calm.get("assignment", {}).get("variant") == "calm" \
		and calm.get("assignment", {}).get("assignment_id") != image.get("assignment_id"), "new slot did not get independent identity")


func _test_legacy(root: String) -> void:
	for state in V1.STATES:
		var path := root.path_join("v1-" + state)
		var bytes := JSON.stringify({"schema": V1.SLOT_VERSION, "variant": "ordinary", "state": state})
		var stale := Start.open_slot(path, "ordinary")
		_check(stale.inspect().outcome == "available" and _write(path, bytes), "legacy setup failed")
		_check(stale.inspect() == {"outcome": "legacy_slot", "state": state}, "legacy slot not recognized")
		_check(stale.start() == {"outcome": "legacy_slot", "state": state}, "legacy slot retagged or accepted")
		_check(Start.open_slot(path, "calm").start() == {"outcome": "invalid_slot"}, "wrong legacy variant opened")
		_check(FileAccess.get_file_as_string(path) == bytes and not DirAccess.dir_exists_absolute(path), "legacy bytes touched")


func _test_fail_closed(root: String) -> void:
	var missing := root.path_join("missing/slot")
	_check(Start.open_slot(missing, "ordinary").start() == {"outcome": "invalid_slot"} \
		and not DirAccess.dir_exists_absolute(missing.get_base_dir()), "missing parent written")
	var path := root.path_join("reserved")
	var staged := path.path_join(Start.STAGED)
	var final := path.path_join(Start.COMMITTED)
	var stale := Start.open_slot(path, "ordinary")
	_check(stale.inspect().outcome == "available" and DirAccess.make_dir_absolute(path) == OK, "cannot set up interrupted reservation")
	_check(stale.start() == {"outcome": "reserved"} and not FileAccess.file_exists(final), "empty reservation taken")
	var valid_but_unpublished := FileAccess.get_file_as_string(root.path_join("ordinary").path_join(Start.COMMITTED))
	_check(_write(staged, valid_but_unpublished), "stage fixture failed")
	_check(stale.start() == {"outcome": "reserved"} and not FileAccess.file_exists(final) \
		and FileAccess.get_file_as_string(staged) == valid_but_unpublished, "interrupted stage was published or removed")
	var corrupt := root.path_join("corrupt")
	_check(DirAccess.make_dir_absolute(corrupt) == OK, "cannot set up malformed record")
	var owner := Start.open_slot(corrupt, "ordinary")
	var record := _record(root.path_join("ordinary"))
	for pair in [["schema", "future"], ["mission", "HIST-02"], ["contract", "other"], \
			["variant", "calm"], ["state", "completed"], ["assignment_id", "0"]]:
		var wrong := record.duplicate()
		wrong[pair[0]] = pair[1]
		_reject(owner, corrupt.path_join(Start.COMMITTED), JSON.stringify(wrong))
	_reject(owner, corrupt.path_join(Start.COMMITTED), valid_but_unpublished.left(-1))
	_reject(owner, corrupt.path_join(Start.COMMITTED), valid_but_unpublished + "x".repeat(1024))
	_reject(owner, corrupt.path_join(Start.COMMITTED), valid_but_unpublished.replace(\
		'{"assignment_id"', '{"state":"available","assignment_id"'))
	var bad_v1 := root.path_join("bad-v1")
	_reject(Start.open_slot(bad_v1, "ordinary"), bad_v1, "{\"schema\":\"gsa-ota-hist-01-v1\"}")


func _race(root: String) -> void:
	var path := root.path_join("raced")
	var children := PackedInt32Array()
	for index in WORKERS:
		children.append(OS.create_process(OS.get_executable_path(), [
			"--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--script", "res://tests/hist_01_assignment_start_smoke.gd", "--",
			"--race-worker", root, str(index),
		]))
	var all_ready := true
	for index in WORKERS:
		all_ready = (await _wait_for(root.path_join("ready%d" % index))) and all_ready
	_check(all_ready and _write(root.path_join("gate"), "go"), "workers failed to reach the launch barrier")
	var winners := 0
	var results: Array[Dictionary] = []
	for index in WORKERS:
		var result_path := root.path_join("result%d" % index)
		if not await _wait_for(result_path):
			_check(false, "missing worker result")
			break
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(result_path))
		if not parsed is Dictionary:
			_check(false, "malformed worker result")
			break
		results.append(parsed)
		winners += int(parsed.get("event") == "contract_accepted")
	for pid in children:
		if pid > 0 and OS.is_process_running(pid):
			OS.kill(pid)
	var committed := _record(path)
	for result in results:
		var outcome: Variant = result.get("outcome")
		_check(outcome in ["started", "already_started", "reserved"], "unexpected worker outcome")
		if outcome == "reserved":
			_check(result == {"outcome": "reserved"}, "reserved result leaked an assignment")
		else:
			_check(result.get("assignment") == committed \
				and result.get("event", "") == ("contract_accepted" if outcome == "started" else ""), "worker saw or accepted a different assignment")
	_check(results.size() == WORKERS and winners == 1 and not committed.is_empty(), "exclusive filesystem race had no unique winner")
	_check(Start.open_slot(path, "ordinary").start() == {\
		"outcome": "already_started", "state": "active", "assignment": committed}, "post-process restart lost committed acceptance")


func _worker(root: String, index: String) -> void:
	var handle := Start.open_slot(root.path_join("raced"), "ordinary")
	if handle.inspect().outcome != "available" or not _write(root.path_join("ready" + index), "ready") \
			or not await _wait_for(root.path_join("gate")):
		quit(2)
		return
	var result: Dictionary = handle.start()
	var temp := root.path_join("out" + index)
	if not _write(temp, JSON.stringify(result)) \
			or DirAccess.rename_absolute(temp, root.path_join("result" + index)) != OK:
		quit(3)
		return
	quit()


func _wait_for(path: String) -> bool:
	var deadline := Time.get_ticks_msec() + 3000
	while not FileAccess.file_exists(path) and Time.get_ticks_msec() < deadline:
		await create_timer(0.005).timeout
	return FileAccess.file_exists(path)


func _record(path: String) -> Dictionary:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path.path_join(Start.COMMITTED)))
	return value if value is Dictionary else {}


func _write(path: String, contents: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	return file != null and file.store_string(contents)


func _reject(owner: RefCounted, path: String, bytes: String) -> void:
	_check(_write(path, bytes) and owner.inspect() == {"outcome": "invalid_slot"} \
		and owner.start() == {"outcome": "invalid_slot"} \
		and FileAccess.get_file_as_string(path) == bytes, "malformed record was accepted or modified")


func _check(pass_condition: bool, message: String) -> void:
	if not pass_condition:
		_failures.append(message)
