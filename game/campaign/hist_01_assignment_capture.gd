extends RefCounted
## In-memory provenance for a future assigned renderer only. The caller owns
## the fresh viewport request/readback; this does not authenticate image pixels
## or accept any serialized raw, envelope or archive as evidence.

const Start := preload("res://campaign/hist_01_assignment_start.gd")
const Route := preload("res://campaign/hist_01_frontages.gd")
const RawImage := preload("res://campaign/hist_01_raw_image.gd")
const SCHEMA := "gsa-ota-hist01-assignment-capture/1"

var _slot: Start
var _assignment: Dictionary
var _session_usec: int
var _lease: RefCounted
var _pose: Transform3D
var _frontage: String
var _trigger_usec: int


class Observation extends RefCounted:
	var _identity: Dictionary
	var _raw: RawImage

	func snapshot() -> Dictionary:
		var result := _identity.duplicate(true)
		result["raw"] = _raw.snapshot()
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
	observation._identity = {
		"schema": SCHEMA,
		"mission": _assignment.mission,
		"contract": _assignment.contract,
		"variant": _assignment.variant,
		"assignment_id": _assignment.assignment_id,
		"observation_id": observation_id,
	}
	observation._raw = raw
	return observation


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
