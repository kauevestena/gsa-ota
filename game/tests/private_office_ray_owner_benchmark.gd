extends SceneTree
const Stock = preload("res://tests/private_stock_photo_support.gd")
const New = preload("res://campaign/hist_01_photo_support.gd")
const Raw = preload("res://campaign/hist_01_raw_image.gd")
const Route = preload("res://campaign/hist_01_frontages.gd")
const N := 10


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Load the actual Scout layout; copy its authored box order and walls
	# into the two independent evaluators. No observations are invented as saved photos.
	change_scene_to_file("res://campaign/hist_01_recon.tscn")
	await scene_changed
	var live = current_scene.get("_photo_support")
	if live == null or live.surface_count() != 20:
		_fail("Unexpected actual Scout geometry")
		return
	var stock = Stock.new()
	var candidate = New.new()
	for f: Dictionary in live.get("_faces"):
		stock.add_rendered_wall(f.id, f.wall, f.base_y)
		candidate.add_rendered_wall(f.id, f.wall, f.base_y)
	for b: Dictionary in live.get("_boxes"):
		stock.add_rendered_box(b.bounds,b.owner,b.name,b.semantic_owner)
		candidate.add_rendered_box(b.bounds,b.owner,b.name,b.semantic_owner)
	var recipes: Array[Dictionary] = []
	for site: Array in Route.FRONTAGES:
		var anchor := Route.local_position(site)
		for option: Vector3 in [Vector3(0,0,0),Vector3(-1.4,0,0),Vector3(1.4,0,2),
				Vector3(-2.1,-12,3),Vector3(.7,16,-8),Vector3(3.3,4,12)]:
			var position := Vector3(anchor.x + option.x,0,0)
			var pose := Raw.optical_pose(position,option.y,option.z)
			var optic := Raw.optics()
			if option.z == -8:
				optic.k1 = -0.14
				optic.k2 = 0.035
			recipes.append({"pose":pose,"k":optic})
	var old_bytes := _receipts(stock,recipes)
	var new_bytes := _receipts(candidate,recipes)
	if old_bytes != new_bytes:
		_fail("Ordering, support cells, pixels or semantic rays changed")
		return
	var save := HashingContext.new()
	save.start(HashingContext.HASH_SHA256)
	save.update(old_bytes)
	print("GSA_PRIVATE_OFFICE_RAY_OWNER_MATCH ", recipes.size(), " ", save.finish().hex_encode())
	# Warm both code paths, then mirror ABBA twice. Use the same host.
	for _warm in 2:
		_measure(stock,recipes)
		_measure(candidate,recipes)
	for candidate_mode: bool in [false,true,true,false,true,false,false,true]:
		var time := _measure(candidate if candidate_mode else stock,recipes)
		print("GSA_PRIVATE_OFFICE_RAY_OWNER_TIME ", candidate_mode, " ", time)
	quit()


func _receipts(s: RefCounted, samples: Array[Dictionary]) -> PackedByteArray:
	var out: Array = []
	for row: Dictionary in samples:
		out.append([s.receipt("prepared",row.pose,row.k),s.visible_facades(row.pose,row.k)])
	return var_to_bytes(out)


func _measure(s: RefCounted, samples: Array[Dictionary]) -> int:
	var start := Time.get_ticks_usec()
	for repeat in N:
		for row: Dictionary in samples:
			s.receipt("prepared",row.pose,row.k)
			s.visible_facades(row.pose,row.k)
	return Time.get_ticks_usec() - start


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
