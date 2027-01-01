extends CharacterBody3D

const CameraClearance = preload("res://street/camera_clearance.gd")
var _camera_clearance := CameraClearance.new()
const StreetHuman = preload("res://street/street_human.gd")
const SurveyRoadWheel = preload("res://street/survey_road_wheel.gd")
const DepotVehicleArt = preload("res://street/street_vehicle_art.gd")
const TAIL_PAINT_PLAIN := Vector2(0.0175, 0.035)

static var _tail_garnish: ImageTexture

const TOP_SPEED := 16.0
const REVERSE_SPEED := 4.5
const ACCELERATION := 5.6
const BRAKING := 12.5
const COASTING := 2.6
const BRAKE_LENS_ENERGY := 1.35
const REVERSE_LENS_ENERGY := 1.12
const BRAKE_LENS_TINT := Color("#f1291c")
const REVERSE_LENS_TINT := Color("#eee6ca")
const SURVEY_MOUNT := Vector3(0, 0.858, 0.42)
const WHEEL_LEFT := Vector3(-0.084, 0.0, -0.046)
const WHEEL_RIGHT := Vector3(0.084, 0.0, -0.046)
const CABIN_ROLL_LIMIT := 0.060
const CABIN_ROLL_PER_LATERAL_ACCEL := 0.016
const CAPTURE_GESTURE_SECONDS := 0.56
const DOOR_HINGE_Z := -0.78
const DOOR_LATCH_Z := 0.22
const DOOR_OPEN_ANGLE := deg_to_rad(64.0)
const DOOR_SEAM := 0.006
const DOOR_SWEEP_STEPS := 16
const ROAD_VISUAL_CURVATURE_LIMIT := 0.15

var occupied := false:
	set(value):
		occupied = value
		_seated_pose_valid = false
		if not value:
			_driver_roll = 0.0
			_capture_gesture_age = CAPTURE_GESTURE_SECONDS
			_reverse_look = 0.0
		if _driver != null:
			_driver.visible = value
const DEFAULT_BODY_PAINT := "#61755b"
var body_paint := DEFAULT_BODY_PAINT
var show_survey_mount := true
# Internal art comparison control; the normal wagon always uses its straps.
var _cargo_tie_downs := true
@export var wait_for_depot_fleet_finish := false
var speed := 0.0
var steering_yaw_rate := 0.0
var _viewing_rear := false
var _driver: StreetHuman
var _front_doors: Array[Node3D] = []
var _door_handles: Array[MeshInstance3D] = []
var _door_clearance := BoxShape3D.new()
var _wheel: MeshInstance3D
var _front_seat_mesh: ArrayMesh
var _wheel_roll := 0.0
var _road_wheels: Array[MeshInstance3D] = []
var _road_wheel_angle := 0.0
var _road_steer := PackedFloat32Array([0.0, 0.0])
var _driver_roll := 0.0
var _reverse_look := 0.0
# Exact stationary witness; moving transforms and every changed visual input
# still use the complete original arm fit. Occupancy resets the witness.
var _seated_pose_valid := false
var _seated_pose_car := Transform3D.IDENTITY
var _seated_pose_wheel := 0.0
var _seated_pose_roll := 0.0
var _seated_pose_gesture := 0.0
var _seated_pose_reverse := 0.0
var _capture_gesture_age := CAPTURE_GESTURE_SECONDS
var _steering_clearance := BoxShape3D.new()
var _steering_query: PhysicsShapeQueryParameters3D
var _steering_query_rid := RID()
var _brake_lenses: Array[MeshInstance3D] = []
var _brake_lamps_on := false
var _reverse_lenses: Array[MeshInstance3D] = []
var _reverse_lamps_on := false
var _part_materials: Dictionary = {}
# Fixed art resources only: the scene still creates every visual node,
# transform, material override and collider independently on every entry.
static var _receiver_mesh: ArrayMesh
static var _default_fenders_mesh: ArrayMesh
static var _default_mirror_meshes: Dictionary[float, ArrayMesh] = {}
var _body_surface: SurfaceTool
var _door_surfaces: Array[SurfaceTool] = []

@onready var _camera: Camera3D = $"../Camera"


func _ready() -> void:
	_steering_clearance.size = Vector3(1.73, 0.92, 3.82)
	# Extend the sweep at the latch by the chord between neighboring
	# samples so a thin obstruction is not skipped between poses.
	_door_clearance.size = Vector3(0.26, 0.94, 1.05)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.73, 1.24, 3.82)
	collider.shape = shape
	add_child(collider)
	_build_visual()
	if not wait_for_depot_fleet_finish:
		reuse_depot_lamp_finish()


func _build_visual() -> void:
	var belt_paint := Color(body_paint).lightened(0.15).to_html(false)
	var floor_profile := Vector4(0.79, 1.83, -0.28, 0)
	var body_profile := Vector4(0.88, 1.91, 0.08, 0)
	var belt_profile := Vector4(0.81, 1.81, 0.28, 0)
	if show_survey_mount:
		_body_surface = SurfaceTool.new()
		_body_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_hull(floor_profile, body_profile, _lower_work_paint().to_html(false), true)
		_hull(body_profile, belt_profile, belt_paint, true)
		_build_front_doors(floor_profile, body_profile, belt_profile, belt_paint)
		_build_cabin()
		_build_equipment_tray(_body_surface)
		_build_hatch_wiper(_body_surface)
	else:
		_hull(floor_profile, body_profile, body_paint)
		_hull(body_profile, belt_profile, belt_paint)
		_hull(Vector4(0.76, 1.22, 0.28, 0.14), Vector4(0.62, 0.87, 0.72, 0.25), "#394a47")
		_body_part(Vector3(0, 0.736, 0.25), Vector3(1.24, 0.075, 1.74), body_paint)
	if show_survey_mount:
		_build_roof_skin(_body_surface)
		_build_rack_extrusion(_body_surface)
		_build_survey_receiver()
		_build_windscreen_wipers(_body_surface)
		_commit_body_surface()
	_build_rear_fascia(Color(belt_paint))
	if show_survey_mount:
		_build_center_stop_lens()
	_build_front_fascia(Color(belt_paint))
	for side in [-1, 1]:
		if not show_survey_mount:
			_body_part(Vector3(side * 0.859, 0.105, 0), Vector3(0.034, 0.06, 1.55), "#384239")
			_body_part(Vector3(side * 0.826, 0.235, 0.28), Vector3(0.06, 0.035, 0.16), "#2c3331")
			_body_part(Vector3(side * 0.81, 0.35, -0.66), Vector3(0.23, 0.11, 0.15), "#4a594a")
		for axle in [-1.2, 1.2]:
			if show_survey_mount:
				var tire := SurveyRoadWheel.make()
				tire.name = "%s%sRoadWheel" % ["Left" if side < 0 else "Right",
					"Front" if axle < 0 else "Rear"]
				tire.position = Vector3(side * 0.82, -0.28, axle)
				tire.basis = Basis(Vector3.UP, PI if side < 0 else 0.0)
				add_child(tire)
				_road_wheels.append(tire)
				continue
			var wheel := CylinderMesh.new()
			wheel.top_radius = 0.34
			wheel.bottom_radius = 0.34
			wheel.height = 0.24
			wheel.radial_segments = 10
			var tire := _part(Vector3(side * 0.82, -0.28, axle), wheel, "#242624")
			tire.rotation.z = PI / 2


func _build_roof_skin(mesh: SurfaceTool) -> void:
	# Keep the original headroom plane and the glass, doors and crossbar
	# attachment locations. The exterior skin has a low folded shoulder.
	var sill := _horizontal_octagon(0.620, 0.870, 0.6985, 0.009)
	for index in sill.size():
		sill[index].z += 0.25
	var hem := _horizontal_octagon(0.620, 0.870, 0.7380, 0.038)
	for index in hem.size():
		hem[index].z += 0.25
	var deck := _horizontal_octagon(0.550, 0.812, 0.7600, 0.056)
	for index in deck.size():
		deck[index].z += 0.25
	var crown := Vector3(0.0, 0.7735, 0.25)
	var under := Vector3(0.0, 0.6985, 0.25)
	var paint := Color(body_paint)
	# The fleet wagon has a lighter enamel cap. The folded outer seam
	# stays body-colored, keeping the original glass-to-roof boundary.
	var cap := paint.lerp(Color("#9d9c82"), 0.66)
	for index in 8:
		var next := (index + 1) % 8
		var outer := (hem[index] + hem[next] - Vector3.BACK * 0.50) * Vector3(1, 0, 1)
		_rear_quad(mesh, sill[index], sill[next], hem[next], hem[index], paint.darkened(0.10), outer)
		_rear_quad(mesh, hem[index], hem[next], deck[next], deck[index], cap.darkened(0.105), outer + Vector3.UP)
		_roof_triangle(mesh, crown, deck[index], deck[next], Vector3.UP, cap)
		_roof_triangle(mesh, under, sill[index], sill[next], Vector3.DOWN, paint.darkened(0.37))


func _roof_triangle(mesh: SurfaceTool, tip: Vector3, a: Vector3, b: Vector3,
		outward: Vector3, paint: Color) -> void:
	var normal := (b - tip).cross(a - tip).normalized()
	var front := normal.dot(outward) >= 0.0
	mesh.set_normal(normal if front else -normal)
	mesh.set_color(paint)
	for vertex in ([tip, a, b] if front else [tip, b, a]):
		mesh.add_vertex(vertex)


func _build_survey_receiver() -> void:
	# This housing is only the visible receiver. SURVEY_MOUNT remains the
	# observation origin and the crossbar and vehicle collision are unchanged.
	if _receiver_mesh == null:
		_receiver_mesh = _author_receiver_mesh()
	var art := _receiver_mesh
	var housing := MeshInstance3D.new()
	housing.name = "SurveyReceiverHousing"
	housing.position = SURVEY_MOUNT
	housing.mesh = art
	# Compatibility already shades in sRGB. Use the same shader variant
	# as the other painted surfaces without changing Forward+ or Mobile.
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	finish.roughness = 0.76
	housing.material_override = finish
	add_child(housing)


func _author_receiver_mesh() -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lower := _horizontal_octagon(0.097, 0.070, -0.060, 0.020)
	var waist := _horizontal_octagon(0.115, 0.085, -0.025, 0.022)
	var rim := _horizontal_octagon(0.115, 0.085, 0.026, 0.022)
	var crown := _horizontal_octagon(0.093, 0.064, 0.060, 0.018)
	var shell := Color("#c5b79b")
	var window := Color("#56605a")
	for i in 8:
		var j := (i + 1) % 8
		var edge := (waist[i] + waist[j]) * 0.5
		var outward := Vector3(edge.x, 0.0, edge.z)
		_rear_quad(mesh, lower[i], lower[j], waist[j], waist[i], shell.darkened(0.22), outward)
		_rear_quad(mesh, waist[i], waist[j], rim[j], rim[i], window, outward)
		_rear_quad(mesh, rim[i], rim[j], crown[j], crown[i], shell, outward)
		_receiver_cap_triangle(mesh, lower[j], lower[i], Vector3.DOWN, shell.darkened(0.22))
		_receiver_cap_triangle(mesh, crown[i], crown[j], Vector3.UP, shell.lightened(0.09))
	mesh.index()
	return mesh.commit()


func _horizontal_octagon(x: float, z: float, y: float, clip: float) -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(-x + clip, y, -z), Vector3(x - clip, y, -z),
		Vector3(x, y, -z + clip), Vector3(x, y, z - clip),
		Vector3(x - clip, y, z), Vector3(-x + clip, y, z),
		Vector3(-x, y, z - clip), Vector3(-x, y, -z + clip)])


func _receiver_cap_triangle(mesh: SurfaceTool, a: Vector3, b: Vector3,
		normal: Vector3, shade: Color) -> void:
	var center := Vector3(0.0, a.y, 0.0)
	var front := (b - center).cross(a - center).dot(normal) > 0.0
	mesh.set_normal(normal)
	mesh.set_color(shade)
	for vertex in ([center, a, b] if front else [center, b, a]):
		mesh.add_vertex(vertex)


