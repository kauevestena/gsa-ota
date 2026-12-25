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
	var gallery := Store.load_slot(1, VAULT, true)
	var decoded := Image.new()
	if first.has("first_image") or gallery.status != "verified" or gallery.digest != first.digest \
			or gallery.records != first.records or gallery.first_image == null \
			or decoded.load_png_from_buffer(first.records[0].png) != OK \
			or gallery.first_image.get_data() != decoded.get_data():
		return false
	# The returned working image must not enter another read or custody.
	gallery.first_image.fill(Color.RED)
	if Store.load_slot(1, VAULT, true).first_image.get_data() != decoded.get_data():
		return false
	var path := VAULT + ("/batch-01/raw-%s.bin" % first.digest)
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty() or not _put_bytes(path, bytes.slice(0, bytes.size() - 1)):
		return false
	var truncated := FileAccess.get_file_as_bytes(path)
	if Store.load_slot(1, VAULT).status != "corrupt" \
			or Store.offload(_fixture(1), VAULT).status != "protected_copy_unreadable" \
			or FileAccess.get_file_as_bytes(path) != truncated:
		return false

	if not _verify_staged_read_source():
		return false
	print("GSA_OTA_HIST01_STAGED_PNG_VALIDATION_PASS")
	print("GSA_OTA_HIST01_STAGED_EXACT_READBACK_PASS 6")

	if not _verify_repeat_digest_boundary():
		return false
	print("GSA_OTA_HIST01_REPEAT_PNG_VALIDATION_PASS")
	print("GSA_OTA_HIST01_VALIDATED_FIRST_IMAGE_PASS")
	if not _verify_display_worker_boundary():
		return false
	if not _verify_gallery_decode_memo() or not _verify_two_copy_memo() or not _verify_offload_pinned_prefix():
		return false
	if not _verify_detached_decode_memo():
		return false
	if not _verify_large_copy_prefix_memo():
		return false
	if not _verify_large_fresh_offload():
		return false
	if not _cpu_affinity_gate():
		push_error("Linux CPU affinity would start duplicate work on a single core")
		return false
	print("GSA_OTA_HIST01_BOUNDED_PNG_VALIDATION_PASS")

	if not _verify_repeat_file_equality():
		return false
	print("GSA_OTA_HIST01_REPEAT_OFFLOAD_BYTES_PASS")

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

	var stage := VAULT + "/.incoming"
	if DirAccess.make_dir_absolute(ProjectSettings.globalize_path(stage)) != OK \
			or not _put_bytes(stage + "/partial.bin", PackedByteArray([1, 2, 3])):
		return false
	return Store.offload(_fixture(100), VAULT).status == "interrupted_or_busy" \
		and Store.slots(VAULT).size() == Store.MAX_BATCHES \
		and Store.load_slot(2, VAULT).records == _fixture(2) \
		and FileAccess.get_file_as_string(SENTINEL) == "unchanged original bytes"


