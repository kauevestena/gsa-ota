extends Node3D
## Secondary blocks close the long sightlines beyond the four intersections.

# Each entry holds a ground centre and an original building envelope.
const BLOCKS := [
	[Vector3(-36, 0, -50), Vector3(17, 10, 10)],
	[Vector3(-20, 0, -57), Vector3(11, 17, 14)],
	[Vector3(-5, 0, -58), Vector3(12, 22, 13)],
	[Vector3(10, 0, -58), Vector3(14, 13, 12)],
	[Vector3(23, 0, -55), Vector3(12, 18, 14)],
	[Vector3(38, 0, -51), Vector3(13, 10, 13)],
	[Vector3(52, 0, -27), Vector3(14, 11, 14)],
	[Vector3(55, 0, -11), Vector3(13, 16, 14)],
	[Vector3(56, 0, 8), Vector3(12, 20, 17)],
	[Vector3(51, 0, 27), Vector3(12, 12, 15)],
	[Vector3(35, 0, 52), Vector3(16, 10, 12)],
	[Vector3(17, 0, 57), Vector3(14, 16, 13)],
	[Vector3(0, 0, 59), Vector3(13, 12, 12)],
	[Vector3(-14, 0, 57), Vector3(11, 18, 12)],
	[Vector3(-34, 0, 51), Vector3(15, 12, 12)],
	[Vector3(-52, 0, 30), Vector3(13, 14, 17)],
	[Vector3(-56, 0, 12), Vector3(13, 11, 14)],
	[Vector3(-53, 0, -6), Vector3(13, 18, 15)],
	[Vector3(-51, 0, -26), Vector3(12, 12, 16)],
]
const WALL_COLORS := [Color("#757771"), Color("#727e79"), Color("#827669")]


var _batches: Dictionary = {}
# This layout, roof list, and glazing never change across Depot entries.
# Only share the immutable visible batches. Keep instance materials and all collision local.
static var _stock_meshes: Dictionary[int, ArrayMesh] = {}
static var _stock_windows: MultiMesh



func _ready() -> void:
	var materials: Array[StandardMaterial3D] = []
	for tint: Color in WALL_COLORS:
		var wall := StandardMaterial3D.new()
		wall.albedo_color = tint
		wall.roughness = 0.94
		materials.append(wall)
	var roof := StandardMaterial3D.new()
	roof.albedo_color = Color("#606761")
	var windows: Array[Transform3D] = []
	var reuse := _stock_meshes.size() == WALL_COLORS.size() + 1 and _stock_windows != null
	var palette: Array[Material] = []
	for wall in materials:
		palette.append(wall)
	palette.append(roof)
	for index in BLOCKS.size():
		var ground: Vector3 = BLOCKS[index][0]
		var size: Vector3 = BLOCKS[index][1]
		var center := ground + Vector3.UP * size.y * 0.5
		if reuse:
			_add_collision(center, size)
			continue
		_add_box(center, size, materials[index % materials.size()], true)
		_add_box(ground + Vector3.UP * size.y, Vector3(size.x + 0.2, 0.4, size.z + 0.2),
			roof, false)
		_add_inward_windows(windows, ground, size, index % 3)
		if index % 3 == 0:
			_add_box(ground + Vector3(-size.x * 0.15, size.y + 0.9, 0),
				Vector3(size.x * 0.38, 1.8, size.z * 0.31), roof, false)

	if reuse:
		# Keep the original material-bucket order: first wall, roof, then walls 2/3.
		for key in _stock_meshes:
			_add_visual_batch(_stock_meshes[key], palette[key])
	else:
		_flush_batches(palette)
	_build_window_batch(windows)


func _add_inward_windows(windows: Array[Transform3D], ground: Vector3,
		size: Vector3, pattern: int) -> void:
	var faces_x := absf(ground.x) > absf(ground.z)
	var normal := Vector3(-signf(ground.x), 0, 0) if faces_x else Vector3(0, 0, -signf(ground.z))
	var tangent := Vector3.UP.cross(normal)
	var width := size.z if faces_x else size.x
	var depth := size.x if faces_x else size.z
	var bays := maxi(2, int(width / (2.65 + 0.50 * pattern)))
	var trim := Basis(tangent * (1.06 + 0.19 * pattern), Vector3.UP * 1.22, normal * 0.04)
	var face := ground + normal * (depth * 0.5 + 0.022)
	for floor_index in range(1, int((size.y - 0.35) / 2.65)):
		for bay in bays:
			var offset := (float(bay) + 0.5) * width / bays - width * 0.5
			var center := face + tangent * offset + Vector3.UP * (1.37 + floor_index * 2.65)
			windows.append(Transform3D(trim, center))


func _build_window_batch(windows: Array[Transform3D]) -> void:
	if _stock_windows == null:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = BoxMesh.new()
		batch.instance_count = windows.size()
		for index in windows.size():
			batch.set_instance_transform(index, windows[index])
		_stock_windows = batch
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("#454e48")
	glass.roughness = 0.96
	var instances := MultiMeshInstance3D.new()
	instances.name = "OuterFacadeWindows"
	instances.multimesh = _stock_windows
	instances.material_override = glass
	instances.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instances)


func _add_box(center: Vector3, size: Vector3, material: Material, solid: bool) -> void:
	var id := material.get_instance_id()
	if not _batches.has(id):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_batches[id] = {"st": st, "mat": material}
	var st: SurfaceTool = _batches[id]["st"]
	var h := size * 0.5
	var faces := [
		[Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3.BACK],
		[Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3.FORWARD],
		[Vector3(h.x, -h.y, h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3.RIGHT],
		[Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z), Vector3.LEFT],
		[Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3.UP],
		[Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z), Vector3.DOWN],
	]
	for face in faces:
		st.set_normal(face[4] as Vector3)
		# Godot treats clockwise triangles as front-facing.
		for idx in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(center + (face[idx] as Vector3))
	if solid:
		_add_collision(center, size)


func _add_collision(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = center
	add_child(body)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)


func _add_visual_batch(mesh: ArrayMesh, material: Material) -> void:
	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.material_override = material
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(model)


func _flush_batches(palette: Array[Material]) -> void:
	for id in _batches:
		var entry: Dictionary = _batches[id]
		var st: SurfaceTool = entry["st"]
		st.index()
		var mesh := st.commit()
		_stock_meshes[palette.find(entry["mat"])] = mesh
		_add_visual_batch(mesh, entry["mat"])
	_batches.clear()