func _build_front_fascia(hood_paint: Color, shaded_lenses := true) -> void:
	# Replace the four cosmetic boxes with one closed-looking, inset nose.
	# Reuse the fascia triangle emitter with front-facing or bevel normals.
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mask := Color("#3e443b")
	var rubber := Color("#3e4238")
	var molding := Color("#717669")
	_front_panel(mesh, -0.785, 0.785, -0.049, 0.218, -1.939, -1.856, mask)
	for side: float in [-1.0, 1.0]:
		_rear_quad(mesh, Vector3(side * 0.785, -0.049, -1.939), Vector3(side * 0.876, -0.030, -1.831),
			Vector3(side * 0.848, 0.169, -1.857), Vector3(side * 0.785, 0.218, -1.856),
			hood_paint.darkened(0.19), Vector3(side, 0.0, -0.52))
		# Cream reflector, narrow glass glint, and an independent amber corner.
		# All sit in the mask, behind the leading edge of the molded bumper.
		# A soft cream-to-smoke gradient on the existing reflector triangles.
		# Retains the 46-triangle stock fascia budget.
		_front_panel(mesh, side * 0.418, side * 0.674, 0.014, 0.156, -1.945, -1.894,
			Color("#929482") if shaded_lenses else Color("#afb09c"), Color("#afb09c") if shaded_lenses else Color.TRANSPARENT)
		_front_panel(mesh, side * 0.426, side * 0.667, 0.105, 0.143, -1.915, -1.899, Color("#dad8ba"))
		_front_panel(mesh, side * 0.688, side * 0.766, 0.014, 0.125, -1.945, -1.905, Color("#b3864f"))
	_front_panel(mesh, -0.382, 0.382, 0.006, 0.153, -1.934, -1.888, Color("#292f2a"))
	_front_grille_rail(mesh, 0.038, 0.067, -1.928, -1.916)
	_front_grille_rail(mesh, 0.093, 0.122, -1.912, -1.898)
	# The three runs form a soft upper bevel, rubber band and lower tuck.
	var widths := [-0.836, -0.686, 0.686, 0.836]
	var depths := [-1.876, -1.985, -1.985, -1.876]
	for index in range(widths.size() - 1):
		var x0: float = widths[index]
		var x1: float = widths[index + 1]
		var z0: float = depths[index]
		var z1: float = depths[index + 1]
		_rear_quad(mesh, Vector3(x0, -0.073, z0), Vector3(x1, -0.073, z1),
			Vector3(x1, -0.031, z1 + 0.044), Vector3(x0, -0.031, z0 + 0.044), molding, Vector3.UP)
		_rear_quad(mesh, Vector3(x0, -0.114, z0), Vector3(x1, -0.114, z1),
			Vector3(x1, -0.073, z1), Vector3(x0, -0.073, z0), rubber, Vector3.FORWARD)
		_rear_quad(mesh, Vector3(x0, -0.159, z0 + 0.038), Vector3(x1, -0.159, z1 + 0.038),
			Vector3(x1, -0.114, z1), Vector3(x0, -0.114, z0), molding.darkened(0.17), Vector3.DOWN)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.78
	mesh.index()
	var trim := MeshInstance3D.new()
	trim.name = "SurveyFrontFascia"
	trim.mesh = mesh.commit()
	trim.material_override = paint
	add_child(trim)


func _front_grille_rail(mesh: SurfaceTool, bottom: float, top: float, low_z: float, high_z: float) -> void:
	# Two simple presses inside the same bumper opening. The shoulder
	# catches light and the return stays dark against the air slot.
	var lip := lerpf(bottom, top, 0.54)
	var proud := low_z - 0.005
	_front_panel(mesh, -0.361, 0.361, bottom, lip, low_z, proud, Color("#494e44"))
	_front_panel(mesh, -0.361, 0.361, lip, top, proud, high_z, Color("#888e7c"))


func _front_panel(mesh: SurfaceTool, x0: float, x1: float, y0: float, y1: float,
		z0: float, z1: float, paint: Color, upper_paint := Color.TRANSPARENT) -> void:
	_rear_quad(mesh, Vector3(x0, y0, z0), Vector3(x1, y0, z0),
		Vector3(x1, y1, z1), Vector3(x0, y1, z1), paint, Vector3.FORWARD, upper_paint)


static func _tail_garnish_texture() -> ImageTexture:
	if _tail_garnish == null:
		# Stock steel tint runs underneath this painted hatch garnish. White
		# leaves the surrounding deck, plate and separate lamps unchanged.
		var mask := Image.create_empty(256, 64, false, Image.FORMAT_RGB8)
		mask.fill(Color.WHITE)
		# Roll the new satin lip into the broader lower ends of the
		# existing hatch inset. Leave the separate lamps and lid steel.
		for y in range(11, 57):
			var above := y - 11
			var below := 56 - y
			var inset := maxi(0, 8 - mini(above, below))
			var nameplate := lerpf(0.76, 0.56, float(above) / 45.0)
			var roll := 0.15 * (1.0 - smoothstep(0.0, 8.0, float(above)))
			var flare := roundi(7.0 * smoothstep(8.0, 31.0, float(above)))
			var half := 24 + flare - inset
			var x := 64 - half
			var width := half * 2
			var edge := minf(1.0, nameplate + roll + 0.08)
			mask.fill_rect(Rect2i(x, y, width, 1), Color(edge, edge, edge))
			var middle := nameplate + roll
			mask.fill_rect(Rect2i(x + 2, y, width - 4, 1), Color(middle, middle, middle))
		# Left 128 columns retain the original hatch mask byte for byte.
		# Place the plate print well inside the separate white right tile.
		mask.fill_rect(Rect2i(154, 28, 34, 2), Color("#9aa8a4"))
		var marks := ["### ###   #   ##  # #", "#   #  #  ## #  # # #",
			"### #  #  #  #  # ###", "  # #  #  #  #  #   #",
			"### ###   #   ##    #"]
		for row in marks.size():
			for column in marks[row].length():
				if marks[row][column] == "#":
					mask.set_pixel(160 + column, 30 + row, Color("#555d55"))
		mask.set_pixel(156, 31, Color("#59645d"))
		mask.set_pixel(185, 31, Color("#59645d"))
		_tail_garnish = ImageTexture.create_from_image(mask)
	return _tail_garnish


func _build_rear_fascia(deck_paint: Color) -> void:
	# Everything here is appearance: the old hull, bumper clearance, collider,
	# cabin, steering and survey mount stay in their original coordinates.
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Carry the painted steel across the tail, distinct from the graphite
	# bumper and separate light assemblies. The lower return is shaded
	# within the exact original panel polygon and opaque surface.
	var rubber := Color("#373a34")
	var molding := Color("#696e61")
	var crease := deck_paint.darkened(0.24)
	var low := deck_paint.darkened(0.44)
	var high := deck_paint.darkened(0.19)
	var lower_left := Vector3(-0.789, -0.057, 1.932)
	var lower_right := Vector3(0.789, -0.057, 1.932)
	var upper_right := Vector3(0.789, 0.148, 1.902)
	var upper_left := Vector3(-0.789, 0.148, 1.902)
	var normal := (upper_right - lower_left).cross(lower_right - lower_left).normalized()
	var front := normal.dot(Vector3.BACK) >= 0.0
	mesh.set_normal(normal if front else -normal)
	for vertex: Vector3 in ([lower_left, lower_right, upper_right, lower_left, upper_right, upper_left] if front else [lower_left, upper_right, lower_right, lower_left, upper_left, upper_right]):
		mesh.set_color(low if vertex == lower_left or vertex == lower_right else high)
		if show_survey_mount:
			mesh.set_uv(Vector2(0.5 * inverse_lerp(-0.789, 0.789, vertex.x),
				inverse_lerp(0.148, -0.057, vertex.y)))
		mesh.add_vertex(vertex)
	if show_survey_mount:
		mesh.set_uv(TAIL_PAINT_PLAIN)
	for side: float in [-1.0, 1.0]:
		# A chamfered end cap leads back into the existing rear quarter.
		_rear_quad(mesh, Vector3(side * 0.789, -0.057, 1.932), Vector3(side * 0.873, -0.046, 1.817),
			Vector3(side * 0.855, 0.126, 1.811), Vector3(side * 0.789, 0.148, 1.902),
			deck_paint.darkened(0.22), Vector3(side, 0.0, 0.55))
		var prefix := "Left" if side < 0.0 else "Right"
		_rear_light(prefix + "BrakeLens", side, 0.536, 0.790, -0.006, 0.116, true)
		_rear_light(prefix + "ReverseLens", side, 0.455, 0.519, -0.006, 0.092, false)
		_rear_panel(mesh, side * 0.555, side * 0.780, 0.122, 0.148, 1.934, 1.922, Color("#ae774c"))
		# Feather the deck-line onto the retained hull behind the backlight.
		_rear_quad(mesh, Vector3(side * 0.688, 0.282, 1.405), Vector3(side * 0.708, 0.282, 1.405),
			Vector3(side * 0.718, 0.282, 1.771), Vector3(side * 0.696, 0.282, 1.752),
			crease, Vector3.UP)
	_rear_quad(mesh, Vector3(-0.696, 0.282, 1.752), Vector3(0.696, 0.282, 1.752),
		Vector3(0.718, 0.282, 1.771), Vector3(-0.718, 0.282, 1.771), crease, Vector3.UP)
	# Three visible faces on the bumper: softened upper lip, flat rubbing
	# strip and shallow lower roll. Its ends wrap within the old envelope.
	var widths := [-0.842, -0.768, -0.653, 0.653, 0.768, 0.842]
	var depths := [1.866, 1.947, 1.975, 1.975, 1.947, 1.866]
	for i in range(widths.size() - 1):
		var x0: float = widths[i]
		var x1: float = widths[i + 1]
		var z0: float = depths[i]
		var z1: float = depths[i + 1]
		_rear_quad(mesh, Vector3(x0, -0.083, z0), Vector3(x1, -0.083, z1),
			Vector3(x1, -0.043, z1 - 0.024), Vector3(x0, -0.043, z0 - 0.024), molding, Vector3.UP)
		_rear_quad(mesh, Vector3(x0, -0.122, z0), Vector3(x1, -0.122, z1),
			Vector3(x1, -0.083, z1), Vector3(x0, -0.083, z0), rubber, Vector3.BACK)
		_rear_quad(mesh, Vector3(x0, -0.164, z0 - 0.026), Vector3(x1, -0.164, z1 - 0.026),
			Vector3(x1, -0.122, z1), Vector3(x0, -0.122, z0), molding.darkened(0.21), Vector3.DOWN)
	# A molded pull sits over the plate, inset from the bumper's rear plane.
	# Keep the pull in the opaque fascia batch and soften the two ends.
	var pull_bottom := [Vector3(-0.182, 0.085, 1.918), Vector3(-0.145, 0.073, 1.934),
		Vector3(0.145, 0.073, 1.934), Vector3(0.182, 0.085, 1.918)]
	var pull_top := [Vector3(-0.182, 0.111, 1.912), Vector3(-0.145, 0.125, 1.934),
		Vector3(0.145, 0.125, 1.934), Vector3(0.182, 0.111, 1.912)]
	for span in 3:
		_rear_quad(mesh, pull_bottom[span], pull_bottom[span + 1], pull_top[span + 1], pull_top[span],
			rubber.darkened(0.24), Vector3.BACK)
		var a: Vector3 = pull_top[span]
		var b: Vector3 = pull_top[span + 1]
		_rear_quad(mesh, a, b, Vector3(b.x, b.y + 0.008, 1.907), Vector3(a.x, a.y + 0.008, 1.907),
			molding.darkened(0.34), Vector3.UP)
	_rear_panel(mesh, -0.173, 0.173, -0.057, 0.048, 1.943, 1.943, rubber.darkened(0.22))
	if show_survey_mount:
		_survey_plate_quad(mesh, -0.148, 0.148, -0.041, 0.031, 1.947)
		_survey_plate_quad(mesh, -0.102, 0.102, -0.014, 0.000, 1.949)
	else:
		_rear_panel(mesh, -0.148, 0.148, -0.041, 0.031, 1.947, 1.947, Color("#b8b3a3"))
		_rear_panel(mesh, -0.102, 0.102, -0.014, 0.000, 1.949, 1.949, Color("#55584e"))
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.78
	mesh.index()
	var trim := MeshInstance3D.new()
	if show_survey_mount:
		paint.albedo_texture = _tail_garnish_texture()
		paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	trim.name = "SurveyRearFascia"
	trim.mesh = mesh.commit()
	trim.material_override = paint
	add_child(trim)


# Original plate polygons and normals; only UV and printed pigment change.
func _survey_plate_quad(mesh: SurfaceTool, x0: float, x1: float,
		y0: float, y1: float, z: float) -> void:
	var points: Array[Vector3] = [Vector3(x0, y0, z), Vector3(x1, y0, z),
		Vector3(x1, y1, z), Vector3(x0, y1, z)]
	mesh.set_color(Color("#b8b3a3"))
	mesh.set_normal(Vector3.BACK)
	for i in [0, 2, 1, 0, 3, 2]:
		var p := points[i]
		var x := 154.5 + 33.0 * inverse_lerp(-0.148, 0.148, p.x)
		var y := 28.5 + 7.0 * inverse_lerp(0.031, -0.041, p.y)
		mesh.set_uv(Vector2(x / 256.0, y / 64.0))
		mesh.add_vertex(p)


func _rear_light(lens_name: String, side: float, lo: float, hi: float,
		bottom: float, top: float, brake: bool) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_uv(DepotVehicleArt.Glass.SOLID_UV)
	_rear_quad(mesh, Vector3(side * lo, bottom, 1.951), Vector3(side * hi, bottom, 1.944),
		Vector3(side * (hi - 0.014), top, 1.926), Vector3(side * lo, top, 1.932),
		Color("#7b372f" if brake else "#888578"), Vector3.BACK,
		Color("#9c493d") if brake else Color.TRANSPARENT)
	var lens := MeshInstance3D.new()
	lens.name = lens_name
	lens.mesh = mesh.commit()
	if brake:
		_brake_lenses.append(lens)
	else:
		_reverse_lenses.append(lens)
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lens)


