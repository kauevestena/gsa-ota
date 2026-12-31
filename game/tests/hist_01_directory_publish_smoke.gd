extends SceneTree

const Proof := preload("res://tests/hist_01_directory_publish_proof.gd")
const MARKER := ".ota-directory-publish-proof"
const FIRST := "revision-0001/receipt.json"
const SECOND := "revision-0002/receipt.json"

func _initialize() -> void:
	if not _check():
		push_error("HIST-01 scratch directory publication proof failed")
		quit(1)
		return
	print("GSA_OTA_HIST01_DIRECTORY_PUBLISH_PASS")
	quit()

func _check() -> bool:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or Proof.inspect(args[0]).outcome != "available" \
			or Proof.inspect("user://").outcome != "invalid_root":
		return false
	var parent := DirAccess.open(args[0])
	if parent == null:
		return false
	parent.include_hidden = true
	if parent.get_files() != PackedStringArray([MARKER]) or not parent.get_directories().is_empty():
		return false
	for name in ["normal", "full", "empty", "file", "link", "bad"]:
		if parent.make_dir(name) != OK or not _put(args[0].path_join(name).path_join(MARKER), ""):
			return false
	var normal := args[0].path_join("normal")
	var prefix := Proof.publish(normal, "0001", "", "prefix")
	if prefix.outcome != "published":
		return false
	var first := FileAccess.get_file_as_string(normal.path_join(FIRST))
	var prior: String = prefix.verified_prefix.sha256
	var orphan := normal.path_join(".candidate-0")
	# Model completed but unpublished bytes. A deliberate retry must leave
	# them alone, not register them or guess whether the writer is alive.
	if DirAccess.make_dir_absolute(orphan) != OK or not _put(orphan.path_join("receipt.json"), first):
		return false
	if Proof.inspect(normal).outcome != "available" or Proof.inspect(normal).verified_prefix.sha256 != prior:
		return false
	if Proof.publish(normal, "0002", "wrong", "protect").outcome != "available":
		return false
	var published := Proof.publish(normal, "0002", prior, "protect")
	if published.outcome != "published":
		return false
	var intended := JSON.stringify({"prior": prior, "receipt": "fixture/protect", "revision": "0002", "transition": "protect"})
	var second := intended.sha256_text() + "\n" + intended
	var loser := Proof.publish(normal, "0002", prior, "abandon")
	if loser.outcome != "complete" or loser.verified_prefix != published.verified_prefix \
			or Proof.inspect(normal) != loser or FileAccess.get_file_as_string(normal.path_join(FIRST)) != first \
			or FileAccess.get_file_as_string(normal.path_join(SECOND)) != second \
			or FileAccess.get_file_as_string(orphan.path_join("receipt.json")) != first:
		return false

	for name in ["empty", "file", "link", "bad", "full"]:
		var fixture := args[0].path_join(name)
		var seeded := Proof.publish(fixture, "0001", "", "prefix")
		if seeded.outcome != "published":
			return false
		var dir := DirAccess.open(fixture)
		var canonical := fixture.path_join("revision-0002")
		match name:
			"empty":
				if dir.make_dir("revision-0002") != OK:
					return false
			"file":
				if not _put(canonical, second):
					return false
			"link":
				if dir.create_link(normal.path_join("revision-0002"), canonical) != OK:
					return false
			"bad":
				if dir.make_dir("revision-0002") != OK or not _put(canonical.path_join("receipt.json"), second + "x"):
					return false
			"full":
				for i in 4:
					if dir.make_dir(".candidate-%d" % i) != OK:
						return false
		var view := Proof.inspect(fixture)
		var refused := Proof.publish(fixture, "0002", prior, "abandon")
		if name == "full":
			if refused.outcome != "scratch_full" or view.outcome != "available" or Proof.inspect(fixture) != view:
				return false
		elif view.outcome != "invalid" or refused != view:
			return false
		if view.verified_prefix != prefix.verified_prefix or FileAccess.get_file_as_string(fixture.path_join(FIRST)) != first:
			return false
	return true

func _put(path: String, contents: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var ok := file.store_string(contents)
	file.close()
	return ok
