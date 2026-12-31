extends SceneTree
## Verify opaque core bounds and isolate the viewport flag to Depot.

func _initialize()->void:
	_run.call_deferred()

func _run()->void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	assert(current_scene.name=="Title" and not root.use_occlusion_culling)
	var occluder_count:=0
	var first_outer: Dictionary = {}
	for cycle in 2:
		current_scene.get_node("Center/Content/Street").pressed.emit()
		await scene_changed
		assert(current_scene.name=="SaoDatum" and root.use_occlusion_culling)
		var outer := _inspect_outer_blocks(current_scene.get_node("OuterBlocks"))
		assert(not outer.is_empty())
		if first_outer.is_empty():
			first_outer = outer
		else:
			assert(outer.meshes == first_outer.meshes and outer.windows == first_outer.windows)
			assert(outer.materials.size() == first_outer.materials.size())
			assert(outer.shapes.size() == first_outer.shapes.size())
			for i in outer.materials.size():
				assert(outer.materials[i] != first_outer.materials[i])
			for i in outer.shapes.size():
				assert(outer.shapes[i] != first_outer.shapes[i])
			assert(outer.collision == first_outer.collision)

		var blockers:=current_scene.find_children("*","OccluderInstance3D",true,false)
		assert(blockers.size()==13)
		for node:OccluderInstance3D in blockers:
			var core:=node.occluder as BoxOccluder3D
			assert(core!=null and node.position.x==0.0 and node.position.z==0.0)
			assert((core.size+Vector3.ONE*.20).y==2*node.position.y)
			var volume:=AABB(node.position-core.size*.5,core.size)
			var matched:=0
			for draw:Node in node.get_parent().get_children():
				if not draw is MeshInstance3D:continue
				var mesh := draw as MeshInstance3D
				var mat:=mesh.get_active_material(0) as StandardMaterial3D
				if mat==null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:continue
				if mesh.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_ON:continue
				var box:=mesh.mesh.get_aabb()
				if box.encloses(volume) and box.size.is_equal_approx(core.size + Vector3.ONE*.20):
					assert(box.get_center().is_equal_approx(node.position))
					assert(mesh.mesh.get_faces().size()==36)
					matched+=1
			assert(matched==1,str(node.get_path())+" no unique opaque 12-triangle body")
			occluder_count+=1
		change_scene_to_file("res://Title.tscn")
		await scene_changed
		assert(current_scene.name=="Title" and not root.use_occlusion_culling)
		var training_button := "Ordinary" if cycle==0 else "Calm"
		current_scene.get_node("Center/Content/"+training_button).pressed.emit()
		await scene_changed
		assert(current_scene.scene_file_path=="res://training/training.tscn" and not root.use_occlusion_culling)
		assert(current_scene.find_children("*","OccluderInstance3D",true,false).is_empty())
		change_scene_to_file("res://Title.tscn")
		await scene_changed
		assert(not root.use_occlusion_culling)
	print("GSA_OTA_OUTER_STATIC_MESH_REUSE_PASS 4")
	print("GSA_OTA_STREET_OCCLUSION_PASS ",occluder_count)
	quit()


func _inspect_outer_blocks(block: Node3D) -> Dictionary:
	var meshes: Array[Mesh] = []
	var windows: MultiMesh
	var materials: Array[Material] = []
	var shapes: Array[BoxShape3D] = []
	var collision: Array = []
	for child in block.get_children():
		if child is MeshInstance3D:
			assert(child.mesh.get_surface_count() == 1)
			assert(child.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			meshes.append(child.mesh)
			materials.append(child.material_override)
		elif child is MultiMeshInstance3D:
			assert(child.name == "OuterFacadeWindows" and child.multimesh.instance_count > 0)
			assert(child.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			windows = child.multimesh
			materials.append(child.material_override)
		elif child is StaticBody3D:
			var shape := child.get_child(0) as CollisionShape3D
			var box := shape.shape as BoxShape3D
			shapes.append(box)
			collision.append([child.position, shape.position, box.size])
	if meshes.size() != 4 or windows == null or collision.size() != 19:
		return {}
	return {"meshes": meshes, "windows": windows, "materials": materials, "shapes": shapes,
		"collision": collision}
