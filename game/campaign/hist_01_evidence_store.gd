extends RefCounted
## Local raw-photo custody only. A protected copy is not encryption, QC,
## an upload to a server, a campaign save or a deliverable.

const Roll := preload("res://campaign/hist_01_capture_roll.gd")
const Sensor := preload("res://campaign/hist_01_raw_image.gd")
const Route := preload("res://campaign/hist_01_frontages.gd")
const VAULT := "user://hist01-protected-raw-v1"
const MAX_BATCHES := 8
const MAX_BATCH_BYTES := Roll.MAX_PNG_BYTES + 1024 * 1024
const MAX_PHOTO_BYTES := 1024 * 1024
const SCHEMA := "gsa-ota-hist01-protected-raw/1"
const PNG_HEADER := [137, 80, 78, 71, 13, 10, 26, 10]
const PNG_END := [0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130]


# Two recent decode verdicts, sharing the same bounded byte budget.
# Batch and image SHA and metadata checks still run at every reopen;
# reuse needs literal previously decoded PNG bytes at the same index.
class GalleryDecodeMemo:
	const LIMIT := 4 * 1024 * 1024
	var _digest := ""
	var _pngs: Array[PackedByteArray] = []
	var _current_size := 0
	var _current_count := 0
	var _earlier_digest := ""
	var _earlier_size := 0
	var _earlier_count := 0
	var _earlier: Array[PackedByteArray] = []

	func clear() -> void:
		_digest = ""
		_pngs.clear()
		_current_size = 0
		_current_count = 0
		_earlier_digest = ""
		_earlier_size = 0
		_earlier_count = 0
		_earlier.clear()

	func _for_copy(digest: String, count: int) -> Array[PackedByteArray]:
		if digest == _digest and count == _current_count:
			return _pngs
		if digest == _earlier_digest and count == _earlier_count:
			return _earlier
		return []

	# A verified batch larger than the memo's byte budget can still
	# retain a literal prefix. Never reuse a verdict for omitted bytes.
	func _remember(digest: String, records: Array) -> void:
		var prefix: Array[PackedByteArray] = []
		var total := 0
		for i in records.size():
			var entry: Dictionary = records[i]
			if entry.png.size() > LIMIT - total:
				break
			total += entry.png.size()
			# PackedByteArray aliases are mutable in GDScript. Never let
			# a caller's returned record rewrite the previous decode witness.
			# Reuse our detached bytes only at exact same-index equality.
			if i < _pngs.size() and _pngs[i] == entry.png:
				prefix.append(_pngs[i])
			elif i < _earlier.size() and _earlier[i] == entry.png:
				prefix.append(_earlier[i])
			else:
				prefix.append(entry.png.duplicate())
		if prefix.is_empty():
			clear()
			return
		if digest != _digest:
			if total + _current_size <= LIMIT:
				_earlier_digest = _digest
				_earlier_size = _current_size
				_earlier_count = _current_count
				_earlier = _pngs
			else:
				_earlier_digest = ""
				_earlier_size = 0
				_earlier_count = 0
				_earlier = []
		elif total + _earlier_size > LIMIT:
			_earlier_digest = ""
			_earlier_size = 0
			_earlier_count = 0
			_earlier = []
		_pngs = prefix
		_digest = digest
		_current_size = total
		_current_count = records.size()


