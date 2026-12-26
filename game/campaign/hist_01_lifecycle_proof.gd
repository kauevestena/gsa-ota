extends RefCounted
## Disposable ordered lifecycle proof. Not a live save or evidence store.
## Each revision has exactly one exclusive creator and one terminal record.

const Codec := preload("res://campaign/hist_01_assigned_payload_codec.gd")
const SealedSelection := preload("res://campaign/hist_01_sealed_selection.gd")
const DirectoryStage := preload("res://campaign/hist_01_scratch_directory_stage.gd")
const STAGED_MARKER := ".ota-hist01-staged-journal-proof"
const STAGED_PROTOCOL := "ota-hist01-staged-journal-proof/1\n"
const SCHEMA := "ota-hist01-lifecycle-proof/1"
const MISSION := "HIST-01"
const CONTRACT := "contract_hist_01"
const ASSIGNED_TERMINAL := "event.bin"
const ASSIGNED_MAGIC := "ota-hist01-lifecycle-assigned/1\n"
# Scratch proof ceilings only. Replay decodes at most two 2 MiB bodies.
const MAX_ASSIGNED_EVENTS := 2
const MAX_ASSIGNED_BODY_BYTES := 2 * 1024 * 1024
const TERMINAL := "event.json"
const STAGE := ".unpublished"
const MAX_REVISIONS := 32
const MAX_FIXTURE_BYTES := 64
const _MAX_EVENT_BYTES := 1024
const _PREFIX := "revision-"

var _root: String
var _variant: String
var _staged_scratch := false
var _grant_stamp := RefCounted.new()


class ActiveGrant extends RefCounted:
	var _seal_stamp := RefCounted.new()
	var _owner: WeakRef
	var _stamp: RefCounted
	var _root: String
	var _revision: int
	var _head: String
	var _id: String
	var _variant: String

	func _current_identity() -> Dictionary:
		var authority: Variant = _owner.get_ref() if _owner != null else null
		return authority._identity_for_grant(self) if authority != null else {}


class FrontierSelection extends SealedSelection:
	var _frontier: ActiveGrant
	var _origin: RefCounted

	func _authorized_at(grant: ActiveGrant) -> bool:
		if grant == null or grant != _frontier or _origin != grant._seal_stamp:
			return false
		var active: Dictionary = grant._current_identity()
		return not active.is_empty() and _header.get("assignment_id") == active.assignment_id \
			and _header.get("variant") == active.variant and _header.get("mission") == active.mission \
			and _header.get("contract") == active.contract


class ProofLease extends RefCounted:
	var _owner: WeakRef
	var _revision: int
	var _id: String
	var _used := false


static func open_root(root: DirAccess, variant: String) -> RefCounted:
	if root == null or variant not in ["ordinary", "calm"]:
		return null
	var path := root.get_current_dir().simplify_path().trim_suffix("/")
	for location: String in ["user://", "res://"]:
		var physical := ProjectSettings.globalize_path(location)
		# A mounted PCK has a virtual res:// with no physical directory.
		# In that mode permit only a direct child of the OS temp directory,
		# retaining the user:// exclusion and physical-directory/link checks.
		if location == "res://" and physical.is_empty():
			var temp := OS.get_temp_dir().simplify_path().trim_suffix("/")
			if not temp.is_absolute_path() or path.get_base_dir() != temp:
				return null
			continue
		var forbidden := physical.simplify_path().trim_suffix("/")
		if forbidden.is_empty() or path == forbidden or path.begins_with(forbidden + "/"):
			return null
	if not path.is_absolute_path() or path.contains("://") or path.get_file().is_empty() or path.get_file().ends_with(":"):
		return null
	var parent := DirAccess.open(path.get_base_dir())
	if parent == null or parent.is_link(path.get_file()) or not parent.dir_exists(path.get_file()):
		return null
	var control := new()
	control._root = path
	control._variant = variant
	return control


