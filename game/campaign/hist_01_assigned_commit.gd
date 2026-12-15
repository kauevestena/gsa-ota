extends RefCounted
## Disposable single-artifact proof. Publication and its registration receipt
## have one authority: a verified terminal file in the exact active namespace.

const Start := preload("res://campaign/hist_01_assignment_start.gd")
const Captures := preload("res://campaign/hist_01_assignment_capture.gd")
const Raw := preload("res://campaign/hist_01_raw_image.gd")
const Route := preload("res://campaign/hist_01_frontages.gd")
const TERMINAL := "registered.bin"
const STAGE := ".unpublished"
const MAGIC := "ota-hist01-assigned-commit/1\n"
const DIGEST_BYTES := 64
const MAX_FILE_BYTES := Captures.MAX_PENDING_PNG_BYTES + 512 * 1024


static func commit(slot: Start, pending: Captures.PendingBatch, storage: DirAccess) -> Dictionary:
	var active := _active(slot)
	if active.is_empty() or pending == null or not pending._from_active_issuer(active):
		return {"outcome": "not_eligible"}
	var root := _root(storage)
	if root.is_empty():
		return {"outcome": "invalid_root"}
	var payload := pending.snapshot()
	if _observation_ids(payload, active).is_empty():
		return {"outcome": "invalid_pending"}
	var body := var_to_bytes(payload)
	var digest := _digest(body)
	if digest.is_empty() or body.size() + MAGIC.length() + DIGEST_BYTES > MAX_FILE_BYTES:
		return {"outcome": "invalid_pending"}

	var folder := root.path_join(active.assignment_id)
	var known := _namespace(root, active.assignment_id)
	if known != "available":
		return _repeat(known, folder, slot, active, body)
	if DirAccess.make_dir_absolute(folder) != OK:
		known = _namespace(root, active.assignment_id)
		return {"outcome": "write_failed"} if known == "available" else _repeat(known, folder, slot, active, body)

	var staging := folder.path_join(STAGE)
	var file := FileAccess.open(staging, FileAccess.WRITE)
	if file == null:
		return {"outcome": "write_failed"}
	var wrote := file.store_string(MAGIC + digest) and file.store_buffer(body)
	file.flush()
	var error := file.get_error()
	file.close()
	if not wrote or error != OK or _read(staging, active).get("body") != body:
		return {"outcome": "write_failed"}
	if _active(slot) != active:
		return {"outcome": "not_eligible"}
	# Only the non-recursive mkdir winner can write this namespace. A failure
	# deliberately leaves it reserved; there is no cleanup or takeover.
	if DirAccess.rename_absolute(staging, folder.path_join(TERMINAL)) != OK:
		return {"outcome": "write_failed"}
	return _read_terminal(folder, slot, active, "protected")


static func inspect(slot: Start, storage: DirAccess) -> Dictionary:
	var active := _active(slot)
	if active.is_empty():
		return {"outcome": "not_eligible"}
	var root := _root(storage)
	if root.is_empty():
		return {"outcome": "invalid_root"}
	var state := _namespace(root, active.assignment_id)
	if state != "terminal":
		return {"outcome": state}
	return _read_terminal(root.path_join(active.assignment_id), slot, active, "protected")


static func _repeat(state: String, folder: String, slot: Start, active: Dictionary, body: PackedByteArray) -> Dictionary:
	if state != "terminal":
		return {"outcome": state}
	var committed := _read(folder.path_join(TERMINAL), active)
	if committed.is_empty():
		return {"outcome": "corrupt"}
	if _active(slot) != active:
		return {"outcome": "not_eligible"}
	return _receipt(committed, active, "already_protected") if committed.body == body else {"outcome": "conflict"}


static func _read_terminal(folder: String, slot: Start, active: Dictionary, outcome: String) -> Dictionary:
	var committed := _read(folder.path_join(TERMINAL), active)
	if _active(slot) != active:
		return {"outcome": "not_eligible"}
	return {"outcome": "corrupt"} if committed.is_empty() else _receipt(committed, active, outcome)


static func _receipt(data: Dictionary, active: Dictionary, outcome: String) -> Dictionary:
	return {"outcome": outcome, "registration": {
		"assignment_id": active.assignment_id, "mission": active.mission, "contract": active.contract,
		"variant": active.variant, "batch_id": data.digest, "observation_ids": data.ids,
	}, "payload": data.payload}


static func _active(slot: Start) -> Dictionary:
	if slot == null:
		return {}
	var result: Dictionary = slot.inspect()
	return result.assignment if result.outcome == "active" else {}


static func _root(storage: DirAccess) -> String:
	if storage == null:
		return ""
	var root := storage.get_current_dir().simplify_path().trim_suffix("/")
	var user := ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	var project := ProjectSettings.globalize_path("res://").simplify_path().trim_suffix("/")
	if root.is_empty() or not root.is_absolute_path() or root.get_file().is_empty() \
			or root.get_file().ends_with(":") or root.contains("://") \
			or root == user or root.begins_with(user + "/") \
			or root == project or root.begins_with(project + "/"):
		return ""
	var parent := DirAccess.open(root.get_base_dir())
	return root if parent != null and not parent.is_link(root.get_file()) and parent.dir_exists(root.get_file()) else ""