func _build_center_stop_lens() -> void:
	# Seat a narrow, solid capsule at the top of the fixed backlight.
	# This shares the existing service-brake signal, not reverse or tail.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_uv(DepotVehicleArt.Glass.SOLID_UV)
	var lo := Vector2(-0.153, 0.660)
	var hi := Vector2(0.153, 0.700)
	var lower_left := Vector2(lo.x + 0.011, lo.y + 0.009)
	var lower_right := Vector2(hi.x - 0.011, lo.y + 0.009)
	var upper_left := Vector2(lo.x + 0.011, hi.y - 0.009)
	var upper_right := Vector2(hi.x - 0.011, hi.y - 0.009)
	_rear_quad(surface, _hatch_wiper_point(lower_left, 0.014), _hatch_wiper_point(lower_right, 0.014),
		_hatch_wiper_point(upper_right, 0.014), _hatch_wiper_point(upper_left, 0.014),
		Color("#973d30"), Vector3(0, 0.24, 0.448))
	var outer_left := Vector2(lo.x, lo.y)
	var outer_right := Vector2(hi.x, lo.y)
	var up_left := Vector2(lo.x, hi.y)
	var up_right := Vector2(hi.x, hi.y)
	var molded_lens_edge := Color("#642b28")
	for outer: Array in [[outer_left, outer_right, lower_right, lower_left],
		[outer_right, up_right, upper_right, lower_right],
		[up_right, up_left, upper_left, upper_right],
		[up_left, outer_left, lower_left, upper_left]]:
		_rear_quad(surface, _hatch_wiper_point(outer[0], 0.010), _hatch_wiper_point(outer[1], 0.010),
			_hatch_wiper_point(outer[2], 0.014), _hatch_wiper_point(outer[3], 0.014),
			molded_lens_edge, Vector3(0, 0.24, 0.448))
	var lens := MeshInstance3D.new()
	lens.name = "CenterStopLens"
	lens.mesh = surface.commit()
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_brake_lenses.append(lens)
	add_child(lens)


func reuse_depot_lamp_finish() -> void:
	# Street calls this after the fleet has established its shared finish.
	# Do not reorder the first fleet registration to create lamp materials.
	if _brake_lenses.is_empty() or _reverse_lenses.is_empty():
		return # Ambient vehicles supply their own opaque shell.
	var material := DepotVehicleArt.opaque_finish()
	for lens in _brake_lenses:
		lens.material_override = material
		lens.set_instance_shader_parameter(&"survey_lens_light", BRAKE_LENS_TINT)
		lens.set_instance_shader_parameter(&"survey_lens_energy", BRAKE_LENS_ENERGY if _brake_lamps_on else 0.0)
	for lens in _reverse_lenses:
		lens.material_override = material
		lens.set_instance_shader_parameter(&"survey_lens_light", REVERSE_LENS_TINT)
		lens.set_instance_shader_parameter(&"survey_lens_energy", REVERSE_LENS_ENERGY if _reverse_lamps_on else 0.0)


func _rear_panel(mesh: SurfaceTool, x0: float, x1: float, y0: float, y1: float,
		z0: float, z1: float, paint: Color) -> void:
	_rear_quad(mesh, Vector3(x0, y0, z0), Vector3(x1, y0, z0),
		Vector3(x1, y1, z1), Vector3(x0, y1, z1), paint, Vector3.BACK)


func _rear_quad(mesh: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		paint: Color, outward: Vector3, upper_paint := Color.TRANSPARENT) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var front := normal.dot(outward) >= 0.0
	mesh.set_normal(normal if front else -normal)
	# The two independent red stop lenses retain their planar shape; their
	# molded pigment darkens toward the lower lip without another atlas.
	mesh.set_color(paint)
	for vertex: Vector3 in ([a, b, c, a, c, d] if front else [a, c, b, a, d, c]):
		if upper_paint.a > 0.0:
			mesh.set_color(upper_paint if vertex.y > a.y else paint)
		mesh.add_vertex(vertex)


const DASH_CENTER := Vector3(0, 0.258, -0.77)
const DASH_SIZE := Vector3(1.29, 0.105, 0.23)
const DASH_CASTER_START := 2.0 / 3.0
const DASH_DETAIL_INDICES := 336 # 112 decorative triangles, no separate draw call.
const CONSOLE_DETAIL_INDICES := 324 # 108 bounded cabin triangles, same shell.
const WINDSCREEN_WIPER_INDICES := 36 # Six quads, emitted last on the shell.


func _build_cabin() -> void:
	# Match the old cabin envelope. Four panes and narrow pillars replace
	# only the opaque presentation mesh on the player's survey car.
	var lower: Array[Vector3] = [
		Vector3(-0.76, 0.278, -1.08), Vector3(0.76, 0.278, -1.08),
		Vector3(0.76, 0.278, 1.36), Vector3(-0.76, 0.278, 1.36)]
	var upper: Array[Vector3] = [
		Vector3(-0.62, 0.726, -0.62), Vector3(0.62, 0.726, -0.62),
		Vector3(0.62, 0.726, 1.12), Vector3(-0.62, 0.726, 1.12)]
	var glass := StandardMaterial3D.new()
	# Same transparent pass: the windshield reads like glass against the
	# sky, but the lower part remains clear enough to see the seated driver.
	glass.albedo_color = Color(1.0, 1.0, 1.0, 0.52)
	glass.vertex_color_use_as_albedo = true
	glass.vertex_color_is_srgb = true
	glass.roughness = 0.42
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 4:
		var next := (i + 1) % 4
		if i % 2 == 0:
			_window_pane(lower[i], lower[next], upper[next], upper[i], glass, i)
		_cabin_pillar(lower[i], upper[i], 0.050 if i < 2 else 0.074)
	for side in [-1.0, 1.0]:
		var index := 0 if side < 0.0 else 1
		var b_lower := Vector3(side * 0.76, 0.278, DOOR_LATCH_Z)
		var b_upper := Vector3(side * 0.62, 0.726, DOOR_LATCH_Z)
		var a_lower := Vector3(side * 0.76, 0.278, -1.08)
		var a_upper := Vector3(side * 0.62, 0.726, -0.62)
		var c_lower := Vector3(side * 0.76, 0.278, 1.36)
		var c_upper := Vector3(side * 0.62, 0.726, 1.12)
		var pivot := _front_doors[index]
		# The glass starts at the windshield rake near the roof and at the
		# actual hinge along the belt. Leave the small forward vent fixed.
		var glass_low := Vector3(side * 0.76, 0.278, DOOR_HINGE_Z + DOOR_SEAM)
		var glass_high := Vector3(side * 0.62, 0.719, -0.591)
		var latch_low := b_lower - Vector3(0.0, 0.0, DOOR_SEAM)
		var latch_high := b_upper - Vector3(0.0, 0.007, DOOR_SEAM)
		_window_pane(a_lower, glass_low, glass_high, a_upper, glass, 4 + index)
		_window_pane(b_lower, c_lower, c_upper, b_upper, glass, 3 if side < 0.0 else 1)
		_window_pane(glass_low, latch_low, latch_high, glass_high, glass, 6 + index, pivot)
		_cabin_pillar(b_lower, b_upper, 0.052)
		_door_frame(pivot, glass_low, glass_high)
		_door_frame(pivot, glass_high, latch_high)
		_door_frame(pivot, latch_high, latch_low)
	for side in [-1.0, 1.0]:
		_build_front_seat(side)
	_emit_box(_body_surface, Transform3D(Basis.IDENTITY, DASH_CENTER), DASH_SIZE, Color("#333a36"), true)
	_build_dashboard_instruments(_body_surface)
	_build_center_console(_body_surface)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.084
	rim.outer_radius = 0.108
	rim.rings = 12
	rim.ring_segments = 6
	_wheel = _part(Vector3(-0.32, 0.364, -0.175), rim, "#303632")
	_wheel.rotation.x = deg_to_rad(53.0)
	_wheel.name = "SteeringWheel"
	_wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dash_mount := Vector3(-0.32, 0.267, -0.666)
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.026
	shaft.bottom_radius = 0.036
	shaft.height = dash_mount.distance_to(_wheel.position)
	shaft.radial_segments = 8
	var column := _part(dash_mount.lerp(_wheel.position, 0.5), shaft, "#424944")
	column.name = "SteeringColumn"
	column.basis = Basis(Quaternion(Vector3.UP, (_wheel.position - dash_mount).normalized()))
	column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hub := CylinderMesh.new()
	hub.top_radius = 0.034
	hub.bottom_radius = 0.032
	hub.height = 0.030
	hub.radial_segments = 8
	var center := MeshInstance3D.new()
	center.mesh = hub
	center.material_override = _wheel.material_override
	center.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wheel.add_child(center)
	var bar := BoxMesh.new()
	bar.size = Vector3(0.19, 0.012, 0.024)
	var spoke := MeshInstance3D.new()
	spoke.mesh = bar
	spoke.material_override = _wheel.material_override
	spoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wheel.add_child(spoke)
	_driver = StreetHuman.new()
	_driver.name = "SeatedSurveyor"
	_driver.surveyor = true
	_driver.jacket = Color("#59624f")
	_driver.position = Vector3(-0.32, -0.472, 0.16)
	_driver.scale = Vector3.ONE * 0.66
	add_child(_driver)
	_update_wheel_pose(true)
	_driver.visible = occupied


# Original analog instrument cluster, heater vents and glovebox seam.
# Keep the stock dash, wheel/column transform, body batch and collision.
func _build_dashboard_instruments(mesh: SurfaceTool) -> void:
	var face_z := DASH_CENTER.z + DASH_SIZE.z * 0.5
	var bezel := Color("#3b423b")
	var black := Color("#232a27")
	# Recessed-looking instrument hood; two octagonal dials sit below the
	# original crash-pad top, not in the windshield or the driver's reach.
	_dash_rect(mesh, -0.506, -0.134, 0.216, 0.302, face_z + 0.003, bezel)
	_dash_rect(mesh, -0.492, -0.148, 0.223, 0.295, face_z + 0.004, black)
	for center_x: float in [-0.406, -0.234]:
		var center := Vector3(center_x, 0.259, face_z + 0.006)
		for k in 12:
			var a := TAU * k / 12.0
			var b := TAU * (k + 1) / 12.0
			var outer_a := Vector3(cos(a) * 0.042, sin(a) * 0.032, 0)
			var outer_b := Vector3(cos(b) * 0.042, sin(b) * 0.032, 0)
			_rear_quad(mesh, center + outer_a, center + outer_b,
				center + outer_b * 0.91, center + outer_a * 0.91, Color("#8c8d77"), Vector3.BACK)
			if k % 2 == 0:
				var tick := center + outer_a * 0.72
				_dash_rect(mesh, tick.x - 0.003, tick.x + 0.003, tick.y - 0.002,
					tick.y + 0.002, face_z + 0.007, Color("#bfbda3"))
		_roof_triangle(mesh, center + Vector3(-0.003, -0.003, 0.002),
			center + Vector3(0.003, 0.003, 0.002), center + Vector3(-0.021, 0.021, 0.002),
			Vector3.BACK, Color("#c18a65"))
	# Simple louvered heater vents and muted radio face in the center.
	for x: float in [-0.105, 0.025]:
		_dash_rect(mesh, x, x + 0.109, 0.251, 0.300, face_z + 0.003, black)
		for row in 4:
			var y := 0.257 + row * 0.010
			_dash_rect(mesh, x + 0.009, x + 0.100, y, y + 0.003, face_z + 0.005, Color("#727a6b"))
	_dash_rect(mesh, -0.102, 0.132, 0.215, 0.244, face_z + 0.003, bezel)
	_dash_rect(mesh, -0.068, 0.098, 0.223, 0.237, face_z + 0.005, Color("#202b28"))
	# Glovebox seam and latch: decoration stays within the stock fascia.
	_dash_rect(mesh, 0.198, 0.612, 0.216, 0.219, face_z + 0.002, Color("#3c443a"))
	_dash_rect(mesh, 0.198, 0.201, 0.219, 0.289, face_z + 0.002, Color("#3c443a"))
	_dash_rect(mesh, 0.609, 0.612, 0.219, 0.289, face_z + 0.002, Color("#3c443a"))
	_dash_rect(mesh, 0.198, 0.612, 0.289, 0.292, face_z + 0.002, Color("#3c443a"))
	_dash_rect(mesh, 0.367, 0.443, 0.276, 0.285, face_z + 0.004, black)


