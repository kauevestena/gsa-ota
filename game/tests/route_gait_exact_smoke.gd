extends SceneTree
const Human=preload("res://street/street_human.gd")
class Stock extends "res://street/street_human.gd":
	func route_gait(distance: float, route_length: float) -> Vector3:
		var nominal := 0.90 + float(variant % 5) * 0.025
		if route_length > 0.0:
			nominal = ROUTE_WALK_CYCLE_METRES[variant % ROUTE_WALK_CYCLE_METRES.size()]
		var travel := distance / scale.x
		var route_metres := route_length / scale.x
		if route_metres <= nominal * 3.0:
			return Vector3(travel / nominal, 0.0, nominal)
		var end_discount := ROUTE_SHORT_CYCLES * (1.0 - ROUTE_END_RATIO)
		var cycles := roundf(route_metres / nominal + 2.0 * end_discount)
		var middle := route_metres / (cycles - 2.0 * end_discount)
		var start_metres := ROUTE_SHORT_CYCLES * middle * ROUTE_END_RATIO
		var cycle := (travel - start_metres) / middle + ROUTE_SHORT_CYCLES
		if travel < start_metres:
			cycle = _route_end_cycle(maxf(0.0, travel) / middle)
		elif travel > route_metres - start_metres:
			cycle = cycles - _route_end_cycle(maxf(0.0, route_metres - travel) / middle)
		return Vector3(cycle + ROUTE_ENDPOINT_PHASE, cycles, middle)
const Ped=preload("res://street/pedestrian.gd")
class StockPed extends "res://street/pedestrian.gd":
	func _ready():
		_avatar._body.free()
		_avatar._leg_rig.free()
		_avatar.free()
		_avatar=Stock.new()
		super._ready()

func _initialize():
	run.call_deferred()
func run():
	var old=Stock.new()
	var fresh=Human.new()
	var probes=0
	for variant in [0,1,2,3,4,5,9]:
		old.variant=variant;fresh.variant=variant
		for stature in [.92,.96,.99,1.,1.03,1.055]:
			old.scale=Vector3.ONE*stature;fresh.scale=old.scale
			for length in [0.,.1,2.7,3.0,3.18,3.3,6.,10.2,30.5,71.75]:
				for k in 101:
					var d=lerpf(-0.01,length+.01,float(k)/100.)
					if var_to_bytes(old.route_gait(d,length))!=var_to_bytes(fresh.route_gait(d,length)):
						push_error("route phase changed "+str([variant,stature,length,d]));quit(1);return
					probes+=1
				# Verify exact repeated and neighboring length refresh.
				for tweak in [-0.00000001,0.00000001,0.]:
					if var_to_bytes(old.route_gait(length*.3,length+tweak))!=var_to_bytes(fresh.route_gait(length*.3,length+tweak)):
						push_error("route cache key changed");quit(1);return
					probes+=1
	print("GSA_OTA_ROUTE_GAIT_EXACT_PASS ",probes)
	if "--bench" in OS.get_cmdline_user_args():
		for model in [old,fresh]:
			model.variant=3;model.scale=Vector3.ONE*1.03
		for repeat in 6:
			for model in [old,fresh,fresh,old]:
				var start=Time.get_ticks_usec()
				var digest=0.
				for j in 100000:
					var distance=15.3*float(j%1000)/1000.
					digest+=model.route_gait(distance,15.3).x
				print("ROUTE_GAIT_BENCH ", "old" if model==old else "new"," ",Time.get_ticks_usec()-start," ",digest)
	old._body.free();old._leg_rig.free();fresh._body.free();fresh._leg_rig.free();old.free();fresh.free()
	if not await walk_bench("--walk-bench" in OS.get_cmdline_user_args()):
		quit(1);return
	if not await yield_bench("--yield-bench" in OS.get_cmdline_user_args()):
		quit(1);return
	# Allow all queued skeleton/render resource retirement to complete before
	# requesting normal SceneTree shutdown. Never treat a timeout as success.
	for frame in 3:await process_frame
	print("GSA_OTA_ROUTE_GAIT_NORMAL_EXIT_READY")
	quit.call_deferred()

