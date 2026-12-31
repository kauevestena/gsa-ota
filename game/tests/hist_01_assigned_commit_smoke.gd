extends SceneTree
## Isolated local custody invariant. Uses two synthetic shutter returns and
## disposable accepted slots; it is not a player, Office or QC test.

const Start := preload("res://campaign/hist_01_assignment_start.gd")
const Captures := preload("res://campaign/hist_01_assignment_capture.gd")
const Sensor := preload("res://campaign/hist_01_raw_image.gd")
const Commit := preload("res://campaign/hist_01_assigned_commit.gd")
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var user_files := DirAccess.get_files_at("user://")
	var user_dirs := DirAccess.get_directories_at("user://")
	var folder := DirAccess.create_temp("ota-assigned-commit")
	var storage := DirAccess.create_temp("ota-assigned-artifact")
	if folder == null or storage == null:
		quit(1)
		return
	var path := folder.get_current_dir().path_join("start-slot")
	var empty := Start.open_slot(path, "ordinary")
	_check(Commit.inspect(empty, storage) == {"outcome": "not_eligible"} \
		and storage.get_directories().is_empty(), "available assignment exposed custody")
	var accepted: Dictionary = empty.start()
	var source := Captures.open(empty)
	if source == null:
		quit(1)
		return
	var image := Image.create(Sensor.IMAGE_SIZE.x, Sensor.IMAGE_SIZE.y, false, Image.FORMAT_RGB8)
	image.fill(Color.CORNFLOWER_BLUE)
	var first := _capture(source, image)
	var second := _capture(source, image)
	var third := _capture(source, image)
	var pending: RefCounted = source.prepare_pending_batch([first, second])
	if pending == null:
		quit(1)
		return
	var forged := Captures.PendingBatch.new()
	forged._header = pending._header.duplicate()
	forged._observations = pending._observations.duplicate(true)
	_check(Commit.commit(empty, forged, storage) == {"outcome": "not_eligible"} \
		and Commit.commit(empty, pending, null) == {"outcome": "invalid_root"} \
		and Commit.inspect(empty, DirAccess.open("user://")) == {"outcome": "invalid_root"} \
		and storage.get_directories().is_empty(), "unissued snapshot or unjustified root became committed")
	var scratch_storage := storage.get_current_dir()
	var wrong_variant := Start.open_slot(path, "calm")
	_check(Commit.commit(wrong_variant, pending, storage) == {"outcome": "not_eligible"} \
		and storage.get_directories().is_empty(), "wrong variant obtained a registration")
	var other := Start.open_slot(folder.get_current_dir().path_join("other"), "ordinary")
	_check(other.start().get("outcome") == "started" and Commit.commit(other, pending, storage) == {"outcome": "not_eligible"},
		"different same-variant assignment obtained a registration")
	var originally: Dictionary = pending.snapshot()
	var good: Dictionary = Commit.commit(empty, pending, storage)
	_check(good.get("outcome") == "protected" and good.get("payload") == originally, "protected exact bytes or status missing")
	if good.get("outcome") != "protected":
		for failure: String in _failures:
			push_error(failure)
		quit(1)
		return

	var id: String = accepted.assignment.assignment_id
	var terminal := scratch_storage.path_join(id).path_join(Commit.TERMINAL)
	var checksum := FileAccess.get_sha256(terminal)
	# Byte-exact verification must reject changed wrappers and bodies;
	# earlier successful writes are not a memo or a validation verdict.
	var body := var_to_bytes(originally)
	var digest := Commit._digest(body)
	var wrapped := (Commit.MAGIC+digest).to_ascii_buffer()+body
	_check(Commit._canonical_staged_body(body,originally),"validated canonical staged body rejected")
	var different := originally.duplicate(true)
	different.observations[0].raw.metadata.trigger_monotonic_usec += 1
	_check(not Commit._canonical_staged_body(body,different),"staged body matched changed validated snapshot")
	_check(not Commit._canonical_staged_body(body+PackedByteArray([0]),originally),"extended Variant became canonical")
	var witness := folder.get_current_dir().path_join("stage-check")
	_check(_write(witness,wrapped) and Commit._same_staged_bytes(witness,body,digest),"exact staged bytes unavailable")
	var changed := wrapped.duplicate()
	changed[Commit.MAGIC.length()] ^= 1
	_check(_write(witness,changed) and not Commit._same_staged_bytes(witness,body,digest),"changed digest header matched")
	changed = wrapped.duplicate()
	changed[changed.size()-1] ^= 1
	_check(_write(witness,changed) and not Commit._same_staged_bytes(witness,body,digest),"changed body matched")
	_check(_write(witness,wrapped.slice(0,wrapped.size()-1)) and not Commit._same_staged_bytes(witness,body,digest),"truncated body matched")
	_check(_write(witness,wrapped+PackedByteArray([0])) and not Commit._same_staged_bytes(witness,body,digest),"extended body matched")
	_check(DirAccess.remove_absolute(witness)==OK,"could not remove staged scratch witness")

	var first_id: String = first.snapshot().observation_id
	var second_id: String = second.snapshot().observation_id
	_check(first_id != second_id and first.snapshot().raw.png == second.snapshot().raw.png \
		and good.registration.observation_ids == [first_id, second_id] and good.registration.assignment_id == id \
		and good.registration.variant == "ordinary" and not checksum.is_empty(), "original exposure receipt was not preserved")
	var reopen := Start.open_slot(path, "ordinary")
	var reopened: Dictionary = Commit.inspect(reopen, DirAccess.open(scratch_storage))
	_check(reopened == good, "reopen did not restore the exact registration and immutable raw")
	var retry: Dictionary = Commit.commit(reopen, pending, storage)
	_check(retry.get("outcome") == "already_protected" and retry.get("registration") == good.registration \
		and retry.get("payload") == originally, "exact retry lost or duplicated its receipt")
	_check(Commit.commit(empty, source.prepare_pending_batch([second, first]), storage) == {"outcome": "conflict"} \
		and Commit.commit(empty, source.prepare_pending_batch([first, third]), storage) == {"outcome": "conflict"} \
		and FileAccess.get_sha256(terminal) == checksum and pending.snapshot() == originally,
		"reorder or partial replay changed the one-batch proof or source")
	_check(DirAccess.get_files_at(terminal.get_base_dir()) == PackedStringArray([Commit.TERMINAL]) \
		and DirAccess.get_files_at(path) == PackedStringArray([Start.COMMITTED]), "published an additional authority")
	reopened.payload.observations[0].raw.png[0] = 0
	_check(Commit.inspect(reopen, storage) == good, "mutating a read result altered durable evidence")
	_test_errors(path, id, terminal, pending, originally, storage)
	_check(DirAccess.get_files_at("user://") == user_files \
		and DirAccess.get_directories_at("user://") == user_dirs, "assigned proof wrote user data")
	for message: String in _failures:
		push_error(message)
	if _failures.is_empty():
		print("GSA_OTA_HIST01_ASSIGNED_COMMIT_PASS")
		print("GSA_OTA_HIST01_ASSIGNED_STAGE_BYTES_PASS 8")
	quit(0 if _failures.is_empty() else 1)


