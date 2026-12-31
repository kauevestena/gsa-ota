extends SceneTree
## Fixed fixtures for the original lip and lid ribbons. Fingerprint their
## full source arrays and Godot mesh arrays, bounds, format and encounter order.
const H = preload("res://street/street_human.gd")
const F = preload("res://street/street_face.gd")
const P = preload("res://street/face_skin_probe.gd")

# Captured from the original procedural ribbon builder on the pinned Godot.
# Keep the original opt-out exact; new production mouth and lid scopes are verified separately.
const ORIGINAL := "a51cedd6fea48d9254e95cef157a13f619cd8e2c8fb2df3cd9d2c384854ff2c0"


func _initialize() -> void:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var count := 0
	for id in 6:
		var h := H.new()
		h.face_id = id
		for pigment: Color in [Color("#a67f61"), Color("#855942"), Color("#b79471"), Color("#414d43")]:
			h.skin = pigment
			var shape: Vector4 = H.HEADS[id]
			var source := F._mesh_from_samples(F._painted_shell(shape.z, shape.w, id, pigment))
			var full := P.new(source.get_faces())
			var patch := P.new(h._face_fit_patch(source.get_faces(), 0.012, 0.045))
			for expression in range(0, H.SMILE_STEPS + 1):
				var pose := float(expression) / H.SMILE_STEPS
				var arrays := h._lip_sample_arrays(full if expression == 0 else patch, pose, false, false)
				digest.update(var_to_bytes(arrays))
				var mesh := ArrayMesh.new()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				digest.update(var_to_bytes([mesh.get_aabb(), mesh.surface_get_format(0), mesh.surface_get_arrays(0)]))
				count += 1
			for side in [-1.0, 1.0]:
				var a := h._eyelid_sample_arrays(side, 0.035, 0.086, full, false)
				digest.update(var_to_bytes(a))
				count += 1
		h._body.free()
		h._leg_rig.free()
		h.free()
	var actual := digest.finish().hex_encode()
	if count != 144 or actual != ORIGINAL:
		push_error("The original lip and eyelid ribbon arrays changed: " + actual)
		quit(1)
		return
	print("GSA_OTA_FACE_RIBBON_EXACT_PASS 144")
	quit()