func walk_bench(benchmark: bool) -> bool:
	var stock: Array[Node3D]=[]
	var trial: Array[Node3D]=[]
	for index in 5:
		var left=Stock.new()
		var right=Human.new()
		for actor in [left,right]:
			actor.variant=index
			actor.scale=Vector3.ONE*(.95+.025*index)
			root.add_child(actor)
			actor.set_process(false)
		stock.append(left);trial.append(right)
	var count=0
	for i in 600:
		for v in 5:
			var d=12.6*float(i%300)/300.
			var a=stock[v];var b=trial[v]
			a.walk(d,.77,12.6);b.walk(d,.77,12.6)
			if var_to_bytes(pose(a)) != var_to_bytes(pose(b)):
				push_error("Full walking pose changed");return false
			count+=1
	print("GSA_OTA_ROUTE_GAIT_WALK_EXACT_PASS ",count)
	for repeat in (5 if benchmark else 0):
		for models in [stock,trial,trial,stock]:
			var t=Time.get_ticks_usec()
			for i in 1000:
				for v in 5:
					models[v].walk(12.6*float(i%300)/300.,.77,12.6)
			print("ROUTE_GAIT_WALK_BENCH ","old" if models==stock else "new"," ",Time.get_ticks_usec()-t)
	return await retire_nodes(stock+trial)
func pose(actor: Node3D)->Array:
	var r=[actor._body.transform,actor._leg_rig.transform,actor._head_pivot.transform]
	for i in 2:
		for n in [actor._hips[i],actor._knees[i],actor._ankles[i],actor._shoulders[i]]:
			r.append(n.transform)
		for rig in [actor._arm_rigs[i],actor._trouser_rigs[i],actor._waist_rig]:
			for bone in rig.get_bone_count():
				r.append(rig.get_bone_pose(bone))
	return r

func yield_bench(benchmark: bool) -> bool:
	var old=StockPed.new()
	var fresh=Ped.new()
	var target:=CharacterBody3D.new()
	root.add_child(target)
	for actor in [old,fresh]:
		actor.start=Vector3.ZERO
		actor.finish=Vector3(0,0,-20)
		actor.phase=.19
		actor.variant=3
		actor.attention_target=target
		root.add_child(actor)
		actor.set_process(false)
		actor.set_physics_process(false)
		actor._avatar.set_process(false)
	var passed=0
	var marked=0
	for i in 121:
		var elapsed:=2.0+float(i)/20.
		for actor in [old,fresh]:
			actor._elapsed=elapsed
			actor._sample_pose(elapsed)
			actor._yield_mark=-1.0
			target.global_position=actor.global_position - actor.global_basis.z*(1.0+float(i%5)*.09)+Vector3.UP*.90
			actor._update_yield_mark(actor._legs[actor._active_leg(elapsed)])
		if old._yield_mark!=fresh._yield_mark or old._yield_at_corner!=fresh._yield_at_corner:
			push_error("Yield search changed");return false
		passed+=1
		if old._yield_mark>=0.0:marked+=1
	print("GSA_OTA_ROUTE_YIELD_EXACT_PASS ",passed," ",marked)
	if marked<60:
		push_error("Need real yield look-ahead cases");return false
	# Actual yield search against a stationary nearby pedestrian on the
	# same route. Keep target position, pose and inputs fixed per pair.
	for actor in [old,fresh]:
		actor._elapsed=4.0
		actor._sample_pose(actor._elapsed)
	target.global_position=old.global_position-old.global_basis.z*1.45+Vector3.UP*.9
	for rep in (6 if benchmark else 0):
		for actor in [old,fresh,fresh,old]:
			var start=Time.get_ticks_usec()
			var sum=0.
			for i in 20000:
				actor._yield_mark=-1.0
				actor._update_yield_mark(actor._legs[actor._active_leg(actor._elapsed)])
				sum+=actor._yield_mark
			print("ROUTE_YIELD_BENCH ","old" if actor==old else "new"," ",Time.get_ticks_usec()-start," ",sum)
	return await retire_nodes([old,fresh,target])

func retire_nodes(nodes: Array) -> bool:
	# The pose comparisons enqueue skeleton transforms. Give those
	# deferred updates an ordinary frame before deleting the carriers.
	for frame in 2:await process_frame
	var identities: Array[int]=[]
	for node: Node in nodes:
		identities.append(node.get_instance_id())
		node.queue_free()
	for frame in 3:await process_frame
	for identity in identities:
		if is_instance_id_valid(identity):
			push_error("Gait fixture node did not retire")
			return false
	return true
