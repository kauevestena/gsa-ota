extends SceneTree

const Human = preload("res://street/street_human.gd")
const Face = preload("res://street/street_face.gd")
const FaceProbe = preload("res://street/face_skin_probe.gd")
const CORRUPT_PATH := "user://lip-bank-corrupt.zst"


func _initialize() -> void:
	var rows := Human._read_lip_bank(Human.LIP_BANK_PATH)
	if rows.size() != 21 or not Human._read_lip_bank("res://street/missing_lip_poses.zst").is_empty():
		_fail("The stock lip bank has the wrong inventory or missing-file behavior")
		return
	var raw := FileAccess.get_file_as_bytes(Human.LIP_BANK_PATH)
	raw[0] ^= 1
	var corrupt := FileAccess.open(CORRUPT_PATH, FileAccess.WRITE)
	if corrupt == null:
		_fail("Could not create the corrupt-data fixture")
		return
	corrupt.store_buffer(raw)
	corrupt.close()
	var rejected := Human._read_lip_bank(CORRUPT_PATH).is_empty()
	DirAccess.remove_absolute(CORRUPT_PATH)
	if not rejected:
		_fail("The lip bank accepted a changed payload")
		return

	var h := Human.new()
	# This model is not added to the world. Own its fresh internal nodes.
	h.add_child(h._body)
	h.add_child(h._leg_rig)
	for key in rows:
		h.face_id = key[0]
		h.skin = key[2]
		var profile: Vector4 = key[1]
		var step: float = key[3]
		var triangles := Face.mesh(profile.z, profile.w, h.face_id, h.skin).get_faces()
		var probe := FaceProbe.new(triangles if step == 0.0 else h._face_fit_patch(triangles, 0.012, 0.045))
		var expected: Array = h._lip_sample_arrays(probe, step)
		if expected != rows[key] or not _same_fresh_meshes(h, probe, step, expected) or Human._lip_bank.has(key):
			h.free()
			_fail("A stock lip pose changed its output, ownership or single-consumption behavior")
			return

	# A custom complexion on the same face must not select an authored pose.
	h.face_id = 2
	h.skin = Color("#123456")
	var custom: Vector4 = Human.HEADS[2]
	var probe := FaceProbe.new(Face.mesh(custom.z, custom.w, h.face_id, h.skin).get_faces())
	var expected := h._lip_sample_arrays(probe, 0.0)
	if not _same_fresh_meshes(h, probe, 0.0, expected):
		h.free()
		_fail("An unlisted complexion did not receive its procedural lip")
		return

	# Simulate an unavailable asset with an empty read and empty runtime cache.
	Human._lip_bank = Human._read_lip_bank("res://street/missing_lip_poses.zst")
	Human._lip_bank_checked = true
	Human._lip_samples.clear()
	var first: Array = rows.keys()[0]
	h.face_id = first[0]
	h.skin = first[2]
	var neutral: Vector4 = first[1]
	probe = FaceProbe.new(Face.mesh(neutral.z, neutral.w, h.face_id, h.skin).get_faces())
	if not _same_fresh_meshes(h, probe, 0.0, rows[first]):
		h.free()
		_fail("Missing stock bank did not preserve the original procedural result")
		return
	h.free()
	print("GSA_OTA_LIP_BANK_EXACT_PASS ", rows.size())
	quit()


func _same_fresh_meshes(h, probe, step: float, expected: Array) -> bool:
	var reference := ArrayMesh.new()
	reference.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, expected)
	var a: ArrayMesh = h._lip_contour(probe, step)
	var b: ArrayMesh = h._lip_contour(probe, step)
	return a != b and a.surface_get_arrays(0) == reference.surface_get_arrays(0) \
		and b.surface_get_arrays(0) == reference.surface_get_arrays(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