# Manual center tunnel, gathered rubber shift boot, short lever and
# parking brake. This is cabin-only trim between the seats, not a new
# transmission mechanic, collider, driver animation, or surface draw.
func _build_center_console(mesh: SurfaceTool) -> void:
	var tunnel_base := _seat_ring(0.104, 0.455, -0.228, -0.070, 0.026)
	var tunnel_top := _seat_ring(0.080, 0.418, -0.084, -0.070, 0.028)
	_console_join(mesh, tunnel_base, tunnel_top, Color("#3b4037"), Color("#515548"))
	_octagon_cap(mesh, tunnel_top, Color("#515548"), Vector3.UP)
	var boot_base := _seat_ring(0.060, 0.078, -0.082, -0.345, 0.019)
	var boot_top := _seat_ring(0.021, 0.024, -0.018, -0.345, 0.007)
	_console_join(mesh, boot_base, boot_top, Color("#282d29"), Color("#3a3f36"))
	_octagon_cap(mesh, boot_top, Color("#2b302b"), Vector3.UP)
	_emit_box(mesh, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.025, -0.345)),
		Vector3(0.018, 0.086, 0.018), Color("#8b8b78"))
	var knob_bottom := _seat_ring(0.027, 0.026, 0.060, -0.345, 0.008)
	var knob_top := _seat_ring(0.034, 0.033, 0.102, -0.345, 0.011)
	_console_join(mesh, knob_bottom, knob_top, Color("#363c33"), Color("#55594c"))
	_octagon_cap(mesh, knob_bottom, Color("#363c33"), Vector3.DOWN)
	_octagon_cap(mesh, knob_top, Color("#626555"), Vector3.UP)
	# Low handbrake pivot and slim grip, separate from the gear lever.
	_emit_box(mesh, Transform3D(Basis.IDENTITY, Vector3(0.025,-0.060,0.168)),
		Vector3(0.034,0.046,0.135), Color("#353a31"))
	_emit_box(mesh, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-8.0)), Vector3(0.025,-0.032,0.128)),
		Vector3(0.038,0.028,0.172), Color("#54574a"))


func _console_join(mesh: SurfaceTool, low: PackedVector3Array, high: PackedVector3Array,
		dark: Color, light: Color) -> void:
	var center := (low[0]+low[4])*0.5
	for i in 8:
		var j := (i+1)%8
		var edge := (low[i]+low[j])*0.5-center
		var paint := dark.lerp(light, 0.64 if i%2==1 else 0.2)
		_rear_quad(mesh,low[i],low[j],high[j],high[i],paint,Vector3(edge.x,0.0,edge.z))


func _dash_rect(mesh: SurfaceTool, x0: float, x1: float, y0: float, y1: float,
		z: float, shade: Color) -> void:
	_rear_quad(mesh, Vector3(x0, y0, z), Vector3(x1, y0, z),
		Vector3(x1, y1, z), Vector3(x0, y1, z), shade, Vector3.BACK)


func _build_windscreen_wipers(mesh: SurfaceTool) -> void:
	# Rest two original, low swept blades across the base of the fixed glass.
	# They follow its rake in the existing opaque body, not the camera mount.
	for x: float in [-0.595, 0.102]:
		var pivot := Vector2(x, 0.302)
		var tip := pivot + Vector2(0.262, 0.058)
		_windscreen_wiper_strip(mesh, pivot, tip, 0.026, 0.008, Color("#3a423a"))
		_windscreen_wiper_strip(mesh, tip - Vector2(0.113, 0.005),
			tip + Vector2(0.302, 0.014), 0.029, 0.012, Color("#2d342e"))
		_windscreen_wiper_strip(mesh, pivot - Vector2(0.025, 0.0),
			pivot + Vector2(0.025, 0.0), 0.038, 0.012, Color("#303a32"))


func _windscreen_wiper_strip(mesh: SurfaceTool, a: Vector2, b: Vector2,
		width: float, proud: float, paint: Color) -> void:
	var edge := (b - a).orthogonal().normalized() * width * 0.5
	_rear_quad(mesh, _windscreen_wiper_point(a - edge, proud),
		_windscreen_wiper_point(b - edge, proud), _windscreen_wiper_point(b + edge, proud),
		_windscreen_wiper_point(a + edge, proud), paint, Vector3(0.0, 0.46, -0.448))


func _windscreen_wiper_point(point: Vector2, proud: float) -> Vector3:
	var front := lerpf(-1.08, -0.62, inverse_lerp(0.278, 0.726, point.y))
	return Vector3(point.x, point.y, front - proud)


func _build_hatch_wiper(mesh: SurfaceTool) -> void:
	# A parked arm follows the backlight rake without obscuring the
	# equipment tray or breaking the existing opaque body batch.
	var pivot := Vector2(0.43, 0.325)
	var joint := Vector2(0.152, 0.419)
	_hatch_wiper_strip(mesh, pivot, joint, 0.025, 0.006, Color("#3c433e"))
	_hatch_wiper_strip(mesh, Vector2(-0.275, 0.389), Vector2(0.238, 0.425), 0.028, 0.012, Color("#303631"))
	_hatch_wiper_strip(mesh, Vector2(-0.243, 0.394), Vector2(0.216, 0.426), 0.010, 0.015, Color("#535c52"))
	# Square drive cap, kept within the fixed pane and hatch lip.
	var left := pivot - Vector2(0.043, 0.0)
	var right := pivot + Vector2(0.043, 0.0)
	_hatch_wiper_strip(mesh, left, right, 0.050, 0.010, Color("#303630"))


func _hatch_wiper_strip(mesh: SurfaceTool, a: Vector2, b: Vector2,
		width: float, proud: float, paint: Color) -> void:
	var edge := (b - a).orthogonal().normalized() * width * 0.5
	_rear_quad(mesh, _hatch_wiper_point(a - edge, proud), _hatch_wiper_point(b - edge, proud),
		_hatch_wiper_point(b + edge, proud), _hatch_wiper_point(a + edge, proud),
		paint, Vector3(0.0, 0.24, 0.448))


func _hatch_wiper_point(point: Vector2, proud: float) -> Vector3:
	var rear := lerpf(1.36, 1.12, inverse_lerp(0.278, 0.726, point.y))
	return Vector3(point.x, point.y, rear + proud)


func _build_equipment_tray(mesh: SurfaceTool) -> void:
	# Stowed field gear reads through the lower hatch glass. These parts
	# sit behind the driver and never participate in mounting or collision.
	_emit_box(mesh, Transform3D(Basis.IDENTITY, Vector3(0, 0.282, 0.938)),
		Vector3(1.23, 0.040, 0.53), Color("#303a37"))
	_equipment_case(mesh, Vector3(-0.315, 0.303, 0.943), Vector3(0.46, 0.179, 0.41), Color("#536260"), true, _cargo_tie_downs)
	_equipment_case(mesh, Vector3(0.165, 0.303, 0.987), Vector3(0.29, 0.100, 0.25), Color("#827750"))


func _equipment_case(mesh: SurfaceTool, base: Vector3, size: Vector3, paint: Color, molded_lid := false, tie_downs := true) -> void:
	var bottom := _horizontal_octagon(size.x * 0.50, size.z * 0.50, 0.0, 0.043)
	var seam := _horizontal_octagon(size.x * 0.50, size.z * 0.50, size.y * 0.67, 0.043)
	var lid := _horizontal_octagon(size.x * 0.453, size.z * 0.447, size.y, 0.036)
	for side in 8:
		var next := (side + 1) % 8
		var outward := (bottom[side] + bottom[next]) * Vector3(1, 0, 1)
		_rear_quad(mesh, base + bottom[side], base + bottom[next], base + seam[next], base + seam[side],
			paint.darkened(0.19), outward)
		_rear_quad(mesh, base + seam[side], base + seam[next], base + lid[next], base + lid[side],
			paint.lightened(0.14), outward + Vector3.UP * 0.3)
		var crown := base + Vector3.UP * size.y
		if molded_lid:
			# Shade the original top fan like a pressed hard-case lid.
			# Keep the envelope, shared surface and cargo silhouette.
			_case_lid_face(mesh, crown, base + lid[side], base + lid[next],
				Color("#485754"), Color("#84918a"))
		else:
			_roof_triangle(mesh, crown, base + lid[side], base + lid[next],
				Vector3.UP, paint.lightened(0.22))
	var front := base.z + size.z * 0.5 + 0.0015
	var handle_half := minf(0.097, size.x * 0.24)
	_rear_panel(mesh, base.x - handle_half, base.x + handle_half, base.y + size.y * 0.29, base.y + size.y * 0.46,
		front, front, Color("#222928"))
	for side: float in [-1.0, 1.0]:
		_rear_panel(mesh, base.x + side * size.x * 0.34 - 0.019, base.x + side * size.x * 0.34 + 0.019,
			base.y + size.y * 0.56, base.y + size.y * 0.79, front, front, Color("#b1a590"))
	if molded_lid and tie_downs:
		# The field hard case is secured to the cargo tray by two webbing
		# straps rather than loose equipment. Keep the original lid and
		# handle, and add only the narrow folded strips to the existing mesh.
		for side: float in [-1.0, 1.0]:
			_case_tie_down(mesh, base, size, side * 0.108)


func _case_tie_down(mesh: SurfaceTool, base: Vector3, size: Vector3, offset: float) -> void:
	var seam_z := size.z * 0.50 + 0.002
	var lid_z := size.z * 0.447
	var seam_y := size.y * 0.67
	var top := size.y + 0.002
	var points := [
		Vector2(-seam_z, 0.002), Vector2(-seam_z, seam_y),
		Vector2(-lid_z, top), Vector2(lid_z, top),
		Vector2(seam_z, seam_y), Vector2(seam_z, 0.002)]
	var shades := [Color("#463e2c"), Color("#61573d"), Color("#75684c"),
		Color("#61573d"), Color("#463e2c")]
	var outward := [Vector3.FORWARD, Vector3(0,0.5,-0.5), Vector3.UP,
		Vector3(0,0.5,0.5), Vector3.BACK]
	for i in 5:
		var a: Vector2 = points[i]
		var b: Vector2 = points[i+1]
		_rear_quad(mesh, base + Vector3(offset-0.017,a.y,a.x),
			base + Vector3(offset+0.017,a.y,a.x), base + Vector3(offset+0.017,b.y,b.x),
			base + Vector3(offset-0.017,b.y,b.x), shades[i], outward[i])



func _case_lid_face(mesh: SurfaceTool, tip: Vector3, a: Vector3, b: Vector3,
		center: Color, rim: Color) -> void:
	var normal := (b - tip).cross(a - tip).normalized()
	var front := normal.dot(Vector3.UP) >= 0.0
	mesh.set_normal(normal if front else -normal)
	mesh.set_color(center)
	mesh.add_vertex(tip)
	mesh.set_color(rim)
	mesh.add_vertex(a if front else b)
	mesh.add_vertex(b if front else a)


func _build_front_seat(side: float) -> void:
	if _front_seat_mesh == null:
		_front_seat_mesh = _author_front_seat(true)
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	finish.roughness = 0.92
	var seat := MeshInstance3D.new()
	seat.name = "LeftClothSeatback" if side < 0.0 else "RightClothSeatback"
	seat.position.x = side * 0.32
	seat.mesh = _front_seat_mesh
	seat.material_override = finish
	add_child(seat)


func _author_front_seat(molded_front: bool, padded_headrest := true) -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Muted taupe seat cloth keeps the separate lead-gray equipment
	# case and dark glass readable under the same 1990s-style light.
	var cloth := Color("#5f6156")
	var back := Color("#443f36")
	var foot := _seat_ring(0.173, 0.054, 0.012, 0.552, 0.025)
	var lower := _seat_ring(0.215, 0.073, 0.065, 0.550, 0.035)
	var shoulder := _seat_ring(0.198, 0.071, 0.313, 0.546, 0.034)
	var crest := _seat_ring(0.145, 0.048, 0.402, 0.552, 0.035)
	_seat_join(mesh, foot, lower, cloth.darkened(0.13), back, molded_front)
	_seat_join(mesh, lower, shoulder, cloth, back.lightened(0.10), molded_front)
	_seat_join(mesh, shoulder, crest, cloth.lightened(0.10), back, molded_front)
	_octagon_cap(mesh, foot, back, Vector3.DOWN)
	_octagon_cap(mesh, crest, cloth, Vector3.UP)
	# Steel posts carry a separate rounded cloth head pad above the shoulders.
	for post: float in [-0.066, 0.066]:
		_seat_post(mesh, post, Color("#7b8072"))
	if padded_headrest:
		_padded_headrest(mesh, cloth, back)
	else:
		var underside := _seat_ring(0.092, 0.048, 0.414, 0.531, 0.020)
		var pad := _seat_ring(0.120, 0.065, 0.452, 0.530, 0.028)
		var top := _seat_ring(0.092, 0.047, 0.505, 0.532, 0.024)
		_seat_join(mesh, underside, pad, cloth, back)
		_seat_join(mesh, pad, top, cloth.lightened(0.13), back.lightened(0.05))
		_octagon_cap(mesh, underside, back, Vector3.DOWN)
		_octagon_cap(mesh, top, cloth, Vector3.UP)
	mesh.index()
	return mesh.commit()


