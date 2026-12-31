extends RefCounted
## Optional start-only slot, not connected to a scene, save slot or evidence store.
## The caller must provide a dedicated name under a trusted existing local parent.
## Only cooperating writers are supported; no power-loss/fsync guarantee.

const V1 := preload("res://campaign/hist_01.gd")
const SCHEMA := "gsa-ota-hist-01-start-v2"
const MISSION := "HIST-01"
const COMMITTED := "start.json"
const STAGED := ".start.pending"
const _MAX_BYTES := 1024

var _path: String
var _variant: String


static func open_slot(path: String, variant: String) -> RefCounted:
	if path.is_empty() or variant not in V1.VARIANTS:
		return null
	var absolute := ProjectSettings.globalize_path(path).simplify_path()
	if not absolute.is_absolute_path() or absolute.get_file() in ["", ".", ".."]:
		return null
	var slot := new()
	slot._path = absolute
	slot._variant = variant
	return slot


func inspect() -> Dictionary:
	var parent := DirAccess.open(_path.get_base_dir())
	if parent == null or parent.is_link(_path.get_file()):
		return {"outcome": "invalid_slot"}
	if parent.file_exists(_path.get_file()):
		var legacy: Variant = _read_json(_path)
		if legacy is Dictionary and legacy.size() == 3 and legacy.get("schema") == V1.SLOT_VERSION \
				and legacy.get("variant") == _variant and legacy.get("state") in V1.STATES:
			return {"outcome": "legacy_slot", "state": legacy.state}
		return {"outcome": "invalid_slot"}
	if not parent.dir_exists(_path.get_file()):
		return {"outcome": "available", "state": "available"}
	var slot := DirAccess.open(_path)
	if slot == null or slot.is_link(COMMITTED) or slot.dir_exists(COMMITTED):
		return {"outcome": "invalid_slot"}
	if not slot.file_exists(COMMITTED):
		# An abandoned reservation is not an assignment and is never reclaimed.
		return {"outcome": "reserved"}
	var record: Variant = _read_json(_path.path_join(COMMITTED), true)
	if not record is Dictionary or record.size() != 6 or record.get("schema") != SCHEMA \
			or record.get("mission") != MISSION or record.get("contract") != V1.CONTRACT_ID \
			or record.get("variant") != _variant or record.get("state") != "active" \
			or not _valid_id(record.get("assignment_id")):
		return {"outcome": "invalid_slot"}
	return _active("active", record)


func start() -> Dictionary:
	var current := inspect()
	if current.outcome != "available":
		return _not_started(current)

	# ATOMIC ownership: non-recursive mkdir must create a new directory.
	# A preflight existence check alone cannot arbitrate stale/process-racing readers.
	var reserved := DirAccess.make_dir_absolute(_path)
	if reserved != OK:
		current = inspect()
		return {"outcome": "save_failed"} if current.outcome == "available" else _not_started(current)

	var random := Crypto.new().generate_random_bytes(16)
	if random.size() != 16:
		return {"outcome": "save_failed"}
	var record := {
		"schema": SCHEMA, "mission": MISSION, "contract": V1.CONTRACT_ID,
		"variant": _variant, "state": "active", "assignment_id": random.hex_encode(),
	}
	var stage := _path.path_join(STAGED)
	var file := FileAccess.open(stage, FileAccess.WRITE)
	if file == null:
		return {"outcome": "save_failed"}
	var stored := file.store_string(JSON.stringify(record))
	file.flush()
	var code := file.get_error()
	file.close()
	if not stored or code != OK:
		return {"outcome": "save_failed"}

	# Only the mkdir winner writes inside its new directory. Same-directory rename
	# publishes the single sealed record. Nothing deletes or takes over a reservation.
	if DirAccess.rename_absolute(stage, _path.path_join(COMMITTED)) != OK:
		return {"outcome": "save_failed"}
	var result := _active("started", record)
	result["event"] = "contract_accepted"
	return result


static func _not_started(current: Dictionary) -> Dictionary:
	if current.outcome == "active":
		current["outcome"] = "already_started"
	return current


static func _active(outcome: String, record: Dictionary) -> Dictionary:
	return {"outcome": outcome, "state": "active", "assignment": record}


static func _read_json(path: String, canonical := false) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > _MAX_BYTES:
		return null
	var length := file.get_length()
	var bytes := file.get_buffer(length)
	if bytes.size() != length:
		return null
	var raw := bytes.get_string_from_utf8()
	var parser := JSON.new()
	if parser.parse(raw) != OK or (canonical and JSON.stringify(parser.data) != raw):
		return null
	return parser.data


static func _valid_id(value: Variant) -> bool:
	if not value is String or value.length() != 32:
		return false
	for digit in value:
		if not digit in "0123456789abcdef":
			return false
	return true
