extends RefCounted
## Attribution only. Keep the normal shader, geometry, directional light and simulation.
## Disable shadow submission for one measured class, never a production option.

func install(street: Node3D, mode: String) -> bool:
	if mode not in ["stock", "people", "vehicles", "structures"]:
		return false
	var classes := {"people":0,"vehicles":0,"structures":0}
	var triangle_sources := {"people":0,"vehicles":0,"structures":0}
	var measured := 0
	for object: Node in street.find_children("*", "GeometryInstance3D", true, false):
		var g := object as GeometryInstance3D
		if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		var from_street := str(street.get_path_to(g))
		var cls := "structures"
		if from_street.begins_with("Walker/") or from_street.begins_with("Pedestrians/"):
			cls = "people"
		elif from_street.begins_with("SurveyCar/") and ("/SeatedSurveyor/" in from_street):
			cls = "people"
		elif from_street.begins_with("SurveyCar/") or from_street.begins_with("Traffic") \
				or from_street.begins_with("DepotServicePickup/") or from_street.begins_with("DepotParkedWagon/") \
				or from_street.begins_with("DepotPanelVan/"):
			cls = "vehicles"
		classes[cls] += 1
		if g is MeshInstance3D and g.mesh:
			for i in g.mesh.get_surface_count():
				var source: Array = g.mesh.surface_get_arrays(i)
				if source.size() != Mesh.ARRAY_MAX:
					continue
				var indices = source[Mesh.ARRAY_INDEX]
				var verts = source[Mesh.ARRAY_VERTEX]
				if indices != null and not indices.is_empty():
					triangle_sources[cls] += int(indices.size() / 3)
				elif verts != null:
					triangle_sources[cls] += int(verts.size() / 3)
		if mode == cls:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			measured += 1
	if classes.people < 10 or classes.vehicles < 10 or classes.structures < 10 \
			or (mode != "stock" and measured != classes[mode]):
		return false
	print("GSA_PRIVATE_DYNAMIC_SHADOW_GROUPS ", JSON.stringify({
		"mode":mode,"disabled":measured,"sources":classes,"candidate_triangles":triangle_sources}))
	return true
