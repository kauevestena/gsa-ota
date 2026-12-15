extends RefCounted
## HIST-01 story state only. Never opens or consumes a practice save.
## Only the story product service may supply validate_product; no gameplay
## caller or input action is wired until full story acquisition/QC exists.

const CONTRACT_ID := "contract_hist_01"
const SUCCESSOR := "HIST-02"
const SLOT_VERSION := "gsa-ota-hist-01-v1"
const STATES := ["available", "active", "completed"]
const VARIANTS := ["ordinary", "calm"]

var _state := "available"
var _path := ""
var _variant := ""
var _validate_product := Callable()


static func open_slot(path: String, variant: String, validate_product := Callable()) -> RefCounted:
	if path.is_empty() or variant not in VARIANTS:
		return null
	var campaign := new()
	campaign._path = ProjectSettings.globalize_path(path)
	campaign._variant = variant
	campaign._validate_product = validate_product
	if not FileAccess.file_exists(path):
		return campaign
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		return null
	var record: Variant = parser.data
	if not record is Dictionary or record.size() != 3 or record.get("schema") != SLOT_VERSION \
			or record.get("variant") != variant or record.get("state") not in STATES:
		return null
	campaign._state = record.state
	return campaign


func snapshot(outcome: String) -> Dictionary:
	var completed := _state == "completed"
	return {
		"outcome": outcome,
		"state": _state,
		"story_coords": 400 if completed else 0,
		"story_xp": 100 if completed else 0,
		"story_reputation": 2 if completed else 0,
		"unlocked": [SUCCESSOR] if completed else [],
		"vehicle_unlocks": [],
	}


func inspect() -> Dictionary:
	return snapshot(_state)


func training_settled() -> Dictionary:
	return snapshot("ignored")


func start() -> Dictionary:
	if _state != "available":
		return snapshot("already_started")
	return snapshot("started" if _commit("active") else "save_failed")


func skip_scene() -> Dictionary:
	return snapshot("skipped" if _state == "active" else "not_active")


func deliver(contract_id: String, product: Dictionary) -> Dictionary:
	if contract_id != CONTRACT_ID:
		return snapshot("wrong_contract")
	if _state == "available":
		return snapshot("not_started")
	if _state == "completed":
		return snapshot("already_settled")
	if not _validate_product.is_valid() or _validate_product.call(product) != true:
		return snapshot("qc_failed")
	return snapshot("settled" if _commit("completed") else "save_failed")


func _commit(next_state: String) -> bool:
	var stage := "%s.%d.%d.tmp" % [_path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(stage, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({
		"schema": SLOT_VERSION, "variant": _variant, "state": next_state,
	}))
	file.flush()
	var code := file.get_error()
	file.close()
	if code == OK:
		code = DirAccess.rename_absolute(stage, _path)
	if code != OK:
		DirAccess.remove_absolute(stage)
		return false
	_state = next_state
	return true
