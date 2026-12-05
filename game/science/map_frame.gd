extends RefCounted
## Do not put absolute ENU coordinates in a Godot Vector3. Its components
## can be float32, even though GDScript scalars are binary64.


static func to_local(enu: PackedFloat64Array, origin: PackedFloat64Array) -> Vector3:
	return Vector3(enu[0] - origin[0], enu[2] - origin[2], origin[1] - enu[1])


static func to_enu(local: Vector3, origin: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([origin[0] + local.x, origin[1] - local.z, origin[2] + local.y])
