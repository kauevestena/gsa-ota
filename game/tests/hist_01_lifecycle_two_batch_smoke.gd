extends SceneTree
## Real issued optical payloads, deterministic synthetic frames, disposable
## journal only. No live assignment, quality gate or product submission.

const Life := preload("res://campaign/hist_01_lifecycle_proof.gd")
const Captures := preload("res://campaign/hist_01_assignment_capture.gd")
const Codec := preload("res://campaign/hist_01_assigned_payload_codec.gd")
const Sensor := preload("res://campaign/hist_01_raw_image.gd")
var _errors: Array[String] = []


func _initialize() -> void:
	var root := DirAccess.create_temp("ota-two-batch-journal")
	if root == null:
		quit(1)
		return
	var journal := Life.open_root(root, "ordinary")
	if journal == null:
		_fail("Disposable root was refused")
		return
	_check(Life.open_root(DirAccess.open("user://"), "ordinary") == null
		and Life.open_root(DirAccess.open("res://"), "ordinary") == null,
		"proof accepted a user or resource root")
	if ProjectSettings.globalize_path("res://").is_empty():
		root.make_dir("nested")
		_check(Life.open_root(DirAccess.open(root.get_current_dir().path_join("nested")), "ordinary") == null,
			"mounted package accepted a non-direct temp child")
		root.remove("nested")
	var started: Dictionary = journal.start(0)
	var id: String = started.get("assignment_id", "")
	var grant: Life.ActiveGrant = journal.grant_capture_frontier()
	var source := Captures.open_lifecycle(grant)
	var image := _image()
	var first: RefCounted = _selection(source, image)
	if first == null or grant == null or id.is_empty():
		_fail("Could not prepare issued first selection")
		return
	var active: Dictionary = grant._current_identity()
	var first_data: Dictionary = first.snapshot()
	var body_a := Codec.encode(first_data, active)
	var foreign_root := DirAccess.create_temp("ota-foreign-assigned-frontier")
	var foreign := Life.open_root(foreign_root, "ordinary")
	_check(foreign.publish_assigned(grant, first) == {"outcome": "not_eligible"}
		and foreign_root.get_directories().is_empty(), "grant was accepted by a different journal")
	var a: Dictionary = journal.publish_assigned(grant, first)
	var a_path := root.get_current_dir().path_join("revision-0002").path_join(Life.ASSIGNED_TERMINAL)
	var a_bytes := FileAccess.get_file_as_bytes(a_path)
	if a.get("outcome") != "protect_assigned" or a_bytes.is_empty():
		_fail("First protected payload was not the single real journal terminal")
		return
	_check(journal.lookup_assigned(body_a) == {"outcome": "found", "registration": a.registration}
		and a.registration.mission == "HIST-01" and a.registration.contract == "contract_hist_01"
		and journal.publish_assigned(grant, first) == {"outcome": "not_eligible"}
		and FileAccess.get_file_as_bytes(a_path) == a_bytes, "exact lookup wrote a repeat or authorized its stale grant")
	_test_malformed(root, a_bytes, active, first_data, journal._replay().head)

	var first_catalog: Dictionary = journal.list_current_assigned()
	_check(first_catalog.registrations == [a.registration] and first_catalog.revision == 2
		and journal.read_current_assigned(2,id,a.registration.batch_id).get("body") == body_a,
		"first current read did not return the exact verified payload")
	var suspended: Dictionary = journal.suspend(2, id)
	var reopened := Life.open_root(DirAccess.open(root.get_current_dir()), "ordinary")
	_check(suspended.get("state") == "suspended" and reopened.grant_capture_frontier() == null
		and reopened.lookup_assigned(body_a).get("registration") == a.registration, "suspended reopen lost first registration")
	_check(reopened.read_current_assigned(2,id,a.registration.batch_id).get("outcome") == "stale"
		and reopened.read_current_assigned(3,id,a.registration.batch_id).get("body") == body_a,
		"suspend did not invalidate old read or retain new read-only visibility")
	var first_ids := PackedStringArray([a.registration.batch_id])
	_check(reopened.read_current_assigned_set(2,id,first_ids) == {"outcome":"stale"}
		and reopened.read_current_assigned_set(3,id,first_ids).get("batches") == [{"registration":a.registration,"body":body_a}],
		"suspended intake does not honor the exact read-only frontier")
	var resumed: Dictionary = reopened.resume(3, id)
	var second_grant: Life.ActiveGrant = reopened.grant_capture_frontier()
	var second_source := Captures.open_lifecycle(second_grant)
	var second: RefCounted = _selection(second_source, image)
	if resumed.get("assignment_id") != id or resumed.has("event") or second == null:
		_fail("Resume did not permit a fresh retake on the same assignment")
		return
	var second_data: Dictionary = second.snapshot()
	var body_b := Codec.encode(second_data, second_grant._current_identity())
	var b: Dictionary = reopened.publish_assigned(second_grant, second)
	var b_path := root.get_current_dir().path_join("revision-0005").path_join(Life.ASSIGNED_TERMINAL)
	var b_bytes := FileAccess.get_file_as_bytes(b_path)
	if b.get("outcome") != "protect_assigned" or b_bytes.is_empty():
		_fail("Disjoint second batch did not commit at its own revision")
		return
	var fresh := Life.open_root(DirAccess.open(root.get_current_dir()), "ordinary")
	_check(fresh.lookup_assigned(body_a).get("registration") == a.registration
		and fresh.lookup_assigned(body_b).get("registration") == b.registration
		and first_data.observations[0].raw.png == second_data.observations[0].raw.png
		and a.registration.observation_ids[0] not in b.registration.observation_ids
		and a.registration.observation_ids[1] not in b.registration.observation_ids,
		"new batch replaced prior evidence or conflated identical pixels")
	_check(Life._read_assigned(a_path, active).body == body_a and Life._read_assigned(b_path, active).body == body_b,
		"journal readback changed the originally sealed payloads")
	var catalog: Dictionary = fresh.list_current_assigned()
	_check(catalog.registrations == [a.registration,b.registration] and catalog.revision == 5
		and fresh.read_current_assigned(5,id,a.registration.batch_id).get("body") == body_a
		and fresh.read_current_assigned(5,id,b.registration.batch_id).get("body") == body_b
		and fresh.read_current_assigned(4,id,b.registration.batch_id).get("outcome") == "stale"
		and fresh.read_current_assigned(5,id,"0".repeat(64)).get("outcome") == "missing"
		and fresh.inspect().revision == 5, "current read is not exact, ordered, or read-only")
	# The Office intake must consume an exact-revision all-or-nothing set.
	var both := PackedStringArray([a.registration.batch_id,b.registration.batch_id])
	var reversed_ids := PackedStringArray([b.registration.batch_id,a.registration.batch_id])
	var row_a := {"registration":a.registration,"body":body_a}
	var row_b := {"registration":b.registration,"body":body_b}
	var expected := {"outcome":"found","revision":5,"assignment_id":id,"batches":[row_a,row_b]}
	_check(fresh.read_current_assigned_set(5,id,both) == expected,
		"two-batch intake was not coherent at one frontier")
	_check(fresh.read_current_assigned_set(5,id,reversed_ids).get("batches") == [row_b,row_a]
		and fresh.read_current_assigned_set(5,id,PackedStringArray([a.registration.batch_id])).get("batches") == [row_a],
		"intake did not preserve caller order or a single batch")
	_check(fresh.read_current_assigned_set(5,id,PackedStringArray([a.registration.batch_id,"0".repeat(64)])) == {"outcome":"missing"}
		and fresh.read_current_assigned_set(4,id,both) == {"outcome":"stale"},
		"missing or stale batch exposed a partial set")
	_check(fresh.read_current_assigned_set(5,id,PackedStringArray([a.registration.batch_id,a.registration.batch_id])) == {"outcome":"missing"}
		and fresh.read_current_assigned_set(5,id,PackedStringArray()) == {"outcome":"missing"}
		and fresh.read_current_assigned_set(5,id,PackedStringArray([a.registration.batch_id,"BAD"])) == {"outcome":"missing"}
		and fresh.read_current_assigned_set(5,id,PackedStringArray([a.registration.batch_id,b.registration.batch_id,"0".repeat(64)])) == {"outcome":"missing"},
		"invalid set request was not rejected")
	var selected: Dictionary = fresh.read_current_assigned_set(5,id,both)
	selected.batches[0].body[0] ^= 0xff
	selected.batches[1].registration.observation_ids.clear()
	_check(fresh.read_current_assigned_set(5,id,both) == expected
		and FileAccess.get_file_as_bytes(a_path) == a_bytes and FileAccess.get_file_as_bytes(b_path) == b_bytes,
		"caller modified retained set or stored byte stream")
	# One bad terminal invalidates the entire replay; restore original bytes.
	var tampered := b_bytes.duplicate()
	tampered[-1] ^= 0xff
	var bad_file := FileAccess.open(b_path,FileAccess.WRITE)
	_check(bad_file != null and bad_file.store_buffer(tampered), "could not write temporary corrupted terminal")
	if bad_file != null: bad_file.close()
	_check(fresh.read_current_assigned_set(5,id,both) == {"outcome":"invalid"},
		"corrupt second terminal returned a partial set")
	var restored := FileAccess.open(b_path,FileAccess.WRITE)
	_check(restored != null and restored.store_buffer(b_bytes), "could not restore disposable terminal")
	if restored != null: restored.close()
	_check(fresh.read_current_assigned_set(5,id,both) == expected, "restored terminal did not recover set")
	var returned: Dictionary = fresh.read_current_assigned(5,id,a.registration.batch_id)
	returned.body[0] ^= 0xff
	catalog.registrations.clear()
	_check(fresh.read_current_assigned(5,id,a.registration.batch_id).get("body") == body_a
		and fresh.list_current_assigned().registrations.size() == 2,
		"caller mutation changed verified stored body or catalog")
	var reordered := second_data.duplicate(true)
	reordered.observations.reverse()
	_check(fresh.lookup_assigned(Codec.encode(reordered, active)) == {"outcome": "missing"},
		"nonidentical order had an exact receipt")
	var third_grant: Life.ActiveGrant = fresh.grant_capture_frontier()
	var third_source := Captures.open_lifecycle(third_grant)
	var third := _selection(third_source, image)
	_check(fresh.publish_assigned(third_grant, third) == {"outcome": "capacity"} and fresh.inspect().revision == 5,
		"exceeded the disposable proof quota")
	_check(fresh.abandon(5, id, true).get("state") == "inactive"
		and fresh.lookup_assigned(body_a) == {"outcome": "missing"}
		and fresh.lookup_assigned(body_b) == {"outcome": "missing"}, "abandon left an archived registration current")
	_check(fresh.list_current_assigned() == {"outcome":"not_current"}
		and fresh.read_current_assigned(6,id,a.registration.batch_id).get("outcome") == "stale",
		"abandon exposed archived bytes to current reader")
	_check(fresh.read_current_assigned_set(6,id,both) == {"outcome":"stale"}, "abandoned set was still accessible")
	var again: Dictionary = fresh.start(6)
	_check(again.get("assignment_id") != id and fresh.publish_assigned(third_grant, third) == {"outcome": "not_eligible"}
		and fresh.lookup_assigned(body_a) == {"outcome": "missing"} and fresh.lookup_assigned(body_b) == {"outcome": "missing"}
		and FileAccess.get_file_as_bytes(a_path) == a_bytes and FileAccess.get_file_as_bytes(b_path) == b_bytes,
		"new generation could use archived receipts or changed archived bytes")
	_check(fresh.list_current_assigned().registrations.is_empty()
		and fresh.read_current_assigned(7,again.assignment_id,a.registration.batch_id).get("outcome") == "missing",
		"new generation exposed old catalog or payload")
	_check(fresh.read_current_assigned_set(7,again.assignment_id,both) == {"outcome":"missing"}, "new generation could read an archived set")
	_check(root.get_files().is_empty() and root.get_directories().size() == 7
		and DirAccess.get_files_at(a_path.get_base_dir()) == PackedStringArray([Life.ASSIGNED_TERMINAL])
		and DirAccess.get_files_at(b_path.get_base_dir()) == PackedStringArray([Life.ASSIGNED_TERMINAL]),
		"real proof wrote a secondary authority or extra terminal")
	for failure: String in _errors:
		push_error(failure)
	if _errors.is_empty():
		print("GSA_OTA_HIST01_LIFECYCLE_TWO_BATCH_PASS")
		print("GSA_OTA_HIST01_CURRENT_ASSIGNED_READER_PASS 2")
		print("GSA_OTA_HIST01_CURRENT_ASSIGNED_SET_PASS 12")
	quit(0 if _errors.is_empty() else 1)


