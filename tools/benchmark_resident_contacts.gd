extends SceneTree
## Run with pinned Godot: --headless --audio-driver Dummy --fixed-fps 60
## --path game --script ../tools/benchmark_resident_contacts.gd.
## CPU timing only, not graphics throughput.
class Stock extends "res://street/street_resident_contacts.gd":
	func refresh_contacts(force: bool) -> void:
		for i in _residents.size():
			var resident: Variant = _residents[i]
			for side in 2:
				var slot := i * 2 + side
				var sample := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.DOWN)
				var weight := 0.0
				if is_instance_valid(resident) and resident.is_visible_in_tree():
					var ankle: Node3D = resident._avatar._ankles[side]
					var toe := ankle.to_global(Vector3(0, -Human.SOLE_HEIGHT, -0.183))
					var heel := ankle.to_global(Vector3(0, -Human.SOLE_HEIGHT, 0.069))
					var foot := heel.lerp(toe, 0.55)
					var axis := Vector3(heel.x - toe.x, 0.0, heel.z - toe.z).normalized()
					var pavement: float = resident.position.y
					weight = 1.0 - smoothstep(0.005, 0.105, minf(toe.y, heel.y) - pavement)
					var size := FOOTPRINT * lerpf(1.15, 1.0, weight)
					var basis := Basis(Vector3.UP, atan2(axis.x, axis.z)) * Basis.from_scale(size)
					sample = Transform3D(basis, Vector3(foot.x, pavement + 0.009, foot.z))
				if force or not sample.is_equal_approx(_poses[slot]):
					multimesh.set_instance_transform(slot, sample)
					_poses[slot] = sample
				if force or absf(weight - _weights[slot]) > 0.005:
					multimesh.set_instance_custom_data(slot, Color(weight, 0.0, 0.0, 0.0))
					_weights[slot] = weight

const Contacts=preload("res://street/street_resident_contacts.gd")
const Human=preload("res://street/street_human.gd")
const STEPS:=10000
func _initialize()->void:_run.call_deferred()
func _run()->void:
	change_scene_to_file("res://Title.tscn");await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit();await scene_changed
	var residents:Array[Node3D]=[]
	var ankles:Array[Array]=[]
	for actor in current_scene.get_node("Pedestrians").get_children():
		actor.set_process(false);actor.set_physics_process(false)
		residents.append(actor)
		ankles.append(actor._avatar._ankles)
	var a=Stock.new();var b=Contacts.new()
	root.add_child(a);root.add_child(b);a.set_process(false);b.set_process(false)
	a.configure(residents);b.configure(residents)
	for n in 501:
		for i in residents.size():
			residents[i].visible=(n+i)%13!=0
			residents[i].position.y=.06+sin(n*.013+i)*.002
			for side in 2:
				ankles[i][side].rotation.x=sin(n*.021+i+side)*.4
		a.refresh_contacts(n%17==0);b.refresh_contacts(n%17==0)
		if a._poses!=b._poses or a._weights!=b._weights:push_error("Mismatch "+str(n));quit(1);return
	print("EXACT 5010")
	for actor in residents:actor.visible=true
	for mode in ["static","moving"]:
		for implementation in [a,b,b,a,a,b,b,a]:
			var start:=Time.get_ticks_usec()
			for n in STEPS:
				if mode=="moving":
					for i in residents.size():
						for side in 2:ankles[i][side].rotation.x=sin(n*.02+i+side)*.4
				implementation.refresh_contacts(false)
			print(mode," ","base" if implementation==a else "candidate"," ",float(Time.get_ticks_usec()-start)/1000.0)
	a.free();b.free()
	unload_current_scene()
	for i in 4:await process_frame
	quit()