static func offload(records: Array, root: String = VAULT, memo: GalleryDecodeMemo = null) -> Dictionary:
	if records.is_empty():
		return {"status": "empty"}
	# A retry or append-only roll may contain the same PNGs as an already
	# verified local copy. Reuse only the decoder verdict at exact byte
	# equality; hash and validate every record, and verify disk independently.
	var prior: Array[PackedByteArray] = []
	if memo != null:
		prior = memo._pngs
	if not _valid_records(records, [], true, prior):
		return {"status": "invalid"}
	var bytes := var_to_bytes({"schema": SCHEMA, "records": records})
	if bytes.size() > MAX_BATCH_BYTES:
		return {"status": "invalid"}
	var digest := _sha256(bytes)
	if digest.is_empty():
		return {"status": "invalid"}
	var folder := ProjectSettings.globalize_path(root)
	if not DirAccess.dir_exists_absolute(folder) and DirAccess.make_dir_recursive_absolute(folder) != OK:
		return {"status": "write_failed"}
	var stage := folder.path_join(".incoming")
	# One exclusive staging directory bounds disk usage even after interruption.
	# Its presence does not make a batch visible to the office.
	if DirAccess.make_dir_absolute(stage) != OK:
		return {"status": "interrupted_or_busy"}
	var result := _commit(folder, stage, bytes, digest)
	var staged_file := stage.path_join(_payload_name(digest))
	if FileAccess.file_exists(staged_file):
		DirAccess.remove_absolute(staged_file)
	if DirAccess.dir_exists_absolute(stage):
		DirAccess.remove_absolute(stage)
	# These exact PNGs were fully validated above and the successful
	# staged write (or matching prior copy) was read back byte for byte.
	# Only remember bounded decode verdicts. The gallery still reads
	# the archive again, checks its digest and each record, and decodes
	# the first image for the fresh view.
	if memo != null and result.status in ["protected", "already_protected"]:
		memo._remember(digest, records)
	return result


static func slots(root: String = VAULT) -> Array[int]:
	var known: Array[int] = []
	var folder := ProjectSettings.globalize_path(root)
	for slot in range(1, MAX_BATCHES + 1):
		if DirAccess.dir_exists_absolute(_slot_path(folder, slot)):
			known.append(slot)
	return known


static func load_slot(slot: int, root: String = VAULT, keep_first_image: bool = false, memo: GalleryDecodeMemo = null) -> Dictionary:
	if slot < 1 or slot > MAX_BATCHES:
		return {"status": "missing"}
	var folder := _slot_path(ProjectSettings.globalize_path(root), slot)
	if not DirAccess.dir_exists_absolute(folder):
		return {"status": "missing"}
	return _read(folder, keep_first_image, memo)


static func _commit(folder: String, stage: String, bytes: PackedByteArray, digest: String) -> Dictionary:
	var free := 0
	for slot in range(1, MAX_BATCHES + 1):
		var dest := _slot_path(folder, slot)
		if DirAccess.dir_exists_absolute(dest):
			if FileAccess.file_exists(dest.path_join(_payload_name(digest))):
				if _same_protected_payload(dest, _payload_name(digest), bytes):
					return {"status": "already_protected", "slot": slot}
				return {"status": "protected_copy_unreadable"}
		elif free == 0 and not FileAccess.file_exists(dest):
			free = slot
	if free == 0:
		return {"status": "full"}
	var writer := FileAccess.open(stage.path_join(_payload_name(digest)), FileAccess.WRITE)
	if writer == null:
		return {"status": "write_failed"}
	writer.store_buffer(bytes)
	writer.flush()
	var error := writer.get_error()
	writer.close()
	# The source has passed full record validation and serialization. Do
	# not publish unless every staged byte is identical. Gallery reads
	# still check the digest and validate each record independently.
	if error != OK or not _same_protected_payload(stage, _payload_name(digest), bytes):
		return {"status": "write_failed"}
	var target := _slot_path(folder, free)
	if DirAccess.dir_exists_absolute(target) or FileAccess.file_exists(target) \
			or DirAccess.rename_absolute(stage, target) != OK:
		return {"status": "write_failed"}
	return {"status": "protected", "slot": free}


# Called only with the exact serialized bytes just validated and hashed
# by this offload attempt. Verify the single published file without
# deserializing or decoding the very same PNGs again.
static func _same_protected_payload(folder: String, name: String, verified: PackedByteArray) -> bool:
	var names := DirAccess.get_files_at(folder)
	if names.size() != 1 or names[0] != name:
		return false
	var stream := FileAccess.open(folder.path_join(name), FileAccess.READ)
	if stream == null or stream.get_length() != verified.size():
		return false
	return stream.get_buffer(verified.size()) == verified


