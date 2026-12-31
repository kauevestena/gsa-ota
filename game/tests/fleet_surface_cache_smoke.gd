extends SceneTree
## Verify the real-fleet CPU cache without relying on timing in CI.

const Art = preload("res://street/street_vehicle_art.gd")


func _initialize() -> void:
	var paint := Color("#667782")
	var direct := Art.new().make_car(Art.Style.SEDAN, paint)
	var first := Art.make_fleet_car(Art.Style.SEDAN, paint)
	var again := Art.make_fleet_car(Art.Style.SEDAN, paint)
	var matching := _matches(direct, first) and _matches(first, again)
	first.set_instance_shader_parameter(&"brake_level", 1.0)
	var independent: bool = first.mesh != again.mesh and again.mesh != direct.mesh 		and first.get_instance_shader_parameter(&"brake_level") != again.get_instance_shader_parameter(&"brake_level")
	# A cache hit must not return the same body for different paint or style.
	var other_style := Art.make_fleet_car(Art.Style.HATCHBACK, paint)
	var other_paint := Art.make_fleet_car(Art.Style.SEDAN, Color("#815c50"))
	var keyed := not _matches(first, other_style) and not _matches(first, other_paint)
	for item in [first, again, other_style, other_paint]:
		item.free()
	for index in Art.FLEET_SURFACE_LIMIT:
		var extra := Art.make_fleet_car(Art.Style.WAGON, Color(float(index) * 0.10, 0.4, 0.3))
		extra.free()
	# Restore the original appearance from a cold eviction, not stale arrays.
	var bounded := Art._fleet_surfaces.size() == Art.FLEET_SURFACE_LIMIT 		and not Art._fleet_surfaces.has([Art.Style.SEDAN, paint])
	var rebuilt := Art.make_fleet_car(Art.Style.SEDAN, paint)
	var restores := _matches(direct, rebuilt)
	rebuilt.free()
	direct.free()
	if not matching or not independent or not keyed or not bounded or not restores:
		push_error("Fleet surface cache changed art, shared instance state or failed eviction")
		quit(1)
		return
	print("GSA_OTA_EXACT_FLEET_SURFACE_CACHE_PASS")
	quit()


func _matches(a: MeshInstance3D, b: MeshInstance3D) -> bool:
	return a.mesh.get_surface_count() == 1 and b.mesh.get_surface_count() == 1 		and a.mesh.get_aabb() == b.mesh.get_aabb() 		and a.mesh.surface_get_format(0) == b.mesh.surface_get_format(0) 		and a.mesh.surface_get_arrays(0) == b.mesh.surface_get_arrays(0) 		and a.material_override == b.material_override