func _verify_staged_read_source() -> bool:
	# This scratch folder is not a visible slot. First validate the source
	# through the same full check run before production creates a stage.
	var folder := FIXTURE + "/stage-source-check"
	if DirAccess.make_dir_absolute(ProjectSettings.globalize_path(folder)) != OK:
		return false
	var source := _fixture(3)
	var alternative := _fixture(4)
	if not Store._valid_records(source) or not Store._valid_records(alternative):
		return false
	var original := var_to_bytes({"schema": Store.SCHEMA, "records": source})
	var wanted := "raw-%s.bin" % _digest(original)
	var expected_path := folder.path_join(wanted)
	for kind in ["unchanged", "different_valid_png", "different_valid_pose", "changed_metadata", "truncated", "stray_file"]:
		var candidate: Array = source.duplicate(true)
		if kind == "different_valid_png":
			candidate[0].png = alternative[0].png
			candidate[0].metadata.png_sha256 = _digest(candidate[0].png)
		elif kind == "different_valid_pose":
			candidate[0].metadata.pose.origin_enu_m[0] += 1.0
		elif kind == "changed_metadata":
			candidate[0].metadata.qc_status = "approved"
		var bytes := var_to_bytes({"schema": Store.SCHEMA, "records": candidate})
		if kind == "truncated":
			bytes.resize(bytes.size() - 1)
		var path := expected_path if kind == "truncated" else folder.path_join("raw-%s.bin" % _digest(bytes))
		if not _put_bytes(path, bytes):
			return false
		var stray := folder.path_join("unexpected.bin")
		if kind == "stray_file" and not _put_bytes(stray, PackedByteArray([1])):
			return false
		var normal: Dictionary = Store._read(ProjectSettings.globalize_path(folder))
		var normal_status := "corrupt" if kind in ["changed_metadata", "truncated", "stray_file"] else "verified"
		if normal.status != normal_status or (kind == "unchanged" and normal.records != source):
			return false
		# Test the same authoritative staged filename even when the data
		# is a separately valid but different archive of the same size.
		if path != expected_path and DirAccess.rename_absolute(ProjectSettings.globalize_path(path),
				ProjectSettings.globalize_path(expected_path)) != OK:
			return false
		if Store._same_protected_payload(ProjectSettings.globalize_path(folder), wanted, original) != (kind == "unchanged"):
			return false
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(expected_path)) != OK:
			return false
		if kind == "stray_file" and DirAccess.remove_absolute(ProjectSettings.globalize_path(stray)) != OK:
			return false
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)) == OK


func _fixture(seed: int) -> Array:
	var image := Image.create(Sensor.IMAGE_SIZE.x, Sensor.IMAGE_SIZE.y, false, Image.FORMAT_RGB8)
	image.fill(Color(0.25, float(seed % 64) / 64.0, 0.42))
	var records := []
	for i in range(2):
		var pose := Sensor.optical_pose(Vector3(20.125, 0, 0), 26.0 if i == 1 else 0.0)
		records.append(Sensor.from_render(image, pose, "facade_01", 200 + seed * 2 + i,
			"hist01-capture-%04d" % (i + 1), 100).snapshot())
	return records


func _verify_repeat_digest_boundary() -> bool:
	var seed := _fixture(3)
	var other := _fixture(4)
	if seed[0].png != seed[1].png or seed[0].png == other[0].png:
		return false
	var folder := FIXTURE + "/repeat-digest-check"
	var global := ProjectSettings.globalize_path(folder)
	if DirAccess.make_dir_recursive_absolute(global) != OK:
		return false
	for outcome in ["verified", "distinct", "corrupt"]:
		var records := seed.duplicate(true)
		if outcome != "verified":
			records[1].png = other[0].png
		if outcome == "distinct":
			records[1].metadata.png_sha256 = _digest(records[1].png)
		# Every file has a valid outer checksum, even the misleading digest.
		var bytes := var_to_bytes({"schema": Store.SCHEMA, "records": records})
		var path := folder.path_join("raw-%s.bin" % _digest(bytes))
		if not _put_bytes(path, bytes):
			return false
		var read := Store._read(global, true)
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) != OK:
			return false
		if outcome == "corrupt":
			if Store._valid_records(records) or read.status != "corrupt" or read.has("first_image"):
				return false
		else:
			var decoded := Image.new()
			if read.status != "verified" or read.records != records or read.first_image == null \
					or decoded.load_png_from_buffer(records[0].png) != OK \
					or read.first_image.get_data() != decoded.get_data():
				return false
	return true


