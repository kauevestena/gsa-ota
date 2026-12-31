extends SceneTree
## Run with the pinned Godot binary: --headless --audio-driver Dummy
## --path game --script ../tools/benchmark_vehicle_contacts.gd.
## Reports CPU microbenchmark only, not rendered gameplay FPS.
class Stock extends "res://street/street_contact_shadows.gd":
	func refresh_contacts(force: bool) -> void:
		for i in _vehicles.size():
			var source: Variant = _vehicles[i]
			if not is_instance_valid(source) or not source.is_visible_in_tree():
				var hidden := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.DOWN)
				if force or not hidden.is_equal_approx(_poses[i]):
					multimesh.set_instance_transform(i, hidden)
					_poses[i] = hidden
				continue
			var heading: float = source.rotation.y
			var origin := Vector3(source.position.x, 0.041, source.position.z)
			var basis := Basis(Vector3.UP, heading) * Basis.from_scale(Vector3(2.24, 1.0, 4.58))
			var sample := Transform3D(basis, origin)
			if force or not sample.is_equal_approx(_poses[i]):
				multimesh.set_instance_transform(i, sample)
				_poses[i] = sample

const New=preload("res://street/street_contact_shadows.gd")
const TICKS:=30000
func _initialize()->void:
	_run.call_deferred()
func _run()->void:
	var vehicles:Array[Node3D]=[]
	for i in 7:
		var v:Node3D=CharacterBody3D.new() if i<4 else StaticBody3D.new()
		root.add_child(v)
		v.position=Vector3(i*3.,.6,-i*4.)
		v.rotation=Vector3(.07*i,.6*i,-.02*i)
		vehicles.append(v)
	var a=Stock.new();var b=New.new()
	root.add_child(a);root.add_child(b)
	a.set_process(false);b.set_process(false)
	a.configure(vehicles);b.configure(vehicles)
	for step in 500:
		for i in 7:
			var v:=vehicles[i]
			v.position=Vector3(sin(step*.017+i)*i, i*.1, cos(step*.011+i)*i)
			v.rotation=Vector3(sin(step*.04)*.2,cos(step*.013+i)*PI,cos(step*.019)*.11)
			v.visible=(step+i)%13!=0
		a.refresh_contacts(step%17==0);b.refresh_contacts(step%17==0)
		if a._poses != b._poses:
			push_error("pose mismatch at %d" % step);quit(1);return
	print("EXACT 500")
	for i in 7: vehicles[i].visible=true
	for mode in ["static","straight","turn"]:
		for candidate in [a,b,b,a,a,b,b,a]:
			var start:=Time.get_ticks_usec()
			for n in TICKS:
				if mode!="static":
					for i in 4:
						vehicles[i].position.x=n*.001+i
						if mode=="turn":vehicles[i].rotation.y=n*.0001+i
				candidate.refresh_contacts(false)
			print(mode," ", "base" if candidate==a else "candidate"," ",float(Time.get_ticks_usec()-start)/1000.)
	a.free();b.free()
	for v in vehicles:v.free()
	quit()
