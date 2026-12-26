extends RefCounted
## Keep the camera's line to its subject clear during corner transitions.


var _ray: PhysicsRayQueryParameters3D
var _subject := RID()


func resolve(space: PhysicsDirectSpaceState3D, focus: Vector3,
		ideal: Vector3, eased: Vector3, subject: RID, clearance: float) -> Vector3:
	# Reuse one query descriptor per live camera; the physics result
	# is always evaluated in the currently supplied space.
	if _ray == null:
		_ray = PhysicsRayQueryParameters3D.create(focus, ideal, 1, [subject])
		_subject = subject
	else:
		_ray.from = focus
		_ray.to = ideal
		if _subject != subject:
			_ray.exclude = [subject]
			_subject = subject
	var wall := space.intersect_ray(_ray)
	# The ideal ray can clear a corner before the eased camera does.
	if wall.is_empty() and not eased.is_equal_approx(ideal):
		_ray.to = eased
		wall = space.intersect_ray(_ray)
	if wall.is_empty():
		return eased
	# Retreat along the verified line instead of sliding across the corner.
	var hit: Vector3 = wall.position
	return hit.move_toward(focus, clearance)
