extends "res://street/street_vehicle_art.gd"
## Original parked compact service pickup. Its open cargo bed, shorter cab
## and static collision distinguish it from the moving street cars.

const FOOTPRINT := Vector3(1.88, 1.54, 4.12)
const OCHRE := Color("#a58b56")
const SILL := Color("#776343")
const BED := Color("#464943")
const BED_START := 0.36
const BED_END := 1.96
const BED_FLOOR := -0.037
const RAIL_HEIGHT := 0.247


func make_pickup() -> StaticBody3D:
	_paint = OCHRE
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_pickup_body()
	_pickup_cabin()
	_pickup_bed()
	_pickup_ends()
	for side: float in [-1.0, 1.0]:
		for axle in AXLES:
			_wheel(side, axle, true)
	var shell := MeshInstance3D.new()
	shell.name = "ServicePickupBody"
	_surface.index()
	shell.mesh = _surface.commit()
	var skin := StandardMaterial3D.new()
	skin.vertex_color_use_as_albedo = true
	skin.vertex_color_is_srgb = true
	skin.roughness = 0.85
	skin.albedo_texture = Glass.atlas()
	skin.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	shell.material_override = skin
	var pickup := StaticBody3D.new()
	pickup.add_child(shell)
	var footprint := BoxShape3D.new()
	footprint.size = FOOTPRINT
	var solid := CollisionShape3D.new()
	solid.shape = footprint
	solid.position.y = 0.112
	pickup.add_child(solid)
	return pickup


func _pickup_body() -> void:
	# Each row is z, half-width and belt height. The short nose tapers
	# into its bumper while the cargo box uses broad square shoulders.
	var sections := PackedVector3Array([
		Vector3(-2.04, 0.713, 0.178), Vector3(-1.86, 0.835, 0.244),
		Vector3(-0.73, 0.864, 0.272), Vector3(BED_START, 0.866, RAIL_HEIGHT),
		Vector3(BED_END, 0.866, RAIL_HEIGHT), Vector3(2.04, 0.818, 0.223)])
	var rows := PackedFloat32Array()
	for row in sections:
		rows.append(row.x)
	for axle in AXLES:
		for fraction: float in [-1.0, -0.83, -0.46, 0.0, 0.46, 0.83, 1.0]:
			rows.append(axle + fraction * ARCH_RADIUS)
	rows.sort()
	for side: float in [-1.0, 1.0]:
		var outward := side * Vector3.RIGHT
		for index in range(rows.size() - 1):
			var za := rows[index]
			var zb := rows[index + 1]
			var a := _profile(sections, za)
			var b := _profile(sections, zb)
			var top_a := Vector3(a.x * side, a.y, za)
			var top_b := Vector3(b.x * side, b.y, zb)
			var mid_a := Vector3(a.x * side, 0.08, za)
			var mid_b := Vector3(b.x * side, 0.08, zb)
			_quad(mid_a, mid_b, top_b, top_a, OCHRE, outward)
			_quad(_lower_edge(a, za, side), _lower_edge(b, zb, side), mid_b, mid_a, SILL, outward)
			if zb <= BED_START + 0.001:
				_quad(top_a, top_b, Vector3(0, b.y + 0.014, zb),
					Vector3(0, a.y + 0.014, za), OCHRE.lightened(0.04), Vector3.UP)
		_quad(Vector3(side * 0.869, 0.056, -0.68), Vector3(side * 0.869, 0.056, 0.24),
			Vector3(side * 0.869, 0.087, 0.24), Vector3(side * 0.869, 0.087, -0.68), TRIM, outward)
		_quad(Vector3(side * 0.869, 0.087, 0.203), Vector3(side * 0.869, 0.087, 0.227),
			Vector3(side * 0.869, 0.242, 0.219), Vector3(side * 0.869, 0.242, 0.195),
			SILL.darkened(0.27), outward)
		_quad(Vector3(side * 0.869, 0.164, 0.005), Vector3(side * 0.869, 0.164, 0.153),
			Vector3(side * 0.869, 0.193, 0.153), Vector3(side * 0.869, 0.193, 0.005), TRIM, outward)
	_quad(Vector3(-0.72, -0.247, -1.86), Vector3(0.72, -0.247, -1.86),
		Vector3(0.72, -0.247, 1.94), Vector3(-0.72, -0.247, 1.94), TRIM, Vector3.DOWN)


