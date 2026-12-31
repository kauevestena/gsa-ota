extends RefCounted
## Pure data/byte validation only. The identity argument is a comparison
## value, not a proof of assignment, shutter, custody, registration or QC.

const DecodeBudget := preload("res://campaign/hist_01_decode_budget.gd")
const Raw := preload("res://campaign/hist_01_raw_image.gd")
const Route := preload("res://campaign/hist_01_frontages.gd")
const OBSERVATION_SCHEMA := "gsa-ota-hist01-assignment-capture/1"
const PENDING_SCHEMA := "gsa-ota-hist01-assignment-pending/1"
const MAX_OBSERVATIONS := 64
const MAX_PNG_BYTES := 24 * 1024 * 1024
const MAX_ENCODED_BYTES := MAX_PNG_BYTES + 512 * 1024


static func encode(payload: Variant, expected: Dictionary, byte_limit: int = MAX_ENCODED_BYTES) -> PackedByteArray:
	if byte_limit <= 0 or _observation_ids(payload, expected).is_empty():
		return PackedByteArray()
	var body := var_to_bytes(payload)
	return body if body.size() <= mini(byte_limit, MAX_ENCODED_BYTES) else PackedByteArray()


static func decode(body: PackedByteArray, expected_digest: String, expected: Dictionary,
		byte_limit: int = MAX_ENCODED_BYTES) -> Dictionary:
	if body.is_empty() or body.size() > mini(byte_limit, MAX_ENCODED_BYTES) \
			or expected_digest.length() != 64 or digest(body) != expected_digest:
		return {}
	# No objects; re-encode to reject trailing bytes or duplicate mapping keys.
	var payload: Variant = bytes_to_var(body)
	var ids := _observation_ids(payload, expected)
	if ids.is_empty() or var_to_bytes(payload) != body:
		return {}
	return {"digest": expected_digest, "payload": payload, "ids": ids}