func _verify_display_worker_boundary() -> bool:
	var folder := FIXTURE + "/multiple-validations"
	var global := ProjectSettings.globalize_path(folder)
	if DirAccess.make_dir_recursive_absolute(global) != OK:
		return false
	var records := []
	var photo := Image.create(Sensor.IMAGE_SIZE.x, Sensor.IMAGE_SIZE.y, false, Image.FORMAT_RGB8)
	var pose := Sensor.optical_pose(Vector3(20.125, 0, 0), 0.0)
	for i in 10:
		# Last capture duplicates the first byte stream exactly.
		photo.fill(Color(0.2, float(i % 9) / 16.0, 0.35))
		records.append(Sensor.from_render(photo, pose, "facade_01", 300 + i,
			"hist01-capture-%04d" % (i + 1), 100).snapshot())
	if records[9].png != records[0].png or records[8].png == records[0].png:
		return false
	var first := Image.new()
	if first.load_png_from_buffer(records[0].png) != OK:
		return false
	var offload_root := FIXTURE + "/bounded-offload"
	for corrupt in [false, true]:
		var witness: Array = records.duplicate(true)
		if corrupt:
			# The individual PNG checksum and enclosing file hash agree.
			# Missing PNG end must still prevent first-image publication.
			witness[9].png = witness[9].png.slice(0, witness[9].png.size() - 12)
			witness[9].metadata.png_sha256 = _digest(witness[9].png)
		var bytes := var_to_bytes({"schema": Store.SCHEMA, "records": witness})
		var path := folder.path_join("raw-%s.bin" % _digest(bytes))
		if not _put_bytes(path, bytes):
			return false
		var review := Store._read(global, true)
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) != OK:
			return false
		var receipt := Store.offload(witness, offload_root)
		if corrupt:
			if review.status != "corrupt" or review.has("first_image") or receipt.status != "invalid" \
					or Store.slots(offload_root) != [1] \
					or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(offload_root.path_join(".incoming"))):
				return false
		elif review.status != "verified" or review.records != records or review.first_image == null \
				or review.first_image.get_data() != first.get_data() or receipt.status != "protected":
			return false
	# A valid but different PNG may claim an earlier digest. Both can be
	# scheduled before workers finish; literal inequality must never
	# become a duplicate verdict, even with an exact prior decode memo.
	var memo := Store.GalleryDecodeMemo.new()
	var seeded := Store.load_slot(1, offload_root, true, memo)
	if seeded.status != "verified":
		return false
	for index in [1, 8]:
		var mismatched: Array = records.duplicate(true)
		mismatched[index].metadata.png_sha256 = records[0].metadata.png_sha256
		var forged := var_to_bytes({"schema": Store.SCHEMA, "records": mismatched})
		var forged_path := folder.path_join("raw-%s.bin" % _digest(forged))
		if not _put_bytes(forged_path, forged):
			return false
		var verdict := Store._read(global, true, memo)
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(forged_path)) != OK \
				or verdict.status != "corrupt" or verdict.has("first_image") \
				or Store.offload(mismatched, offload_root, memo).status != "invalid" \
				or memo._digest != seeded.digest:
			return false
	print("GSA_OTA_HIST01_PARALLEL_HASH_EXACT_PASS 2")
	var readback := Store.load_slot(1, offload_root)
	if readback.status != "verified" or readback.records != records \
			or Store.offload(records, offload_root).status != "already_protected":
		return false
	print("GSA_OTA_HIST01_BOUNDED_OFFLOAD_VALIDATION_PASS")
	return DirAccess.remove_absolute(global) == OK


