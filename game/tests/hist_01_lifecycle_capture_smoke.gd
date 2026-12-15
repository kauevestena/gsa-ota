extends SceneTree
## Synthetic frames exercise a typed lifecycle frontier, not native gameplay.

const Life := preload("res://campaign/hist_01_lifecycle_proof.gd")
const Captures := preload("res://campaign/hist_01_assignment_capture.gd")
const Raw := preload("res://campaign/hist_01_raw_image.gd")
const Start := preload("res://campaign/hist_01_assignment_start.gd")
const OldCommit := preload("res://campaign/hist_01_assigned_commit.gd")
const FRONTAGE := "facade_01"

var _errors: Array[String] = []


func _initialize() -> void:
	var root := DirAccess.create_temp("ota-lifecycle-capture")
	if root == null:
		quit(1)
		return
	var journal := Life.open_root(root, "ordinary")
	_check(journal.grant_capture_frontier() == null and Captures.open_lifecycle(null) == null, "fresh journal authorized a shutter")
	var started: Dictionary = journal.start(0)
	var id: String = started.get("assignment_id", "")
	var grant: Life.ActiveGrant = journal.grant_capture_frontier()
	var source := Captures.open_lifecycle(grant)
	if source == null or started.get("event") != "contract_accepted":
		push_error("Could not open exact accepted lifecycle frontier")
		quit(1)
		return
	var other := Life.open_root(root, "ordinary")
	var wrong := Life.open_root(root, "calm")
	_check(wrong.grant_capture_frontier() == null and other._identity_for_grant(grant).is_empty() \
		and Captures.open_lifecycle(Life.ActiveGrant.new()) == null, "foreign owner/variant or unissued grant authorized acquisition")
	var image := Image.create(Raw.IMAGE_SIZE.x, Raw.IMAGE_SIZE.y, false, Image.FORMAT_RGB8)
	image.fill(Color.BISQUE)
	var first := _capture(source, image)
	var first_id: String = first.snapshot().observation_id if first != null else ""
	var pending: RefCounted = source.prepare_pending_batch([first])
	_check(pending is Captures.LifecycleSelection and pending._authorized_at(grant) \
		and source.prepare_pending_batch([first.snapshot(), first.snapshot().raw]) == null,
		"issued capture denied or raw dictionary admitted")
	if pending == null:
		push_error("Could not prepare the first scoped fixture")
		quit(1)
		return
	_test_legacy_boundary(source, pending, grant)
	var tampered: Life.ActiveGrant = journal.grant_capture_frontier()
	tampered._head = "0".repeat(64)
	_check(Captures.open_lifecycle(tampered) == null, "matching ID and revision with wrong predecessor admitted")
	tampered = journal.grant_capture_frontier()
	tampered._root += "-foreign"
	_check(Captures.open_lifecycle(tampered) == null, "matching ID and revision with wrong root admitted")

	var pending_draw: RefCounted = source.arm_shutter(_pose(), FRONTAGE)
	var suspended: Dictionary = other.suspend(1, id)
	_check(pending_draw != null and suspended.get("state") == "suspended" \
		and journal.grant_capture_frontier() == null and source.finish_render(pending_draw, image) == null \
		and source.prepare_pending_batch([first]) == null and not pending._authorized_at(grant),
		"suspend did not revoke pending shutter/seal")
	var reopened := Life.open_root(DirAccess.open(root.get_current_dir()), "ordinary")
	var resumed: Dictionary = reopened.resume(2, id)
	var fresh: Life.ActiveGrant = reopened.grant_capture_frontier()
	var next := Captures.open_lifecycle(fresh)
	_check(resumed.get("assignment_id") == id and not resumed.has("event") and next != null \
		and Captures.open_lifecycle(grant) == null and source.arm_shutter(_pose(), FRONTAGE) == null \
		and not pending._authorized_at(fresh) and next.prepare_pending_batch([first]) == null \
		and source.finish_render(pending_draw, image) == null, "resume revived a stale grant, raw or lease")

	var second := _capture(next, image)
	var sealed: RefCounted = next.prepare_pending_batch([second]) if next != null else null
	_check(second != null and second.snapshot().observation_id != first_id \
		and second.snapshot().assignment_id == id and first.snapshot().raw.png == second.snapshot().raw.png \
		and sealed is Captures.LifecycleSelection and sealed._authorized_at(fresh), "fresh grant did not issue a new exposure")
	var mid_abandon: RefCounted = next.arm_shutter(_pose(), FRONTAGE) if next != null else null
	_check(other.abandon(3, id, true).get("state") == "inactive" and reopened.grant_capture_frontier() == null \
		and mid_abandon != null and next.finish_render(mid_abandon, image) == null \
		and sealed != null and not sealed._authorized_at(fresh), "abandon did not revoke the old generation")
	var again: Dictionary = other.start(4)
	var third_grant: Life.ActiveGrant = other.grant_capture_frontier()
	var third := Captures.open_lifecycle(third_grant)
	var third_image := _capture(third, image)
	_check(again.get("assignment_id") != id and third_image != null \
		and third_image.snapshot().assignment_id == again.get("assignment_id") \
		and third.prepare_pending_batch([second]) == null and not sealed._authorized_at(third_grant),
		"reaccept admitted previous assignment evidence")
	_check(root.get_files().is_empty() and root.get_directories().size() == 5, "shutter or pending path created another authority")
	_test_blocked()
	_test_advanced_same_state(image)
	for failure: String in _errors:
		push_error(failure)
	if _errors.is_empty():
		print("GSA_OTA_HIST01_LIFECYCLE_CAPTURE_PASS")
	quit(0 if _errors.is_empty() else 1)


