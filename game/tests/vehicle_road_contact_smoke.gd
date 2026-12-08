extends SceneTree
## Read only the visual road-contact batch from an ordinary title-to-street boot.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var batch := current_scene.get_node_or_null("VehicleRoadContacts") as MultiMeshInstance3D
	if batch == null or batch.multimesh == null or batch.multimesh.instance_count != 7 \
			or not batch.multimesh.mesh is PlaneMesh or batch.multimesh.mesh.get_surface_count() != 1 \
			or batch.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		_fail("Seven depot vehicles must share a single non-casting road-contact batch")
		return
	var hull_names := ["SurveyCar", "TrafficWest", "TrafficEast", "TrafficDockVan",
		"DepotServicePickup", "DepotParkedWagon", "DepotPanelVan"]
	# A render update follows the physics transforms. Park these test nodes
	# momentarily so all seven initial transforms can be compared exactly.
	for name in hull_names:
		current_scene.get_node(name).set_physics_process(false)
	for frame in 3:
		await process_frame
	for i in hull_names.size():
		if not _verify_contact(batch, i, current_scene.get_node(hull_names[i]) as Node3D):
			return
	var car := current_scene.get_node("TrafficEast") as CharacterBody3D
	var before := car.position
	car.set_physics_process(true)
	for frame in 45:
		await physics_frame
	car.set_physics_process(false)
	for frame in 3:
		await process_frame
	if car.position.distance_to(before) < 2.0 or not _verify_contact(batch, 2, car):
		_fail("Traffic road contact did not track an ordinary moving vehicle")
		return
	car.queue_free()
	for frame in 3:
		await process_frame
	var hidden := _contact_pose(batch, 2)
	if hidden.basis.x.length_squared() > 0.0001 or hidden.origin.y >= 0.0:
		_fail("A removed car left a dark patch on the street")
		return
	print("Vehicle road contacts: 7 instances of 2 triangles, on the carriageway.")
	print("GSA_OTA_VEHICLE_ROAD_CONTACT_PASS")
	quit()


func _verify_contact(batch: MultiMeshInstance3D, index: int, source: Node3D) -> bool:
	var visual := _contact_pose(batch, index)
	var p := visual.origin
	if Vector2(p.x, p.z).distance_to(Vector2(source.position.x, source.position.z)) > 0.001 \
			or p.y < 0.0385 or p.y > 0.055 \
			or visual.basis.z.normalized().dot(source.basis.z.normalized()) < 0.9999:
		_fail("Vehicle road contact %s moved from its matched pose: contact %s, vehicle %s." %
			[source.name, visual, source.transform])
		return false
	return true


func _contact_pose(batch: MultiMeshInstance3D, index: int) -> Transform3D:
	# The dummy rendering backend returns identity for MultiMesh reads.
	# The normal renderer must also expose the exact transform we submitted.
	var logical: Array[Transform3D] = batch.get("_poses")
	if DisplayServer.get_name() == "headless":
		return logical[index]
	return batch.multimesh.get_instance_transform(index)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
