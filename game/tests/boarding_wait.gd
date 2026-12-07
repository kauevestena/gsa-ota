extends RefCounted
## Wait for the real keyboard-triggered approach and door, not a forced seat.

static func until_seated(tree: SceneTree, car: CharacterBody3D) -> bool:
	for frame in 240:
		if not is_instance_valid(car):
			return false
		if car.get("occupied"):
			return true
		await tree.physics_frame
	return false