func _test_errors(slot_path: String, id: String, terminal: String, pending: RefCounted, payload: Dictionary,
		storage: DirAccess) -> void:
	var slot := Start.open_slot(slot_path, "ordinary")
	var reserved_root := DirAccess.create_temp("ota-interrupted-artifact")
	var root := reserved_root.get_current_dir()
	var reserved := root.path_join(id)
	if DirAccess.make_dir_absolute(reserved) != OK:
		_check(false, "setup could not reserve")
		return
	var staged := reserved.path_join(Commit.STAGE)
	var bytes := FileAccess.get_file_as_bytes(terminal)
	_check(_write(staged, bytes) and Commit.inspect(slot, reserved_root) == {"outcome": "reserved"} \
		and Commit.commit(slot, pending, reserved_root) == {"outcome": "reserved"} \
		and FileAccess.get_file_as_bytes(staged) == bytes \
		and not FileAccess.file_exists(reserved.path_join(Commit.TERMINAL)), "interruption promoted or overwrote a valid staged file")

	var malformed_root := DirAccess.create_temp("ota-corrupt-artifact")
	var malformed := malformed_root.get_current_dir().path_join(id)
	_check(_write(malformed, bytes) and Commit.inspect(slot, malformed_root) == {"outcome": "corrupt"} \
		and Commit.commit(slot, pending, malformed_root) == {"outcome": "corrupt"}, "non-directory namespace replaced or opened")
	_check(DirAccess.remove_absolute(malformed) == OK and DirAccess.make_dir_absolute(malformed) == OK,
		"setup cannot replace malformed scratch namespace")
	var bad := malformed.path_join(Commit.TERMINAL)
	_check(_write(bad, bytes.slice(0, bytes.size() - 1)) and Commit.inspect(slot, malformed_root) == {"outcome": "corrupt"} \
		and Commit.commit(slot, pending, malformed_root) == {"outcome": "corrupt"}, "truncated terminal accepted or overwritten")
	var wrong := payload.duplicate(true)
	wrong.observations[1] = wrong.observations[0]
	_check(_write(bad, _wrapper(wrong)) and Commit.inspect(slot, malformed_root) == {"outcome": "corrupt"}, "rehashed duplicate accepted")
	wrong = payload.duplicate(true)
	wrong.observations[1].raw.metadata.capture_id = "hist01-assigned-" + wrong.observations[0].observation_id
	_check(_write(bad, _wrapper(wrong)) and Commit.inspect(slot, malformed_root) == {"outcome": "corrupt"}, "rehashed rebound raw accepted")
	wrong = payload.duplicate(true)
	wrong.variant = "calm"
	_check(_write(bad, _wrapper(wrong)) and Commit.inspect(slot, malformed_root) == {"outcome": "corrupt"}, "rehashed wrong variant accepted")
	_check(_write(bad, bytes) and _write(malformed.path_join(Commit.STAGE), bytes) \
		and Commit.inspect(slot, malformed_root) == {"outcome": "corrupt"}, "terminal and unpublished copy both recognized")
	var giant := FileAccess.open(bad, FileAccess.WRITE)
	if giant != null:
		giant.seek(Commit.MAX_FILE_BYTES)
		var oversized := giant.store_8(0)
		giant.close()
		_check(oversized and DirAccess.remove_absolute(malformed.path_join(Commit.STAGE)) == OK \
			and Commit.inspect(slot, malformed_root) == {"outcome": "corrupt"}, "oversized terminal could be decoded")
	else:
		_check(false, "setup cannot make oversized scratch file")
	if OS.get_name() == "Linux":
		_check(DirAccess.remove_absolute(bad) == OK \
			and DirAccess.open(malformed).create_link(terminal, bad) == OK \
			and Commit.inspect(slot, malformed_root) == {"outcome": "corrupt"}, "linked terminal followed")
		DirAccess.remove_absolute(bad)
		var parent := DirAccess.create_temp("ota-assignment-links")
		var alias := parent.get_current_dir().path_join(id)
		_check(parent.create_link(terminal.get_base_dir(), alias) == OK \
			and Commit.inspect(slot, parent) == {"outcome": "corrupt"} \
			and Commit.commit(slot, pending, parent) == {"outcome": "corrupt"}, "linked assignment namespace followed")
		DirAccess.remove_absolute(alias)

	var start := slot_path.path_join(Start.COMMITTED)
	var saved := FileAccess.get_file_as_bytes(start)
	_check(_write(start, "{}".to_utf8_buffer()) and Commit.inspect(slot, storage) == {"outcome": "not_eligible"} \
		and Commit.commit(slot, pending, storage) == {"outcome": "not_eligible"} \
		and FileAccess.get_file_as_bytes(terminal) == bytes and pending.snapshot() == payload, "invalid active state used or altered protected evidence")
	_check(_write(start, saved), "could not restore scratch commitment")


func _wrapper(payload: Dictionary) -> PackedByteArray:
	var body := var_to_bytes(payload)
	return (Commit.MAGIC + Commit._digest(body)).to_ascii_buffer() + body


func _write(path: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	return file != null and file.store_buffer(bytes)


func _capture(source: RefCounted, image: Image) -> RefCounted:
	return source.finish_render(source.arm_shutter(Sensor.optical_pose(Vector3.ZERO), "facade_01"), image)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures.append(message)