func _verify_offload_pinned_prefix() -> bool:
	var folder := FIXTURE + "/repeat-prefix-vault"
	var memo := Store.GalleryDecodeMemo.new()
	var full: Array = []
	for i in 10:
		var row: Dictionary = _fixture(135 + i)[0]
		row.metadata.capture_id = "hist01-capture-%04d" % (i + 1)
		row.metadata.session_started_monotonic_usec = 2000
		row.metadata.trigger_monotonic_usec = 2000 + i
		full.append(row)
	var prefix := full.slice(0, 8)
	var cold := Store.offload(prefix, folder, memo)
	var first := Store.load_slot(1, folder, true)
	if cold.status != "protected" or first.status != "verified" or memo._digest != first.digest \
			or Store.offload(prefix, folder, memo).status != "already_protected":
		return false
	var wrong := full.duplicate(true)
	wrong[4].png = wrong[4].png.slice(0, -12)
	wrong[4].metadata.png_sha256 = _digest(wrong[4].png)
	if Store.offload(wrong, folder, memo).status != "invalid" or memo._digest != first.digest:
		return false
	var changed := full.duplicate(true)
	changed[7].metadata.privacy_status = "approved"
	if Store.offload(changed, folder, memo).status != "invalid" or memo._digest != first.digest:
		return false
	var appended := Store.offload(full, folder, memo)
	var second := Store.load_slot(2, folder, true)
	if appended != {"status": "protected", "slot": 2} or second.status != "verified" \
			or second.records != full or second.first_image.get_data() != first.first_image.get_data():
		return false
	var archive := folder + "/batch-02/raw-%s.bin" % second.digest
	var exact := FileAccess.get_file_as_bytes(archive)
	var damaged := exact.slice(0, -1)
	if exact.is_empty() or not _put_bytes(archive, damaged) \
			or Store.offload(full, folder, memo).status != "protected_copy_unreadable" \
			or Store.load_slot(2, folder, true, memo).status != "corrupt" \
			or FileAccess.get_file_as_bytes(archive) != damaged:
		return false
	print("GSA_OTA_HIST01_OFFLOAD_BYTE_PREFIX_PASS 10")
	return true


func _verify_two_copy_memo() -> bool:
	var folder := FIXTURE + "/two-copy-vault"
	var memo := Store.GalleryDecodeMemo.new()
	var copies := []
	for i in 3:
		if Store.offload(_fixture(31 + i), folder).status != "protected":
			return false
		var baseline := Store.load_slot(i + 1, folder, true)
		if baseline.status != "verified":
			return false
		copies.append(baseline)
	var first := Store.load_slot(1, folder, true, memo)
	var second := Store.load_slot(2, folder, true, memo)
	if first.status != "verified" or second.status != "verified" \
			or memo._for_copy(first.digest, 2).size() != 2 \
			or memo._for_copy(second.digest, 2).size() != 2 \
			or not memo._for_copy(first.digest, 1).is_empty():
		return false
	for i in [0, 1, 0]:
		var view := Store.load_slot(i + 1, folder, true, memo)
		if view.status != "verified" or view.records != copies[i].records \
				or view.digest != copies[i].digest or view.first_image == null \
				or view.first_image.get_data() != copies[i].first_image.get_data():
			return false
	var third := Store.load_slot(3, folder, true, memo)
	if third.status != "verified" or not memo._for_copy(second.digest, 2).is_empty() \
			or memo._for_copy(first.digest, 2).size() != 2 \
			or memo._for_copy(third.digest, 2).size() != 2:
		return false
	var prior_path := folder + ("/batch-01/raw-%s.bin" % first.digest)
	var raw := FileAccess.get_file_as_bytes(prior_path)
	var shortened := raw.slice(0, raw.size() - 1)
	if raw.is_empty() or not _put_bytes(prior_path, shortened):
		return false
	var unavailable := Store.load_slot(1, folder, true, memo)
	if unavailable.status != "corrupt" or unavailable.has("first_image") \
			or FileAccess.get_file_as_bytes(prior_path) != shortened:
		return false
	# Test the memo's retention quota independently of archive validation.
	memo.clear()
	var half := PackedByteArray()
	half.resize(Store.GalleryDecodeMemo.LIMIT / 2)
	var beyond := half.duplicate()
	beyond.append(0)
	memo._remember("left-budget", [{"png": half}])
	memo._remember("right-budget", [{"png": half}])
	if memo._current_size + memo._earlier_size != Store.GalleryDecodeMemo.LIMIT:
		return false
	memo._remember("right-budget", [{"png": beyond}])
	if memo._current_size != beyond.size() or not memo._for_copy("left-budget", 1).is_empty():
		return false
	memo._remember("right-half", [{"png": half}])
	memo._remember("second-half", [{"png": half}])
	if memo._current_size + memo._earlier_size != Store.GalleryDecodeMemo.LIMIT:
		return false
	memo._remember("over-budget", [{"png": beyond}])
	if memo._earlier_size != 0 or not memo._for_copy("second-half", 1).is_empty():
		return false
	memo.clear()
	if not memo._for_copy("over-budget", 1).is_empty() or not memo._for_copy("right-half", 1).is_empty():
		return false
	print("GSA_OTA_HIST01_TWO_COPY_DECODE_MEMO_PASS")
	return true


