extends SceneTree
const Ped = preload("res://street/pedestrian.gd")
class Stock extends "res://street/pedestrian.gd":
	func _update_yield_mark(leg: WalkLeg) -> void:
		if leg.length < 1.0 or not is_instance_valid(attention_target) or \
				not attention_target.visible or attention_target.collision_layer == 0:
			_yield_mark = -1.0
			return
		var offset := attention_target.global_position - global_position
		if absf(offset.y - 0.90) > 0.24 or offset.length_squared() > 5.0:
			_yield_mark = -1.0
			return
		offset.y = 0.0
		var heading := -global_basis.z
		var ahead := offset.dot(heading)
		var side := absf(offset.dot(global_basis.x))
		var leg_time := _elapsed - leg.starts_at
		var target := global_position + offset
		var parent := get_parent_node_3d()
		if parent != null:
			target = parent.to_local(target)
		if _yield_mark >= 0.0:
			# A wider release lane avoids oscillation at the edge of the path.
			var off_route := _corner_route_distance(leg, target, 0.65) < 0.0 if _yield_at_corner else side > 0.70
			if off_route or ahead < 0.15 or ahead > 1.80:
				_yield_mark = -1.0
			return
		if leg_time >= leg.travel_time or ahead < 0.15:
			return
		var speed := attention_target.get_real_velocity()
		if Vector2(speed.x, speed.z).length_squared() > 0.14:
			return
		var current_walked := _distance_at_time(leg, leg_time)
		var distance_to_corner := leg.length - current_walked
		var corner_distance := -1.0
		if distance_to_corner < YIELD_LOOKAHEAD and leg.corner_radius > 0.0:
			corner_distance = _corner_route_distance(leg, target, YIELD_HALF_WIDTH)
		var corner_block := corner_distance >= 0.0 and distance_to_corner + corner_distance <= YIELD_LOOKAHEAD
		corner_block = corner_block and offset.length() >= YIELD_MIN_GAP
		if not corner_block and (side > YIELD_HALF_WIDTH or ahead < YIELD_MIN_GAP or ahead > YIELD_LOOKAHEAD):
			return
		# Choose the last reachable two-shoe support before the buffer.
		# Freezing a normal step half way through would leave a shoe in midair.
		for sample in range(18, 79):
			var delay := sample / 120.0
			var time := leg_time + delay
			if time >= leg.travel_time:
				break
			var walked := _distance_at_time(leg, time)
			if corner_block:
				# The next leg can be across our shoulder instead of straight
				# ahead. Keep a real distance buffer before the entering arc.
				var stop := leg.start.lerp(leg.finish, walked / leg.length)
				if stop.distance_to(target) < YIELD_MIN_GAP:
					break
			elif walked - current_walked > ahead - YIELD_MIN_GAP:
				break
			var gait := _avatar.route_gait(walked, leg.length)
			var phase := fposmod(gait.x, 0.5)
			if gait.y > 0.0 and phase > YIELD_PHASE_MARGIN and \
					phase < StreetHuman.STANCE_FRACTION - 0.5 - YIELD_PHASE_MARGIN:
				_yield_mark = _elapsed + delay
				_yield_at_corner = corner_block
func _initialize() -> void:
	_run.call_deferred()
func make_actor(script_type,mode: int,parent: Node3D,target: CharacterBody3D)->Node3D:
	var actor:Node3D=script_type.new()
	actor.start=Vector3.ZERO
	actor.finish=Vector3(0,0,-20)
	if mode==1:actor.waypoints=PackedVector3Array([Vector3(11,0,0),Vector3(11,0,-20)])
	actor.variant=3
	actor.attention_target=target
	parent.add_child(actor)
	actor.set_process(false);actor.set_physics_process(false)
	return actor
func _run() -> void:
	var parent:=Node3D.new()
	root.add_child(parent)
	parent.position=Vector3(12.3,.2,5.7)
	parent.rotation.y=.71
	var target:=CharacterBody3D.new()
	root.add_child(target)
	var stock:Array[Node3D]=[]
	var candidate:Array[Node3D]=[]
	for mode in 2:
		stock.append(make_actor(Stock,mode,parent,target))
		candidate.append(make_actor(Ped,mode,parent,target))
	var count:=0
	var marked:=0
	var corner_count:=0
	for mode in 2:
		var a:=stock[mode]
		var b:=candidate[mode]
		for leg_index in a._legs.size():
			var leg=a._legs[leg_index]
			for k in 80:
				var t:float=leg.starts_at+float(k)/80.0*(leg.travel_time+leg.turn_time)
				for held in [0,1,2]:
					for actor in [a,b]:
						actor._elapsed=t
						actor._sample_pose(t)
						actor._yield_mark=-1.0 if held==0 else t+.3
						actor._yield_at_corner=held==2
						target.global_position=actor.global_position-actor.global_basis.z*(.4+float(k%7)*.27)+actor.global_basis.x*(float(k%5)-2.0)*.21+Vector3.UP*.90
						actor._update_yield_mark(actor._legs[leg_index])
					if a._yield_mark!=b._yield_mark or a._yield_at_corner!=b._yield_at_corner:
						push_error("Yield decision changed");quit(1);return
					count+=1
					if a._yield_mark>=0.0:marked+=1
					if a._yield_at_corner and a._yield_mark>=0.0:corner_count+=1
	print("GSA_OTA_YIELD_TARGET_EXACT_PASS ",count," ",marked," ",corner_count)
	if "--benchmark" in OS.get_cmdline_user_args():
		for situation in [0,1]:
			for actor in [stock[0],candidate[0]]:
				actor._elapsed=4.0
				actor._sample_pose(4.0)
			target.global_position=stock[0].global_position-stock[0].global_basis.z*1.45+Vector3.UP*.90
			for rep in 4:
				for old in [true,false,false,true]:
					var actor:=stock[0] if old else candidate[0]
					var clock:=Time.get_ticks_usec()
					var total:=0.0
					for i in (40000 if situation==0 else 200000):
						actor._yield_mark=-1.0 if situation==0 else 4.3
						actor._yield_at_corner=false
						actor._update_yield_mark(actor._legs[0])
						total+=actor._yield_mark
					print("YIELD_TARGET_BENCH ",situation," ",old," ",Time.get_ticks_usec()-clock," ",total)
	parent.free();target.free()
	for i in 4:await process_frame
	quit()
