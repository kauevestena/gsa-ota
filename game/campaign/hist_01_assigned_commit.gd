extends RefCounted
## Disposable single-artifact proof. Publication and its registration receipt
## have one authority: a verified terminal file in the exact active namespace.

const Start := preload("res://campaign/hist_01_assignment_start.gd")
const Captures := preload("res://campaign/hist_01_assignment_capture.gd")
const Codec := preload("res://campaign/hist_01_assigned_payload_codec.gd")
const TERMINAL := "registered.bin"
const STAGE := ".unpublished"
const MAGIC := "ota-hist01-assigned-commit/1\n"
const DIGEST_BYTES := 64
const MAX_FILE_BYTES := Codec.MAX_ENCODED_BYTES


static func commit(slot: Start, pending: Captures.PendingBatch, storage: DirAccess) -> Dictionary:
	var active := _active(slot)
	if active.is_empty() or pending == null or not pending._from_active_issuer(active):
		return {"outcome": "not_eligible"}
	var root := _root(storage)
	if root.is_empty():
		return {"outcome": "invalid_root"}
	var payload := pending.snapshot()
	var body := Codec.encode(payload, active, MAX_FILE_BYTES - MAGIC.length() - DIGEST_BYTES)
	var digest := _digest(body)
	if body.is_empty() or digest.is_empty():
		return {"outcome": "invalid_pending"}

	var folder := root.path_join(active.assignment_id)
	var known := _namespace(root, active.assignment_id)
	if known != "available":
		return _repeat(known, folder, slot, active, body)
	if DirAccess.make_dir_absolute(folder) != OK:
		known = _namespace(root, active.assignment_id)
		return {"outcome": "write_failed"} if known == "available" else _repeat(known, folder, slot, active, body)

	var staging := folder.path_join(STAGE)
	var file := FileAccess.open(staging, FileAccess.WRITE)
	if file == null:
		return {"outcome": "write_failed"}
	var wrote := file.store_string(MAGIC + digest) and file.store_buffer(body)
	file.flush()
	var error := file.get_error()
	file.close()
	if not wrote or error != OK or not _same_staged_bytes(staging, body, digest) \
			or not _canonical_staged_body(body, payload):
		return {"outcome": "write_failed"}
	if _active(slot) != active:
		return {"outcome": "not_eligible"}
	# Only the non-recursive mkdir winner can write this namespace. A failure
	# deliberately leaves it reserved; there is no cleanup or takeover.
	if DirAccess.rename_absolute(staging, folder.path_join(TERMINAL)) != OK:
		return {"outcome": "write_failed"}
	return _read_terminal(folder, slot, active, "protected")


static func inspect(slot: Start, storage: DirAccess) -> Dictionary:
	var active := _active(slot)
	if active.is_empty():
		return {"outcome": "not_eligible"}
	var root := _root(storage)
	if root.is_empty():
		return {"outcome": "invalid_root"}
	var state := _namespace(root, active.assignment_id)
	if state != "terminal":
		return {"outcome": state}
	return _read_terminal(root.path_join(active.assignment_id), slot, active, "protected")


static func _repeat(state: String, folder: String, slot: Start, active: Dictionary, body: PackedByteArray) -> Dictionary:
	if state != "terminal":
		return {"outcome": state}
	var committed := _read(folder.path_join(TERMINAL), active)
	if committed.is_empty():
		return {"outcome": "corrupt"}
	if _active(slot) != active:
		return {"outcome": "not_eligible"}
	return _receipt(committed, active, "already_protected") if committed.body == body else {"outcome": "conflict"}


static func _read_terminal(folder: String, slot: Start, active: Dictionary, outcome: String) -> Dictionary:
	var committed := _read(folder.path_join(TERMINAL), active)
	if _active(slot) != active:
		return {"outcome": "not_eligible"}
	return {"outcome": "corrupt"} if committed.is_empty() else _receipt(committed, active, outcome)


static func _receipt(data: Dictionary, active: Dictionary, outcome: String) -> Dictionary:
	return {"outcome": outcome, "registration": {
		"assignment_id": active.assignment_id, "mission": active.mission, "contract": active.contract,
		"variant": active.variant, "batch_id": data.digest, "observation_ids": data.ids,
	}, "payload": data.payload}


static func _active(slot: Start) -> Dictionary:
	if slot == null:
		return {}
	var result: Dictionary = slot.inspect()
	return result.assignment if result.outcome == "active" else {}


static func _root(storage: DirAccess) -> String:
	if storage == null:
		return ""
	var root := storage.get_current_dir().simplify_path().trim_suffix("/")
	var user := ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	var project := ProjectSettings.globalize_path("res://").simplify_path().trim_suffix("/")
	if root.is_empty() or not root.is_absolute_path() or root.get_file().is_empty() \
			or root.get_file().ends_with(":") or root.contains("://") \
			or root == user or root.begins_with(user + "/") \
			or root == project or root.begins_with(project + "/"):
		return ""
	var parent := DirAccess.open(root.get_base_dir())
	return root if parent != null and not parent.is_link(root.get_file()) and parent.dir_exists(root.get_file()) else ""


static func _namespace(root: String, id: String) -> String:
	var parent := DirAccess.open(root)
	if parent == null or parent.is_link(id) or parent.file_exists(id):
		return "corrupt"
	if not parent.dir_exists(id):
		return "available"
	var child := DirAccess.open(root.path_join(id))
	if child == null or child.is_link(TERMINAL) or child.dir_exists(TERMINAL):
		return "corrupt"
	# A staged file is never treated as a publication. A legitimate rename
	# also cannot leave both file names for the same one-shot commit.
	if child.file_exists(TERMINAL):
		return "corrupt" if child.file_exists(STAGE) or child.dir_exists(STAGE) or child.is_link(STAGE) else "terminal"
	return "reserved"


# A synchronous new commit just validated and hashed this immutable
# serialized body. Check the exact staged header, length and body against
# those bytes; do not re-deserialize and re-decode identical photo data.
# The published terminal is still independently opened and fully validated.
static func _same_staged_bytes(path: String, body: PackedByteArray, digest: String) -> bool:
	var prefix := (MAGIC + digest).to_ascii_buffer()
	var length := prefix.size() + body.size()
	if body.is_empty() or digest.length() != DIGEST_BYTES or length > MAX_FILE_BYTES:
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != length or file.get_buffer(prefix.size()) != prefix:
		return false
	return file.get_buffer(body.size()) == body


# Preserve the decoder's canonical Variant round trip before publication.
# Equality with the original validated plain-data snapshot is required;
# a malformed encoding must never become a terminal file. PNG pixels and
# digests need not be rechecked until the independent terminal read.
static func _canonical_staged_body(body: PackedByteArray, payload: Dictionary) -> bool:
	var decoded: Variant = bytes_to_var(body)
	return decoded is Dictionary and decoded == payload and var_to_bytes(decoded) == body


static func _read(path: String, active: Dictionary) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	var prefix_size := MAGIC.length() + DIGEST_BYTES
	if file == null or file.get_length() <= prefix_size or file.get_length() > MAX_FILE_BYTES:
		return {}
	var length := file.get_length() - prefix_size
	var header := file.get_buffer(prefix_size).get_string_from_ascii()
	var body := file.get_buffer(length)
	if not header.begins_with(MAGIC) or body.size() != length:
		return {}
	var decoded := Codec.decode(body, header.substr(MAGIC.length()), active, MAX_FILE_BYTES - prefix_size)
	if not decoded.is_empty():
		decoded["body"] = body
	return decoded


static func _digest(bytes: PackedByteArray) -> String:
	return Codec.digest(bytes)
