extends SceneTree

const Human := preload("res://street/street_human.gd")


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var actor := Human.new()
	actor.surveyor = true
	root.add_child(actor)
	for side in 2:
		var phase := Human.JOG_STANCE * 0.5 + side * 0.5
		actor.jog(phase * Human.JOG_CYCLE_METRES * actor.scale.x, 1.0)
		var x := _rib_relative_to_waist(actor)
		if not (x * (-1.0 if side == 0 else 1.0) > 0.010 and absf(x) < 0.028):
			_fail("The ribcage must lean modestly toward the loaded shoe.")
			return
		actor.jog(phase * Human.JOG_CYCLE_METRES * actor.scale.x, 0.42)
		if absf(_rib_relative_to_waist(actor)) > 0.003:
			_fail("The weight shift should fade out during the walk transition.")
			return
	print("GSA_OTA_SURVEYOR_JOG_LOAD_PASS")
	quit()


func _rib_relative_to_waist(actor: Human) -> float:
	return (actor._body.basis * Vector3(0.0, 0.36, 0.0)).x


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
