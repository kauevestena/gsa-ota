extends RefCounted
## Commits fixture observations and settles a single persistent facade job.
## The host supplies the camera pose and velocity in the level-north scene frame.

signal capture_saved(observation_count: int)

const Capture := preload("res://science/facade_capture.gd")
const Contract := preload("res://science/facade_contract.gd")
const Quality := preload("res://science/facade_qc.gd")
const Save := preload("res://training/survey_save.gd")
const SCENE := {"facade-a": [-3.0, 12.0, 2.0], "facade-b": [0.0, 12.0, 2.0], "facade-c": [3.0, 12.0, 2.0]}
# Separate synthetic check survey; never used to generate images or estimate a point.
const CHECKS := {"facade-a": [-3.0, 12.0, 2.03], "facade-b": [0.0, 12.0, 2.03], "facade-c": [3.0, 12.0, 2.03]}

var _slot: String
var _session := Contract.new()
var _sequence := 0
var _save_blocked := false


func open(slot: String) -> Dictionary:
	_slot = slot
	var stored := Save.load_slot(_slot)
	_save_blocked = stored.is_empty()
	if not _save_blocked:
		_session = stored.session
		_sequence = stored.sequence
	return {"blocked": _save_blocked, "resumed": stored.get("resumed", false)}


func capture(origin: Array, velocity: Array) -> String:
	if _save_blocked:
		return "Save slot unavailable. No capture kept."
	if _session.is_settled():
		return "This contract was already delivered."
	var rollback := _session.capture_rollback()
	var count := 0
	var failures: Array[String] = []
	var now_s := Time.get_unix_time_from_system()
	for feature in Contract.FEATURES:
		var record := Capture.capture("%d-%s" % [_sequence + 1, feature], feature, SCENE[feature],
			origin, velocity, now_s)
		if record.has("reason"):
			if not failures.has(record.reason):
				failures.append(record.reason)
		else:
			var outcome := _session.submit(record)
			if outcome == "accepted":
				count += 1
			elif not failures.has(outcome):
				failures.append(outcome)
	if count == 0:
		return "No image accepted: " + ", ".join(failures)
	if Save.write_slot(_slot, _session, _sequence + 1) != OK:
		rollback.call()
		return "Capture could not be saved. No observations from that exposure were kept."
	_sequence += 1
	capture_saved.emit(count)
	return "%d image observation(s) saved." % count


func deliver() -> String:
	if _save_blocked:
		return "Save slot unavailable. No payment committed."
	var rollback := _session.settlement_rollback()
	var report := Quality.evaluate(_session.process(), CHECKS)
	var result := _session.settle(report.qc)
	match result:
		"approved":
			if Save.write_slot(_slot, _session, _sequence) != OK:
				rollback.call()
				return "Delivery could not be saved. No payment committed."
			return "Delivery accepted. 400 Coords deposited."
		"already_settled":
			return "Already delivered. No additional payment."
		_:
			return "Delivery refused. Check QC and recollect the gaps."


func inspect() -> Dictionary:
	var product := _session.process()
	return {
		"product": product,
		"report": Quality.evaluate(product, CHECKS),
		"ledger": _session.ledger(),
		"settled": _session.is_settled(),
	}
