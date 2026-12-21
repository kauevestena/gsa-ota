extends RefCounted
## Only IDs of prepared masked thumbnails. No images, custody, files, or rewards.
const CAPACITY := 30
const MESSAGE := {
	"added":"album.status.saved", "already_present":"album.status.already_saved",
	"needs_confirmation":"album.prompt.full_confirm_replacement", "replaced":"album.status.replaced",
}


static func restore(rows: Variant) -> Variant:
	var state := _copy(rows)
	return null if state.is_empty() else state.entries


static func apply(rows: Variant, request: Dictionary) -> Dictionary:
	var state := _copy(rows)
	var id: Variant = request.get("entry_id")
	if state.is_empty() or not _valid_id(id):
		return {}
	var entries: Array[String] = state.entries
	var indices: Dictionary[String, int] = state.indices
	if request.get("op") == "remove":
		var index: int = indices.get(id, -1)
		if index >= 0:
			entries.remove_at(index)
		return {"entries": entries, "removed": index >= 0}
	if request.get("op") != "add" or not request.get("prepared_masked") is bool or not request.prepared_masked:
		return {}
	var confirm: Variant = request.get("confirm", false)
	var target: Variant = request.get("replace_id", "")
	if not confirm is bool or not target is String:
		return {}

	var result := {"entries": entries, "privacy_masked": true}
	var status := "needs_confirmation"
	if indices.has(id):
		status = "already_present"
	elif entries.size() < CAPACITY:
		entries.append(id)
		status = "added"
	elif confirm and _valid_id(target):
		var at: int = indices.get(target, -1)
		if at < 0:
			result.message_key = "album.error.replace_target_not_found"
		else:
			entries[at] = id
			result.replaced_id = target
			status = "replaced"
	result.status = status
	if not result.has("message_key"):
		result.message_key = MESSAGE[status]
	return result


static func _copy(rows: Variant) -> Dictionary:
	if not rows is Array or rows.size() > CAPACITY:
		return {}
	var entries: Array[String] = []
	var indices: Dictionary[String, int] = {}
	for id: Variant in rows:
		if not _valid_id(id) or indices.has(id):
			return {}
		indices[id] = entries.size()
		entries.append(id)
	return {"entries": entries, "indices": indices}


static func _valid_id(id: Variant) -> bool:
	return id is String and not id.strip_edges().is_empty()
