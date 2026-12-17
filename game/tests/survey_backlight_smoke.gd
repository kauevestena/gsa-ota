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
	var shell := car.get_node_or_null("SurveyBodyShell") as MeshInstance3D
	if glass == null or glass.mesh.get_surface_count() != 1 or shell.mesh.get_surface_count() != 1 \
			or glass.material_override != car.get_node("CabinPane0").material_override:
		return _reject("Rear glass must keep the existing opaque shell and transparent pane")
	var pane := glass.mesh.get_faces()
	if pane.size() != 18 or glass.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return _reject("The inset backlight needs six triangles in the original shadowless pass")
	var perimeter: Dictionary[Vector3, bool] = {}
	for p: Vector3 in pane:
		var plane := lerpf(1.36, 1.12, inverse_lerp(0.278, 0.726, p.y))
		if absf(p.z - plane - 0.003) > 0.0001 or absf(p.x) > 0.701 or p.y < 0.312 or p.y > 0.695:
			return _reject("The inset pane must stay on the original hatch rake")
		perimeter[p] = true
	var sealed: Dictionary[Vector3, bool] = {}
	var opaque := shell.mesh.get_faces()
	var seal_faces := 0
	for i in range(0, opaque.size(), 3):
		var on_plane := true
		var touching := false
		for corner in 3:
			var p := opaque[i + corner]
			on_plane = on_plane and p.z > 1.11 and p.y >= 0.277 and p.y <= 0.727 and \
				absf(p.z - lerpf(1.36, 1.12, inverse_lerp(0.278, 0.726, p.y))) < 0.0031
			touching = touching or perimeter.has(p)
		if on_plane and touching:
			seal_faces += 1
			for corner in 3:
				if perimeter.has(opaque[i + corner]):
					sealed[opaque[i + corner]] = true
	if perimeter.size() != 8 or sealed.size() != 8 or seal_faces != 16:
		return _reject("The opaque seal must join all eight glass corners without a new surface")
	print("GSA_OTA_SURVEY_BACKLIGHT_SEAL_PASS")
	return true
