extends "res://tests/survey_door_art_smoke.gd"
## Both ordinary E-entry routes keep the same hinge and hand target.
## The before run restores just the original handle block and material.

var _before := "--old-pull" in OS.get_cmdline_user_args()


func _verify_skin(index: int) -> bool:
	if not super._verify_skin(index):
		return false
	var side := -1.0 if index == 0 else 1.0
	var handle: MeshInstance3D = _car._door_handles[index]
	if handle.get_parent() != _car._front_doors[index] or \
			handle.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return _fail("Door pull no longer follows the original hinge")
	var mesh := handle.mesh as ArrayMesh
	var finish := handle.material_override as StandardMaterial3D
	if mesh == null or mesh.get_surface_count() != 1 or finish == null or \
			not finish.vertex_color_use_as_albedo or finish.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return _fail("Door pull must have one bounded opaque surface")
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.size() != 132 or points.size() != normals.size() or points.size() != colors.size():
		return _fail("Door pull should have 44 triangles and matching vertex attributes")
	var front := 0
	var bevel := 0
	var tones: Dictionary = {}
	for i in points.size():
		var p := points[i]
		var n := normals[i]
		if absf(p.x) > .02401 or absf(p.y) > .01751 or absf(p.z) > .07501:
			return _fail("Door pull crossed its original envelope")
		if absf(n.length() - 1.0) > .0001:
			return _fail("Door pull has an invalid normal")
		if is_equal_approx(p.x * side, .024) and n.x * side > .99:
			front += 1
		if n.x * side > .01 and n.x * side < .99:
			bevel += 1
		tones[colors[i].to_html(false)] = true
	if front < 8 or bevel < 8 or tones.size() < 4:
		return _fail("Door pull needs an outer cap and shaded bevel")
	if _before:
		for pull: MeshInstance3D in _car._door_handles:
			var old := BoxMesh.new()
			old.size = Vector3(.048, .035, .15)
			var material := StandardMaterial3D.new()
			material.albedo_color = Color("#2c3331")
			material.roughness = .78
			pull.mesh = old
			pull.material_override = material
	print("GSA_OTA_SURVEY_DOOR_PULL_SCOPE_PASS %d" % index)
	return true