# A large exact copy may retain a prefix of independently validated PNG
# byte streams under the existing 4 MiB quota. It must never retain an
# omitted stream, accept a forged record, or reuse a first-display image.
func _verify_large_copy_prefix_memo() -> bool:
	var folder := FIXTURE + "/large-prefix-vault"
	var memo := Store.GalleryDecodeMemo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 508733
	var noise := PackedByteArray()
	noise.resize(Sensor.IMAGE_SIZE.x * Sensor.IMAGE_SIZE.y * 3)
	for i in range(0, noise.size(), 3):
		var word := rng.randi()
		noise[i] = word & 255
		noise[i + 1] = (word >> 8) & 255
		noise[i + 2] = (word >> 16) & 255
	var image := Image.create_from_data(Sensor.IMAGE_SIZE.x, Sensor.IMAGE_SIZE.y, false, Image.FORMAT_RGB8, noise)
	var pose := Sensor.optical_pose(Vector3(20.125, 0, 0), 0.0)
	var records := []
	var total := 0
	for i in 9:
		image.set_pixel(0, 0, Color8(i, 255 - i, 12 + i))
		var row: Dictionary = Sensor.from_render(image, pose, "facade_01", 1000 + i,
			"hist01-capture-%04d" % (i + 1), 100).snapshot()
		total += row.png.size()
		records.append(row)
	if total <= Store.GalleryDecodeMemo.LIMIT or Store.offload(records, folder, memo).status != "protected":
		return false
	var prior := memo._pngs
	var retained := prior.size()
	var bytes := 0
	for i in retained:
		if prior[i] != records[i].png:
			return false
		bytes += prior[i].size()
	if retained < 2 or retained >= records.size() or bytes != memo._current_size \
			or bytes > Store.GalleryDecodeMemo.LIMIT \
			or bytes + records[retained].png.size() <= Store.GalleryDecodeMemo.LIMIT \
			or memo._earlier_size + bytes > Store.GalleryDecodeMemo.LIMIT:
		return false
	var loaded := Store.load_slot(1, folder, true, memo)
	var first := Image.new()
	if first.load_png_from_buffer(records[0].png) != OK or loaded.status != "verified" \
			or loaded.records != records or loaded.first_image.get_data() != first.get_data() \
			or memo._for_copy(loaded.digest, records.size()) != prior \
			or not memo._for_copy(loaded.digest, retained).is_empty():
		return false
	loaded.first_image.fill(Color.GREEN)
	var reopened := Store.load_slot(1, folder, true, memo)
	if reopened.status != "verified" or reopened.first_image.get_data() != first.get_data():
		return false
	# Exact bytes and claimed SHA must still be validated for both a cached
	# index and an omitted index, even in a forged outer-valid container.
	for index in [1, retained, records.size() - 1]:
		var broken: Array = records.duplicate(true)
		broken[index].png = broken[index].png.slice(0, -12)
		broken[index].metadata.png_sha256 = _digest(broken[index].png)
		var empty: Array[Image] = []
		if Store._valid_records(broken, empty, true, memo._pngs):
			return false
		var payload := var_to_bytes({"schema": Store.SCHEMA, "records": broken})
		var suspect := ProjectSettings.globalize_path(FIXTURE + "/large-prefix-bad-%d" % index)
		if DirAccess.make_dir_recursive_absolute(suspect) != OK \
				or not _put_bytes(suspect.path_join(Store._payload_name(_digest(payload))), payload) \
				or Store._read(suspect, true, memo).status != "corrupt" \
				or memo._digest != loaded.digest:
			return false
	if Store.load_slot(1, folder, true, memo).records != records:
		return false
	print("GSA_OTA_HIST01_LARGE_COPY_PREFIX_MEMO_PASS 3")
	# Two different large protected copies share literal PNGs at the same
	# positions. They cannot both fit in the existing memo quota, and
	# neither a valid archive digest nor reused bytes can grant QC status.
	var shorter: Array = records.slice(0, records.size() - 1)
	var shorter_size := 0
	for row: Dictionary in shorter:
		shorter_size += row.png.size()
	if shorter_size <= Store.GalleryDecodeMemo.LIMIT or Store.offload(shorter, folder).status != "protected":
		return false
	var second := Store.load_slot(2, folder, true, memo)
	if second.status != "verified" or second.records != shorter or second.digest == loaded.digest \
			or second.first_image.get_data() != first.get_data() or memo._earlier_size != 0 \
			or not memo._for_copy(loaded.digest, records.size()).is_empty():
		return false
	second.first_image.fill(Color.MAGENTA)
	var again := Store.load_slot(1, folder, true, memo)
	if again.status != "verified" or again.records != records or again.first_image.get_data() != first.get_data() \
			or again.digest != loaded.digest or memo._earlier_size + memo._current_size > Store.GalleryDecodeMemo.LIMIT:
		return false
	# Outer-valid rival copy, same literal cached PNGs, incompatible
	# metadata: a prior decoder verdict must not accept it.
	for bad in ["status", "hash"]:
		var rival: Array = shorter.duplicate(true)
		if bad == "status":
			rival[1].metadata.qc_status = "approved"
		else:
			rival[1].metadata.png_sha256 = rival[0].metadata.png_sha256
		var encoded := var_to_bytes({"schema": Store.SCHEMA, "records": rival})
		var suspect := ProjectSettings.globalize_path(FIXTURE + "/cross-copy-bad-" + bad)
		if DirAccess.make_dir_recursive_absolute(suspect) != OK \
				or not _put_bytes(suspect.path_join(Store._payload_name(_digest(encoded))), encoded) \
				or Store._read(suspect, true, memo).status != "corrupt" \
				or memo._digest != loaded.digest:
			return false
	print("GSA_OTA_HIST01_CROSS_COPY_PREFIX_PASS 2")
	return true


