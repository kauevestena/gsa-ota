extends RefCounted
## The production brake and reverse lights vary only a scalar after Street boots.

const Art = preload("res://street/street_vehicle_art.gd")

static func pair_matches(car: Node3D, kind: String, energy: float) -> bool:
	var finish := Art.opaque_finish()
	var tint := Color("#f1291c") if kind == "Brake" else Color("#eee6ca")
	for side: String in ["Left", "Right"]:
		var lens := car.get_node_or_null(side + kind + "Lens") as MeshInstance3D
		if lens == null or lens.material_override != finish or lens.mesh.get_surface_count() != 1:
			return false
		if lens.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			return false
		var raw: Variant = lens.get_instance_shader_parameter(&"survey_lens_energy")
		var light: Variant = lens.get_instance_shader_parameter(&"survey_lens_light")
		if not (raw is float and is_equal_approx(raw, energy) and light is Color and light.is_equal_approx(tint)):
			return false
		var data: Array = lens.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
		if points.size() != 6 or colors.size() != 6:
			return false
		var upper := 0
		for i in points.size():
			var is_top := points[i].y > 0.0
			var height := (0.116 if kind == "Brake" else 0.092) if is_top else -0.006
			if not is_equal_approx(points[i].y, height):
				return false
			var pigment := Color("#888578")
			if kind == "Brake":
				pigment = Color("#9c493d" if is_top else "#7b372f")
			if not colors[i].is_equal_approx(pigment):
				return false
			upper += int(is_top)
		if upper != 3:
			return false
	return true