func _test_malformed(root: DirAccess, original: PackedByteArray, active: Dictionary, selection: Dictionary, head: String) -> void:
	for kind: String in ["repeat", "reorder", "overlap", "bad_digest", "bad_path", "interrupted"]:
		var scratch := DirAccess.create_temp("ota-tampered-journal-proof")
		var prefix := scratch.get_current_dir()
		_write_revision(prefix, 1, Life.TERMINAL,
			FileAccess.get_file_as_bytes(root.get_current_dir().path_join("revision-0001").path_join(Life.TERMINAL)))
		_write_revision(prefix, 2, Life.ASSIGNED_TERMINAL, original)
		var payload := selection.duplicate(true)
		if kind == "reorder":
			payload.observations.reverse()
		if kind == "overlap":
			# Valid data shape with one old ID and one different ID. It is
			# deliberately built only as a malformed journal fixture, not issued.
			var id: String = payload.observations[1].observation_id
			var other := ("f" if id[0] != "f" else "e") + id.substr(1)
			payload.observations[1].observation_id = other
			payload.observations[1].raw.metadata.capture_id = "hist01-assigned-" + other
		var body := Codec.encode(payload, active)
		var event := {
			"schema": Life.SCHEMA, "revision": "3", "variant": "ordinary",
			"assignment_id": active.assignment_id, "previous_sha256": head, "operation": "protect_assigned", "fixture": "",
			"payload_sha256": Codec.digest(body), "payload_size": str(body.size()),
		}
		var header := JSON.stringify(event)
		var encoded := (Life.ASSIGNED_MAGIC + header.sha256_text() + "\n" + header + "\n").to_utf8_buffer() + body
		if kind == "bad_digest":
			encoded[encoded.size() - 1] = int(encoded[-1]) ^ 1
		var filename := Life.STAGE if kind == "interrupted" else Life.ASSIGNED_TERMINAL
		_write_revision(prefix, 3, filename, encoded)
		if kind == "bad_path":
			_write_revision(prefix, 3, Life.TERMINAL, "not a second authority".to_utf8_buffer())
		var candidate := Life.open_root(scratch, "ordinary")
		var expected := "reserved" if kind == "interrupted" else "invalid"
		_check(candidate.inspect() == {"outcome": expected} and candidate.grant_capture_frontier() == null
			and candidate.lookup_assigned(Codec.encode(selection, active)) == {"outcome": expected}
			and candidate.list_current_assigned() == {"outcome": expected}
			and candidate.read_current_assigned(2,active.assignment_id,Codec.digest(Codec.encode(selection, active))) == {"outcome": expected},
			"malformed or interrupted fixture became a registration: " + kind)


func _write_revision(root: String, revision: int, name: String, bytes: PackedByteArray) -> void:
	var folder := root.path_join("revision-%04d" % revision)
	if not DirAccess.dir_exists_absolute(folder):
		DirAccess.make_dir_absolute(folder)
	var file := FileAccess.open(folder.path_join(name), FileAccess.WRITE)
	_check(file != null and file.store_buffer(bytes), "could not stage malformed fixture")


func _selection(source: RefCounted, image: Image) -> RefCounted:
	if source == null:
		return null
	var observations: Array[RefCounted] = []
	for i in range(2):
		var lease: RefCounted = source.arm_shutter(Sensor.optical_pose(Vector3(20.0, 0.0, 0.0), 12.0, 15.0 * i), "facade_01")
		observations.append(source.finish_render(lease, image))
	return source.prepare_pending_batch(observations)


func _image() -> Image:
	var image := Image.create(Sensor.IMAGE_SIZE.x, Sensor.IMAGE_SIZE.y, false, Image.FORMAT_RGB8)
	image.fill(Color.CORNFLOWER_BLUE)
	image.set_pixel(1, 1, Color.DARK_ORANGE)
	return image


func _check(value: bool, message: String) -> void:
	if not value:
		_errors.append(message)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