func _pickup_cabin() -> void:
	var lower := PackedVector3Array([Vector3(-0.765, 0.263, -0.87), Vector3(0.765, 0.263, -0.87),
		Vector3(0.765, 0.252, BED_START), Vector3(-0.765, 0.252, BED_START)])
	var upper := PackedVector3Array([Vector3(-0.628, 0.866, -0.465), Vector3(0.628, 0.866, -0.465),
		Vector3(0.628, 0.833, 0.284), Vector3(-0.628, 0.833, 0.284)])
	_quad(upper[0], upper[1], upper[2], upper[3], OCHRE.lightened(0.12), Vector3.UP)
	for edge in 4:
		var next := (edge + 1) % 4
		var outward: Vector3 = [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT][edge]
		var pane: Glass.Pane = [Glass.Pane.REAR, Glass.Pane.SIDE_REAR,
			Glass.Pane.REAR, Glass.Pane.SIDE_REAR][edge]
		_window(lower[edge], lower[next], upper[next], upper[edge], outward, 0.119, pane, edge == 3)


func _pickup_bed() -> void:
	# The actual cargo floor sits 28 cm below the rails. Contrasting steel
	# ribs and the shut tailgate read from the unmodified chase camera.
	for side: float in [-1.0, 1.0]:
		_quad(Vector3(side * 0.866, RAIL_HEIGHT, BED_START), Vector3(side * 0.866, RAIL_HEIGHT, BED_END),
			Vector3(side * 0.72, RAIL_HEIGHT, BED_END), Vector3(side * 0.72, RAIL_HEIGHT, BED_START),
			OCHRE.lightened(0.08), Vector3.UP)
		_quad(Vector3(side * 0.72, RAIL_HEIGHT, BED_START), Vector3(side * 0.72, RAIL_HEIGHT, BED_END),
			Vector3(side * 0.68, BED_FLOOR, BED_END), Vector3(side * 0.68, BED_FLOOR, BED_START),
			BED.lightened(0.065), -side * Vector3.RIGHT)
	_quad(Vector3(-0.68, BED_FLOOR, BED_START), Vector3(0.68, BED_FLOOR, BED_START),
		Vector3(0.68, BED_FLOOR, BED_END), Vector3(-0.68, BED_FLOOR, BED_END), BED, Vector3.UP)
	_flat_panel(-0.68, 0.68, BED_FLOOR, RAIL_HEIGHT, BED_START + 0.003, BED, Vector3.BACK)
	_flat_panel(-0.719, 0.719, BED_FLOOR, RAIL_HEIGHT, BED_END, BED.lightened(0.05), Vector3.FORWARD)
	_quad(Vector3(-0.866, RAIL_HEIGHT, BED_END), Vector3(0.866, RAIL_HEIGHT, BED_END),
		Vector3(0.818, 0.223, 2.04), Vector3(-0.818, 0.223, 2.04), OCHRE, Vector3.UP)
	for x: float in [-0.49, -0.295, -0.10, 0.10, 0.295, 0.49]:
		_quad(Vector3(x - 0.022, BED_FLOOR + 0.003, BED_START + 0.044),
			Vector3(x + 0.022, BED_FLOOR + 0.003, BED_START + 0.044),
			Vector3(x + 0.022, BED_FLOOR + 0.003, BED_END - 0.047),
			Vector3(x - 0.022, BED_FLOOR + 0.003, BED_END - 0.047), BED.lightened(0.13), Vector3.UP)


func _pickup_ends() -> void:
	_flat_panel(-0.713, 0.713, -0.187, 0.177, -2.041, SILL, Vector3.FORWARD)
	_flat_panel(-0.817, 0.817, -0.189, 0.223, 2.041, OCHRE.darkened(0.10), Vector3.BACK)
	_flat_panel(-0.713, 0.713, -0.159, -0.083, -2.058, TRIM, Vector3.FORWARD)
	_flat_panel(-0.80, 0.80, -0.159, -0.082, 2.058, TRIM, Vector3.BACK)
	_flat_panel(-0.345, 0.345, -0.006, 0.114, -2.048, TRIM, Vector3.FORWARD)
	_flat_panel(-0.315, 0.315, 0.045, 0.064, -2.050, Color("#74776a"), Vector3.FORWARD)
	_flat_panel(-0.26, 0.26, 0.157, 0.183, 2.047, SILL.darkened(0.14), Vector3.BACK)
	_flat_panel(-0.141, 0.141, -0.046, 0.023, 2.049, Color("#a6a391"), Vector3.BACK)
	for side: float in [-1.0, 1.0]:
		_flat_panel(side * 0.414, side * 0.635, 0.014, 0.124, -2.048, Color("#ccc0a0"), Vector3.FORWARD)
		_flat_panel(side * 0.653, side * 0.693, 0.014, 0.108, -2.049, Color("#c28b52"), Vector3.FORWARD)
		_flat_panel(side * 0.627, side * 0.776, -0.036, 0.120, 2.046, Color("#a44f3d"), Vector3.BACK)
		_flat_panel(side * 0.644, side * 0.777, 0.096, 0.147, 2.049, Color("#bb7c49"), Vector3.BACK)
