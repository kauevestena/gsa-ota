extends RefCounted
## In-memory provenance for a future assigned renderer only. The caller owns
## the fresh viewport request/readback; this does not authenticate image pixels
## or accept any serialized raw, envelope or archive as evidence.

const Start := preload("res://campaign/hist_01_assignment_start.gd")
const Route := preload("res://campaign/hist_01_frontages.gd")
const RawImage := preload("res://campaign/hist_01_raw_image.gd")
const SCHEMA := "gsa-ota-hist01-assignment-capture/1"
const PENDING_SCHEMA := "gsa-ota-hist01-assignment-pending/1"
# Conservative memory ceilings for this isolated seam, not mission criteria.
const MAX_LIVE_OBSERVATIONS := 64
const MAX_PENDING_PNG_BYTES := 24 * 1024 * 1024

var _slot: Start
var _assignment: Dictionary
var _session_usec: int
var _lease: RefCounted
var _pose: Transform3D
var _frontage: String
var _trigger_usec: int
var _issued: Dictionary = {}
var _pending_origin := RefCounted.new()


class Observation extends RefCounted:
	var _identity: Dictionary
	var _raw: RawImage

	func snapshot() -> Dictionary:
		var result := _identity.duplicate(true)
		result["raw"] = _raw.snapshot()
		return result


class PendingBatch extends RefCounted:
	var _header: Dictionary
	var _observations: Array[Dictionary]
	var _issuer: WeakRef
	var _origin: RefCounted

	func _from_active_issuer(active: Dictionary) -> bool:
		var issuer: Variant = _issuer.get_ref() if _issuer != null else null
		return issuer != null and _origin == issuer._pending_origin \
			and issuer._assignment == active and issuer._same_active_assignment()

	func snapshot() -> Dictionary:
		var result := _header.duplicate(true)
		var observations: Array[Dictionary] = []
		for original in _observations:
			var entry := original.duplicate()
			entry["raw"] = {
				"metadata": original.raw.metadata.duplicate(true),
				"png": original.raw.png.duplicate(),
			}
			observations.append(entry)
		result["observations"] = observations
		return result


static func open(slot: Start) -> RefCounted:
	if slot == null:
		return null
	var committed: Dictionary = slot.inspect()
	if committed.outcome != "active":
		return null
	var source := new()
	source._slot = slot
	source._assignment = committed.assignment
	source._session_usec = Time.get_ticks_usec()
	return source


func arm_shutter(pose: Transform3D, intended_frontage: String) -> RefCounted:
	if _lease != null or not pose.is_finite() or not _known_frontage(intended_frontage) \
			or not _same_active_assignment():
		return null
	# Weak ownership does not keep a second live roll. Bound bookkeeping even
	# when a caller deliberately retains all its observations.
	_forget_released()
	if _issued.size() >= MAX_LIVE_OBSERVATIONS:
		return null
	# The opaque handle has no caller-settable assignment or metadata. It is
	# issued before the viewport draw and accepted only by this exact adapter.
	_lease = RefCounted.new()
	_pose = pose
	_frontage = intended_frontage
	_trigger_usec = Time.get_ticks_usec()
	return _lease


func cancel_shutter(lease: RefCounted) -> bool:
	if lease == null or lease != _lease:
		return false
	_lease = null
	return true


func finish_render(lease: RefCounted, frame: Image) -> RefCounted:
	# Consume even on failure: a later or unrelated frame cannot reuse a shutter.
	if not cancel_shutter(lease) or not _same_active_assignment():
		return null
	var random := Crypto.new().generate_random_bytes(16)
	if random.size() != 16:
		return null
	var observation_id := random.hex_encode()
	var raw := RawImage.from_render(frame, _pose, _frontage, _trigger_usec,
		"hist01-assigned-" + observation_id, _session_usec)
	if raw == null:
		return null
	var observation := Observation.new()
	observation._identity = _observation_identity(observation_id)
	observation._raw = raw
	_issued[observation.get_instance_id()] = {
		"object": weakref(observation), "raw": weakref(raw),
		"observation_id": observation_id, "metadata": raw.metadata(),
	}
	return observation


func prepare_pending_batch(selection: Array) -> RefCounted:
	if selection.is_empty() or selection.size() > MAX_LIVE_OBSERVATIONS or not _same_active_assignment():
		return null
	var seen := {}
	var snapshots: Array[Dictionary] = []
	var remaining := MAX_PENDING_PNG_BYTES
	for chosen: Variant in selection:
		if not chosen is Observation:
			return null
		var issued: Dictionary = _issued.get(chosen.get_instance_id(), {})
		if issued.is_empty() or issued.object.get_ref() != chosen or chosen._raw == null \
				or issued.raw.get_ref() != chosen._raw:
			return null
		var id: String = issued.observation_id
		if seen.has(id) or chosen._identity != _observation_identity(id):
			return null
		var size: int = chosen._raw.png_size()
		if size <= 0 or size > remaining:
			return null
		var entry: Dictionary = chosen.snapshot()
		if entry.raw.metadata != issued.metadata \
				or not _matches_digest(entry.raw.png, issued.metadata.png_sha256):
			return null
		seen[id] = true
		remaining -= size
		snapshots.append(entry)
	if not _same_active_assignment():
		return null
	# No source/lease mutation on either path. This is merely the immutable
	# pending selection; publication and registration are explicitly absent.
	var pending := PendingBatch.new()
	pending._issuer = weakref(self)
	pending._origin = _pending_origin
	pending._header = {
		"schema": PENDING_SCHEMA, "state": "pending_unprotected",
		"mission": _assignment.mission, "contract": _assignment.contract,
		"variant": _assignment.variant, "assignment_id": _assignment.assignment_id,
	}
	pending._observations = snapshots
	return pending


func _observation_identity(id: String) -> Dictionary:
	return {
		"schema": SCHEMA, "mission": _assignment.mission, "contract": _assignment.contract,
		"variant": _assignment.variant, "assignment_id": _assignment.assignment_id,
		"observation_id": id,
	}


func _forget_released() -> void:
	for instance_id: int in _issued.keys():
		if _issued[instance_id].object.get_ref() == null:
			_issued.erase(instance_id)


static func _matches_digest(bytes: PackedByteArray, expected: String) -> bool:
	var digest := HashingContext.new()
	return digest.start(HashingContext.HASH_SHA256) == OK and digest.update(bytes) == OK \
		and digest.finish().hex_encode() == expected


func _same_active_assignment() -> bool:
	if _slot == null:
		return false
	var current: Dictionary = _slot.inspect()
	return current.outcome == "active" and current.assignment == _assignment


static func _known_frontage(id: String) -> bool:
	for frontage: Array in Route.FRONTAGES:
		if frontage[0] == id:
			return true
	return false