func _verify_gallery_decode_memo() -> bool:
	var root_path := FIXTURE + "/memo-vault"
	var records := _fixture(91)
	if Store.offload(records, root_path).status != "protected":
		return false
	var memo := Store.GalleryDecodeMemo.new()
	var first := Store.load_slot(1, root_path, true, memo)
	if first.status != "verified" or memo._pngs.size() != records.size():
		return false
	# A fresh U can seed exactly the existing O-validation memo. Invalid
	# transfers must not replace it; the next independent review still
	# verifies and returns a new working image.
	var primed := Store.GalleryDecodeMemo.new()
	var seeded_root := FIXTURE + "/primed-memo-vault"
	if Store.offload(records, seeded_root, primed).status != "protected" \
			or primed._digest != first.digest or primed._pngs.size() != records.size():
		return false
	var seeded := Store.load_slot(1, seeded_root, true, primed)
	if seeded.status != "verified" or seeded.records != records or seeded.first_image == null \
			or seeded.first_image.get_data() != first.first_image.get_data():
		return false
	var invalid: Array = records.duplicate(true)
	invalid[0].metadata.qc_status = "approved"
	if Store.offload(invalid, seeded_root, primed).status != "invalid" or primed._digest != first.digest:
		return false
	var seeded_path := seeded_root + ("/batch-01/raw-%s.bin" % first.digest)
	var seeded_bytes := FileAccess.get_file_as_bytes(seeded_path)
	if not _put_bytes(seeded_path, seeded_bytes.slice(0, seeded_bytes.size() - 1)):
		return false
	primed.clear()
	if Store.offload(records, seeded_root, primed).status != "protected_copy_unreadable" \
			or not primed._digest.is_empty() or Store.load_slot(1, seeded_root, true, primed).status != "corrupt":
		return false
	if not _put_bytes(seeded_path, seeded_bytes) \
			or Store.offload(records, seeded_root, primed).status != "already_protected" \
			or primed._digest != first.digest:
		return false
	print("GSA_OTA_HIST01_OFFLOAD_GALLERY_MEMO_PASS")
	var path := root_path + ("/batch-01/raw-%s.bin" % first.digest)
	var stored := FileAccess.get_file_as_bytes(path)
	var image: PackedByteArray = first.first_image.get_data()
	first.first_image.fill(Color.GREEN)
	var again := Store.load_slot(1, root_path, true, memo)
	if again.status != "verified" or again.records != records or again.first_image.get_data() != image:
		return false
	# Always re-read the file and its checksum, even with a warm memo.
	var damaged := stored.slice(0, stored.size() - 1)
	if not _put_bytes(path, damaged):
		return false
	var rejected := Store.load_slot(1, root_path, true, memo)
	if rejected.status != "corrupt" or rejected.has("first_image") or FileAccess.get_file_as_bytes(path) != damaged:
		return false
	if not _put_bytes(path, stored):
		return false
	var restored := Store.load_slot(1, root_path, true, memo)
	if restored.status != "verified" or restored.records != records or restored.first_image.get_data() != image:
		return false
	if Store.offload(_fixture(92), root_path).status != "protected":
		return false
	var different := Store.load_slot(2, root_path, true, memo)
	if different.status != "verified" or different.digest == again.digest or memo._digest != different.digest:
		return false
	var too_large := PackedByteArray()
	too_large.resize(Store.GalleryDecodeMemo.LIMIT + 1)
	memo._remember("private-bound-check", [{"png": too_large}])
	if not memo._pngs.is_empty() or not memo._digest.is_empty():
		return false
	print("GSA_OTA_HIST01_GALLERY_DECODE_MEMO_PASS")
	return true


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


