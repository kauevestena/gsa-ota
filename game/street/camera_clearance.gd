extends RefCounted
## Keep the camera's line to its subject clear during corner transitions.


static func resolve(space: PhysicsDirectSpaceState3D, focus: Vector3,
		ideal: Vector3, eased: Vector3, subject: RID, clearance: float) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(focus, ideal, 1, [subject])
	var wall := space.intersect_ray(ray)
	# The ideal ray can clear a corner before the eased camera does.
	if wall.is_empty() and not eased.is_equal_approx(ideal):
		ray.to = eased
		wall = space.intersect_ray(ray)
	if wall.is_empty():
		return eased
	# Retreat along the verified line instead of sliding across the corner.
	var hit: Vector3 = wall.position
	return hit.move_toward(focus, clearance)