# Four rounded-rectangle rings instead of a single sharp widest belt.
# Both steel rails and the original clearance envelope remain untouched.
func _padded_headrest(mesh: SurfaceTool, cloth: Color, back: Color) -> void:
	var rings: Array[PackedVector3Array] = []
	for profile: Vector4 in [Vector4(0.082, 0.042, 0.414, 0.531),
			Vector4(0.120, 0.065, 0.437, 0.530),
			Vector4(0.120, 0.065, 0.482, 0.530),
			Vector4(0.092, 0.043, 0.505, 0.532)]:
		var ring := PackedVector3Array()
		# Superellipse exponent 1/2 gives a gently rounded rectangle.
		for i in 12:
			var angle := TAU * float(i) / 12.0
			var x := cos(angle)
			var z := sin(angle)
			if absf(x) < 0.000001: x = 0.0
			if absf(z) < 0.000001: z = 0.0
			ring.append(Vector3(profile.x*signf(x)*sqrt(absf(x)), profile.z,
				profile.w+profile.y*signf(z)*sqrt(absf(z))))
		rings.append(ring)
	# Fit one shared smooth normal and local pigment to each side-ring
	# vertex. The top and bottom caps retain independent flat normals.
	var normals: Array[PackedVector3Array] = []
	var colors: Array[PackedColorArray] = []
	for row in rings.size():
		var ring_normals := PackedVector3Array()
		var ring_colors := PackedColorArray()
		for i in 12:
			var p := rings[row][i]
			var tangent := rings[row][(i+1)%12]-rings[row][(i+11)%12]
			var rise := rings[mini(3,row+1)][i]-rings[maxi(0,row-1)][i]
			var n := rise.cross(tangent).normalized()
			ring_normals.append(n)
			var weight := smoothstep(-0.06,0.045,0.530-p.z)
			var color := back.lerp(cloth,weight)
			ring_colors.append(color.lightened(0.10*inverse_lerp(0.414,0.505,p.y)))
		normals.append(ring_normals)
		colors.append(ring_colors)
	for row in 3:
		for i in 12:
			var j := (i+1)%12
			var a := rings[row][i]
			var b := rings[row][j]
			var c := rings[row+1][j]
			var edge := (a+b)*0.5 - Vector3(0.0,a.y,0.530)
			var front := (c-a).cross(b-a).dot(edge)>=0.0
			var winding := [Vector2i(row,i),Vector2i(row,j),Vector2i(row+1,j),
				Vector2i(row,i),Vector2i(row+1,j),Vector2i(row+1,i)]
			if not front:
				winding = [winding[0],winding[2],winding[1],winding[3],winding[5],winding[4]]
			for at: Vector2i in winding:
				mesh.set_normal(normals[at.x][at.y])
				mesh.set_color(colors[at.x][at.y])
				mesh.add_vertex(rings[at.x][at.y])
	for row in [0,3]:
		var ring := rings[row]
		var normal := Vector3.DOWN if row == 0 else Vector3.UP
		var forward := (ring[2]-ring[0]).cross(ring[1]-ring[0]).dot(normal)>0.0
		mesh.set_normal(normal)
		mesh.set_color(back if row == 0 else cloth.lightened(0.10))
		for i in range(1,ring.size()-1):
			for vertex: Vector3 in ([ring[0],ring[i],ring[i+1]] if forward else [ring[0],ring[i+1],ring[i]]):
				mesh.add_vertex(vertex)


func _seat_ring(x: float, depth: float, y: float, z: float, clip: float) -> PackedVector3Array:
	var points := _horizontal_octagon(x, depth, y, clip)
	for i in points.size():
		points[i] += Vector3(0.0, 0.0, z)
	return points


func _seat_join(mesh: SurfaceTool, low: PackedVector3Array, high: PackedVector3Array,
		cloth: Color, back: Color, fitted_front := false) -> void:
	var center := (low[0] + low[4]) * 0.5
	for i in low.size():
		var j := (i + 1) % low.size()
		if i == 0 and fitted_front:
			_seat_front_panel(mesh, low, high, cloth)
			continue
		var edge := (low[i] + low[j]) * 0.5 - center
		var color := cloth if i == 0 else back
		if i == 1 or i == 7:
			color = cloth.lightened(0.13)
		_rear_quad(mesh, low[i], low[j], high[j], high[i], color, edge)


# Keep every outer upholstery ring and head pad. Shape the front cloth
# into two rounded side bolsters and a recessed center (18 mm), tapering
# the depression into the unchanged bottom and shoulder caps.
func _seat_front_panel(mesh: SurfaceTool, low: PackedVector3Array,
		high: PackedVector3Array, cloth: Color) -> void:
	var lower := PackedVector3Array()
	var upper := PackedVector3Array()
	for fraction: float in [0.0, 0.21, 0.79, 1.0]:
		var a := low[0].lerp(low[1], fraction)
		var b := high[0].lerp(high[1], fraction)
		if fraction > 0.0 and fraction < 1.0:
			if is_equal_approx(a.y, 0.065) or is_equal_approx(a.y, 0.313):
				a.z += 0.018
			if is_equal_approx(b.y, 0.065) or is_equal_approx(b.y, 0.313):
				b.z += 0.018
		lower.append(a)
		upper.append(b)
	for column in 3:
		var paint := cloth if column == 1 else cloth.lightened(0.065)
		_rear_quad(mesh, lower[column], lower[column + 1], upper[column + 1],
			upper[column], paint, Vector3.FORWARD)


func _seat_post(mesh: SurfaceTool, x: float, shade: Color) -> void:
	var lower := PackedVector3Array([
		Vector3(x - 0.008, 0.387, 0.525), Vector3(x + 0.008, 0.387, 0.525),
		Vector3(x + 0.008, 0.387, 0.543), Vector3(x - 0.008, 0.387, 0.543)])
	var rise := Vector3(0.0, 0.038, 0.0)
	for i in 4:
		var j := (i + 1) % 4
		var edge := (lower[i] + lower[j]) * 0.5 - Vector3(x, 0.387, 0.534)
		_rear_quad(mesh, lower[i], lower[j], lower[j] + rise, lower[i] + rise, shade, edge)


func _window_pane(a: Vector3, b: Vector3, c: Vector3, d: Vector3, material: Material,
		index: int, hinge: Node3D = null) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sky := Color(0.65, 0.76, 0.73, 0.82)
	var lower := Color(0.30, 0.42, 0.40, 0.43)
	if index == 2 and hinge == null:
		# Fine heating traces on the fixed hatch glass. Split the existing
		# pane, without adding a transparent draw or another depth layer.
		_emit_hatch_glass(surface, a, b, c, d, lower, sky)
	else:
		for point in [a, b, c, a, c, d]:
			# Color by vehicle-local height so doors and fixed panes meet
			# at the same gradient, including while a door is open.
			var height := clampf(inverse_lerp(0.278, 0.726, point.y), 0.0, 1.0)
			surface.set_color(lower.lerp(sky, height))
			surface.add_vertex(point - (hinge.position if hinge != null else Vector3.ZERO))
	surface.generate_normals()
	var pane := MeshInstance3D.new()
	pane.name = "CabinPane%d" % index
	pane.mesh = surface.commit()
	pane.material_override = material
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if hinge == null:
		add_child(pane)
	else:
		hinge.add_child(pane)


func _emit_hatch_glass(surface: SurfaceTool, a: Vector3, b: Vector3,
		c: Vector3, d: Vector3, lower: Color, sky: Color) -> void:
	var rows := PackedFloat32Array([0.0, 0.354, 0.384, 0.503, 0.533,
		0.651, 0.681, 0.799, 0.829, 1.0])
	for row in range(rows.size() - 1):
		var t := rows[row]
		var u := rows[row + 1]
		var e := a.lerp(d, t)
		var f := b.lerp(c, t)
		var g := b.lerp(c, u)
		var h := a.lerp(d, u)
		var is_trace := row % 2 == 1
		var near := lower.lerp(sky, t)
		var far := lower.lerp(sky, u)
		if is_trace:
			var metal := Color(0.66, 0.49, 0.35)
			near = near.lerp(Color(metal, near.a), 0.48)
			far = far.lerp(Color(metal, far.a), 0.48)
		var points := [e, f, g, e, g, h]
		for i in 6:
			surface.set_color(near if i in [0, 1, 3] else far)
			surface.add_vertex(points[i])


func _cabin_pillar(lower: Vector3, upper: Vector3, width: float) -> void:
	var xform := Transform3D(Basis(Quaternion(Vector3.UP, (upper - lower).normalized())), (lower + upper) * 0.5)
	_emit_box(_body_surface, xform, Vector3(width, lower.distance_to(upper), width), Color(body_paint))


func _physics_process(delta: float) -> void:
	steering_yaw_rate = 0.0
	var heading_before := rotation.y
	if occupied:
		_read_driver(delta)
	else:
		_set_brake_lamps(false)
	velocity = -transform.basis.z * speed + Vector3.DOWN * 2.0
	move_and_slide()
	if occupied:
		_update_road_wheels(get_position_delta().dot(-global_basis.z),
			angle_difference(heading_before, rotation.y), delta)
	elif not is_zero_approx(_road_steer[0]) or not is_zero_approx(_road_steer[1]):
		_update_road_wheels(0.0, 0.0, delta)
	for index in get_slide_collision_count():
		if absf(get_slide_collision(index).get_normal().y) < 0.5:
			speed = move_toward(speed, 0.0, BRAKING * delta * 2.0)
	_set_reverse_lamps(occupied and speed < -0.05)
	if occupied:
		if _driver != null:
			# Steering the wheel at rest or against a wall should not throw
			# the body sideways. React only to actual yaw and travel.
			var forward_speed := get_real_velocity().dot(-global_basis.z)
			# A blocked attempt to reverse is not a reason to twist in the seat.
			var looking_back := smoothstep(0.30, 1.40, -forward_speed)
			_reverse_look = move_toward(_reverse_look, looking_back, delta * 3.2)
			var signed_yaw_rate := angle_difference(heading_before, rotation.y) / delta
			var lateral := forward_speed * signed_yaw_rate
			var goal := clampf(-lateral * CABIN_ROLL_PER_LATERAL_ACCEL, -CABIN_ROLL_LIMIT, CABIN_ROLL_LIMIT)
			_driver_roll = move_toward(_driver_roll, goal, delta * 0.45)
			_update_wheel_pose()
			_capture_gesture_age = minf(_capture_gesture_age + delta, CAPTURE_GESTURE_SECONDS)
		_update_camera(delta)


func _update_road_wheels(signed_travel: float, heading_change: float, delta: float) -> void:
	# Only real longitudinal ground travel rolls the tires. The steering
	# pose likewise follows accepted movement, not a blocked turn input.
	var moved := not is_zero_approx(signed_travel)
	if moved:
		_road_wheel_angle = wrapf(_road_wheel_angle - signed_travel / SurveyRoadWheel.RADIUS, -PI, PI)
	var curvature := 0.0
	if absf(signed_travel) > 0.001:
		curvature = clampf(heading_change / signed_travel, -ROAD_VISUAL_CURVATURE_LIMIT, ROAD_VISUAL_CURVATURE_LIMIT)
	var roll := Basis(Vector3.RIGHT, _road_wheel_angle)
	for tire in _road_wheels:
		var side := signf(tire.position.x)
		var pose := Basis.IDENTITY
		if tire.position.z < 0.0:
			var i := 0 if side < 0.0 else 1
			# The inner tire needs a tighter angle because its axle is
			# closer to the turn centre. The bound keeps it under the arch.
			var desired := atan2(2.4 * curvature, 1.0 + tire.position.x * curvature)
			var steered := move_toward(_road_steer[i], desired, delta * 6.0)
			if not moved and is_equal_approx(_road_steer[i], steered):
				continue
			_road_steer[i] = steered
			pose = Basis(Vector3.UP, steered)
		elif not moved:
			continue
		tire.basis = pose * roll * Basis(Vector3.UP, PI if side < 0.0 else 0.0)


func _set_brake_lamps(active: bool) -> void:
	if _brake_lamps_on == active:
		return
	_brake_lamps_on = active
	for lens in _brake_lenses:
		lens.set_instance_shader_parameter(&"survey_lens_energy", BRAKE_LENS_ENERGY if active else 0.0)


func _set_reverse_lamps(active: bool) -> void:
	if _reverse_lamps_on == active:
		return
	_reverse_lamps_on = active
	for lens in _reverse_lenses:
		lens.set_instance_shader_parameter(&"survey_lens_energy", REVERSE_LENS_ENERGY if active else 0.0)


func _read_driver(delta: float) -> void:
	var throttle := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
	var target := throttle * (TOP_SPEED if throttle >= 0 else REVERSE_SPEED)
	var rate := ACCELERATION
	if Input.is_physical_key_pressed(KEY_SPACE):
		target = 0.0
		rate = BRAKING
	elif is_zero_approx(throttle):
		rate = COASTING
	elif signf(speed) != signf(throttle) and not is_zero_approx(speed):
		target = 0.0
		rate = BRAKING
	_set_brake_lamps(rate == BRAKING)
	speed = move_toward(speed, target, rate * delta)
	var steering := float(Input.is_physical_key_pressed(KEY_A)) - float(Input.is_physical_key_pressed(KEY_D))
	if _driver != null:
		_wheel_roll = move_toward(_wheel_roll, steering, delta * 4.5)
	var steering_response := clampf(absf(speed) / 2.8, 0.0, 1.0)
	var steering_rate := lerpf(1.65, 0.85, clampf(absf(speed) / TOP_SPEED, 0.0, 1.0))
	var yaw := steering * steering_response * steering_rate * signf(speed) * delta
	if not is_zero_approx(yaw):
		# Sweep a conservative perimeter when rotating in close quarters.
		if _steering_open(get_world_3d().direct_space_state,
				Transform3D(Basis(Vector3.UP, rotation.y + yaw), global_position)):
			rotation.y += yaw
			steering_yaw_rate = absf(yaw) / delta


