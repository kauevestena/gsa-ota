extends "res://tests/street_cast_motion.gd"
## Ordinary eastern sidewalk coverage for the commuter and quilted resident.
## This adds evidence, not a new route or a replacement for human playtesting.

const EAST_ROUTE := [[KEY_D, 584], [KEY_W, 147], [0, 2050]]
const EAST_CAST := ["quilted vest", "crossbody commuter"]
const EAST_THRESHOLDS := [80.0, 95.0]


func _run() -> void:
	if change_scene_to_file("res://Title.tscn") != OK:
		return _fail("Could not open the title before the East-side review")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: CharacterBody3D = current_scene.get_node("Walker")
	var start := walker.global_position
	var camera := root.get_camera_3d()
	var cast: Array[Node] = current_scene.get_node("Pedestrians").get_children()
	var models: Array[Node3D] = []
	for outfit: String in EAST_CAST:
		for resident in cast:
			var model: Node3D = resident.get_node("StreetHuman")
			if model.outfit_id == outfit:
				models.append(model)
	if models.size() != EAST_CAST.size() or camera == null:
		return _fail("The East-side residents or original camera are missing")
	var totals := [0, 0]
	var start_seen := [Vector3.INF, Vector3.INF]
	var travel := [0.0, 0.0]
	var shots := [false, false]
	var folder := OS.get_environment("GSA_OTA_STREET_CAPTURE")
	var draw_stills := not folder.is_empty() and DisplayServer.get_name() != "headless"
	# Sparse output: advance ordinary inputs and physics on every tick,
	# but draw only the two requested image-evidence frames.
	RenderingServer.render_loop_enabled = not draw_stills
	for leg in EAST_ROUTE:
		var key: Key = leg[0]
		if key != 0:
			_key(key, true)
		for i in int(leg[1]):
			await physics_frame
			if root.get_camera_3d() != camera or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
				return _fail("The eastern route lost its ordinary walking camera")
			for n in models.size():
				var height := _natural_height(walker, camera, models[n])
				if height <= 0.0:
					continue
				totals[n] += 1
				if start_seen[n] == Vector3.INF:
					start_seen[n] = models[n].global_position
				travel[n] = maxf(travel[n], models[n].global_position.distance_to(start_seen[n]))
				if not draw_stills or shots[n] or height < EAST_THRESHOLDS[n]:
					continue
				RenderingServer.render_loop_enabled = true
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				var path := folder.path_join("east-" + EAST_CAST[n].replace(" ", "-") + ".png")
				if image == null or image.get_size() != Vector2i(960, 540) or image.save_png(path) != OK:
					return _fail("Could not save the ordinary East-side walking view")
				RenderingServer.render_loop_enabled = false
				shots[n] = true
		if key != 0:
			_key(key, false)
	RenderingServer.render_loop_enabled = true
	if walker.global_position.distance_to(start) < 40.0 or totals[0] < 120 or totals[1] < 100 \
			or travel[0] < 1.5 or travel[1] < 1.5 or (draw_stills and not (shots[0] and shots[1])):
		return _fail("East-side witnesses need readable movement and both requested views: %s %s %s" %
			[totals, travel, shots])
	print("East cast readable ticks %s, travel %s m" % [totals, travel])
	print("GSA_OTA_EAST_CAST_WALKING_VIEW_PASS 2")
	quit(0)
