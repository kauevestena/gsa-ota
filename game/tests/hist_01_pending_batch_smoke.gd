extends SceneTree
## Synthetic acquisition fixtures. No batch is published or registered.

const Start := preload("res://campaign/hist_01_assignment_start.gd")
const Captures := preload("res://campaign/hist_01_assignment_capture.gd")
const Sensor := preload("res://campaign/hist_01_raw_image.gd")
const FRONTAGE := "facade_01"

var _errors: Array[String] = []


func _initialize() -> void:
	var temporary := DirAccess.create_temp("ota-pending-batch")
	if temporary == null:
		_fail("Cannot open disposable assignment slots")
		return
	var path := temporary.get_current_dir().path_join("slot")
	var slot := Start.open_slot(path, "ordinary")
	var accepted: Dictionary = slot.start()
	var source := Captures.open(slot)
	if accepted.get("outcome") != "started" or source == null:
		_fail("Cannot open committed assignment acquisition source")
		return
	_test_membership(temporary.get_current_dir(), slot, source, accepted.assignment)
	_test_quota(path)
	_test_owner_capacity(path)
	var committed := path.path_join(Start.COMMITTED)
	_check(DirAccess.get_files_at(path) == PackedStringArray([Start.COMMITTED]) \
		and not FileAccess.get_sha256(committed).is_empty(), "preparation wrote an assignment artifact")
	for error: String in _errors:
		push_error(error)
	if _errors.is_empty():
		print("GSA_OTA_HIST01_PENDING_BATCH_PASS")
	quit(0 if _errors.is_empty() else 1)


func _test_membership(root: String, slot: RefCounted, source: RefCounted, assignment: Dictionary) -> void:
	var image := Image.create(Sensor.IMAGE_SIZE.x, Sensor.IMAGE_SIZE.y, false, Image.FORMAT_RGB8)
	image.fill(Color.SADDLE_BROWN)
	var first := _capture(source, image)
	var second := _capture(source, image)
	if first == null or second == null:
		_check(false, "setup failed to issue assigned captures")
		return
	var first_receipt: Dictionary = first.snapshot()
	var second_receipt: Dictionary = second.snapshot()
	_check(first_receipt.raw.png == second_receipt.raw.png \
		and first_receipt.observation_id != second_receipt.observation_id, "setup did not create distinct equal-pixel exposures")
	var sibling := Captures.open(slot)
	var sibling_photo := _capture(sibling, image)
	var calm_slot := Start.open_slot(root.path_join("calm"), "calm")
	var calm_start: Dictionary = calm_slot.start()
	var calm_source := Captures.open(calm_slot)
	var calm_photo := _capture(calm_source, image)
	var fake := Captures.Observation.new()
	fake._identity = first._identity.duplicate()
	fake._raw = first._raw
	_check(sibling_photo != null and calm_photo != null and calm_start.get("outcome") == "started",
		"setup cannot exercise cross-context and variant rejection")

	var active_lease: RefCounted = source.arm_shutter(_pose(), FRONTAGE)
	_check(active_lease != null, "setup has no active shutter to preserve")
	var forged_saved: Dictionary = first.snapshot()
	var foreign := [[], [null], [first, forged_saved], [first_receipt.raw], [first, fake], [first, first], \
		[first, sibling_photo], [first, calm_photo]]
	for selection: Array in foreign:
		_check(source.prepare_pending_batch(selection) == null, "foreign, absent or duplicate member accepted")
	_check(sibling.prepare_pending_batch([first]) == null, "reopened context acquired ownership")

	var metadata: Dictionary = first._raw.metadata()
	first._raw._metadata.qc_status = "forged"
	_check(source.prepare_pending_batch([second, first]) == null, "mutated optical metadata accepted")
	first._raw._metadata = metadata
	var png: PackedByteArray = first_receipt.raw.png.duplicate()
	first._raw._png[9] = int(first._raw._png[9]) ^ 1
	_check(source.prepare_pending_batch([second, first]) == null, "mutated PNG accepted")
	first._raw._png = png

	var slot_path := root.path_join("slot").path_join(Start.COMMITTED)
	var before := FileAccess.get_file_as_string(slot_path)
	var changed := assignment.duplicate()
	changed.assignment_id = ("f" if assignment.assignment_id[0] != "f" else "e") + assignment.assignment_id.substr(1)
	_check(_write(slot_path, JSON.stringify(changed)) and source.prepare_pending_batch([first]) == null,
		"prior assignment became eligible under a new active identity")
	changed = assignment.duplicate()
	changed.variant = "calm"
	_check(_write(slot_path, JSON.stringify(changed)) and source.prepare_pending_batch([first]) == null, "mismatched variant accepted")
	_check(_write(slot_path, before), "could not restore disposable commitment")

	var selected := [second, first]
	var pending: RefCounted = source.prepare_pending_batch(selected)
	selected.clear()
	if pending == null:
		_check(false, "valid distinct equal-byte exposures were rejected")
		return
	var snapshot: Dictionary = pending.snapshot()
	_check(snapshot.schema == Captures.PENDING_SCHEMA and snapshot.state == "pending_unprotected" \
		and snapshot.assignment_id == assignment.assignment_id and snapshot.variant == "ordinary" \
		and snapshot.mission == "HIST-01" and snapshot.contract == "contract_hist_01" \
		and snapshot.observations == [second_receipt, first_receipt] \
		and snapshot.observations[0].raw.metadata.qc_status == "not_evaluated" \
		and snapshot.observations[0].raw.metadata.privacy_status == "not_evaluated", "pending selection changed or overstated status")
	snapshot.assignment_id = "forged"
	snapshot.observations[0].raw.metadata.pose.origin_enu_m[0] = -10
	snapshot.observations[0].raw.png[0] = 0
	snapshot.observations.pop_back()
	var again: Dictionary = pending.snapshot()
	_check(again.assignment_id == assignment.assignment_id and again.observations == [second_receipt, first_receipt],
		"returned pending snapshot could alter the sealed batch")
	_check(first.snapshot() == first_receipt and second.snapshot() == second_receipt \
		and FileAccess.get_file_as_string(slot_path) == before \
		and source.finish_render(active_lease, image) != null, "preparation changed originals, committed start or outstanding shutter")
	var transient := _capture(source, image)
	if transient == null:
		_check(false, "setup failed to issue transient observation")
	else:
		var weak: WeakRef = weakref(transient)
		transient = null
		_check(weak.get_ref() == null, "issuer kept a second roll of frame objects")