static func _read(folder: String, keep_first_image: bool = false, memo: GalleryDecodeMemo = null) -> Dictionary:
	var names := DirAccess.get_files_at(folder)
	if names.size() != 1:
		return {"status": "corrupt"}
	var name := names[0]
	if not name.begins_with("raw-") or not name.ends_with(".bin"):
		return {"status": "corrupt"}
	var expected := name.substr(4, name.length() - 8)
	if expected.length() != 64 or not expected.is_valid_hex_number():
		return {"status": "corrupt"}
	var stream := FileAccess.open(folder.path_join(name), FileAccess.READ)
	if stream == null:
		return {"status": "corrupt"}
	var length := stream.get_length()
	if length <= 0 or length > MAX_BATCH_BYTES:
		stream.close()
		return {"status": "corrupt"}
	var bytes := stream.get_buffer(length)
	stream.close()
	if bytes.size() != length or _sha256(bytes) != expected:
		return {"status": "corrupt"}
	# bytes_to_var does not permit object deserialization. All values are
	# data for this versioned store; never instantiate scripts from custody.
	var body: Variant = bytes_to_var(bytes)
	if not body is Dictionary or body.get("schema") != SCHEMA or not body.get("records") is Array:
		return {"status": "corrupt"}
	# Requested first-photo pixels belong to this one read and never leave
	# it unless the full archive and every record passed validation.
	var first: Array[Image] = []
	if keep_first_image:
		first.resize(1)
	var prior: Array[PackedByteArray] = []
	if keep_first_image and memo != null:
		prior = memo._for_copy(expected, body.records.size())
		if prior.is_empty():
			# Distinct append-only copies can share their verified PNG prefix.
			# Reuse only the literal stream at the same index, exactly as offload.
			# The first image, each claimed hash, every metadata field and
			# the independently read outer archive are still checked anew.
			prior = memo._pngs
	if not _valid_records(body.records, first, false, prior):
		return {"status": "corrupt"}
	if keep_first_image and memo != null:
		memo._remember(expected, body.records)
	var result := {"status": "verified", "digest": expected, "records": body.records}
	if keep_first_image:
		result.first_image = first[0]
	return result


