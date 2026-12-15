extends SceneTree
## Only fresh temporary roots. This is a synthetic transition/arbitration probe.

const Life := preload("res://campaign/hist_01_lifecycle_proof.gd")
var _errors: Array[String] = []


func _initialize() -> void:
	var root := DirAccess.create_temp("ota-lifecycle")
	if root == null:
		quit(1)
		return
	var first := Life.open_root(root, "ordinary")
	if first == null:
		quit(1)
		return
	_lifecycle(root, first)
	_fail_closed()
	for failure: String in _errors:
		push_error(failure)
	if _errors.is_empty():
		print("GSA_OTA_HIST01_LIFECYCLE_PROOF_PASS")
	quit(0 if _errors.is_empty() else 1)


func _lifecycle(root: DirAccess, actor: RefCounted) -> void:
	var stale := Life.open_root(root, "ordinary")
	_check(actor.inspect().get("state") == "available" and stale.inspect().get("revision") == 0, "fresh journal not available")
	var bad := Life.open_root(root, "calm")
	_check(Life.open_root(DirAccess.open("user://"), "ordinary") == null \
		and Life.open_root(root, "practice") == null, "foreign mode/root opened")
	var first: Dictionary = actor.start(0)
	var id: String = first.get("assignment_id", "")
	_check(first.get("event") == "contract_accepted" and first.get("state") == "active" \
		and first.get("revision") == 1 and not id.is_empty(), "initial acceptance not committed")
	_check(bad.inspect() == {"outcome": "invalid"} and bad.start(0) == {"outcome": "invalid"}, "different variant reused active history")
	_check(stale.start(0) == {"outcome": "stale"} and stale.start(1) == {"outcome": "invalid_transition"},
		"stale or current duplicate accepted")
	var pre_suspend: RefCounted = actor.arm_fixture()
	var suspended: Dictionary = actor.suspend(1, id)
	_check(suspended.get("state") == "suspended" and suspended.get("assignment_id") == id \
		and not suspended.has("event") and stale.inspect().get("state") == "suspended" \
		and stale.publish_fixture(pre_suspend, "fixture:wrong-owner") == {"outcome": "invalid_lease"}, "suspend or ownership changed")
	var reopened := Life.open_root(DirAccess.open(root.get_current_dir()), "ordinary")
	_check(reopened.arm_fixture() == null and not reopened.inspect().has("event") \
		and reopened.inspect().get("assignment_id") == id, "suspended reopen accepted or lost identity")
	var resumed: Dictionary = reopened.resume(2, id)
	_check(resumed.get("state") == "active" and resumed.get("assignment_id") == id and not resumed.has("event") \
		and actor.publish_fixture(pre_suspend, "fixture:obsolete-lease") == {"outcome": "stale"}, "resume reaccepted or revived a stale lease")
	var lease: RefCounted = reopened.arm_fixture()
	var old_after_other_write: RefCounted = reopened.arm_fixture()
	var saved: Dictionary = reopened.publish_fixture(lease, "fixture:same-generation-bytes")
	_check(saved.get("outcome") == "protect_fixture" and saved.get("receipt", {}).get("assignment_id") == id \
		and reopened.publish_fixture(lease, "fixture:again") == {"outcome": "invalid_lease"}, "fixture registration or duplicate lease wrong")
	var record := root.get_current_dir().path_join("revision-0004").path_join(Life.TERMINAL)
	var preserved := FileAccess.get_sha256(record)
	_check(not preserved.is_empty() and reopened.abandon(4, id, false) == {"outcome": "confirmation_required"} \
		and reopened.inspect().get("revision") == 4 and reopened.inspect().get("receipt") == saved.get("receipt"),
		"abandon prompt changed committed evidence")
	var ended: Dictionary = reopened.abandon(4, id, true)
	_check(ended.get("state") == "inactive" and ended.get("assignment_id") == "" and ended.get("receipt") == {} \
		and reopened.publish_fixture(old_after_other_write, "fixture:old-receipt") == {"outcome": "stale"}, "abandoned generation remained current")
	var again: Dictionary = stale.start(5)
	_check(again.get("assignment_id") != id and again.get("event") == "contract_accepted" and again.get("receipt") == {} \
		and reopened.resume(6, id) == {"outcome": "invalid_transition"} and FileAccess.get_sha256(record) == preserved,
		"reaccept overwrote immutable evidence or revived old assignment")
	_check(root.get_directories().size() == 6 and root.get_files().is_empty(), "lifecycle created a second authority")


