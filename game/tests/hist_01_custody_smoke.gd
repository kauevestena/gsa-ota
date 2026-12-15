extends SceneTree
## Two independent process launches exercise exact custody restore and failure
## handling. Synthetic fixture pixels are used only for the storage protocol.

const Store := preload("res://campaign/hist_01_evidence_store.gd")
const Sensor := preload("res://campaign/hist_01_raw_image.gd")
const FIXTURE := "user://hist01-custody-test"
const VAULT := FIXTURE + "/vault"
const SENTINEL := FIXTURE + "/unchanged-practice-fixture.json"


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var ok := false
	if args == ["--write"]:
		ok = _write_phase()
	elif args == ["--restore"]:
		ok = _restore_phase()
	if not ok:
		printerr("HIST-01 local custody regression failed: ", args)
		quit(1)
	else:
		print("GSA_OTA_HIST01_CUSTODY_" + ("WRITE_PASS" if args[0] == "--write" else "RESTORE_PASS"))
		quit()


func _write_phase() -> bool:
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(FIXTURE)) \
			or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FIXTURE)) != OK:
		return false
	var keep := FileAccess.open(SENTINEL, FileAccess.WRITE)
	if keep == null:
		return false
	keep.store_string("unchanged original bytes")
	keep.close()
	if Store.offload([], VAULT).status != "empty" or not Store.slots(VAULT).is_empty():
		return false
	for seed in range(1, Store.MAX_BATCHES + 1):
		var outcome := Store.offload(_fixture(seed), VAULT)
		if outcome.status != "protected" or outcome.slot != seed:
			return false
	var repeated := Store.offload(_fixture(1), VAULT)
	var pending := _fixture(99)
	return repeated.status == "already_protected" and repeated.slot == 1 \
		and Store.offload(pending, VAULT).status == "full" and pending == _fixture(99) \
		and Store.slots(VAULT).size() == Store.MAX_BATCHES


func _restore_phase() -> bool:
	for slot in range(1, Store.MAX_BATCHES + 1):
		var loaded := Store.load_slot(slot, VAULT)
		if loaded.status != "verified" or loaded.records != _fixture(slot):
			return false
	var first := Store.load_slot(1, VAULT)
	var path := VAULT + ("/batch-01/raw-%s.bin" % first.digest)
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty() or not _put_bytes(path, bytes.slice(0, bytes.size() - 1)):
		return false
	var truncated := FileAccess.get_file_as_bytes(path)
	if Store.load_slot(1, VAULT).status != "corrupt" \
			or Store.offload(_fixture(1), VAULT).status != "protected_copy_unreadable" \
			or FileAccess.get_file_as_bytes(path) != truncated:
		return false

	# The forged container filename has its correct checksum, and the PNG's
	# checksum is also updated: truncated image structure must still fail.
	var shortened := _fixture(4)
	shortened[0].png = shortened[0].png.slice(0, shortened[0].png.size() - 12)
	shortened[0].metadata.png_sha256 = _digest(shortened[0].png)
	var previous := Store.load_slot(4, VAULT)
	var rewritten := var_to_bytes({"schema": Store.SCHEMA, "records": shortened})
	var dir := VAULT + "/batch-04"
	if DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join("raw-%s.bin" % previous.digest))) != OK \
			or not _put_bytes(dir.path_join("raw-%s.bin" % _digest(rewritten)), rewritten) \
			or Store.load_slot(4, VAULT).status != "corrupt" \
			or Store.offload(shortened, VAULT).status != "invalid":
		return false

	# The already-validated readback must reject a different complete
	# body, even if the file's own digest, schema and data are all valid.
	var folder := FIXTURE + "/readback"
	var stage_path := folder.path_join(".incoming")
	var a := _fixture(6)
	var a_bytes := var_to_bytes({"schema": Store.SCHEMA, "records": a})
	var b_bytes := var_to_bytes({"schema": Store.SCHEMA, "records": _fixture(7)})
	var a_digest := _digest(a_bytes)
	var b_digest := _digest(b_bytes)
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(stage_path)) != OK \
			or not _put_bytes(stage_path.path_join("raw-%s.bin" % a_digest), a_bytes) \
			or Store._read(stage_path, a_bytes).records != a \
			or Store._read(stage_path, b_bytes).status != "corrupt" \
			or DirAccess.remove_absolute(ProjectSettings.globalize_path(stage_path.path_join("raw-%s.bin" % a_digest))) != OK:
		return false
	# A mismatched staged pathname digest must not allow an atomic
	# publication. This uses a test-only folder outside the main fixture.
	var rejected := Store._commit(ProjectSettings.globalize_path(folder),
		ProjectSettings.globalize_path(stage_path), a_bytes, b_digest)
	if rejected.status != "write_failed" or not Store.slots(folder).is_empty():
		return false

	var stage := VAULT + "/.incoming"
	if DirAccess.make_dir_absolute(ProjectSettings.globalize_path(stage)) != OK \
			or not _put_bytes(stage + "/partial.bin", PackedByteArray([1, 2, 3])):
		return false
	return Store.offload(_fixture(100), VAULT).status == "interrupted_or_busy" \
		and Store.slots(VAULT).size() == Store.MAX_BATCHES \
		and Store.load_slot(2, VAULT).records == _fixture(2) \
		and FileAccess.get_file_as_string(SENTINEL) == "unchanged original bytes"


func _fixture(seed: int) -> Array:
	var image := Image.create(Sensor.IMAGE_SIZE.x, Sensor.IMAGE_SIZE.y, false, Image.FORMAT_RGB8)
	image.fill(Color(0.25, float(seed % 64) / 64.0, 0.42))
	var records := []
	for i in range(2):
		var pose := Sensor.optical_pose(Vector3(20.125, 0, 0), 26.0 if i == 1 else 0.0)
		records.append(Sensor.from_render(image, pose, "facade_01", 200 + seed * 2 + i,
			"hist01-capture-%04d" % (i + 1), 100).snapshot())
	return records


func _put_bytes(path: String, bytes: PackedByteArray) -> bool:
	var writer := FileAccess.open(path, FileAccess.WRITE)
	if writer == null:
		return false
	writer.store_buffer(bytes)
	writer.flush()
	var code := writer.get_error()
	writer.close()
	return code == OK


func _digest(bytes: PackedByteArray) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	return digest.finish().hex_encode()
