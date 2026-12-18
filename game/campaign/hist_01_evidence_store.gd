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


static func offload(records: Array, root: String = VAULT) -> Dictionary:
	if records.is_empty():
		return {"status": "empty"}
	if not _valid_records(records):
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
	var result := _commit(folder, stage, bytes, digest, records)
	var staged_file := stage.path_join(_payload_name(digest))
	if FileAccess.file_exists(staged_file):
		DirAccess.remove_absolute(staged_file)
	if DirAccess.dir_exists_absolute(stage):
		DirAccess.remove_absolute(stage)
	return result


static func slots(root: String = VAULT) -> Array[int]:
	var known: Array[int] = []
	var folder := ProjectSettings.globalize_path(root)
	for slot in range(1, MAX_BATCHES + 1):
		if DirAccess.dir_exists_absolute(_slot_path(folder, slot)):
			known.append(slot)
	return known


static func load_slot(slot: int, root: String = VAULT, keep_first_image: bool = false) -> Dictionary:
	if slot < 1 or slot > MAX_BATCHES:
		return {"status": "missing"}
	var folder := _slot_path(ProjectSettings.globalize_path(root), slot)
	if not DirAccess.dir_exists_absolute(folder):
		return {"status": "missing"}
	return _read(folder, [], keep_first_image)


static func _commit(folder: String, stage: String, bytes: PackedByteArray, digest: String, validated: Array) -> Dictionary:
	var free := 0
	for slot in range(1, MAX_BATCHES + 1):
		var dest := _slot_path(folder, slot)
		if DirAccess.dir_exists_absolute(dest):
			if FileAccess.file_exists(dest.path_join(_payload_name(digest))):
				var present := _read(dest)
				if present.status == "verified" and present.digest == digest:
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
	var written := _read(stage, validated)
	if error != OK or written.status != "verified" or written.digest != digest:
		return {"status": "write_failed"}
	var target := _slot_path(folder, free)
	if DirAccess.dir_exists_absolute(target) or FileAccess.file_exists(target) \
			or DirAccess.rename_absolute(stage, target) != OK:
		return {"status": "write_failed"}
	return {"status": "protected", "slot": free}


static func _read(folder: String, validated: Array = [], keep_first_image: bool = false) -> Dictionary:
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
	if not _valid_records(body.records, validated, first):
		return {"status": "corrupt"}
	var result := {"status": "verified", "digest": expected, "records": body.records}
	if keep_first_image:
		result.first_image = first[0]
	return result


static func _valid_records(records: Array, validated: Array = [], first: Array[Image] = []) -> bool:
	if records.is_empty() or records.size() > Roll.MAX_CAPTURES \
			or (not validated.is_empty() and records.size() != validated.size()):
		return false
	var payload_bytes := 0
	var session: Variant = null
	var previous := -1
	# References to fully checked bytes from this one read. Never keep an
	# approval across batch reads, or trust a metadata digest on its own.
	var verified_pngs: Dictionary[String, PackedByteArray] = {}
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
		if validated.is_empty():
			var claimed: Variant = m.get("png_sha256")
			if claimed is String and verified_pngs.has(claimed) and png == verified_pngs[claimed]:
				image_digest = claimed
			else:
				var pixels := _verified_png_image(png)
				if pixels == null:
					return false
				if i == 0 and not first.is_empty():
					first[0] = pixels
				image_digest = _sha256(png)
				if not image_digest.is_empty() and claimed == image_digest:
					verified_pngs[image_digest] = png
		else:
			# Only the immediate staged read receives the already verified
			# source. Require exact PNG bytes, not just a matching hash.
			if png != validated[i].png:
				return false
			image_digest = validated[i].metadata.png_sha256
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