func _test_legacy_boundary(source: RefCounted, pending: RefCounted, grant: Life.ActiveGrant) -> void:
	var legacy_fixture := DirAccess.create_temp("ota-isolated-old-start")
	var old_root := DirAccess.create_temp("ota-isolated-old-commit")
	var start := Start.open_slot(legacy_fixture.get_current_dir().path_join("start"), "ordinary")
	var legacy_id: Dictionary = start.start()
	var forged := Captures.PendingBatch.new()
	forged._header = pending.snapshot()
	forged._issuer = weakref(source)
	forged._origin = source._pending_origin
	var active := grant._current_identity()
	_check(legacy_id.get("outcome") == "started" and (pending as Captures.PendingBatch) == null \
		and not forged._from_active_issuer(active) and not forged._from_active_issuer(legacy_id.get("assignment", {})) \
		and OldCommit.commit(start, pending as Captures.PendingBatch, old_root) == {"outcome": "not_eligible"} \
		and OldCommit.commit(start, forged, old_root) == {"outcome": "not_eligible"} \
		and old_root.get_directories().is_empty() and old_root.get_files().is_empty(),
		"legacy fixed custody recognized a lifecycle selection or matching-looking snapshot")


func _test_blocked() -> void:
	var root := DirAccess.create_temp("ota-blocked-frontier")
	var authority := Life.open_root(root, "calm")
	_check(authority.start(0).get("outcome") == "start", "blocked fixture did not start")
	var grant: Life.ActiveGrant = authority.grant_capture_frontier()
	_check(DirAccess.make_dir_absolute(root.get_current_dir().path_join("revision-0002")) == OK \
		and authority.inspect() == {"outcome": "reserved"} and authority.grant_capture_frontier() == null \
		and Captures.open_lifecycle(grant) == null, "reserved frontier still grants capture")


func _test_advanced_same_state(image: Image) -> void:
	var root := DirAccess.create_temp("ota-lifecycle-advanced-frontier")
	var authority := Life.open_root(root, "ordinary")
	var started: Dictionary = authority.start(0)
	var old: Life.ActiveGrant = authority.grant_capture_frontier()
	var source := Captures.open_lifecycle(old)
	var lease: RefCounted = source.arm_shutter(_pose(), FRONTAGE)
	var advanced: Dictionary = authority.publish_fixture(authority.arm_fixture(), "fixture:advances-order")
	var next: Life.ActiveGrant = authority.grant_capture_frontier()
	var next_source := Captures.open_lifecycle(next)
	_check(advanced.get("state") == "active" and advanced.get("assignment_id") == started.get("assignment_id") \
		and source.finish_render(lease, image) == null and Captures.open_lifecycle(old) == null \
		and next_source != null and _capture(next_source, image) != null,
		"same active ID at a newly committed revision revived the previous shutter")


func _capture(source: RefCounted, image: Image) -> RefCounted:
	return source.finish_render(source.arm_shutter(_pose(), FRONTAGE), image) if source != null else null


func _pose() -> Transform3D:
	return Raw.optical_pose(Vector3(20, 0, 0), 12, 15)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_errors.append(message)
