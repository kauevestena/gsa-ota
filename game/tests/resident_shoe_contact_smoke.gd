extends SceneTree
## Check shadow follows real plant/release, never the body or the carriageway.

const Human = preload("res://street/street_human.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var batch := current_scene.get_node_or_null("ResidentShoeContacts") as MultiMeshInstance3D
	var residents := current_scene.get_node("Pedestrians").get_children()
	if batch == null or batch.multimesh == null or not batch.multimesh.use_custom_data \
			or batch.multimesh.instance_count != residents.size() * 2 or residents.size() != 5 \
			or not batch.multimesh.mesh is PlaneMesh or batch.multimesh.mesh.get_surface_count() != 1 \
			or batch.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		_fail("Five residents must share one contact shadow batch.")
		return
	var lit := 0
	var faded := 0
	for tick in 2400:
		await physics_frame
		batch.refresh_contacts(false)
		for i in residents.size():
			var resident: Node3D = residents[i]
			for side in 2:
				var ankle: Node3D = resident._avatar._ankles[side]
				var toe := ankle.to_global(Vector3(0, -Human.SOLE_HEIGHT, -0.183))
				var heel := ankle.to_global(Vector3(0, -Human.SOLE_HEIGHT, 0.069))
				var slot := i * 2 + side
				var visual := _pose(batch, slot)
				var p := visual.origin
				if absf(p.y - 0.069) > 0.001 or absf(p.x - (toe.x + heel.x) * 0.5) > 0.02 \
						or absf(p.z - (toe.z + heel.z) * 0.5) > 0.02:
					_fail("Contact shadow not anchored under the actual shoe.")
					return
				if not _on_pavement(p):
					_fail("A contact shadow escaped onto the street at %s." % p)
					return
				var gap := minf(toe.y, heel.y) - 0.06
				var opacity := _opacity(batch, slot)
				if gap < 0.003 and opacity > 0.97:
					lit += 1
				elif gap > 0.095 and opacity < 0.05:
					faded += 1
	if lit < 350 or faded < 40:
		_fail("Planted and swinging feet did not get different shadows: %d full, %d faded." % [lit, faded])
		return
	residents[0].hide()
	batch.refresh_contacts(false)
	if _pose(batch, 0).origin.y >= 0.0 or _opacity(batch, 0) > 0.01:
		_fail("A hidden resident left a visible shadow.")
		return
	if not _verify_exact_refresh(batch, residents):
		return
	print("Resident shoe contacts: %d planted and %d faded samples across five residents." % [lit, faded])
	print("GSA_OTA_RESIDENT_SHOE_CONTACT_PASS")
	quit()


func _verify_exact_refresh(batch: MultiMeshInstance3D, residents: Array[Node]) -> bool:
	# A deterministic sequence after the normal walking route. The
	# reference below keeps the original per-foot computation and
	# approximate transform/float32 opacity write policy intact.
	batch.set_process(false)
	var expected: Array[Transform3D] = []
	expected.resize(residents.size()*2)
	var weights := PackedFloat32Array()
	weights.resize(expected.size())
	var parent := residents[0].get_parent() as Node3D
	for step in 501:
		parent.visible = step % 37 != 0
		for i in residents.size():
			var resident: Variant = residents[i]
			resident.visible = (step+i)%13 != 0
			resident.position.y = 0.06 + sin(step*0.013+i)*0.002
			for side in 2:
				resident._avatar._ankles[side].rotation.x = sin(step*0.021+i+side)*0.4
		var force := step % 17 == 0
		for i in residents.size():
			var resident: Variant = residents[i]
			for side in 2:
				var slot := i*2+side
				var sample := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.DOWN)
				var weight := 0.0
				if is_instance_valid(resident) and resident.is_visible_in_tree():
					var ankle: Node3D = resident._avatar._ankles[side]
					var toe := ankle.to_global(Vector3(0, -Human.SOLE_HEIGHT, -0.183))
					var heel := ankle.to_global(Vector3(0, -Human.SOLE_HEIGHT, 0.069))
					var foot := heel.lerp(toe, 0.55)
					var axis := Vector3(heel.x-toe.x, 0.0, heel.z-toe.z).normalized()
					var pavement: float = resident.position.y
					weight = 1.0-smoothstep(0.005,0.105,minf(toe.y,heel.y)-pavement)
					var size := Vector3(0.34,1.0,0.52)*lerpf(1.15,1.0,weight)
					var basis := Basis(Vector3.UP,atan2(axis.x,axis.z))*Basis.from_scale(size)
					sample = Transform3D(basis,Vector3(foot.x,pavement+0.009,foot.z))
				if force or not sample.is_equal_approx(expected[slot]):
					expected[slot] = sample
				if force or absf(weight-weights[slot])>0.005:
					weights[slot] = weight
		batch.refresh_contacts(force)
		if batch.get("_poses") != expected or batch.get("_weights") != weights:
			_fail("Resident contact exact transform/opacity mismatch at %d" % step)
			return false
	print("GSA_OTA_RESIDENT_SHOE_CONTACT_EXACT_PASS 5010")
	return true


func _on_pavement(p: Vector3) -> bool:
	return (p.x > -14.60 and p.x < 15.5 and absf(p.z) < 21.5) \
		or (p.x > -29.5 and p.x < -27.35 and absf(p.z) < 36.5) \
		or (p.x > 25.5 and p.x < 29.5 and absf(p.z) < 36.5)


func _pose(batch: MultiMeshInstance3D, slot: int) -> Transform3D:
	if DisplayServer.get_name() != "headless":
		return batch.multimesh.get_instance_transform(slot)
	return batch.get("_poses")[slot]


func _opacity(batch: MultiMeshInstance3D, slot: int) -> float:
	if DisplayServer.get_name() != "headless":
		return batch.multimesh.get_instance_custom_data(slot).r
	return batch.get("_weights")[slot]


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