# Reuse only the private query descriptor. Each requested swept pose still
# intersects the current physics world, including newly moved obstructions.
func _steering_open(space: PhysicsDirectSpaceState3D, target: Transform3D) -> bool:
	if _steering_query == null:
		_steering_query = PhysicsShapeQueryParameters3D.new()
		_steering_query.shape = _steering_clearance
	elif _steering_query.shape != _steering_clearance:
		_steering_query.shape = _steering_clearance
	var subject := get_rid()
	if _steering_query_rid != subject:
		_steering_query_rid = subject
		_steering_query.exclude = [subject]
	_steering_query.transform = target
	return space.intersect_shape(_steering_query, 1).is_empty()


func confirm_saved_exposure() -> void:
	if occupied and _driver != null:
		_capture_gesture_age = 0.0


func _update_wheel_pose(fit_seated_legs := false) -> void:
	var gesture := smoothstep(0.0, 0.14, _capture_gesture_age) * \
		(1.0 - smoothstep(0.19, CAPTURE_GESTURE_SECONDS, _capture_gesture_age))
	# A quick glance toward the dash after confirmation, not another input.
	# Release the glance if the player immediately drives away.
	gesture *= 1.0 - smoothstep(0.8, 2.0, absf(speed))
	var glance := gesture * (1.0 - _reverse_look)
	# Restrict the witness to a truly stopped vehicle; driving still takes
	# the unmodified wheel/arm path without transform bookkeeping.
	if speed == 0.0:
		var car_pose := global_transform
		if (not fit_seated_legs and _seated_pose_valid and car_pose == _seated_pose_car
				and _wheel_roll == _seated_pose_wheel and _driver_roll == _seated_pose_roll
				and glance == _seated_pose_gesture and _reverse_look == _seated_pose_reverse):
			return
		_seated_pose_valid = true
		_seated_pose_car = car_pose
		_seated_pose_wheel = _wheel_roll
		_seated_pose_roll = _driver_roll
		_seated_pose_gesture = glance
		_seated_pose_reverse = _reverse_look
	else:
		_seated_pose_valid = false
	_wheel.basis = Basis(Vector3.RIGHT, deg_to_rad(53.0)) * Basis(Vector3.UP, _wheel_roll * 0.62)
	_driver.seated_at_wheel(_wheel_roll, _wheel.to_global(WHEEL_LEFT), _wheel.to_global(WHEEL_RIGHT),
		_driver_roll, glance, _reverse_look, fit_seated_legs)


func _update_camera(delta: float) -> void:
	var focus := global_position + Vector3.UP * 0.68
	var viewing_rear := Input.is_physical_key_pressed(KEY_R)
	var camera_side := -1.0 if viewing_rear else 1.0
	var offset := transform.basis * Vector3(0, 1.95, 5.8 * camera_side)
	var desired := focus + offset
	var eased := desired
	if viewing_rear == _viewing_rear:
		eased = _camera.global_position.lerp(desired, minf(1.0, delta * 6.0))
	var candidate := _camera_clearance.resolve(
		get_world_3d().direct_space_state, focus, desired, eased, get_rid(), 0.24)
	var look_ahead := 1.8 * camera_side if candidate.is_equal_approx(eased) else 0.0
	_viewing_rear = viewing_rear
	_camera.global_position = candidate
	_camera.look_at(focus - transform.basis.z * look_ahead)