func _cpu_affinity_gate() -> bool:
	return Store._has_multiple_allowed_cpus("Name:\tgodot\nCpus_allowed_list:\t2-3\n") \
		and Store._has_multiple_allowed_cpus("Cpus_allowed_list:\t0,8,12-15\n") \
		and not Store._has_multiple_allowed_cpus("Cpus_allowed_list:\t2\n") \
		and not Store._has_multiple_allowed_cpus("Cpus_allowed_list:\t2-2\n") \
		and not Store._has_multiple_allowed_cpus("Cpus_allowed_list:\t2,2\n") \
		and not Store._has_multiple_allowed_cpus("Cpus_allowed_list:\t3-2\n") \
		and not Store._has_multiple_allowed_cpus("Cpus_allowed_list:\t2,\n") \
		and not Store._has_multiple_allowed_cpus("Cpus_allowed:\t004\n")


func _verify_repeat_file_equality() -> bool:
	var before := Store.load_slot(2, VAULT)
	var directory := VAULT + "/batch-02"
	var original := directory.path_join("raw-%s.bin" % before.digest)
	var stray := directory.path_join("foreign.bin")
	var clean := FileAccess.get_file_as_bytes(original)
	if clean.is_empty() or not _put_bytes(stray, PackedByteArray([21])):
		return false
	if Store.offload(_fixture(2), VAULT).status != "protected_copy_unreadable" \
			or FileAccess.get_file_as_bytes(original) != clean \
			or FileAccess.get_file_as_bytes(stray) != PackedByteArray([21]) \
			or DirAccess.remove_absolute(ProjectSettings.globalize_path(stray)) != OK:
		return false
	var same_size := clean.duplicate()
	same_size[same_size.size() >> 1] ^= 1
	if not _put_bytes(original, same_size) \
			or Store.offload(_fixture(2), VAULT).status != "protected_copy_unreadable" \
			or FileAccess.get_file_as_bytes(original) != same_size \
			or not _put_bytes(original, clean):
		return false
	return Store.offload(_fixture(2), VAULT) == {"status": "already_protected", "slot": 2} \
		and FileAccess.get_file_as_bytes(original) == clean