func _fail_closed() -> void:
	var root := DirAccess.create_temp("ota-lifecycle-invalid")
	var path := root.get_current_dir()
	var front := path.path_join("revision-0001")
	var actor := Life.open_root(root, "calm")
	_check(DirAccess.make_dir_absolute(front) == OK and _write(front.path_join(Life.STAGE), "uncommitted") \
		and actor.inspect() == {"outcome": "reserved"} and actor.start(0) == {"outcome": "reserved"}, "stale frontier restarted silently")
	var later := path.path_join("revision-0002")
	_check(DirAccess.make_dir_absolute(later) == OK and actor.inspect() == {"outcome": "invalid"}, "invalid timeline beyond reserve accepted")
	var bad := DirAccess.create_temp("ota-lifecycle-truncated")
	var bad_path := bad.get_current_dir().path_join("revision-0001")
	var bad_actor := Life.open_root(bad, "ordinary")
	_check(DirAccess.make_dir_absolute(bad_path) == OK \
		and _write(bad_path.path_join(Life.TERMINAL), "{") \
		and bad_actor.inspect() == {"outcome": "invalid"} and bad_actor.start(0) == {"outcome": "invalid"}, "corrupt terminal became fresh")
	var chain := DirAccess.create_temp("ota-lifecycle-chain")
	var chain_actor := Life.open_root(chain, "calm")
	var recorded: Dictionary = chain_actor.start(0)
	var recorded_id: String = recorded.get("assignment_id", "")
	var second := chain.get_current_dir().path_join("revision-0002").path_join(Life.TERMINAL)
	_check(not recorded_id.is_empty() and chain_actor.suspend(1, recorded_id).get("state") == "suspended",
		"setup cannot create checksum chain")
	var text := FileAccess.get_file_as_string(second)
	var event: Variant = JSON.parse_string(text.substr(65))
	if event is Dictionary:
		event.previous_sha256 = "0".repeat(64)
		var body := JSON.stringify(event)
		_check(_write(second, body.sha256_text() + "\n" + body) \
			and chain_actor.inspect() == {"outcome": "invalid"} and chain_actor.start(0) == {"outcome": "invalid"},
			"valid checksum with wrong prior revision accepted")
	else:
		_check(false, "setup could not recover the recorded transition")
	var legacy := DirAccess.create_temp("ota-lifecycle-foreign")
	var old := legacy.get_current_dir().path_join("start.json")
	_check(_write(old, '{"schema":"gsa-ota-hist-01-v1","variant":"ordinary","state":"active"}') \
		and Life.open_root(legacy, "ordinary").start(0) == {"outcome": "invalid"}, "legacy record imported as a journal")
	var gap := DirAccess.create_temp("ota-lifecycle-gap")
	_check(DirAccess.make_dir_absolute(gap.get_current_dir().path_join("revision-0002")) == OK \
		and Life.open_root(gap, "ordinary").inspect() == {"outcome": "invalid"}, "revision gap looked fresh")
	if OS.get_name() == "Linux":
		var linked := DirAccess.create_temp("ota-lifecycle-linked")
		var link := linked.get_current_dir().path_join("revision-0001")
		_check(linked.create_link(front, link) == OK \
			and Life.open_root(linked, "calm").start(0) == {"outcome": "invalid"}, "linked event namespace was followed")


func _write(path: String, contents: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	return file != null and file.store_string(contents)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_errors.append(message)
