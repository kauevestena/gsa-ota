extends SceneTree
## The same assigned payload/replay authority on a separate Linux scratch root.

const Life := preload("res://campaign/hist_01_lifecycle_proof.gd")
const Captures := preload("res://campaign/hist_01_assignment_capture.gd")
const Codec := preload("res://campaign/hist_01_assigned_payload_codec.gd")
const Raw := preload("res://campaign/hist_01_raw_image.gd")


func _initialize() -> void:
	if not _prove():
		push_error("HIST-01 staged real-payload proof failed")
		quit(1)
		return
	print("GSA_OTA_HIST01_LIFECYCLE_STAGED_PASS")
	quit()


func _prove() -> bool:
	var root := DirAccess.create_temp("ota-staged-lifecycle")
	if root == null:
		return false
	var path := root.get_current_dir()
	if Life.open_staged_scratch(path, "calm") != null or not _mark(root):
		return false
	var legacy := Life.open_root(root, "calm")
	if legacy.inspect() != {"outcome": "invalid"} or legacy.start(0) != {"outcome": "invalid"}:
		return false
	var journal := Life.open_staged_scratch(path, "calm")
	if journal == null:
		return false
	var started: Dictionary = journal.start(0)
	var id: String = started.get("assignment_id", "")
	var first_grant: Life.ActiveGrant = journal.grant_capture_frontier()
	var first := _sample(first_grant)
	if first.is_empty() or started.get("event") != "contract_accepted":
		return false
	var a: Dictionary = journal.publish_assigned(first_grant, first.selection)
	var a_path := path.path_join("revision-0002/event.bin")
	var committed := FileAccess.get_file_as_bytes(a_path)
	if a.get("outcome") != "protect_assigned" or committed.is_empty():
		return false
	var stale_grant: Life.ActiveGrant = journal.grant_capture_frontier()
	var uncommitted := _sample(stale_grant)
	if uncommitted.is_empty():
		return false
	var previous: Dictionary = journal._replay()
	var header := JSON.stringify({
		"schema": Life.SCHEMA, "revision": "3", "variant": "calm", "operation": "protect_assigned",
		"assignment_id": id, "fixture": "", "previous_sha256": previous.head,
		"payload_sha256": Codec.digest(uncommitted.body), "payload_size": str(uncommitted.body.size()),
	})
	var orphan := path.path_join(".candidate-0/event.bin")
	var bytes := (Life.ASSIGNED_MAGIC + header.sha256_text() + "\n" + header + "\n").to_utf8_buffer()
	bytes.append_array(uncommitted.body)
	if root.make_dir(".candidate-0") != OK or not _put(orphan, bytes):
		return false
	var reopened := Life.open_staged_scratch(path, "calm")
	if reopened.inspect() != journal.inspect() or reopened.lookup_assigned(first.body).get("registration") != a.registration \
			or reopened.lookup_assigned(uncommitted.body) != {"outcome": "missing"} \
			or reopened.publish_assigned(stale_grant, uncommitted.selection) != {"outcome": "not_eligible"}:
		return false
	if reopened.suspend(2, id).get("state") != "suspended":
		return false
	reopened = Life.open_staged_scratch(path, "calm")
	if reopened.grant_capture_frontier() != null:
		return false
	var resumed: Dictionary = reopened.resume(3, id)
	var fresh_grant: Life.ActiveGrant = reopened.grant_capture_frontier()
	var second := _sample(fresh_grant)
	if resumed.get("assignment_id") != id or resumed.has("event") or second.is_empty() \
			or not stale_grant._current_identity().is_empty() or first.ids[0] == second.ids[0] \
			or second.ids[0] == uncommitted.ids[0] or second.png != first.png:
		return false
	var b: Dictionary = reopened.publish_assigned(fresh_grant, second.selection)
	var fresh := Life.open_staged_scratch(path, "calm")
	var b_path := path.path_join("revision-0005/event.bin")
	var correct: bool = a.registration.observation_ids == first.ids and b.get("outcome") == "protect_assigned" \
		and b.registration.observation_ids == second.ids and fresh.lookup_assigned(second.body).get("registration") == b.registration \
		and fresh.lookup_assigned(first.body).get("registration") == a.registration \
		and fresh.lookup_assigned(uncommitted.body) == {"outcome": "missing"} \
		and Life._read_assigned(b_path, second.active).get("body") == second.body \
		and FileAccess.get_file_as_bytes(a_path) == committed \
		and FileAccess.get_file_as_bytes(orphan) == bytes
	if not correct:
		return false
	var wrong := Life.open_staged_scratch(path, "ordinary")
	if wrong.lookup_assigned(first.body) != {"outcome": "invalid"}:
		return false
	# Saturation preserves both valid registrations and current state.
	for slot in [1, 2, 3]:
		if root.make_dir(".candidate-%d" % slot) != OK:
			return false
	return fresh.abandon(5, id, true) == {"outcome": "scratch_full"} \
		and fresh.lookup_assigned(second.body).get("registration") == b.registration \
		and fresh.inspect().revision == 5 and FileAccess.get_file_as_bytes(orphan) == bytes \
		and _invalid_siblings(path, first.body)


