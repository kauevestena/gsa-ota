extends SceneTree
## A display-only idle asymmetry must ease on the normal gait blend;
## it does not move feet or the shared waist datum.

const Human := preload("res://street/street_human.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var human := Human.new()
	human.surveyor = true
	host.add_child(human)
	var prior := 0.0
	for i in 61:
		var strength := minf(i, 60 - i) / 30.0
		var without := _state(human, strength, false)
		var current := _state(human, strength, true)
		var roll: float = current.roll - without.roll
		if without.soles != current.soles or without.hip != current.hip \
				or not current.waist.is_equal_approx(without.waist):
			_fail("The surveyor idle lean moved support or waist attachment.")
			return
		if absf(roll - prior) > 0.006 or (i == 30 and not is_equal_approx(roll, 0.082)) \
				or (strength == 0.0 and absf(roll) > 0.0001) \
				or absf((current.head - without.head) + 0.8 * roll) > 0.0001:
			_fail("The standing lean did not ease, settle and release with a level head.")
			return
		prior = roll
	# The existing phase release moves at most 4 units per second.
	var played := 0.082
	for tick in range(1, 17):
		var strength := maxf(0.0, 1.0 - float(tick) * 4.0 / 60.0)
		var without := _state(human, strength, false)
		var current := _state(human, strength, true)
		var value: float = current.roll - without.roll
		if absf(value - played) > 0.0056:
			_fail("The idle pose popped when the field pause ends.")
			return
		played = value
	if absf(played) > 0.0001:
		_fail("The lean remained after the field-pose release.")
		return
	print("GSA_OTA_PLAYER_SETTLED_LEAN_PASS")
	quit()


func _state(human: Human, strength: float, use_lean: bool) -> Dictionary:
	human.surveyor = true
	human.jog(0.13, 0.3)
	human.rest(2.6, 1.0)
	if use_lean:
		human.show_surveyor_settled_lean(strength)
	return {
		"soles": [human._shoes[0].global_transform, human._shoes[1].global_transform],
		"hip": human._leg_rig.global_transform,
		"waist": human._body.to_global(Vector3(0.0, 0.95, 0.0)),
		"roll": human._body.rotation.z, "head": human._head_pivot.rotation.z,
	}


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