func _hull(lower: Vector4, upper: Vector4, color: String, cut_doors := false) -> void:
	if cut_doors:
		# Keep the front and rear clips closed while freeing both moving
		# door leaves. The fixed narrow sill is below the opening.
		if lower.z < 0.0:
			_build_wheel_fenders(lower, upper, Color(color))
		else:
			_build_rear_quarter_shoulder(lower, upper, Color(color))
		for side in [-1.0, 1.0]:
			if lower.z >= 0.0:
				_panel_strip(self, side, lower, upper, -lower.y, DOOR_HINGE_Z,
					-upper.y, DOOR_HINGE_Z, color)
			else:
				var sill := lower.lerp(upper, 0.20)
				_panel_strip(self, side, lower, sill, DOOR_HINGE_Z, DOOR_LATCH_Z,
					DOOR_HINGE_Z, DOOR_LATCH_Z, color)
		var front_low := lower.w - lower.y
		var back_low := lower.w + lower.y
		var front_high := upper.w - upper.y
		var back_high := upper.w + upper.y
		_shell_quad(self, Vector3(-lower.x, lower.z, front_low), Vector3(lower.x, lower.z, front_low),
			Vector3(upper.x, upper.z, front_high), Vector3(-upper.x, upper.z, front_high), color)
		if lower.z < 0.0:
			_shell_quad(self, Vector3(lower.x, lower.z, back_low), Vector3(-lower.x, lower.z, back_low),
				Vector3(-upper.x, upper.z, back_high), Vector3(upper.x, upper.z, back_high), color)
			_emit_or_part(Vector3(0, lower.z + 0.029, 0.0), Vector3(1.52, 0.045, 3.63), "#444741")
		else:
			_build_front_bonnet(front_high, -1.08, upper.x, upper.z, Color(color))
			_emit_or_part(Vector3(0, upper.z - 0.014, (1.36 + back_high) * 0.5),
				Vector3(upper.x * 2.0, 0.028, back_high - 1.36), color)
		return
	var corners: Array[Vector3] = []
	# Each profile specifies half-width, half-length, height and fore-aft offset.
	for profile in [lower, upper]:
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			corners.append(Vector3(corner.x * profile.x, profile.z, corner.y * profile.y + profile.w))
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in [[3, 2, 1, 0], [4, 5, 6, 7], [0, 1, 5, 4],
			[1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]:
		mesh.set_smooth_group(-1)
		for index in [0, 1, 2, 0, 2, 3]:
			mesh.add_vertex(corners[face[index]])
	mesh.generate_normals()
	_part(Vector3.ZERO, mesh.commit(), color)


func _build_rear_quarter_shoulder(lower: Vector4, upper: Vector4, paint: Color) -> void:
	# The fixed upper quarter skin turns into the back panel in one wrap.
	# Keep the door latch, the deck perimeter and the old fascia interface
	# fixed. The widest part of the pressing stays inside the belt width.
	var levels := PackedFloat32Array([0.0, 0.34, 0.59, 0.84, 1.0])
	var fullness := PackedFloat32Array([0.0, 0.0, 0.039, 0.058, 0.0])
	var turn_depth := PackedFloat32Array([0.0, 0.0, 0.159, 0.148, 0.0])
	var turn_width := PackedFloat32Array([0.0, 0.0, 0.080, 0.081, 0.0])
	const LANES := 7
	const MITER := 0.293
	for side: float in [-1.0, 1.0]:
		var points := PackedVector3Array()
		var shades := PackedColorArray()
		for row in levels.size():
			var shape := lower.lerp(upper, levels[row])
			var x := shape.x
			var z := shape.y + shape.w
			var y := shape.z
			var x_turn := x + fullness[row]
			var z_turn := z - turn_depth[row]
			points.append(Vector3(side * x, y, DOOR_LATCH_Z))
			points.append(Vector3(side * (x + 0.37 * fullness[row]), y, lerpf(DOOR_LATCH_Z, z_turn, 0.23)))
			points.append(Vector3(side * (x + 0.88 * fullness[row]), y, lerpf(DOOR_LATCH_Z, z_turn, 0.59)))
			points.append(Vector3(side * x_turn, y, z_turn))
			points.append(Vector3(side * (x_turn - MITER * turn_width[row]), y, z - MITER * turn_depth[row]))
			points.append(Vector3(side * (x_turn - turn_width[row]), y, z))
			points.append(Vector3(0.0, y, z))
			var highlight := 0.145 * fullness[row] / 0.058
			for fraction: float in [0.0, 0.37, 0.88, 1.0, 0.80, 0.50, 0.50]:
				shades.append(paint.lightened(fraction * highlight))
		var normals := PackedVector3Array()
		for row in levels.size():
			var start := row * LANES
			for lane in LANES:
				var i := start + lane
				var p := points[i]
				var travel := Vector3.ZERO
				# The rolled corner collapses exactly into the old perimeter
				# at the terminal rows. Ignore the duplicate edge samples.
				for previous in range(lane - 1, -1, -1):
					var incoming := p - points[start + previous]
					if incoming.length_squared() > 0.00000001:
						travel += incoming.normalized()
						break
				for next in range(lane + 1, LANES):
					var outgoing := points[start + next] - p
					if outgoing.length_squared() > 0.00000001:
						travel += outgoing.normalized()
						break
				var height := points[mini(row + 1, levels.size() - 1) * LANES + lane] - \
					points[maxi(row - 1, 0) * LANES + lane]
				var normal := height.cross(travel).normalized()
				if normal.dot(Vector3(side, 0.0, 1.0)) < 0.0:
					normal = -normal
				normals.append(normal)
		for row in range(levels.size() - 1):
			for lane in range(LANES - 1):
				var i := row * LANES + lane
				_emit_shoulder_triangle(points, normals, shades, i, i + 1, i + LANES + 1)
				_emit_shoulder_triangle(points, normals, shades, i, i + LANES + 1, i + LANES)


func _emit_shoulder_triangle(points: PackedVector3Array, normals: PackedVector3Array,
		shades: PackedColorArray, a: int, b: int, c: int) -> void:
	var cross := (points[c] - points[a]).cross(points[b] - points[a])
	if cross.length_squared() <= 0.0000000001:
		return
	var outward := normals[a] + normals[b] + normals[c]
	for i in ([a, b, c] if cross.dot(outward) >= 0.0 else [a, c, b]):
		_body_surface.set_normal(normals[i])
		_body_surface.set_color(shades[i])
		_body_surface.add_vertex(points[i])


func _build_front_bonnet(front: float, rear: float, half: float, belt_y: float, paint: Color) -> void:
	# Retain the exact top perimeter and windshield junction of the flat
	# slab. Shape a shallow crease inside it rather than adding decals.
	var stops := PackedFloat32Array([0.0, 0.04, 0.065, 0.21, 0.66, 0.966, 1.0])
	var width := PackedFloat32Array([-1.0, -0.91, -0.882, -0.72, 0.0, 0.72, 0.882, 0.91, 1.0])
	# Keep the recessed channels but let the paint turn continuously into
	# them rather than coloring each whole grid cell a different stripe.
	var tones := PackedColorArray([
		paint, paint.darkened(0.07), paint.darkened(0.16), paint.lightened(0.018),
		paint.lightened(0.041), paint.lightened(0.018), paint.darkened(0.16), paint.darkened(0.07), paint])
	var fade := PackedFloat32Array([0.0, 0.55, 0.84, 1.0, 1.0, 0.28, 0.0])
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(stops.size() - 1):
		for col in range(width.size() - 1):
			var points := [
				_bonnet_point(width[col], stops[row], front, rear, half, belt_y),
				_bonnet_point(width[col + 1], stops[row], front, rear, half, belt_y),
				_bonnet_point(width[col + 1], stops[row + 1], front, rear, half, belt_y),
				_bonnet_point(width[col], stops[row + 1], front, rear, half, belt_y)]
			var normal: Vector3 = (points[2] - points[0]).cross(points[1] - points[0]).normalized()
			var front_face := normal.dot(Vector3.UP) >= 0.0
			mesh.set_normal(normal if front_face else -normal)
			var shades := [
				paint.lerp(tones[col], fade[row]), paint.lerp(tones[col + 1], fade[row]),
				paint.lerp(tones[col + 1], fade[row + 1]), paint.lerp(tones[col], fade[row + 1])]
			for vertex in ([0, 1, 2, 0, 2, 3] if front_face else [0, 2, 1, 0, 3, 2]):
				mesh.set_color(shades[vertex])
				mesh.add_vertex(points[vertex])
	mesh.index()
	var surface := MeshInstance3D.new()
	surface.name = "SurveyFrontBonnet"
	surface.mesh = mesh.commit()
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = true
	finish.roughness = 0.81
	surface.material_override = finish
	add_child(surface)


func _bonnet_point(x: float, t: float, front: float, rear: float, half: float, height: float) -> Vector3:
	var fade := smoothstep(0.0, 0.17, t) * (1.0 - smoothstep(0.72, 1.0, t))
	var shoulder := 1.0 - smoothstep(0.0, 0.12, absf(absf(x) - 0.892))
	var recess := (0.003 + 0.014 * shoulder) * fade * (1.0 - smoothstep(0.95, 1.0, absf(x)))
	var front_lip := 0.011 * smoothstep(0.0, 0.012, t) * \
		(1.0 - smoothstep(0.0, 0.05, absf(t - 0.046))) * (1.0 - absf(x))
	return Vector3(x * half, height - recess - front_lip, lerpf(front, rear, t))


func _build_wheel_fenders(lower: Vector4, upper: Vector4, paint: Color) -> void:
	var canonical := (body_paint == DEFAULT_BODY_PAINT
		and lower == Vector4(0.79, 1.83, -0.28, 0)
		and upper == Vector4(0.88, 1.91, 0.08, 0) and paint == _lower_work_paint())
	var art: ArrayMesh = _default_fenders_mesh if canonical else null
	if art == null:
		art = _author_fenders_mesh(lower, upper, paint)
		if canonical:
			_default_fenders_mesh = art
	var fenders := MeshInstance3D.new()
	fenders.name = "SurveyWheelFenders"
	fenders.mesh = art
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	material.roughness = 0.80
	fenders.material_override = material
	add_child(fenders)


func _author_fenders_mesh(lower: Vector4, upper: Vector4, paint: Color) -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var liner := Color("#3a4037")
	var radius := SurveyRoadWheel.RADIUS + 0.010
	for side: float in [-1.0, 1.0]:
		var outward := Vector3(side, 0.0, 0.0)
		for axle: float in [-1.2, 1.2]:
			var front := axle < 0.0
			var start_low := -(lower.y) if front else DOOR_LATCH_Z
			var start_high := -(upper.y) if front else DOOR_LATCH_Z
			var end_low := DOOR_HINGE_Z if front else lower.y
			var end_high := DOOR_HINGE_Z if front else upper.y
			var start := axle - radius
			var end := axle + radius
			_rear_quad(mesh, Vector3(side * lower.x, lower.z, start_low),
				Vector3(side * lower.x, lower.z, start), Vector3(side * upper.x, upper.z, start),
				Vector3(side * upper.x, upper.z, start_high), paint, outward)
			_rear_quad(mesh, Vector3(side * lower.x, lower.z, end),
				Vector3(side * lower.x, lower.z, end_low), Vector3(side * upper.x, upper.z, end_high),
				Vector3(side * upper.x, upper.z, end), paint, outward)
			for segment in 12:
				var a := PI * float(segment) / 12.0
				var b := PI * float(segment + 1) / 12.0
				var p := _wheel_arch_point(side, axle, radius, a, lower, upper)
				var q := _wheel_arch_point(side, axle, radius, b, lower, upper)
				_rear_quad(mesh, p, q, Vector3(side * upper.x, upper.z, q.z),
					Vector3(side * upper.x, upper.z, p.z), paint, outward)
				var inward := Vector3(-side * 0.065, 0.0, 0.0)
				var into_opening := Vector3(0.0, lower.z - (p.y + q.y) * 0.5,
					axle - (p.z + q.z) * 0.5)
				_rear_quad(mesh, p, p + inward, q + inward, q, liner, into_opening)
	mesh.index()
	return mesh.commit()


func _wheel_arch_point(side: float, axle: float, radius: float, angle: float,
		lower: Vector4, upper: Vector4) -> Vector3:
	var y := lower.z + radius * sin(angle)
	var x := lerpf(lower.x, upper.x, inverse_lerp(lower.z, upper.z, y))
	return Vector3(side * x, y, axle - radius * cos(angle))


func _build_front_doors(lower: Vector4, middle: Vector4, upper: Vector4, upper_paint: String) -> void:
	var sill := lower.lerp(middle, 0.20)
	for side in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.name = "LeftFrontDoor" if side < 0.0 else "RightFrontDoor"
		pivot.position = Vector3(side * upper.x, 0.0, DOOR_HINGE_Z)
		add_child(pivot)
		_front_doors.append(pivot)
		var door_surface := SurfaceTool.new()
		door_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var nose := DOOR_HINGE_Z + DOOR_SEAM
		var tail := DOOR_LATCH_Z - DOOR_SEAM
		var bottom := lower.lerp(middle, 0.22)
		_build_front_door_skin(door_surface, -pivot.position, side, bottom, middle, upper,
			nose, tail, Color(upper_paint))
		# Add a thin inner door card so an open door has a finished edge.
		var card_lo := Vector4(sill.x - 0.035, sill.y, bottom.z, 0)
		var card_mid := Vector4(middle.x - 0.035, middle.y, middle.z, 0)
		var card_up := Vector4(upper.x - 0.035, upper.y, upper.z, 0)
		# The upper cloth insert reads above the molded dark pocket panel.
		# Both remain on the original interior plane of the moving door.
		_panel_strip_to(door_surface, -pivot.position, side, card_lo, card_mid, nose, tail, nose, tail, "#3c4039")
		_panel_strip_to(door_surface, -pivot.position, side, card_mid, card_up, nose, tail, nose, tail, "#716b59")
		for end in [nose, tail]:
			_emit_quad(door_surface, Vector3(side * bottom.x, bottom.z, end) - pivot.position,
				Vector3(side * card_lo.x, bottom.z, end) - pivot.position,
				Vector3(side * card_mid.x, middle.z, end) - pivot.position,
				Vector3(side * middle.x, middle.z, end) - pivot.position, _lower_work_paint())
			_emit_quad(door_surface, Vector3(side * middle.x, middle.z, end) - pivot.position,
				Vector3(side * card_mid.x, middle.z, end) - pivot.position,
				Vector3(side * card_up.x, upper.z, end) - pivot.position,
				Vector3(side * upper.x, upper.z, end) - pivot.position, Color(upper_paint))
		var handle := _part(Vector3(side * 0.843, 0.226, 0.103), _author_door_pull(side), "#2c3331")
		var handle_finish := StandardMaterial3D.new()
		handle_finish.vertex_color_use_as_albedo = true
		handle_finish.vertex_color_is_srgb = RenderingServer.get_current_rendering_method() == "gl_compatibility"
		handle_finish.roughness = 0.78
		handle.material_override = handle_finish
		handle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		handle.reparent(pivot)
		_build_door_mirror(pivot, side)
		_door_handles.append(handle)
		_door_surfaces.append(door_surface)


func _lower_work_paint() -> Color:
	# Quiet graphite-green protection below the beltline contrasts with
	# the original upper paint on the field wagon.
	return Color(Color(body_paint).lerp(Color("#343e37"), 0.55).to_html(false))


func _build_front_door_skin(mesh: SurfaceTool, offset: Vector3, side: float, bottom: Vector4, middle: Vector4,
		upper: Vector4, nose: float, tail: float, belt_paint: Color) -> void:
	# A shallow pressed section across the middle of the door, with the
	# rubber rub strip baked into the same surface. Neither outer seam
	# nor the glass and sill interfaces move. Only the skin follows the hinge.
	var rows := PackedFloat32Array([bottom.z, -0.108, 0.010, 0.070, 0.080,
			0.126, 0.145, 0.205, upper.z])
	var relief := PackedFloat32Array([0.0, -0.017, -0.021, -0.012, 0.004,
			0.012, 0.004, -0.010, 0.0])
	var cuts := PackedFloat32Array([0.0, 0.055, 0.16, 0.50, 0.84, 0.945, 1.0])
	var paint := _lower_work_paint()
	var tones := PackedColorArray([paint.darkened(0.09), paint.darkened(0.04),
			paint, paint.lightened(0.045), Color("#384239"), belt_paint.lightened(0.07),
			belt_paint, belt_paint.lightened(0.025)])
	for row in range(rows.size() - 1):
		for col in range(cuts.size() - 1):
			var stamp := tones[row]
			if row == 4:
				var fade := _door_stamp_fade((cuts[col] + cuts[col + 1]) * 0.5)
				stamp = belt_paint.lerp(tones[row], fade)
			_rear_quad(mesh, _door_skin_point(side, bottom, middle, upper, nose, tail, rows[row], cuts[col], relief[row]) + offset,
				_door_skin_point(side, bottom, middle, upper, nose, tail, rows[row], cuts[col + 1], relief[row]) + offset,
				_door_skin_point(side, bottom, middle, upper, nose, tail, rows[row + 1], cuts[col + 1], relief[row + 1]) + offset,
				_door_skin_point(side, bottom, middle, upper, nose, tail, rows[row + 1], cuts[col], relief[row + 1]) + offset,
				stamp, Vector3(side, 0, 0))


func _door_stamp_fade(along: float) -> float:
	return smoothstep(0.0, 0.14, along) * (1.0 - smoothstep(0.86, 1.0, along))


func _door_skin_point(side: float, bottom: Vector4, middle: Vector4, upper: Vector4,
		nose: float, tail: float, y: float, along: float, relief: float) -> Vector3:
	var low := bottom if y < middle.z else middle
	var high := middle if y < middle.z else upper
	var x := lerpf(low.x, high.x, inverse_lerp(low.z, high.z, y))
	return Vector3(side * (x + relief * _door_stamp_fade(along)), y, lerpf(nose, tail, along))


func _door_pull_ring(side: float, depth: float, height: float, half_length: float,
		clip_y: float, clip_z: float) -> PackedVector3Array:
	var x := side * depth
	return PackedVector3Array([
		Vector3(x, -height, -half_length + clip_z), Vector3(x, -height, half_length - clip_z),
		Vector3(x, -height + clip_y, half_length), Vector3(x, height - clip_y, half_length),
		Vector3(x, height, half_length - clip_z), Vector3(x, height, -half_length + clip_z),
		Vector3(x, height - clip_y, -half_length), Vector3(x, -height + clip_y, -half_length)])


func _author_door_pull(side: float) -> ArrayMesh:
	# A molded horizontal pull replaces the old rectangular block. The
	# unchanged node origin remains the boarding hand target on both doors.
	# The full shape stays inside the former .048 x .035 x .15 m envelope.
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var backing := _door_pull_ring(side, -.024, .0175, .075, .006, .010)
	var shoulder := _door_pull_ring(side, .012, .016, .072, .006, .011)
	var face := _door_pull_ring(side, .024, .010, .060, .005, .008)
	for i in 8:
		var j := (i + 1) % 8
		var outward := (shoulder[i] + shoulder[j]) * 0.5
		outward.x = 0.0
		var shine := clampf(outward.y / .016 * .5 + .5, 0.0, 1.0)
		_rear_quad(mesh, backing[i], backing[j], shoulder[j], shoulder[i],
			Color("#272e29"), outward)
		_rear_quad(mesh, shoulder[i], shoulder[j], face[j], face[i],
			Color("#2b332e").lerp(Color("#798076"), shine * .55), outward + Vector3.RIGHT * side * .012)
	_octagon_cap(mesh, face, Color("#424944"), Vector3.RIGHT * side)
	_octagon_cap(mesh, backing, Color("#2c3331"), Vector3.LEFT * side)
	mesh.index()
	return mesh.commit()


func _build_door_mirror(hinge: Node3D, side: float) -> void:
	var canonical := body_paint == DEFAULT_BODY_PAINT and absf(side) == 1.0
	var art: ArrayMesh = _default_mirror_meshes.get(side) if canonical else null
	if art == null:
		art = _author_mirror_mesh(side)
		if canonical:
			_default_mirror_meshes[side] = art
	var mirror := MeshInstance3D.new()
	mirror.name = "DoorMirror"
	mirror.position = -hinge.position
	mirror.mesh = art
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	material.roughness = 0.72
	mirror.material_override = material
	mirror.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hinge.add_child(mirror)


func _author_mirror_mesh(side: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Old block: x 0.695–0.925, y 0.295–0.405, z -0.735–-0.585.
	# Give the driver a recessed rear-facing insert without a reflected render.
	var shell := Color(body_paint).darkened(0.25)
	var housing := _mirror_ring(side, 0.856, 0.358, 0.069, 0.043, -0.609, 0.016)
	var nose := _mirror_ring(side, 0.851, 0.352, 0.053, 0.032, -0.730, 0.014)
	var lip := _mirror_ring(side, 0.856, 0.358, 0.060, 0.036, -0.585, 0.014)
	var lens := _mirror_ring(side, 0.856, 0.358, 0.053, 0.029, -0.594, 0.012)
	var center := Vector3(side * 0.856, 0.358, -0.650)
	for i in 8:
		var j := (i + 1) % 8
		var outward := (housing[i] + housing[j]) * 0.5 - center
		outward.z = 0.0
		_rear_quad(surface, nose[i], nose[j], housing[j], housing[i], shell, outward)
		_rear_quad(surface, housing[i], housing[j], lip[j], lip[i], shell.lightened(0.08), outward)
		_rear_quad(surface, lip[i], lip[j], lens[j], lens[i], Color("#343b35"), Vector3.BACK)
	# A compact dark mount tapers out of the door corner.
	var root := _mirror_stalk_end(side * 0.759, 0.322, -0.664, 0.025, 0.038)
	var tip := _mirror_stalk_end(side * 0.836, 0.349, -0.664, 0.018, 0.026)
	for i in 4:
		var j := (i + 1) % 4
		var edge := (root[i] + root[j]) * 0.5 - Vector3(side * 0.759, 0.322, -0.664)
		_rear_quad(surface, root[i], root[j], tip[j], tip[i], Color("#343b35"), edge)
	_rear_quad(surface, root[0], root[1], root[2], root[3], Color("#343b35"), Vector3(-side, 0, 0))
	_rear_quad(surface, tip[0], tip[1], tip[2], tip[3], Color("#343b35"), Vector3(side, 0, 0))
	# An eight-sided flat face uses six triangles, not a separate surface.
	_octagon_cap(surface, nose, shell.darkened(0.09), Vector3.FORWARD)
	_octagon_cap(surface, lens, Color("#8b9b96"), Vector3.BACK)
	surface.index()
	return surface.commit()


func _mirror_ring(side: float, x: float, y: float, dx: float, dy: float, z: float,
		clip: float) -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(side * (x - dx + clip), y - dy, z), Vector3(side * (x + dx - clip), y - dy, z),
		Vector3(side * (x + dx), y - dy + clip, z), Vector3(side * (x + dx), y + dy - clip, z),
		Vector3(side * (x + dx - clip), y + dy, z), Vector3(side * (x - dx + clip), y + dy, z),
		Vector3(side * (x - dx), y + dy - clip, z), Vector3(side * (x - dx), y - dy + clip, z)])


