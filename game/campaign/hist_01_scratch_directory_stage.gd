extends RefCounted
## Physical scratch stage for disposable Linux proofs only. No event authority.

const SLOTS := 4


static func is_candidate_name(name: String) -> bool:
	for i in SLOTS:
		if name == ".candidate-%d" % i:
			return true
	return false


static func trusted_folder(path: String) -> DirAccess:
	if OS.get_name() != "Linux" or not path.is_absolute_path() or path.contains("://") \
			or path != path.simplify_path().trim_suffix("/") or path.get_file().is_empty():
		return null
	for scope: String in ["user://", "res://"]:
		var forbidden := ProjectSettings.globalize_path(scope).simplify_path().trim_suffix("/")
		if path == forbidden or path.begins_with(forbidden + "/"):
			return null
	var ancestor := path
	while ancestor != "/":
		var parent := DirAccess.open(ancestor.get_base_dir())
		if parent == null or parent.is_link(ancestor.get_file()) or not parent.dir_exists(ancestor.get_file()):
			return null
		ancestor = ancestor.get_base_dir()
	return DirAccess.open(path)


static func allocate(parent: String) -> String:
	for i in SLOTS:
		var path := parent.path_join(".candidate-%d" % i)
		if DirAccess.make_dir_absolute(path) == OK:
			return path
	return ""


static func publish(candidate: String, destination: String, terminal: String) -> Error:
	var parent := candidate.get_base_dir()
	var root := DirAccess.open(parent)
	if OS.get_name() != "Linux" or root == null or parent != destination.get_base_dir() \
			or not is_candidate_name(candidate.get_file()) or not destination.get_file().begins_with("revision-") \
			or root.is_link(candidate.get_file()) or root.is_link(destination.get_file()) \
			or root.file_exists(destination.get_file()) or root.dir_exists(destination.get_file()):
		return ERR_ALREADY_EXISTS
	var folder := DirAccess.open(candidate)
	if folder == null or folder.is_link(terminal):
		return ERR_INVALID_DATA
	folder.include_hidden = true
	if folder.get_files() != PackedStringArray([terminal]) or not folder.get_directories().is_empty():
		return ERR_INVALID_DATA
	var file := FileAccess.open(candidate.path_join(terminal), FileAccess.READ)
	if file == null or file.get_length() <= 0:
		return ERR_INVALID_DATA
	file.close()
	# Cooperating writers never create/empty a canonical folder. A concurrently
	# published nonempty destination cannot be replaced on the same local FS.
	return DirAccess.rename_absolute(candidate, destination)