static func open_staged_scratch(path: String, variant: String) -> RefCounted:
	# The fixture must explicitly provision a separate disposable protocol
	# root. Opening does not create or convert a journal.
	if variant not in ["ordinary", "calm"] or _staged_root(path) == null:
		return null
	var control := new()
	control._root = path
	control._variant = variant
	control._staged_scratch = true
	return control


static func _staged_root(path: String) -> DirAccess:
	var directory := DirectoryStage.trusted_folder(path)
	if directory == null or directory.is_link(STAGED_MARKER) or not directory.file_exists(STAGED_MARKER):
		return null
	return directory if _bounded_text(path.path_join(STAGED_MARKER)) == STAGED_PROTOCOL else null


func inspect() -> Dictionary:
	var state := _replay()
	return _snapshot(state) if state.outcome == "ok" else state


func start(expected_revision: int) -> Dictionary:
	var random := Crypto.new().generate_random_bytes(16)
	if random.size() != 16:
		return {"outcome": "write_failed"}
	return _append(expected_revision, "start", random.hex_encode())


func suspend(expected_revision: int, id: String) -> Dictionary:
	return _append(expected_revision, "suspend", id)


func resume(expected_revision: int, id: String) -> Dictionary:
	return _append(expected_revision, "resume", id)


func abandon(expected_revision: int, id: String, confirmed: bool) -> Dictionary:
	if not confirmed:
		return {"outcome": "confirmation_required"}
	return _append(expected_revision, "abandon", id)


func grant_capture_frontier() -> ActiveGrant:
	var state := _replay()
	if state.outcome != "ok" or state.state != "active":
		return null
	var grant := ActiveGrant.new()
	grant._owner = weakref(self)
	grant._stamp = _grant_stamp
	grant._root = _root
	grant._revision = state.revision
	grant._head = state.head
	grant._id = state.assignment_id
	grant._variant = _variant
	return grant


func _identity_for_grant(grant: ActiveGrant) -> Dictionary:
	if grant == null or grant._owner == null or grant._owner.get_ref() != self \
			or grant._stamp != _grant_stamp or grant._root != _root or grant._variant != _variant:
		return {}
	var state := _replay()
	if state.outcome != "ok" or state.state != "active" or state.revision != grant._revision \
			or state.head != grant._head or state.assignment_id != grant._id:
		return {}
	return {
		"schema": "ota-hist01-active-frontier/1", "mission": MISSION,
		"contract": CONTRACT, "state": "active", "assignment_id": grant._id, "variant": _variant,
	}


func arm_fixture() -> RefCounted:
	var state := _replay()
	if state.outcome != "ok" or state.state != "active" or not state.receipt.is_empty():
		return null
	var lease := ProofLease.new()
	lease._owner = weakref(self)
	lease._revision = state.revision
	lease._id = state.assignment_id
	return lease


func publish_fixture(lease: ProofLease, fixture: String) -> Dictionary:
	# This fixture publication shares the lifecycle frontier so a stale lease
	# cannot win after abandonment. It never accepts a photo or archived asset.
	if lease == null or lease._used or lease._owner == null or lease._owner.get_ref() != self:
		return {"outcome": "invalid_lease"}
	lease._used = true
	return _append(lease._revision, "protect_fixture", lease._id, fixture)


func publish_assigned(grant: ActiveGrant, selection: FrontierSelection) -> Dictionary:
	var active := _identity_for_grant(grant)
	if active.is_empty() or selection == null or not selection._authorized_at(grant):
		return {"outcome": "not_eligible"}
	var body := Codec.encode(selection.snapshot(), active, MAX_ASSIGNED_BODY_BYTES)
	var validated := Codec.decode(body, Codec.digest(body), active, MAX_ASSIGNED_BODY_BYTES)
	if validated.is_empty():
		return {"outcome": "invalid_pending"}
	validated["body"] = body
	return _append(grant._revision, "protect_assigned", grant._id, "", validated, grant._head)


