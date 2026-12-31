extends SceneTree
const Human = preload("res://street/street_human.gd")
const Face = preload("res://street/street_face.gd")
const Probe = preload("res://street/face_skin_probe.gd")
const COMPLEXIONS := [Color("#a67f61"), Color("#ae8065"), Color("#825a4b"),
	Color("#b28465"), Color("#855942"), Color("#b79471")]

func _initialize() -> void:
	var bytes := FileAccess.get_file_as_bytes(Human.EYE_BANK_PATH)
	if bytes.size() == Human.EYE_BANK_SIZE:
		bytes[73] ^= 8
		var file := FileAccess.open("user://eye-bank-corrupt.zst", FileAccess.WRITE)
		if file == null:
			push_error("Cannot make corrupt eye fixture")
			quit(2)
			return
		file.store_buffer(bytes)
		file.close()
		assert(Human._read_eye_bank("user://eye-bank-corrupt.zst").is_empty())
	assert(Human._read_eye_bank("user://eye-bank-missing.zst").is_empty())
	var fallback := "fallback" in OS.get_cmdline_user_args()
	var rows := Human._read_eye_bank(Human.EYE_BANK_PATH)
	assert(rows.size() == (0 if fallback else 6))
	var count := 0
	var owner := Human.new()
	for id in 6:
		owner.face_id = id
		owner.skin = COMPLEXIONS[id]
		var profile: Vector4 = Human.HEADS[id]
		var face := Face._mesh_from_samples(Face._painted_shell(profile.z, profile.w, id, owner.skin)).get_faces()
		var probe := Probe.new(face)
		var spacing: float = [0.033, 0.035, 0.034, 0.035, 0.036, 0.032][id]
		var lift: float = [0.001, 0.0, 0.004, -0.002, 0.0, 0.005][id]
		var y := 0.086 + lift * 0.3
		if not fallback and id == 0:
			for drift in [[Color("#7a6859"), spacing, y],[owner.skin, spacing + 0.001, y],[owner.skin, spacing, y - 0.001]]:
				owner.skin = drift[0]
				assert(owner._take_eye_bank(face, drift[1], drift[2]).is_empty())
				assert(Human._eye_bank.size() == 6 and Human._lid_samples.is_empty())
			owner.skin = COMPLEXIONS[id]
			var changed := face.duplicate()
			changed[0].x += 0.00001
			assert(owner._take_eye_bank(changed, spacing, y).is_empty())
			assert(Human._eye_bank.size() == 5 and Human._lid_samples.is_empty())
			Human._eye_bank = Human._read_eye_bank(Human.EYE_BANK_PATH)
			owner.face_id = 99
			assert(owner._take_eye_bank(face, spacing, y).is_empty() and Human._eye_bank.size() == 6)
			owner.face_id = id
		var prepared := owner._take_eye_bank(face, spacing, y)
		assert(prepared.size() == (0 if fallback else 2))
		for eye in 2:
			var side := -1.0 if eye == 0 else 1.0
			var entry: Array = [] if fallback else prepared[eye]
			var lid := owner._eyelid_sample_arrays(side, spacing, y, probe)
			assert(fallback or var_to_bytes(entry[1]) == var_to_bytes(lid))
			var lid1 := owner._eyelid_contour(side, spacing, y, probe, [] if fallback else entry[1])
			var lid2 := owner._eyelid_contour(side, spacing, y, probe)
			assert(lid1 != lid2 and lid1.get("_surfaces") == lid2.get("_surfaces"))
			var facets := lid1.get_faces()
			assert(fallback or facets.to_byte_array() == entry[2].to_byte_array())
			for step in range(-Human.EYE_STEPS,Human.EYE_STEPS+1):
				var at := Vector2(side*spacing + float(step)*Human.IRIS_TRAVEL/Human.EYE_STEPS,y+0.00015)
				var iris := owner._round_iris_sample_arrays(at,facets)
				# New visible iris remains inside the central sclera ribbon,
				# including extreme gaze. Neutral area must actually increase.
				assert(facets.size() == 90 and _inside_sclera(iris,facets))
				if step == 0:
					var original := owner._round_iris_sample_arrays(at,facets,false)
					assert(_area(iris) > 1.5 * _area(original))
				var shape: Array = [] if fallback else entry[3][step+Human.EYE_STEPS][1]
				assert(fallback or (at == entry[3][step+Human.EYE_STEPS][0] and var_to_bytes(shape) == var_to_bytes(iris)))
				var one := owner._round_iris(at,facets,shape)
				var two := owner._round_iris(at,facets)
				assert(one != two and one.get("_surfaces") == two.get("_surfaces"))
				count += 1
		assert(Human._eye_bank.size() == (0 if fallback else 5 - id))
	assert(Human._eye_bank.is_empty() and Human._lid_samples.size() == 12 and Human._iris_samples.size() == 60)
	if not fallback:
		# Subsequent custom centres spend existing cache capacity, never add
		# more entries or revive a disposable authored record.
		for i in 85:
			var tri := triangles_for_test()
			owner._round_iris(Vector2(0.002 + i*0.000001,0.086),tri)
		assert(Human._iris_samples.size() == Human.IRIS_SAMPLE_LIMIT and Human._eye_bank.is_empty())
	owner.add_child(owner._body)
	owner.add_child(owner._leg_rig)
	owner.free()
	print("EYE_BANK_EXACT lids=12 irises=",count," fallback=",fallback)
	print("GSA_OTA_EYE_IRIS_APERTURE_PASS 60")
	quit()

func triangles_for_test() -> PackedVector3Array:
	return PackedVector3Array([Vector3(-0.005,0.081,-0.06),Vector3(0.008,0.081,-0.063),Vector3(0,0.091,-0.06)])


func _area(arrays: Array) -> float:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var sum := 0.0
	for i in range(0, ids.size(), 3):
		var a := vertices[ids[i]]
		var b := vertices[ids[i + 1]]
		var c := vertices[ids[i + 2]]
		sum += absf(Vector2(b.x-a.x, b.y-a.y).cross(Vector2(c.x-a.x,c.y-a.y))) * 0.5
	return sum


func _inside_sclera(arrays: Array, facets: PackedVector3Array) -> bool:
	for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		var contained := false
		for t in [1,5,6,11,12,17,18,23,24,28]:
			var a := Vector2(facets[3*t].x,facets[3*t].y)
			var b := Vector2(facets[3*t+1].x,facets[3*t+1].y)
			var c := Vector2(facets[3*t+2].x,facets[3*t+2].y)
			var pt := Vector2(p.x,p.y)
			var d := (b-a).cross(c-a)
			if absf(d)<1e-12:
				continue
			var u := (pt-a).cross(c-a)/d
			var v := (b-a).cross(pt-a)/d
			if u >= -0.002 and v >= -0.002 and u+v <= 1.002:
				contained=true
				break
		if not contained:
			return false
	return not arrays[Mesh.ARRAY_VERTEX].is_empty()
