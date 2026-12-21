extends SceneTree
## Preserve the ambient route and the ordinary Street camera. Only the
## walker's starting mark and an optional review lighting condition vary.
const MARK := Vector3(-19.0, 0.90, 19.0)
var _folder := OS.get_environment("GSA_PRIVATE_EVIDENCE_SHOTS")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size=Vector2i(960,540)
	for label in ["sun", "low-light"]:
		change_scene_to_file("res://Title.tscn")
		await scene_changed
		current_scene.get_node("Center/Content/Street").pressed.emit()
		await scene_changed
		var walker: CharacterBody3D=current_scene.get_node("Walker")
		var taxi: CharacterBody3D=current_scene.get_node("TrafficEast")
		var camera: Camera3D=current_scene.get_node("Camera")
		walker.global_position=MARK
		if label=="low-light":
			for node in current_scene.get_children():
				if node is DirectionalLight3D and node.shadow_enabled:
					node.light_energy=0.22
		var draw := RenderingServer.render_loop_enabled
		RenderingServer.render_loop_enabled=false
		var accepted := false
		for at in range(2000):
			await physics_frame
			var target := taxi.to_global(Vector3(0, 0.07, 1.937))
			var depth := -(camera.global_transform.affine_inverse() * target).z
			if depth<6.7 or depth>12.5 or taxi.global_basis.z.dot(target.direction_to(camera.global_position))<0.76:
				continue
			var screen := camera.unproject_position(target)
			if not Rect2(Vector2(140,110),Vector2(680,320)).has_point(screen):
				continue
			var a:=camera.unproject_position(taxi.to_global(Vector3(-0.365,0.07,1.937)))
			var b:=camera.unproject_position(taxi.to_global(Vector3(0.365,0.07,1.937)))
			if a.distance_to(b)<22.0:
				continue
			var ray := PhysicsRayQueryParameters3D.create(camera.global_position,target,1,[walker.get_rid(),taxi.get_rid()])
			if not taxi.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				continue
			RenderingServer.render_loop_enabled=draw
			var wv := [label,at,depth,screen,a.distance_to(b),taxi.global_transform,camera.global_transform]
			print("GSA_OTA_PRIVATE_SEDAN_REAR_FRAME ",str(wv))
			if not _folder.is_empty():
				if DisplayServer.get_name()=="headless":
					push_error("Native sedan capture requires a display"); quit(1); return
				await RenderingServer.frame_post_draw
				var image:=root.get_texture().get_image()
				if image==null or image.is_empty() or image.get_size()!=Vector2i(960,540) \
						or image.save_png(_folder.path_join(label+".png"))!=OK:
					push_error("Couldn't preserve sedan rear frame"); quit(1); return
			accepted=true
			break
		RenderingServer.render_loop_enabled=draw
		if not accepted:
			push_error("The ambient route never presented its rear to the walker"); quit(1); return
	print("GSA_OTA_PRIVATE_SEDAN_REAR_CAMERA_PASS 2")
	quit()