static func _namespace(root: String, id: String) -> String:
	var parent := DirAccess.open(root)
	if parent == null or parent.is_link(id) or parent.file_exists(id):
		return "corrupt"
	if not parent.dir_exists(id):
		return "available"
	var child := DirAccess.open(root.path_join(id))
	if child == null or child.is_link(TERMINAL) or child.dir_exists(TERMINAL):
		return "corrupt"
	# A staged file is never treated as a publication. A legitimate rename
	# also cannot leave both file names for the same one-shot commit.
	if child.file_exists(TERMINAL):
		return "corrupt" if child.file_exists(STAGE) or child.dir_exists(STAGE) or child.is_link(STAGE) else "terminal"
	return "reserved"


static func _read(path: String, active: Dictionary) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	var prefix_size := MAGIC.length() + DIGEST_BYTES
	if file == null or file.get_length() <= prefix_size or file.get_length() > MAX_FILE_BYTES:
		return {}
	var length := file.get_length() - prefix_size
	var header := file.get_buffer(prefix_size).get_string_from_ascii()
	var body := file.get_buffer(length)
	if not header.begins_with(MAGIC) or body.size() != length or _digest(body) != header.substr(MAGIC.length()):
		return {}
	# Only data variants, re-encoded to reject trailing bytes or duplicate mapping keys.
	var payload: Variant = bytes_to_var(body)
	var ids := _observation_ids(payload, active)
	if ids.is_empty() or var_to_bytes(payload) != body:
		return {}
	return {"body": body, "digest": header.substr(MAGIC.length()), "payload": payload, "ids": ids}


static func _observation_ids(payload: Variant, active: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	if not payload is Dictionary or payload.size() != 7 \
			or payload.get("schema") != Captures.PENDING_SCHEMA or payload.get("state") != "pending_unprotected" \
			or not _matches_assignment(payload, active) or not payload.get("observations") is Array \
			or payload.observations.is_empty() or payload.observations.size() > Captures.MAX_LIVE_OBSERVATIONS:
		return []
	var remaining := Captures.MAX_PENDING_PNG_BYTES
	for row: Variant in payload.observations:
		if not row is Dictionary or row.size() != 7 or row.get("schema") != Captures.SCHEMA \
				or not _matches_assignment(row, active) or not Start._valid_id(row.get("observation_id")) \
				or row.observation_id in ids or not row.get("raw") is Dictionary or row.raw.size() != 2 \
				or not row.raw.get("png") is PackedByteArray or not row.raw.get("metadata") is Dictionary:
			return []
		var png: PackedByteArray = row.raw.png
		if png.size() > remaining or not _valid_png(png, row.raw.metadata, row.observation_id, active.contract):
			return []
		remaining -= png.size()
		ids.append(row.observation_id)
	return ids


static func _matches_assignment(value: Dictionary, active: Dictionary) -> bool:
	for key: String in ["mission", "contract", "variant", "assignment_id"]:
		if value.get(key) != active.get(key):
			return false
	return true


static func _valid_png(png: PackedByteArray, m: Dictionary, id: String, contract: String) -> bool:
	# Bound decoded dimensions before asking the engine to decode an archive.
	if png.size() < 33 or png.slice(0, 8).hex_encode() != "89504e470d0a1a0a" \
			or png.slice(8, 16).hex_encode() != "0000000d49484452" \
			or _png_size(png) != Raw.IMAGE_SIZE \
			or png.slice(png.size() - 12).hex_encode() != "0000000049454e44ae426082" \
			or m.size() != 15 or m.get("schema") != "gsa-ota-hist01-raw-image/2" \
			or m.get("capture_id") != "hist01-assigned-" + id or m.get("contract_id") != contract \
			or m.get("png_sha256") != _digest(png) or m.get("camera_profile") != Raw.PROFILE \
			or m.get("source") != "simulation_scene_renderer" or m.get("weather") != "dry_day" \
			or m.get("pose_provenance") != "ideal_simulation_mount_not_a_gnss_measurement" \
			or m.get("privacy_status") != "not_evaluated" or m.get("qc_status") != "not_evaluated" \
			or m.get("intrinsics_px") != Raw.optics() or not m.get("pose") is Dictionary or m.pose.size() != 4 \
			or not m.get("session_started_monotonic_usec") is int or not m.get("trigger_monotonic_usec") is int \
			or m.session_started_monotonic_usec < 0 or m.trigger_monotonic_usec < m.session_started_monotonic_usec:
		return false
	for axis: String in ["origin_enu_m", "right_enu", "down_enu", "forward_enu"]:
		var values: Variant = m.pose.get(axis)
		if not values is Array or values.size() != 3:
			return false
		for value: Variant in values:
			if not (value is int or value is float) or not is_finite(float(value)):
				return false
	for frontage: Array in Route.FRONTAGES:
		if frontage[0] == m.get("intended_frontage"):
			return Image.new().load_png_from_buffer(png) == OK
	return false


static func _png_size(png: PackedByteArray) -> Vector2i:
	return Vector2i(png[16] << 24 | png[17] << 16 | png[18] << 8 | png[19],
		png[20] << 24 | png[21] << 16 | png[22] << 8 | png[23])


static func _digest(bytes: PackedByteArray) -> String:
	var sha := HashingContext.new()
	return sha.finish().hex_encode() if sha.start(HashingContext.HASH_SHA256) == OK and sha.update(bytes) == OK else ""
