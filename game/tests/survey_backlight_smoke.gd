extends SceneTree

const SurveyCar = preload("res://street/survey_car.gd")


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var camera := Camera3D.new()
	camera.name = "Camera"
	root.add_child(camera)
	var car := SurveyCar.new()
	root.add_child(car)
	var passed := _verify_hatch_backlight(car)
	car.free()
	camera.free()
	quit(0 if passed else 1)


func _reject(message: String) -> bool:
	push_error(message)
	return false


func _verify_hatch_backlight(car: CharacterBody3D) -> bool:
	var glass := car.get_node_or_null("CabinPane2") as MeshInstance3D
	if glass == null or glass.mesh.get_surface_count() != 1 \
			or glass.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return _reject("Rear glass must retain its single shadowless pane draw")
	var mat := glass.material_override as StandardMaterial3D
	if mat != car.get_node("CabinPane0").material_override or \
			mat.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA or not is_equal_approx(mat.albedo_color.a, 0.52):
		return _reject("Rear glass must retain the original shared tint pass and driver visibility")
	var arrays := glass.mesh.surface_get_arrays(0)
	var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	if vertices.size() != 66 or colors.size() != 66:
		return _reject("Rear window must use sixteen gasket and six glass triangles in the same pass")
	var gasket: Dictionary[Vector3, bool] = {}
	var pane: Dictionary[Vector3, bool] = {}
	for i in vertices.size():
		var p := vertices[i]
		var plane := lerpf(1.36, 1.12, inverse_lerp(0.278, 0.726, p.y))
		if absf(p.z - plane) > 0.0001 or absf(p.x) > 0.761 or p.y < 0.277 or p.y > 0.727:
			return _reject("Rear window must stay on the original hatch rake and stamping")
		if i < 48 and colors[i].a > 0.99:
			gasket[p] = true
		elif i >= 48 and colors[i].a > 0.43 and colors[i].a < 0.82:
			pane[p] = true
		else:
			return _reject("Backlight alpha must separate the darker seal and original tinted glass")
	for p in pane:
		if not gasket.has(p):
			return _reject("Seal must join every corner of the inset glass")
	if pane.size() != 8 or gasket.size() != 16:
		return _reject("Rear window requires a closed eight-corner glazing gasket")
	print("GSA_OTA_SURVEY_BACKLIGHT_SEAL_PASS")
	return true