func lookup_assigned(body: PackedByteArray) -> Dictionary:
	if body.is_empty() or body.size() > MAX_ASSIGNED_BODY_BYTES:
		return {"outcome": "missing"}
	var state := _replay("", body)
	if state.outcome != "ok":
		return state
	return {"outcome": "missing"} if state.matched.is_empty() else {"outcome": "found", "registration": state.matched}


## Read-only verified frontier for a future Office consumer of the disposable
## proof. Listing grants no custody or settlement authority; the exact
## revision and generation must still match for a subsequent read.
func list_current_assigned() -> Dictionary:
	var state := _replay("", PackedByteArray(), "", true)
	if state.outcome != "ok":
		return state
	if state.state not in ["active", "suspended"]:
		return {"outcome": "not_current"}
	return {"outcome": "ok", "revision": state.revision, "assignment_id": state.assignment_id,
		"state": state.state, "registrations": state.catalog}


func read_current_assigned(expected_revision: int, id: String, batch_id: String) -> Dictionary:
	if expected_revision < 1 or not _opaque_id(id) or batch_id.length() != 64:
		return {"outcome": "missing"}
	for digit in batch_id:
		if not digit in "0123456789abcdef":
			return {"outcome": "missing"}
	var state := _replay("", PackedByteArray(), batch_id, false)
	if state.outcome != "ok":
		return state
	if state.state not in ["active", "suspended"] or state.revision != expected_revision or state.assignment_id != id:
		return {"outcome": "stale"}
	if state.selected.is_empty():
		return {"outcome": "missing"}
	return {"outcome": "found", "revision": state.revision,
		"registration": state.selected.registration, "body": state.selected.body}


## Read one internally coherent, exact-revision collection for a future
## Office intake. Never return a partial set or authority to settle.
func read_current_assigned_set(expected_revision: int, id: String, batch_ids: PackedStringArray) -> Dictionary:
	if expected_revision < 1 or not _opaque_id(id) or batch_ids.is_empty() or batch_ids.size() > MAX_ASSIGNED_EVENTS:
		return {"outcome": "missing"}
	var requested := {}
	for batch_id: String in batch_ids:
		if batch_id.length() != 64 or requested.has(batch_id):
			return {"outcome": "missing"}
		for digit in batch_id:
			if not digit in "0123456789abcdef":
				return {"outcome": "missing"}
		requested[batch_id] = true
	var state := _replay("", PackedByteArray(), "", false, requested)
	if state.outcome != "ok":
		return state
	if state.state not in ["active", "suspended"] or state.revision != expected_revision or state.assignment_id != id:
		return {"outcome": "stale"}
	if state.selected_set.size() != batch_ids.size():
		return {"outcome": "missing"}
	var batches: Array[Dictionary] = []
	for batch_id: String in batch_ids:
		batches.append(state.selected_set[batch_id])
	return {"outcome": "found", "revision": state.revision, "assignment_id": id, "batches": batches}