static func _valid_records(records: Array, first: Array[Image] = [],
		allow_offload_workers := false,
		prior_decoded: Array[PackedByteArray] = []) -> bool:
	if records.is_empty() or records.size() > Roll.MAX_CAPTURES:
		return false
	var payload_bytes := 0
	var session: Variant = null
	var previous := -1
	# Literal byte sequences already hashed or queued for verification in
	# this read. Scheduled digest claims are not accepted before worker completion.
	var hashed_pngs: Dictionary[String, PackedByteArray] = {}
	# Only the gallery and a fresh offload can request workers.
	# Other independent reads retain the single-decoder path.
	var parallel := (allow_offload_workers or not first.is_empty()) and records.size() >= 8 \
		and Thread.is_main_thread() and _can_split_gallery_decode()
	# A full-size first offload can combine its independent digest and decode
	# work on the same existing two-worker budget as gallery reopen. Keep
	# smaller offloads and prior-prefix retries on the previous path.
	var parallel_hash := parallel and (not first.is_empty() or (allow_offload_workers \
		and records.size() >= 64 and prior_decoded.is_empty()))
	var candidates: Array[PackedByteArray] = []
	var hash_candidates: Array[Dictionary] = []
	for i in records.size():
		var entry: Variant = records[i]
		if not entry is Dictionary or not entry.get("metadata") is Dictionary \
				or not entry.get("png") is PackedByteArray:
			return false
		var m: Dictionary = entry.metadata
		var png: PackedByteArray = entry.png
		payload_bytes += png.size()
		if payload_bytes > Roll.MAX_PNG_BYTES:
			return false
		var image_digest: String
		var claimed: Variant = m.get("png_sha256")
		if claimed is String and hashed_pngs.has(claimed) and png == hashed_pngs[claimed]:
			image_digest = claimed
		else:
			var first_needed := i == 0 and not first.is_empty()
			var already_decoded := not first_needed and i < prior_decoded.size() and png == prior_decoded[i]
			if parallel_hash:
				# Queue the exact bytes and claimed fingerprint. Every distinct
				# scheduled byte sequence is still hashed, even when its decoder
				# verdict may be reused. No success is returned before all jobs.
				if not claimed is String or claimed.is_empty():
					return false
				hash_candidates.append({"png": png, "claimed": claimed, "decode": not already_decoded,
					"first": first_needed})
				image_digest = claimed
				hashed_pngs[claimed] = png
			else:
				if not already_decoded and parallel:
					candidates.append(png)
				elif not already_decoded:
					var pixels := _verified_png_image(png)
					if pixels == null:
						return false
					if i == 0 and not first.is_empty():
						first[0] = pixels
				image_digest = _sha256(png)
				if not image_digest.is_empty() and claimed == image_digest:
					hashed_pngs[image_digest] = png
		if m.get("schema") != "gsa-ota-hist01-raw-image/2" or m.get("contract_id") != "contract_hist_01" \
				or m.get("camera_profile") != Sensor.PROFILE or m.get("intrinsics_px") != Sensor.optics() \
				or not _valid_pose(m.get("pose")) or m.get("png_sha256") != image_digest \
				or m.get("capture_id") != ("hist01-capture-%04d" % (i + 1)) \
				or not _known_frontage(m.get("intended_frontage")) or m.get("qc_status") != "not_evaluated" \
				or m.get("privacy_status") != "not_evaluated" \
				or m.get("source") != "simulation_scene_renderer" \
				or m.get("pose_provenance") != "ideal_simulation_mount_not_a_gnss_measurement":
			return false
		if not m.get("trigger_monotonic_usec") is int or not m.get("session_started_monotonic_usec") is int:
			return false
		if i == 0:
			session = m.session_started_monotonic_usec
		if m.session_started_monotonic_usec != session or m.trigger_monotonic_usec < maxi(session, previous):
			return false
		previous = m.trigger_monotonic_usec
	if parallel_hash:
		return _check_hash_and_decode(hash_candidates, first)
	return not parallel or _check_distinct_images(candidates, first)


static func _can_split_gallery_decode() -> bool:
	if OS.has_feature("web") or OS.get_processor_count() < 2:
		return false
	if not OS.has_feature("linux"):
		return true
	# Godot reports system CPUs, which can exceed this Linux thread's
	# allowed CPUs. In that case two decoder tasks add work without overlap.
	var status := FileAccess.open("/proc/thread-self/status", FileAccess.READ)
	if status == null:
		return false
	return _has_multiple_allowed_cpus(status.get_buffer(4096).get_string_from_ascii())


static func _has_multiple_allowed_cpus(status: String) -> bool:
	var label := "Cpus_allowed_list:"
	for line in status.split("\n"):
		if not line.begins_with(label):
			continue
		var count := 0
		var previous := -1
		for span in line.trim_prefix(label).strip_edges().split(","):
			var ends := span.split("-")
			if ends.size() > 2 or not ends[0].is_valid_int() or not ends[-1].is_valid_int():
				return false
			var lo := int(ends[0])
			var hi := int(ends[-1])
			if lo <= previous or hi < lo:
				return false
			previous = hi
			count += mini(hi - lo, 1) + 1
		return count >= 2
	return false