func _invalid_siblings(good: String, known: PackedByteArray) -> bool:
	for kind in ["missing_marker", "bad_marker", "empty", "file", "link", "corrupt", "extra", "scratch_file", "scratch_link"]:
		var root := DirAccess.create_temp("ota-staged-rejected")
		if root == null:
			return false
		var path := root.get_current_dir()
		if kind != "missing_marker" and not _mark(root, "broken" if kind == "bad_marker" else Life.STAGED_PROTOCOL):
			return false
		for i in [1, 2]:
			var revision := "revision-%04d" % i
			var terminal := Life.TERMINAL if i == 1 else Life.ASSIGNED_TERMINAL
			if root.make_dir(revision) != OK or not _put(path.path_join(revision).path_join(terminal),
					FileAccess.get_file_as_bytes(good.path_join(revision).path_join(terminal))):
				return false
		var next := path.path_join("revision-0003")
		match kind:
			"empty", "corrupt":
				if root.make_dir("revision-0003") != OK:
					return false
				if kind == "corrupt" and not _put(next.path_join(Life.ASSIGNED_TERMINAL), "fake".to_utf8_buffer()):
					return false
			"file", "scratch_file":
				if not _put(next if kind == "file" else path.path_join(".candidate-2"), "fake".to_utf8_buffer()):
					return false
			"link", "scratch_link":
				if root.create_link(good.path_join("revision-0003"),
						next if kind == "link" else path.path_join(".candidate-2")) != OK:
					return false
			"extra":
				if root.make_dir(".candidate-4") != OK:
					return false
		var bad := Life.open_staged_scratch(path, "calm")
		if kind in ["missing_marker", "bad_marker"]:
			if bad != null:
				return false
		elif bad == null or bad.lookup_assigned(known) != {"outcome": "invalid"} or bad.grant_capture_frontier() != null:
			return false
	return true


func _sample(grant: Life.ActiveGrant) -> Dictionary:
	var source := Captures.open_lifecycle(grant)
	if source == null:
		return {}
	var image := Image.create(Raw.IMAGE_SIZE.x, Raw.IMAGE_SIZE.y, false, Image.FORMAT_RGB8)
	image.fill(Color.CORNFLOWER_BLUE)
	var lease: RefCounted = source.arm_shutter(Raw.optical_pose(Vector3(20, 0, 0), 12, 0), "facade_01")
	var observation: RefCounted = source.finish_render(lease, image)
	var selection: RefCounted = source.prepare_pending_batch([observation] as Array[RefCounted])
	if selection == null:
		return {}
	var active: Dictionary = grant._current_identity()
	var snapshot: Dictionary = selection.snapshot()
	return {"selection": selection, "active": active, "body": Codec.encode(snapshot, active),
		"ids": [snapshot.observations[0].observation_id], "png": snapshot.observations[0].raw.png}


func _mark(root: DirAccess, marker := Life.STAGED_PROTOCOL) -> bool:
	return _put(root.get_current_dir().path_join(Life.STAGED_MARKER), marker.to_utf8_buffer())


func _put(path: String, contents: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var ok := file.store_buffer(contents)
	file.close()
	return ok