func _mirror_stalk_end(x: float, y: float, z: float, dy: float, dz: float) -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(x, y - dy, z - dz), Vector3(x, y - dy, z + dz),
		Vector3(x, y + dy, z + dz), Vector3(x, y + dy, z - dz)])


func _octagon_cap(surface: SurfaceTool, ring: PackedVector3Array, shade: Color, normal: Vector3) -> void:
	var front := (ring[2] - ring[0]).cross(ring[1] - ring[0]).dot(normal) > 0.0
	surface.set_normal(normal)
	surface.set_color(shade)
	for i in range(1, 7):
		for point in ([ring[0], ring[i], ring[i + 1]] if front else [ring[0], ring[i + 1], ring[i]]):
			surface.add_vertex(point)


func _panel_strip(target: Node3D, side: float, lower: Vector4, upper: Vector4,
		z0: float, z1: float, z2: float, z3: float, color: String) -> void:
	_shell_quad(target, Vector3(side * lower.x, lower.z, z0), Vector3(side * lower.x, lower.z, z1),
		Vector3(side * upper.x, upper.z, z3), Vector3(side * upper.x, upper.z, z2), color)


func _panel_strip_to(surface: SurfaceTool, offset: Vector3, side: float, lower: Vector4, upper: Vector4,
		z0: float, z1: float, z2: float, z3: float, color: String) -> void:
	_emit_quad(surface, Vector3(side * lower.x, lower.z, z0) + offset,
		Vector3(side * lower.x, lower.z, z1) + offset,
		Vector3(side * upper.x, upper.z, z3) + offset,
		Vector3(side * upper.x, upper.z, z2) + offset, Color(color))


func _shell_quad(target: Node3D, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: String) -> void:
	if target == self and _body_surface != null:
		_emit_quad(_body_surface, a, b, c, d, Color(color))
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for point in [a, b, c, a, c, d]:
		surface.add_vertex(point)
	surface.generate_normals()
	var panel := _part(Vector3.ZERO, surface.commit(), color)
	var material := panel.material_override as StandardMaterial3D
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if target != self:
		panel.reparent(target)


func _door_frame(pivot: Node3D, start: Vector3, finish: Vector3) -> void:
	var idx := _front_doors.find(pivot)
	if idx >= 0 and idx < _door_surfaces.size():
		var xform := Transform3D(Basis(Quaternion(Vector3.UP, (finish - start).normalized())),
			(start + finish) * 0.5 - pivot.position)
		_emit_box(_door_surfaces[idx], xform, Vector3(0.028, start.distance_to(finish), 0.029), Color("#414a3e"))
		return
	var beam := _body_part((start + finish) * 0.5, Vector3(0.028, start.distance_to(finish), 0.029), "#414a3e")
	beam.basis = Basis(Quaternion(Vector3.UP, (finish - start).normalized()))
	beam.reparent(pivot)


func _emit_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	surface.set_normal(n)
	surface.set_color(color)
	for point in [a, b, c, a, c, d]:
		surface.add_vertex(point)


func _emit_box(surface: SurfaceTool, xform: Transform3D, size: Vector3, color: Color, dashboard := false) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3.BACK],
		[Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3.FORWARD],
		[Vector3(h.x, -h.y, h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3.RIGHT],
		[Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z), Vector3.LEFT],
		[Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3.UP],
		[Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z), Vector3.DOWN],
	]
	surface.set_color(color)
	for face in faces:
		if dashboard:
			surface.set_color(color)
		surface.set_normal(xform.basis * (face[4] as Vector3))
		if dashboard and _use_dashboard_shadow() and face[4] == Vector3.FORWARD:
			# Split this same plane only in height. The upper caster
			# remains in place, including when seen from outside.
			for row in 2:
				var start := 0.0 if row == 0 else DASH_CASTER_START
				var end := DASH_CASTER_START if row == 0 else 1.0
				var lo_right: Vector3 = face[0].lerp(face[3], start)
				var lo_left: Vector3 = face[1].lerp(face[2], start)
				var hi_left: Vector3 = face[1].lerp(face[2], end)
				var hi_right: Vector3 = face[0].lerp(face[3], end)
				for point in [lo_right,lo_left,hi_left,lo_right,hi_left,hi_right]:
					surface.add_vertex(xform * point)
			continue
		for idx in [0, 1, 2, 0, 2, 3]:
			var point: Vector3 = face[idx]
			if dashboard:
				# Matte crash pad above a faded cabin-facing fascia.
				# Keep every dash face, caster and surrounding glass in place.
				var tone := color
				if face[4] == Vector3.UP:
					tone = Color("#34423d").lerp(Color("#51584d"), inverse_lerp(-h.z, h.z, point.z))
				elif face[4] == Vector3.BACK:
					tone = Color("#716f5e").lerp(Color("#4b4f43"), inverse_lerp(-h.y, h.y, point.y))
				elif face[4] == Vector3.LEFT or face[4] == Vector3.RIGHT:
					tone = color.lerp(Color("#4d5145"), inverse_lerp(-h.z, h.z, point.z) * 0.60)
				surface.set_color(tone)
			surface.add_vertex(xform * point)


func _build_rack_extrusion(surface: SurfaceTool) -> void:
	# Keep the original forward face, middle attachment pad and roof
	# seating face. Face the original polygons outwards so the extrusion
	# stays solid rather than showing its back wall through the top.
	var paint := Color("#323b39")
	var rail := Color("#657069")
	var end_cap := Color("#414741")
	var back_edge := Color("#565e54")
	var fl := Vector3(-0.645, 0.8025, 0.360)
	var fr := Vector3(0.645, 0.8025, 0.360)
	var bl := Vector3(-0.645, 0.8025, 0.455)
	var br := Vector3(0.645, 0.8025, 0.455)
	var il := Vector3(-0.16, 0.8025, 0.480)
	var ir := Vector3(0.16, 0.8025, 0.480)
	var lf := Vector3(-0.645, 0.7375, 0.360)
	var rf := Vector3(0.645, 0.7375, 0.360)
	var lb := Vector3(-0.645, 0.7375, 0.480)
	var rb := Vector3(0.645, 0.7375, 0.480)
	_rear_quad(surface, il, ir, fr, fl, rail, Vector3.UP)
	_roof_triangle(surface, bl, il, fl, Vector3.UP, end_cap)
	_roof_triangle(surface, ir, br, fr, Vector3.UP, end_cap)
	_rear_quad(surface, rf, lf, fl, fr, paint, Vector3.FORWARD)
	_rear_quad(surface, lb, rb, ir, il, back_edge, Vector3.BACK)
	_roof_triangle(surface, lb, il, bl, Vector3(-0.025, 0.0, 0.485), end_cap)
	_roof_triangle(surface, rb, br, ir, Vector3(0.025, 0.0, 0.485), end_cap)
	_rear_quad(surface, lf, rf, rb, lb, paint, Vector3.DOWN)
	_rear_quad(surface, lf, lb, bl, fl, paint, Vector3.LEFT)
	_rear_quad(surface, rb, rf, fr, br, paint, Vector3.RIGHT)


func _emit_or_part(center: Vector3, size: Vector3, color: String) -> void:
	if _body_surface != null:
		_emit_box(_body_surface, Transform3D(Basis.IDENTITY, center), size, Color(color))
	else:
		_body_part(center, size, color)


func _use_dashboard_shadow() -> bool:
	# Compatibility uses this proxy only for light shadows. Other
	# renderers can also use it for camera depth, so keep the closed
	# stock box on those backends.
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


static func _is_dash_detail_vertex(p: Vector3) -> bool:
	var face := DASH_CENTER.z + DASH_SIZE.z * 0.5
	return p.z > face + 0.001 and p.z < face + 0.010 and p.y >= 0.210 \
		and p.y <= 0.303 and p.x >= -0.510 and p.x <= 0.615


static func _is_console_detail_vertex(p: Vector3) -> bool:
	return absf(p.x) <= 0.10401 and p.y >= -0.22801 and p.y <= 0.10201 \
		and p.z >= -0.52501 and p.z <= 0.38501


func _set_dashboard_shadow(mesh: ArrayMesh) -> void:
	# The lower front of the dashboard can cast patterned self-shadow
	# through the windshield. Keep its upper exterior caster and the
	# original shell casters. The thin parked wiper strips are decorative
	# and stay out of the directional shadow pass.
	var surface := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var source: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
	var indices := PackedInt32Array()
	var half := DASH_SIZE * 0.5
	var front := DASH_CENTER.z - half.z
	var lower := DASH_CENTER.y - half.y - 0.00001
	var split := DASH_CENTER.y - half.y + DASH_SIZE.y * DASH_CASTER_START + 0.00001
	if source.size() < WINDSCREEN_WIPER_INDICES:
		return
	for i in range(0, source.size() - WINDSCREEN_WIPER_INDICES, 3):
		var panel := true
		for k in 3:
			var point := vertices[source[i + k]]
			panel = panel and is_equal_approx(point.z, front) \
				and is_equal_approx(absf(point.x - DASH_CENTER.x), half.x) \
				and point.y >= lower and point.y <= split
		var detail := true
		var console := true
		for k in 3:
			detail = detail and _is_dash_detail_vertex(vertices[source[i + k]])
			console = console and _is_console_detail_vertex(vertices[source[i + k]])
		if not panel and not detail and not console:
			for k in 3:
				indices.append(source[i + k])
	if source.size() - indices.size() != 6 + WINDSCREEN_WIPER_INDICES + DASH_DETAIL_INDICES + CONSOLE_DETAIL_INDICES:
		# A reshaped dash should keep its original shadow until reviewed.
		return
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_INDEX] = indices
	var proxy := ArrayMesh.new()
	proxy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	mesh.shadow_mesh = proxy


func _commit_body_surface() -> void:
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = true
	finish.roughness = 0.78
	finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _body_surface != null:
		_body_surface.index()
		var body_mesh := MeshInstance3D.new()
		body_mesh.name = "SurveyBodyShell"
		var shell := _body_surface.commit()
		if _use_dashboard_shadow():
			_set_dashboard_shadow(shell)
		body_mesh.mesh = shell
		body_mesh.material_override = finish
		add_child(body_mesh)
		_body_surface = null
	for i in _door_surfaces.size():
		_door_surfaces[i].index()
		var door_mesh := MeshInstance3D.new()
		door_mesh.name = "DoorPanel"
		door_mesh.mesh = _door_surfaces[i].commit()
		door_mesh.material_override = finish
		_front_doors[i].add_child(door_mesh)
	_door_surfaces.clear()


func set_front_door_open(side: int, fraction: float) -> void:
	# This is a visual hinge; occupancy, inputs and collision do not change.
	if side >= 0 and side < _front_doors.size():
		_front_doors[side].rotation.y = _front_door_angle(side, fraction)


func front_door_has_clearance(side: int) -> bool:
	if side < 0 or side >= _front_doors.size():
		return false
	var pivot := _front_doors[side]
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _door_clearance
	query.exclude = [get_rid()]
	var space := get_world_3d().direct_space_state
	for step in range(DOOR_SWEEP_STEPS + 1):
		var angle := _front_door_angle(side, float(step) / DOOR_SWEEP_STEPS)
		var rotated := Basis(Vector3.UP, angle)
		var center := pivot.position + rotated * Vector3(-0.05 if side == 1 else 0.05, 0.25, 0.5)
		query.transform = global_transform * Transform3D(rotated, center)
		if not space.intersect_shape(query, 1).is_empty():
			return false
	return true


func _front_door_angle(side: int, fraction: float) -> float:
	return (-1.0 if side == 0 else 1.0) * DOOR_OPEN_ANGLE * clampf(fraction, 0.0, 1.0)


func front_door_handle(side: int) -> Vector3:
	return _door_handles[side].global_position


func _body_part(center: Vector3, size: Vector3, color: String) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(center, mesh, color)


func _part(center: Vector3, mesh: Mesh, color: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.position = center
	part.mesh = mesh
	if not _part_materials.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(color)
		material.roughness = 0.78
		_part_materials[color] = material
	part.material_override = _part_materials[color]
	add_child(part)
	return part