static func _check_distinct_images(candidates: Array[PackedByteArray], first: Array[Image]) -> bool:
	# Validate every distinct candidate exactly once. Workers hold only
	# two transient decoded images; publish only the first with a verified
	# archive, never change the original PNGs or promote unvalidated data.
	if candidates.is_empty():
		# An offload can have a prior exact verdict for every photo. A
		# gallery read must still decode a fresh first image.
		return first.is_empty()
	if candidates.size() < 4:
		for i in candidates.size():
			var pixels := _verified_png_image(candidates[i])
			if pixels == null:
				return false
			if i == 0 and not first.is_empty():
				first[0] = pixels
		return first.is_empty() or first[0] != null
	var accepted: Array[bool] = []
	accepted.resize(candidates.size())
	var keep_first := not first.is_empty()
	var first_pixels: Array[Image] = [null]
	var verify := func(i: int) -> void:
		var pixels := _verified_png_image(candidates[i])
		accepted[i] = pixels != null
		if i == 0 and keep_first:
			first_pixels[0] = pixels
	var job := WorkerThreadPool.add_group_task(verify, candidates.size(), 2)
	WorkerThreadPool.wait_for_group_task_completion(job)
	if false in accepted:
		return false
	if keep_first:
		first[0] = first_pixels[0]
		return first[0] != null
	return true


static func _check_hash_and_decode(candidates: Array[Dictionary], first: Array[Image]) -> bool:
	# Hash each independent candidate on the same two-worker budget as
	# its decode. Only a fresh first image can be returned to the gallery.
	if candidates.is_empty():
		return first.is_empty()
	var accepted: Array[bool] = []
	accepted.resize(candidates.size())
	var first_pixels: Array[Image] = [null]
	var verify := func(i: int) -> void:
		var row: Dictionary = candidates[i]
		if _sha256(row.png) != row.claimed:
			accepted[i] = false
			return
		if row.decode:
			var pixels := _verified_png_image(row.png)
			accepted[i] = pixels != null
			if row.first:
				first_pixels[0] = pixels
		else:
			accepted[i] = true
	if candidates.size() < 4:
		for i in candidates.size():
			verify.call(i)
	else:
		var job := WorkerThreadPool.add_group_task(verify, candidates.size(), 2)
		WorkerThreadPool.wait_for_group_task_completion(job)
	if false in accepted:
		return false
	if not first.is_empty():
		first[0] = first_pixels[0]
		return first[0] != null
	return true


static func _known_frontage(candidate: Variant) -> bool:
	for frontage: Array in Route.FRONTAGES:
		if frontage[0] == candidate:
			return true
	return false


static func _valid_pose(pose: Variant) -> bool:
	if not pose is Dictionary:
		return false
	for key: String in ["origin_enu_m", "right_enu", "down_enu", "forward_enu"]:
		var axis: Variant = pose.get(key)
		if not axis is Array or axis.size() != 3:
			return false
		for value: Variant in axis:
			if not (value is int or value is float) or not is_finite(float(value)):
				return false
	return true


static func _verified_png_image(png: PackedByteArray) -> Image:
	if png.size() < 45 or png.size() > MAX_PHOTO_BYTES or Array(png.slice(0, 8)) != PNG_HEADER \
			or Array(png.slice(png.size() - 12)) != PNG_END:
		return null
	var dimensions := Vector2i((png[16] << 24) | (png[17] << 16) | (png[18] << 8) | png[19],
		(png[20] << 24) | (png[21] << 16) | (png[22] << 8) | png[23])
	if dimensions != Sensor.IMAGE_SIZE:
		return null
	var image := Image.new()
	return image if image.load_png_from_buffer(png) == OK and image.get_size() == Sensor.IMAGE_SIZE else null


static func _sha256(bytes: PackedByteArray) -> String:
	var digest := HashingContext.new()
	if digest.start(HashingContext.HASH_SHA256) != OK or digest.update(bytes) != OK:
		return ""
	return digest.finish().hex_encode()


static func _slot_path(folder: String, slot: int) -> String:
	return folder.path_join("batch-%02d" % slot)


static func _payload_name(digest: String) -> String:
	return "raw-%s.bin" % digest