static func _observation_ids(payload: Variant, active: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	if not _valid_assignment(active) or not payload is Dictionary or payload.size() != 7 \
			or payload.get("schema") != PENDING_SCHEMA or payload.get("state") != "pending_unprotected" \
			or not _matches_assignment(payload, active) or not payload.get("observations") is Array \
			or payload.observations.is_empty() or payload.observations.size() > MAX_OBSERVATIONS:
		return []
	var remaining := MAX_PNG_BYTES
	# Only during this synchronous validation; never retain caller bytes across calls.
	var verified_images: Dictionary[String, PackedByteArray] = {}
	var tasks: Array[Dictionary] = []
	# In the parallel path the dictionary holds queued literal bytes,
	# not successful verdicts. No rows are accepted before every job.
	# All metadata is checked independently, even for equal PNG bytes.
	var parallel: bool = payload.observations.size() >= 16 and Thread.is_main_thread() \
		and _enough_claimed_images(payload.observations) and _decode_budget()
	for row: Variant in payload.observations:
		if not row is Dictionary or row.size() != 7 or row.get("schema") != OBSERVATION_SCHEMA \
				or not _matches_assignment(row, active) or not _valid_id(row.get("observation_id")) \
				or row.observation_id in ids or not row.get("raw") is Dictionary or row.raw.size() != 2 \
				or not row.raw.get("png") is PackedByteArray or not row.raw.get("metadata") is Dictionary:
			return []
		var png: PackedByteArray = row.raw.png
		if png.size() > remaining or not _valid_png(png, row.raw.metadata, row.observation_id, active.contract, verified_images, tasks, parallel):
			return []
		remaining -= png.size()
		ids.append(row.observation_id)
	if parallel and not _verify_tasks(tasks):
		return []
	return ids


static func _valid_assignment(active: Dictionary) -> bool:
	return active.get("mission") == "HIST-01" and active.get("contract") == "contract_hist_01" \
		and active.get("variant") in ["ordinary", "calm"] and _valid_id(active.get("assignment_id"))


static func _valid_id(value: Variant) -> bool:
	if not value is String or value.length() != 32:
		return false
	for digit in value:
		if not digit in "0123456789abcdef":
			return false
	return true


static func _matches_assignment(value: Dictionary, active: Dictionary) -> bool:
	for key: String in ["mission", "contract", "variant", "assignment_id"]:
		if value.get(key) != active.get(key):
			return false
	return true


static func _valid_png(png: PackedByteArray, m: Dictionary, id: String, contract: String, verified: Dictionary[String, PackedByteArray], tasks: Array[Dictionary], parallel: bool) -> bool:
	var claimed: Variant = m.get("png_sha256")
	if not claimed is String:
		return false
	var exact := verified.has(claimed) and verified[claimed] == png
	# Bound decoded dimensions before asking the engine to decode an archive.
	if not exact and (png.size() < 33 or png.slice(0, 8).hex_encode() != "89504e470d0a1a0a" \
			or png.slice(8, 16).hex_encode() != "0000000d49484452" \
			or _png_size(png) != Raw.IMAGE_SIZE \
			or png.slice(png.size() - 12).hex_encode() != "0000000049454e44ae426082" \
			or (not parallel and claimed != digest(png))):
		return false
	if m.size() != 15 or m.get("schema") != "gsa-ota-hist01-raw-image/2" \
			or m.get("capture_id") != "hist01-assigned-" + id or m.get("contract_id") != contract \
			or m.get("camera_profile") != Raw.PROFILE \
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
	# Optical right, down and forward form a proper rotation in ENU.
	# Validate independently of PNG reuse; a fresh hash is not pose evidence.
	var right: Array = m.pose.right_enu
	var down: Array = m.pose.down_enu
	var forward: Array = m.pose.forward_enu
	if not Raw.is_rigid_basis(Basis(Vector3(right[0],right[1],right[2]),
			Vector3(down[0],down[1],down[2]),Vector3(forward[0],forward[1],forward[2]))):
		return false
	for frontage: Array in Route.FRONTAGES:
		if frontage[0] == m.get("intended_frontage"):
			if not exact:
				if parallel:
					tasks.append({"png": png, "claimed": claimed})
				elif Image.new().load_png_from_buffer(png) != OK:
					return false
				verified[claimed] = png
			return true
	return false


# This inexpensive advisory check avoids waking workers (or loading the
# budget helper) for repeated retakes. Claims never constitute proof:
# actual bytes and every piece of metadata are checked independently.
static func _enough_claimed_images(rows: Array) -> bool:
	var claims: Dictionary = {}
	for row: Variant in rows:
		if not row is Dictionary or not row.get("raw") is Dictionary \
				or not row.raw.get("metadata") is Dictionary:
			continue
		var claimed: Variant = row.raw.metadata.get("png_sha256")
		if claimed is String:
			claims[claimed] = true
			if claims.size() >= 8:
				return true
	return false


# Apply the existing Gallery decoder's hardware/affinity check at the
# same two-worker budget. Do not run concurrent image jobs on a single
# allowed CPU, HTML5 or a caller which is already a worker.
static func _decode_budget() -> bool:
	return DecodeBudget.can_split()


static func _verify_tasks(tasks: Array[Dictionary]) -> bool:
	var accepted: Array[bool] = []
	accepted.resize(tasks.size())
	var check := func(i: int) -> void:
		var row: Dictionary = tasks[i]
		# Only two transient decoded images; no output image or caller data
		# is cached by this synchronous check.
		accepted[i] = digest(row.png) == row.claimed and Image.new().load_png_from_buffer(row.png) == OK
	if tasks.size() < 8:
		for i in tasks.size():
			check.call(i)
	else:
		var group := WorkerThreadPool.add_group_task(check,tasks.size(),2)
		WorkerThreadPool.wait_for_group_task_completion(group)
	return not false in accepted


static func _png_size(png: PackedByteArray) -> Vector2i:
	return Vector2i(png[16] << 24 | png[17] << 16 | png[18] << 8 | png[19],
		png[20] << 24 | png[21] << 16 | png[22] << 8 | png[23])


static func digest(bytes: PackedByteArray) -> String:
	var sha := HashingContext.new()
	return sha.finish().hex_encode() if sha.start(HashingContext.HASH_SHA256) == OK and sha.update(bytes) == OK else ""