func _append(revision: int, operation: String, id: String, fixture := "", assigned := {}, expected_head := "") -> Dictionary:
	var current := _replay()
	if current.outcome != "ok":
		return current
	if current.revision != revision or (not assigned.is_empty() and current.head != expected_head):
		return {"outcome": "stale"}
	if current.revision >= MAX_REVISIONS:
		return {"outcome": "capacity"}
	var event := {
		"schema": SCHEMA, "revision": str(revision + 1), "variant": _variant,
		"operation": operation, "assignment_id": id, "fixture": fixture, "previous_sha256": current.head,
	}
	var real_batch := operation == "protect_assigned"
	if real_batch:
		event["payload_sha256"] = assigned.digest
		event["payload_size"] = str(assigned.body.size())
		if current.assigned_count >= MAX_ASSIGNED_EVENTS:
			return {"outcome": "capacity"}
	# Validate and compute the outcome in a disposable projection, not game state.
	if not _apply(current, event, assigned):
		return {"outcome": "conflict" if real_batch else "invalid_transition"}
	var destination := _root.path_join(_name(revision + 1))
	var folder := destination
	if _staged_scratch:
		folder = DirectoryStage.allocate(_root)
		if folder.is_empty():
			return {"outcome": "scratch_full"}
	elif DirAccess.make_dir_absolute(folder) != OK:
		var newer := _replay()
		if newer.outcome != "ok":
			return newer
		return {"outcome": "stale" if newer.revision != revision else "write_failed"}
	var filename := ASSIGNED_TERMINAL if real_batch else TERMINAL
	var staging := folder.path_join(filename if _staged_scratch else STAGE)
	var file := FileAccess.open(staging, FileAccess.WRITE)
	if file == null:
		return {"outcome": "write_failed"}
	var canonical := JSON.stringify(event)
	var encoded: String = current.head + "\n" + canonical
	var wrote := file.store_string(ASSIGNED_MAGIC + encoded + "\n") and file.store_buffer(assigned.body) \
		if real_batch else file.store_string(encoded)
	file.flush()
	var error := file.get_error()
	file.close()
	if not wrote or error != OK:
		return {"outcome": "write_failed"}
	if _staged_scratch or real_batch:
		# Legacy's exclusive mkdir winner alone can exclude its reserved
		# tail. Scratch candidates were never part of canonical replay.
		var prefix := _replay("" if _staged_scratch else _name(revision + 1))
		if prefix.outcome != "ok":
			return prefix if _staged_scratch else {"outcome": "stale"}
		if prefix.head != event.previous_sha256 or prefix.revision != revision:
			return {"outcome": "stale"}
		if real_batch:
			if prefix.head != expected_head or prefix.assignment_id != id or prefix.state != "active":
				return {"outcome": "stale"}
			var verified := _read_assigned(staging, prefix)
			if verified.get("event") != event or verified.get("body") != assigned.body:
				return {"outcome": "write_failed"}
	if not real_batch and _bounded_text(staging) != encoded:
		return {"outcome": "write_failed"}
	# Publication and registration share one terminal. The opt-in physical
	# policy publishes the whole nonempty directory at the same frontier.
	if _staged_scratch:
		if DirectoryStage.publish(folder, destination, filename) != OK:
			var newer := _replay()
			if newer.outcome != "ok":
				return newer
			return {"outcome": "stale" if newer.revision != revision else "write_failed"}
	elif DirAccess.rename_absolute(staging, folder.path_join(filename)) != OK:
		return {"outcome": "write_failed"}
	if real_batch:
		# Read the committed frontier with the same validator before exposing its receipt.
		var registered := _replay("", assigned.body)
		return {"outcome": "protect_assigned", "registration": registered.matched} \
			if registered.outcome == "ok" and not registered.matched.is_empty() else {"outcome": "not_current"}
	var result := _snapshot(current)
	result["outcome"] = operation
	if operation == "start":
		result["event"] = "contract_accepted"
	return result


