extends RefCounted
## The production brake and reverse lights vary only a scalar after Street boots.

const Art = preload("res://street/street_vehicle_art.gd")

static func pair_matches(car: Node3D, kind: String, energy: float) -> bool:
	var finish := Art.opaque_finish()
	var tint := Color("#f1291c") if kind == "Brake" else Color("#eee6ca")
	var pigment := Color("#973d30") if kind == "Brake" else Color("#888578")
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
		var colors: PackedColorArray = lens.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		if colors.is_empty():
			return false
		for color in colors:
			if not color.is_equal_approx(pigment):
				return false
	return true
