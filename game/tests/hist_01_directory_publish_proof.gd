extends RefCounted
## Scratch-only two-revision filesystem witness; no story or custody authority.

const RECEIPT := "receipt.json"
const MAX := 512
const CANDIDATES := 4

static func inspect(path: String) -> Dictionary:
	var root := _open_scratch(path)
	if root == null:
		return {"outcome": "invalid_root"}
	var receipt := {}
	for number in [1, 2]:
		var key := "%04d" % number
		var name := "revision-" + key
		var prior: String = receipt.get("sha256", "")
		if root.is_link(name) or root.file_exists(name):
			return {"outcome": "invalid", "verified_prefix": receipt}
		if not root.dir_exists(name):
			if number == 1 and (root.dir_exists("revision-0002") or root.file_exists("revision-0002") or root.is_link("revision-0002")):
				return {"outcome": "invalid", "verified_prefix": receipt}
			return {"outcome": "available", "next": key, "verified_prefix": receipt}
		var record := _read(root.get_current_dir().path_join(name), key, prior)
		if record.is_empty():
			return {"outcome": "invalid", "verified_prefix": receipt}
		receipt = record
	return {"outcome": "complete", "verified_prefix": receipt}

static func publish(parent: String, expected: String, previous: String, transition: String) -> Dictionary:
	var view := inspect(parent)
	if view.outcome != "available" or view.next != expected or view.verified_prefix.get("sha256", "") != previous:
		return view
	if transition not in ["prefix", "protect", "abandon"]:
		return {"outcome": "invalid_intent"}
	var data := {"revision": expected, "prior": previous, "transition": transition, "receipt": "fixture/" + transition}
	var canonical := JSON.stringify(data)
	var encoded := canonical.sha256_text() + "\n" + canonical
	var candidate := ""
	for i in CANDIDATES:
		var path := parent.path_join(".candidate-%d" % i)
		if DirAccess.make_dir_absolute(path) == OK:
			candidate = path
			break
	if candidate.is_empty():
		return {"outcome": "scratch_full"}
	var file := FileAccess.open(candidate.path_join(RECEIPT), FileAccess.WRITE)
	if file == null or not file.store_string(encoded):
		return {"outcome": "write_failed"}
	file.flush()
	var error := file.get_error()
	file.close()
	var verified := _read(candidate, expected, previous)
	if error != OK or verified.get("sha256") != canonical.sha256_text():
		return {"outcome": "verify_failed"}
	var preflight := inspect(parent)
	if preflight != view:
		return preflight
	# Both paths have the same validated parent. Only validated nonempty
	# candidates can publish. Never create canonical dirs before this call.
	if DirAccess.rename_absolute(candidate, parent.path_join("revision-" + expected)) != OK:
		var winner := inspect(parent)
		return winner if winner != view else {"outcome": "unsupported_or_failed"}
	var committed := _read(parent.path_join("revision-" + expected), expected, previous)
	return {"outcome": "published", "verified_prefix": committed} if committed == verified else {"outcome": "invalid"}

static func _read(path: String, revision: String, prior: String) -> Dictionary:
	var folder := DirAccess.open(path)
	if folder == null or folder.is_link(RECEIPT) or folder.dir_exists(RECEIPT):
		return {}
	folder.include_hidden = true
	if folder.get_files() != PackedStringArray([RECEIPT]) or not folder.get_directories().is_empty():
		return {}
	var file := FileAccess.open(path.path_join(RECEIPT), FileAccess.READ)
	if file == null or file.get_length() < 66 or file.get_length() > MAX:
		return {}
	var bytes := file.get_buffer(file.get_length())
	var encoded := bytes.get_string_from_utf8()
	if encoded.to_utf8_buffer() != bytes or encoded.length() < 66:
		return {}
	var canonical := encoded.substr(65)
	var sha := canonical.sha256_text()
	var parser := JSON.new()
	if encoded[64] != "\n" or encoded.left(64) != sha or parser.parse(canonical) != OK:
		return {}
	var data: Variant = parser.data
	if not data is Dictionary or data.size() != 4 or JSON.stringify(data) != canonical or data.get("revision") != revision \
			or data.get("prior") != prior or data.get("transition") not in ["prefix", "protect", "abandon"] \
			or data.get("receipt") != "fixture/" + data.transition:
		return {}
	data["sha256"] = sha
	return data

static func _open_scratch(path: String) -> DirAccess:
	if OS.get_name() != "Linux" or not path.is_absolute_path() or path.contains("://") \
			or path != path.simplify_path().trim_suffix("/") or path.get_file().is_empty():
		return null
	for scope: String in ["user://", "res://"]:
		var forbidden := ProjectSettings.globalize_path(scope).simplify_path().trim_suffix("/")
		if path == forbidden or path.begins_with(forbidden + "/"):
			return null
	# The caller supplies a fresh trusted local filesystem root. Reject symlinks
	# and paths not explicitly provisioned for this test; no liveness oracle.
	var ancestor := path
	while ancestor != "/":
		var parent := DirAccess.open(ancestor.get_base_dir())
		if parent == null or parent.is_link(ancestor.get_file()) or not parent.dir_exists(ancestor.get_file()):
			return null
		ancestor = ancestor.get_base_dir()
	var root := DirAccess.open(path)
	if root == null or root.is_link(".ota-directory-publish-proof") or not root.file_exists(".ota-directory-publish-proof"):
		return null
	return root
