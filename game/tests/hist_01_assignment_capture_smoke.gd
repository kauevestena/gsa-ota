extends SceneTree
## Synthetic frames exercise the adapter contract, not native shutter behavior.

const Start := preload("res://campaign/hist_01_assignment_start.gd")
const Captures := preload("res://campaign/hist_01_assignment_capture.gd")
const Store := preload("res://campaign/hist_01_evidence_store.gd")
const RawImage := preload("res://campaign/hist_01_raw_image.gd")
const FRONTAGE := "facade_01"

var _failures: Array[String] = []


func _initialize() -> void:
	var scratch := DirAccess.create_temp("ota-assignment-capture")
	if scratch == null:
		push_error("Could not create disposable assignment slots")
		quit(1)
		return
	var root := scratch.get_current_dir()
	var slot := Start.open_slot(root.path_join("ordinary"), "ordinary")
	_test_not_active(root, slot)
	var accepted: Dictionary = slot.start()
	_check(accepted.get("outcome") == "started", "test assignment did not commit")
	var source := Captures.open(slot)
	if source == null:
		_check(false, "active assignment did not open an acquisition context")
	else:
		_test_capture(root, slot, source, accepted.get("assignment", {}))
		_test_reread(root, slot, source)
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("GSA_OTA_HIST01_ASSIGNMENT_CAPTURE_PASS")
	quit(0 if _failures.is_empty() else 1)


func _test_not_active(root: String, slot: RefCounted) -> void:
	_check(Captures.open(null) == null and Captures.open(slot) == null, "available slot could arm")
	var reserved := root.path_join("reserved")
	_check(DirAccess.make_dir_absolute(reserved) == OK and \
		Captures.open(Start.open_slot(reserved, "ordinary")) == null, "reserved slot could arm")
	var v1 := root.path_join("legacy")
	_check(_write(v1, '{"schema":"gsa-ota-hist-01-v1","variant":"ordinary","state":"active"}') and \
		Captures.open(Start.open_slot(v1, "ordinary")) == null, "legacy-active slot could arm")
	var malformed := root.path_join("malformed")
	_check(_write(malformed, "{}") and Captures.open(Start.open_slot(malformed, "ordinary")) == null, "malformed slot could arm")


