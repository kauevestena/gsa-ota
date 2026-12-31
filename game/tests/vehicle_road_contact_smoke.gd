extends SceneTree
## Compare the exact stock transform algorithm, then read the live road-contact
## batch from an ordinary title-to-street boot.
const Contacts = preload("res://street/street_contact_shadows.gd")

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _verify_exact_refresh():
		return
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


func _verify_exact_refresh() -> bool:
	# Use real Node3D properties, including hidden and removed objects.
	# Keep the pre-optimization transform calculation independent of the
	# production constants and retain the same approximate update policy.
	var stage := Node3D.new()
	root.add_child(stage)
	var vehicles: Array[Node3D] = []
	for i in 7:
		var source: Node3D = CharacterBody3D.new() if i < 4 else StaticBody3D.new()
		stage.add_child(source)
		source.rotation = Vector3(0.07*i, 0.6*i, -0.02*i)
		source.position = Vector3(i*3, 0.6, -i*4)
		vehicles.append(source)
	var batch := Contacts.new()
	stage.add_child(batch)
	batch.set_process(false)
	batch.configure(vehicles)
	var expected: Array[Transform3D] = []
	expected.resize(vehicles.size())
	for step in 501:
		if step > 0:
			if step == 400:
				vehicles[1].free()
			stage.visible = step % 37 != 0
			for i in vehicles.size():
				var source: Variant = vehicles[i]
				if not is_instance_valid(source):
					continue
				if i < 4 or step % 5 == 0:
					source.position = Vector3(sin(step*0.017+i)*i, i*0.1, cos(step*0.011+i)*i)
					source.rotation = Vector3(sin(step*0.04)*0.2, cos(step*0.013+i)*PI, cos(step*0.019)*0.11)
				else:
					# Include sub-epsilon changes, ignored body height, and
					# stable parked vehicles as well as moving traffic.
					source.position += Vector3(0.0000001, 0.01, -0.0000001)
				source.visible = (step+i)%13 != 0
		var force := step % 17 == 0
		for i in vehicles.size():
			var source: Variant = vehicles[i]
			var sample := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.DOWN)
			if is_instance_valid(source) and source.is_visible_in_tree():
				var heading: float = source.rotation.y
				var origin := Vector3(source.position.x, 0.041, source.position.z)
				var basis := Basis(Vector3.UP, heading) * Basis.from_scale(Vector3(2.24, 1.0, 4.58))
				sample = Transform3D(basis, origin)
			if force or not sample.is_equal_approx(expected[i]):
				expected[i] = sample
		batch.refresh_contacts(force)
		if batch._poses != expected:
			stage.free()
			_fail("Road contact transform drift at deterministic step %d" % step)
			return false
	stage.free()
	print("GSA_OTA_VEHICLE_ROAD_CONTACT_EXACT_PASS 3507")
	return true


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
