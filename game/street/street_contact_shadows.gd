extends MultiMeshInstance3D
## Depot street has a flat carriageway at y=0. This presentation batch does
## not follow the decorative body pitch, wheels, cameras, or survey captures.

const Shade = preload("res://street/street_contact_shadow.gdshader")
const ROAD_SHADOW_Y := 0.041 # Above crossings; below the 60 mm sidewalk.
const WIDTH := 2.24
const LENGTH := 4.58
var _vehicles: Array[Node3D] = []
var _poses: Array[Transform3D] = []


func configure(vehicles: Array[Node3D]) -> void:
	_vehicles = vehicles
	_poses.resize(vehicles.size())
	var meshes := MultiMesh.new()
	meshes.transform_format = MultiMesh.TRANSFORM_3D
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	meshes.mesh = quad
	meshes.instance_count = vehicles.size()
	meshes.custom_aabb = AABB(Vector3(-37, 0, -37), Vector3(74, 0.10, 74))
	multimesh = meshes
	var finish := ShaderMaterial.new()
	finish.shader = Shade
	material_override = finish
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	refresh_contacts(true)


func _process(_delta: float) -> void:
	if not is_inside_tree() or not get_tree().has_meta("private_sim_timing"):
		_private__process(_delta)
		return
	var begin := Time.get_ticks_usec()
	_private__process(_delta)
	var elapsed := Time.get_ticks_usec() - begin
	var counters: Dictionary = get_tree().get_meta("private_sim_timing")
	var row: Vector2i = counters.get("street_contact_shadows.process",Vector2i.ZERO)
	counters["street_contact_shadows.process"] = row + Vector2i(1,elapsed)


func _private__process(_delta: float) -> void:
	refresh_contacts(false)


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
		var origin := Vector3(source.position.x, ROAD_SHADOW_Y, source.position.z)
		var basis := Basis(Vector3.UP, heading) * Basis.from_scale(Vector3(WIDTH, 1.0, LENGTH))
		var sample := Transform3D(basis, origin)
		if force or not sample.is_equal_approx(_poses[i]):
			multimesh.set_instance_transform(i, sample)
			_poses[i] = sample