func _test_capture(root: String, slot: RefCounted, source: RefCounted, assignment: Dictionary) -> void:
	var pose := RawImage.optical_pose(Vector3(2.0, 0.0, 1.0), 12.0, -15.0)
	var image := _image()
	_check(source.finish_render(null, image) == null \
		and source.finish_render(RefCounted.new(), image) == null, "unarmed frame was admitted")
	_check(Captures.open(Start.open_slot(root.path_join("ordinary"), "calm")) == null, "mismatched variant opened")
	_check(source.arm_shutter(pose, "not-an-authored-stop") == null, "unknown intended frontage armed")
	var lease: RefCounted = source.arm_shutter(pose, FRONTAGE)
	_check(lease != null and source.arm_shutter(pose, FRONTAGE) == null, "more than one in-flight shutter")
	var sibling := Captures.open(slot)
	var other := Start.open_slot(root.path_join("calm"), "calm")
	var other_commit: Dictionary = other.start()
	var rival := Captures.open(other)
	_check(sibling != null and rival != null and other_commit.get("assignment", {}).get("assignment_id") != assignment.get("assignment_id"),
		"independent or reopened context missing")
	if sibling == null or rival == null:
		return
	var other_lease: RefCounted = rival.arm_shutter(pose, FRONTAGE)
	_check(not sibling.cancel_shutter(lease) and sibling.finish_render(lease, image) == null \
		and not rival.cancel_shutter(lease) and rival.finish_render(lease, image) == null \
		and source.finish_render(other_lease, image) == null, "shared or other assignment stole a lease")
	_check(rival.cancel_shutter(other_lease) and rival.finish_render(other_lease, image) == null, "cancelled render was admitted")
	var first: RefCounted = source.finish_render(lease, image)
	if first == null:
		_check(false, "issuing adapter could not finish its still-owned lease")
		return
	var snapshot: Dictionary = first.snapshot()
	var receipt: Dictionary = snapshot.get("raw", {})
	var m: Dictionary = receipt.get("metadata", {})
	var original_png: PackedByteArray = receipt.get("png", PackedByteArray()).duplicate()
	_check(snapshot.size() == 7 and snapshot.get("schema") == Captures.SCHEMA \
		and snapshot.get("mission") == "HIST-01" and snapshot.get("contract") == "contract_hist_01" \
		and snapshot.get("variant") == "ordinary" and snapshot.get("assignment_id") == assignment.get("assignment_id") \
		and Start._valid_id(snapshot.get("observation_id")), "wrong committed identity or schema")
	_check(not original_png.is_empty() and m.get("pose") == RawImage.pose_in_enu(pose) \
		and m.get("intended_frontage") == FRONTAGE and m.get("qc_status") == "not_evaluated" \
		and m.get("privacy_status") == "not_evaluated", "raw receipt changed optics, intent or evaluation")
	var assigned_id: String = snapshot.get("observation_id", "")
	_check(not source.cancel_shutter(lease) and source.finish_render(lease, image) == null, "completed lease was reused")

	# Same renderer bytes in another exposure are allowed, not merged into one ID.
	var next: RefCounted = sibling.finish_render(sibling.arm_shutter(pose, FRONTAGE), image)
	_check(next != null, "reopened committed assignment could not acquire a new exposure")
	if next != null:
		var second: Dictionary = next.snapshot()
		_check(second.assignment_id == assignment.assignment_id and second.observation_id != assigned_id \
			and second.raw.png == original_png and second.raw.metadata.png_sha256 == m.get("png_sha256"),
			"identical PNGs were conflated into one exposure")
	var invalid: RefCounted = source.arm_shutter(pose, FRONTAGE)
	_check(source.finish_render(invalid, Image.new()) == null and source.finish_render(invalid, image) == null,
		"failed frame did not consume its lease")

	var old_vault := root.path_join("old-vault")
	_check(Store.offload([snapshot], old_vault) == {"status": "invalid"} \
		and Store.offload([receipt], old_vault) == {"status": "invalid"} \
		and not DirAccess.dir_exists_absolute(old_vault), "assigned record fell through to the scouting vault")
	var free := RawImage.from_render(image, pose, FRONTAGE, 100, "hist01-capture-0001", 1)
	_check(free.metadata().png_sha256 == m.get("png_sha256") \
		and free.metadata().capture_id != m.get("capture_id") \
		and source.finish_render(lease, free.decoded_image()) == null, "scout raster could reuse a past lease")
	var protected_free := Store.offload([free.snapshot()], old_vault)
	var restored := Store.load_slot(1, old_vault)
	_check(protected_free.get("status") == "protected" and restored.get("status") == "verified" \
		and Store.offload([snapshot, free.snapshot()], old_vault) == {"status": "invalid"} \
		and Store.load_slot(1, old_vault) == restored and Store.slots(old_vault) == [1],
		"existing verified Scout copy changed or mixed with assigned evidence")

	image.fill(Color.BLUE)
	snapshot.assignment_id = "changed"
	snapshot.raw.metadata.pose.origin_enu_m[0] = -123.0
	snapshot.raw.png[0] = 0
	var reread: Dictionary = first.snapshot()
	_check(reread.assignment_id == assignment.assignment_id and reread.observation_id == assigned_id \
		and reread.raw.metadata.pose == RawImage.pose_in_enu(pose) and reread.raw.png == original_png,
		"input image or returned snapshot mutated the observation")


func _test_reread(root: String, slot: RefCounted, source: RefCounted) -> void:
	var path := root.path_join("ordinary").path_join(Start.COMMITTED)
	var pose := RawImage.optical_pose(Vector3.ZERO)
	var original := FileAccess.get_file_as_string(path)
	var rebuilt: Variant = JSON.parse_string(original)
	if not rebuilt is Dictionary:
		_check(false, "setup: missing committed record")
		return
	var image := _image()
	var lease: RefCounted = source.arm_shutter(pose, FRONTAGE)
	_check(lease != null and _write(path, "{}") and source.finish_render(lease, image) == null \
		and source.arm_shutter(pose, FRONTAGE) == null and Captures.open(slot) == null, "corrupted committed state not reread")
	_check(_write(path, original) and source.finish_render(lease, image) == null, "restoring identity revived discarded lease")
	var next: RefCounted = source.arm_shutter(pose, FRONTAGE)
	rebuilt.assignment_id = "0123456789abcdef0123456789abcdef"
	_check(next != null and _write(path, JSON.stringify(rebuilt)) and slot.inspect().get("outcome") == "active" \
		and source.finish_render(next, image) == null and source.arm_shutter(pose, FRONTAGE) == null, "replaced active identity admitted")
	_check(_write(path, original), "setup: restore original scratch record")


func _image() -> Image:
	var image := Image.create(RawImage.IMAGE_SIZE.x, RawImage.IMAGE_SIZE.y, false, Image.FORMAT_RGB8)
	image.fill(Color(0.36, 0.24, 0.13))
	image.set_pixel(20, 20, Color.WHITE)
	return image


func _write(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	return file != null and file.store_string(text)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures.append(message)