func _test_quota(path: String) -> void:
	var source := Captures.open(Start.open_slot(path, "ordinary"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5007
	var noise := PackedByteArray()
	noise.resize(Sensor.IMAGE_SIZE.x * Sensor.IMAGE_SIZE.y * 4)
	for i in noise.size():
		noise[i] = rng.randi_range(0, 255)
	var image := Image.create_from_data(Sensor.IMAGE_SIZE.x, Sensor.IMAGE_SIZE.y, false, Image.FORMAT_RGBA8, noise)
	var frames := []
	var bytes := 0
	while bytes <= Captures.MAX_PENDING_PNG_BYTES and frames.size() < Captures.MAX_LIVE_OBSERVATIONS:
		var observation := _capture(source, image)
		if observation == null:
			break
		frames.append(observation)
		bytes += observation._raw.png_size()
	var excessive_entries: Array = []
	excessive_entries.resize(Captures.MAX_LIVE_OBSERVATIONS + 1)
	_check(source.prepare_pending_batch(excessive_entries) == null, "excessive item count accepted")
	_check(bytes > Captures.MAX_PENDING_PNG_BYTES, "setup did not cross the actual byte budget")
	if not frames.is_empty():
		_check(source.prepare_pending_batch(frames) == null \
			and source.prepare_pending_batch([frames.front()]) != null, "byte quota was ignored or altered the selected source")


func _test_owner_capacity(path: String) -> void:
	var source := Captures.open(Start.open_slot(path, "ordinary"))
	var image := Image.create(Sensor.IMAGE_SIZE.x, Sensor.IMAGE_SIZE.y, false, Image.FORMAT_RGB8)
	var held: Array[RefCounted] = []
	for index in range(Captures.MAX_LIVE_OBSERVATIONS):
		var issued := _capture(source, image)
		if issued == null:
			break
		held.append(issued)
	_check(held.size() == Captures.MAX_LIVE_OBSERVATIONS \
		and source.arm_shutter(_pose(), FRONTAGE) == null, "weak issuer receipt state had no fixed bound")
	if not held.is_empty():
		held.pop_front()
		_check(_capture(source, image) != null, "released observation did not free issuer capacity")


func _capture(source: RefCounted, image: Image) -> RefCounted:
	return source.finish_render(source.arm_shutter(_pose(), FRONTAGE), image) if source != null else null


func _pose() -> Transform3D:
	return Sensor.optical_pose(Vector3(20, 0, 0))


func _write(path: String, contents: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	return file != null and file.store_string(contents)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors.append(message)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
