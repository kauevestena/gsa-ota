extends RefCounted
## Disposable ordered lifecycle proof. Not a live save or evidence store.
## Each revision has exactly one exclusive creator and one terminal record.

const SCHEMA := "ota-hist01-lifecycle-proof/1"
const TERMINAL := "event.json"
const STAGE := ".unpublished"
const MAX_REVISIONS := 32
const MAX_FIXTURE_BYTES := 64
const _MAX_EVENT_BYTES := 1024
const _PREFIX := "revision-"

var _root: String
var _variant: String
var _grant_stamp := RefCounted.new()


class ActiveGrant extends RefCounted:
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
		var forbidden := ProjectSettings.globalize_path(location).simplify_path().trim_suffix("/")
		if path == forbidden or path.begins_with(forbidden + "/"):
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
		"schema": "ota-hist01-active-frontier/1", "mission": "HIST-01",
		"contract": "contract_hist_01", "state": "active", "assignment_id": grant._id, "variant": _variant,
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


func _append(revision: int, operation: String, id: String, fixture := "") -> Dictionary:
	var current := _replay()
	if current.outcome != "ok":
		return current
	if current.revision != revision:
		return {"outcome": "stale"}
	if current.revision >= MAX_REVISIONS:
		return {"outcome": "capacity"}
	var event := {
		"schema": SCHEMA, "revision": str(revision + 1), "variant": _variant,
		"operation": operation, "assignment_id": id, "fixture": fixture, "previous_sha256": current.head,
	}
	# Validate and compute the outcome in a disposable projection, not game state.
	if not _apply(current, event):
		return {"outcome": "invalid_transition"}
	var folder := _root.path_join(_name(revision + 1))
	if DirAccess.make_dir_absolute(folder) != OK:
		var newer := _replay()
		if newer.outcome != "ok":
			return newer
		return {"outcome": "stale" if newer.revision != revision else "write_failed"}
	var staging := folder.path_join(STAGE)
	var file := FileAccess.open(staging, FileAccess.WRITE)
	if file == null:
		return {"outcome": "write_failed"}
	var canonical := JSON.stringify(event)
	var encoded: String = current.head + "\n" + canonical
	var wrote := file.store_string(encoded)
	file.flush()
	var error := file.get_error()
	file.close()
	if not wrote or error != OK or _bounded_text(staging) != encoded:
		return {"outcome": "write_failed"}
	# Once mkdir is owned no other cooperating event can overtake this frontier.
	# The verified rename is the only point that publishes the transition.
	if DirAccess.rename_absolute(staging, folder.path_join(TERMINAL)) != OK:
		return {"outcome": "write_failed"}
	var result := _snapshot(current)
	result["outcome"] = operation
	if operation == "start":
		result["event"] = "contract_accepted"
	return result


func _replay() -> Dictionary:
	var parent := DirAccess.open(_root.get_base_dir())
	if parent == null or parent.is_link(_root.get_file()):
		return {"outcome": "invalid"}
	var directory := DirAccess.open(_root)
	if directory == null:
		return {"outcome": "invalid"}
	directory.include_hidden = true
	var names := directory.get_directories()
	if not directory.get_files().is_empty() or names.size() > MAX_REVISIONS:
		return {"outcome": "invalid"}
	names.sort()
	var state := {
		"outcome": "ok", "revision": 0, "state": "available", "variant": _variant,
		"assignment_id": "", "receipt": {}, "used": {}, "head": "",
	}
	for i in names.size():
		var name := names[i]
		if name != _name(i + 1) or directory.is_link(name):
			return {"outcome": "invalid"}
		var path := _root.path_join(name)
		var child := DirAccess.open(path)
		if child == null or child.is_link(TERMINAL) or child.is_link(STAGE):
			return {"outcome": "invalid"}
		child.include_hidden = true
		var files := child.get_files()
		if not child.get_directories().is_empty():
			return {"outcome": "invalid"}
		if files.is_empty() or files == PackedStringArray([STAGE]):
			return {"outcome": "reserved" if i == names.size() - 1 else "invalid"}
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


func _apply(state: Dictionary, event: Dictionary) -> bool:
	if event.size() != 7 or event.get("schema") != SCHEMA or event.get("variant") != _variant \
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


static func _snapshot(state: Dictionary) -> Dictionary:
	var result := state.duplicate(true)
	result.erase("used")
	result.erase("head")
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
