extends SceneTree
## Force one car through the full fit; compare the other exactly.
const Fast=preload("res://street/survey_car.gd")
func _initialize()->void: run.call_deferred()
func pose(car:Node3D,n:int,mode:int)->void:
	var changing:=mode==1 or (mode==2 and n%600<300)
	var tick:=n if changing else 0
	car.position=Vector3(0.012*tick,.67,sin(tick*.02))
	car.rotation.y=sin(tick*.01)
	car._wheel_roll=sin(tick*.021)
	car._driver_roll=.06*cos(tick*.043)
	car._reverse_look=absf(sin(tick*.031))
	car.speed=sin(tick*.02)*5.0
	car._capture_gesture_age=fmod(tick*.013,.8)
	car._update_wheel_pose()
func snapshot(c:Node3D)->Array:
	var d=c._driver
	var a:Array=[c._wheel.transform,d._body.transform,d._leg_rig.transform,d._head_pivot.transform]
	for side in 2:
		for field in ["_shoulders","_hips","_knees","_ankles"]:
			a.append(d.get(field)[side].transform)
		for rig in [d._arm_rigs[side],d._trouser_rigs[side],d._neck_rig,d._waist_rig]:
			for i in rig.get_bone_count():
				a.append(rig.get_bone_pose(i))
	return a
func run()->void:
	var a=Fast.new();var b=Fast.new()
	var cam:=Camera3D.new();cam.name="Camera";root.add_child(cam)
	for c in [a,b]:
		root.add_child(c)
		c.set_physics_process(false)
		c.occupied=true
	for mode in 3:
		for n in 1200:
			for c in [a,b]:
				if n%277==0:
					c.occupied=false
					if c._seated_pose_valid: return _fail("Exit retained stale seated pose")
					c.occupied=true
					if c._seated_pose_valid: return _fail("Entry retained stale seated pose")
				if c==a:c._seated_pose_valid=false # forced full fit witness
				pose(c,n,mode)
				if c.speed!=0.0 and c._seated_pose_valid:return _fail("Moving pose was retained")
			if snapshot(a)!=snapshot(b):
				return _fail("POSE_DIFF %d %d"%[mode,n])
	if not b._seated_pose_valid:
		# The final mixed sample is stopped. Force the neutral pose once
		# more to exercise the repeated stopped path.
		pose(b,0,0)
	pose(b,0,0)
	if not b._seated_pose_valid:
		push_error("Stopped pose was not retained")
		quit(1)
		return
	# Exercise the ordinary exposure cue while stopped, including the
	# next sample which changes the gaze, and ensure it still fits.
	pose(a,0,0)
	pose(b,0,0)
	for c in [a,b]:
		c.confirm_saved_exposure()
		c._capture_gesture_age=.14
		if c==a:c._seated_pose_valid=false
		c._update_wheel_pose()
	if snapshot(a)!=snapshot(b):return _fail("Exposure glance diverged")
	print("GSA_OTA_STATIONARY_DRIVER_POSE_EXACT_PASS 3600")
	quit()

func _fail(message:String)->void:
	push_error(message)
	quit(1)