func _replay(owned_tail := "", lookup := PackedByteArray(), selected_digest := "", catalog_requested := false, requested_set := {}) -> Dictionary:
	var parent := DirAccess.open(_root.get_base_dir())
	if parent == null or parent.is_link(_root.get_file()):
		return {"outcome": "invalid"}
	var directory := _staged_root(_root) if _staged_scratch else DirAccess.open(_root)
	if directory == null:
		return {"outcome": "invalid"}
	directory.include_hidden = true
	var names := directory.get_directories()
	if _staged_scratch:
		if directory.get_files() != PackedStringArray([STAGED_MARKER]) or not owned_tail.is_empty():
			return {"outcome": "invalid"}
		var canonical := PackedStringArray()
		for name in names:
			if DirectoryStage.is_candidate_name(name):
				if directory.is_link(name):
					return {"outcome": "invalid"}
			else:
				canonical.append(name)
		names = canonical
	elif not directory.get_files().is_empty():
		return {"outcome": "invalid"}
	if names.size() > MAX_REVISIONS:
		return {"outcome": "invalid"}
	names.sort()
	if not owned_tail.is_empty():
		if names.is_empty() or names[-1] != owned_tail or directory.is_link(owned_tail):
			return {"outcome": "invalid"}
		names.resize(names.size() - 1)
	var state := {
		"outcome": "ok", "revision": 0, "state": "available", "variant": _variant,
		"assignment_id": "", "receipt": {}, "used": {}, "head": "",
		"assigned_count": 0, "seen_assigned": {}, "matched": {}, "catalog": [], "selected": {}, "selected_set": {},
	}
	for i in names.size():
		var name := names[i]
		if name != _name(i + 1) or directory.is_link(name):
			return {"outcome": "invalid"}
		var path := _root.path_join(name)
		var child := DirAccess.open(path)
		if child == null or child.is_link(TERMINAL) or child.is_link(ASSIGNED_TERMINAL) or child.is_link(STAGE):
			return {"outcome": "invalid"}
		child.include_hidden = true
		var files := child.get_files()
		if not child.get_directories().is_empty():
			return {"outcome": "invalid"}
		if files.is_empty() or files == PackedStringArray([STAGE]):
			return {"outcome": "reserved" if not _staged_scratch and i == names.size() - 1 else "invalid"}
		if files == PackedStringArray([ASSIGNED_TERMINAL]):
			if state.assigned_count >= MAX_ASSIGNED_EVENTS:
				return {"outcome": "invalid"}
			var record := _read_assigned(path.path_join(ASSIGNED_TERMINAL), state)
			if record.is_empty() or not _apply(state, record.event, record):
				return {"outcome": "invalid"}
			if record.body == lookup:
				state.matched = _registration(record, state)
			if catalog_requested:
				state.catalog.append(_registration(record, state))
			if not selected_digest.is_empty() and record.digest == selected_digest:
				state.selected = {"registration": _registration(record, state), "body": record.body}
			if requested_set.has(record.digest):
				state.selected_set[record.digest] = {"registration": _registration(record, state), "body": record.body}
			continue
		if files != PackedStringArray([TERMINAL]):
			return {"outcome": "invalid"}
		var encoded := _bounded_text(path.path_join(TERMINAL))
		var body := encoded.substr(65)
		var parser := JSON.new()
		if encoded.length() <= 65 or encoded[64] != "\n" or encoded.left(64) != body.sha256_text() \
				or parser.parse(body) != OK or not parser.data is Dictionary \
				or JSON.stringify(parser.data) != body or not _apply(state, parser.data):
			return {"outcome": "invalid"}
	return state


func _apply(state: Dictionary, event: Dictionary, assigned := {}) -> bool:
	var real_batch: bool = event.get("operation") == "protect_assigned"
	if event.size() != (9 if real_batch else 7) or event.get("schema") != SCHEMA or event.get("variant") != _variant \
			or event.get("previous_sha256") != state.head \
			or event.get("revision") != str(state.revision + 1) or not event.get("fixture") is String \
			or not _opaque_id(event.get("assignment_id")):
		return false
	var id: String = event.assignment_id
	var operation: Variant = event.get("operation")
	var fixture: String = event.fixture
	if operation != "protect_fixture" and not fixture.is_empty():
		return false
	if operation != "start" and state.assignment_id != id:
		return false
	match operation:
		"start":
			if state.state not in ["available", "inactive"] or state.used.has(id):
				return false
			state.used[id] = true
			state.assignment_id = id
			state.state = "active"
		"suspend":
			if state.state != "active":
				return false
			state.state = "suspended"
		"resume":
			if state.state != "suspended":
				return false
			state.state = "active"
		"abandon":
			if state.state not in ["active", "suspended"]:
				return false
			state.state = "inactive"
			state.assignment_id = ""
			state.receipt = {}
			state.seen_assigned = {}
			state.matched = {}
			state.catalog = []
			state.selected = {}
			state.selected_set = {}
		"protect_assigned":
			if state.state != "active" or state.assigned_count >= MAX_ASSIGNED_EVENTS or assigned.is_empty() \
					or event.get("payload_sha256") != assigned.digest or event.get("payload_size") != str(assigned.body.size()):
				return false
			for observation_id: String in assigned.ids:
				if state.seen_assigned.has(observation_id):
					return false
			for observation_id: String in assigned.ids:
				state.seen_assigned[observation_id] = true
			state.assigned_count += 1
		"protect_fixture":
			if state.state != "active" or not state.receipt.is_empty() \
					or not fixture.begins_with("fixture:") or fixture.to_utf8_buffer().size() > MAX_FIXTURE_BYTES:
				return false
			state.receipt = {"assignment_id": id, "sha256": fixture.sha256_text(), "fixture": fixture}
		_:
			return false
	state.revision += 1
	state.head = JSON.stringify(event).sha256_text()
	return true