func _verify_large_fresh_offload() -> bool:
	var folder := FIXTURE + "/large-fresh-vault"
	var memo := Store.GalleryDecodeMemo.new()
	var records: Array = []
	var pose := Sensor.optical_pose(Vector3(20,0,0))
	var image := Image.create_empty(Sensor.IMAGE_SIZE.x,Sensor.IMAGE_SIZE.y,false,Image.FORMAT_RGB8)
	for i in 64:
		# Distinct byte streams plus an exact duplicate in each half.
		image.fill(Color8(i if i not in [31,63] else i-1,80,121))
		var row: Dictionary = Sensor.from_render(image,pose,"facade_01",200+i,
			"hist01-capture-%04d"%(i+1),100).snapshot()
		records.append(row)
	var saved := var_to_bytes(records)
	# The just-below-threshold fresh batch remains a separate, exact receipt.
	var smaller: Array = records.slice(0,63)
	var smaller_path := folder + "-63"
	if Store.offload(smaller,smaller_path).status != "protected" \
			or Store.load_slot(1,smaller_path,true).records != smaller:
		return false
	for failure in ["claimed_digest","same_claim_different_bytes","bad_structure","metadata"]:
		var broken: Array = records.duplicate(true)
		match failure:
			"claimed_digest":
				broken[63].metadata.png_sha256 = "0".repeat(64)
			"same_claim_different_bytes":
				broken[0].metadata.png_sha256 = broken[32].metadata.png_sha256
			"bad_structure":
				broken[63].png = broken[63].png.slice(0, -12)
				broken[63].metadata.png_sha256 = _digest(broken[63].png)
			"metadata":
				broken[33].metadata.qc_status = "approved"
		if Store.offload(broken,folder,memo).status != "invalid" or not Store.slots(folder).is_empty() \
				or not memo._pngs.is_empty() or not memo._digest.is_empty():
			return false
	if Store.offload(records,folder,memo).status != "protected" or Store.slots(folder) != [1]:
		return false
	var view := Store.load_slot(1,folder,true,memo)
	var first := Image.new()
	if view.status != "verified" or view.records != records or memo._digest != view.digest \
			or first.load_png_from_buffer(records[0].png) != OK or view.first_image.get_data() != first.get_data() \
			or var_to_bytes(records) != saved:
		return false
	if Store.offload(records,folder,memo).status != "already_protected" or Store.slots(folder) != [1]:
		return false
	print("GSA_OTA_HIST01_FULL_FRESH_OFFLOAD_PASS 7")
	return true


func _verify_detached_decode_memo() -> bool:
	# Exercise both returned-record boundaries with an in-place byte edit
	# (replacing the PackedByteArray would not reproduce the alias).
	for mode: String in ["offload", "gallery"]:
		var folder := FIXTURE + "/detached-memo-" + mode
		var memo := Store.GalleryDecodeMemo.new()
		var records := _fixture(15)
		if Store.offload(records, folder, memo if mode == "offload" else null).status != "protected":
			return false
		if mode == "gallery":
			var view := Store.load_slot(1, folder, true, memo)
			if view.status != "verified":
				return false
			records = view.records
		var before: PackedByteArray = records[1].png.duplicate()
		records[1].png[0] = 0
		records[1].metadata.png_sha256 = _digest(records[1].png)
		if memo._pngs[1] != before or Store.offload(records, folder, memo).status != "invalid" \
				or Store.slots(folder) != [1]:
			return false
		var reopened := Store.load_slot(1, folder, true, memo)
		if reopened.status != "verified" or reopened.records != _fixture(15) \
				or Store.offload(reopened.records, folder, memo).status != "already_protected":
			return false
	print("GSA_OTA_HIST01_DETACHED_DECODE_MEMO_PASS 2")
	return true