static func _read_assigned(path: String, state: Dictionary) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	var prefix_size := ASSIGNED_MAGIC.length() + 65
	if file == null or file.get_length() <= prefix_size \
			or file.get_length() > prefix_size + _MAX_EVENT_BYTES + 1 + MAX_ASSIGNED_BODY_BYTES:
		return {}
	var prefix := file.get_buffer(prefix_size).get_string_from_ascii()
	if not prefix.begins_with(ASSIGNED_MAGIC) or not prefix.ends_with("\n"):
		return {}
	var start := file.get_position()
	var available := file.get_length() - start
	var view := file.get_buffer(mini(available, _MAX_EVENT_BYTES + 1))
	var end := view.find(10)
	if end <= 0 or end > _MAX_EVENT_BYTES:
		return {}
	var canonical := view.slice(0, end).get_string_from_utf8()
	if canonical.sha256_text() != prefix.substr(ASSIGNED_MAGIC.length(), 64):
		return {}
	var parser := JSON.new()
	if parser.parse(canonical) != OK or not parser.data is Dictionary or JSON.stringify(parser.data) != canonical:
		return {}
	var event: Dictionary = parser.data
	var length := available - end - 1
	if event.get("operation") != "protect_assigned" or event.get("payload_size") != str(length) \
			or not event.get("payload_sha256") is String or length <= 0 or length > MAX_ASSIGNED_BODY_BYTES:
		return {}
	file.seek(start + end + 1)
	var body := file.get_buffer(length)
	if body.size() != length:
		return {}
	var decoded := Codec.decode(body, event.payload_sha256, {
		"mission": MISSION, "contract": CONTRACT,
		"variant": state.variant, "assignment_id": state.assignment_id,
	}, MAX_ASSIGNED_BODY_BYTES)
	if decoded.is_empty():
		return {}
	return {"event": event, "body": body, "digest": decoded.digest, "ids": decoded.ids}


static func _registration(record: Dictionary, state: Dictionary) -> Dictionary:
	return {"assignment_id": state.assignment_id, "variant": state.variant, "mission": MISSION, "contract": CONTRACT,
		"batch_id": record.digest, "observation_ids": record.ids, "revision": state.revision}


static func _snapshot(state: Dictionary) -> Dictionary:
	var result := state.duplicate(true)
	result.erase("used")
	result.erase("head")
	result.erase("assigned_count")
	result.erase("seen_assigned")
	result.erase("matched")
	result.erase("catalog")
	result.erase("selected")
	result.erase("selected_set")
	return result


static func _name(revision: int) -> String:
	return "%s%04d" % [_PREFIX, revision]


static func _opaque_id(value: Variant) -> bool:
	if not value is String or value.length() != 32:
		return false
	for digit in value:
		if digit not in "0123456789abcdef":
			return false
	return true


static func _bounded_text(path: String) -> String:
	var input := FileAccess.open(path, FileAccess.READ)
	if input == null or input.get_length() <= 0 or input.get_length() > _MAX_EVENT_BYTES:
		return ""
	var length := input.get_length()
	var bytes := input.get_buffer(length)
	return bytes.get_string_from_utf8() if bytes.size() == length else ""
