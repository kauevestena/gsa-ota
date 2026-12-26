extends Node3D

signal boarding_started

const DisplayFilter = preload("res://presentation/daguerreotype_view.gd")
const DisplaySettings = preload("res://presentation/street_display_settings.gd")
const SurveyCar = preload("res://street/survey_car.gd")
const Walker = preload("res://street/walker.gd")
const Pedestrian = preload("res://street/pedestrian.gd")
const AmbientCar = preload("res://street/ambient_car.gd")
const ParkedFactory = preload("res://street/street_parked_factory.gd")
const StreetHuman = preload("res://street/street_human.gd")
const ResidentContacts = preload("res://street/street_resident_contacts.gd")
const ContactShadows = preload("res://street/street_contact_shadows.gd")

# Keep the existing camera viewpoints. Recess just the west curbs so the
# parked survey car and walking lanes occupy different parts of the section.
const BLOCK_WEST_CURB := -14.60
const BLOCK_EAST_CURB := 15.5
const OUTER_WEST_FRONTAGE := -29.5
const OUTER_WEST_CURB := -27.35

var _asphalt: StandardMaterial3D
var _concrete: StandardMaterial3D
var _glass: StandardMaterial3D
var _steel: StandardMaterial3D
var _trim: StandardMaterial3D
var _paint: StandardMaterial3D
const GRAIN_SIZE := 64
const GRAIN_CACHE_LIMIT := 16
# Keep the CPU mip bytes, not textures: each street still uploads fresh RIDs.
static var _grain_mip_bytes: Dictionary[float, PackedByteArray] = {}
const GRAIN_BANK_PATH := "res://street/street_grain.zst"
const GRAIN_STOCK := [0.37, 0.22, 0.39, 0.26, 0.32, 0.23, 0.29, 0.20, 0.31, 0.36, 0.24, 0.18, 0.10, 0.19, 0.15]
const GRAIN_CHAIN_SIZE := 16_383
const GRAIN_BANK_RAW_SIZE := 245745
const GRAIN_BANK_PACKED_SIZE := 83023
const GRAIN_BANK_SHA256 := "09a3179af4c830e967461d34076080b05c0fc6bc9ab7c4373ee41e7662dfbe76"
static var _grain_bank_attempted := false
var _grain_preset := PackedByteArray()


var _raw_grain: Image
var _raw_grain_bytes := PackedByteArray()
var _grain_ramp: Image
var _grain_textures: Dictionary = {}
const FRONTAGE_BATCH_LIMIT := 128
const FRONTAGE_SAMPLE_BYTES := 1_572_864
const FRONTAGE_PRESET_PATH := "res://street/frontage_samples.zst"
const FRONTAGE_PRESET_HEADER := 40
static var _frontage_preset_attempted := false
var _frontage_preset: Dictionary = {}
# Face corners in the original first-use vertex order. Adjacent faces
# use different flat normals, even when their positions are shared.
const FRONTAGE_FACE_CORNERS := [[4, 7, 5, 6], [1, 2, 0, 3], [5, 3, 1, 7],
	[0, 6, 4, 2], [6, 3, 7, 2], [0, 5, 1, 4]]
const FRONTAGE_FACE_NORMALS := [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT,
	Vector3.LEFT, Vector3.UP, Vector3.DOWN]
# The ordered geometry is immutable. Keep only the bounded ArrayMesh, not a
# second copy of its source arrays. Materials and instances remain scene-local.
static var _frontage_meshes: Dictionary = {}
static var _frontage_bytes := 0

var _active_viewport: Viewport
var _previous_viewport_occlusion := false

var _batch_buckets: Dictionary = {}
var _batch_active := false
var _vehicle_toggle_requested := false
var _boarding_side := -1
var _exiting_car := false
var _boarding_seconds := -1.0
var _boarding_walk_seconds := 0.0
var _boarding_blocked_hint := 0.0
var _boarding_left := Transform3D.IDENTITY
var _boarding_right := Transform3D.IDENTITY
var _boarding_ground := Vector2.ZERO
var _boarding_source := Transform3D.IDENTITY
var _boarding_pose_start: Array[Transform3D] = []
var _boarding_pose_finish: Array[Transform3D] = []
const BOARD_DUCK_COMPLETE := 0.94
const BOARD_SEAT_COMPLETE := 1.64
const BOARD_LATCHED := 1.88
const EXIT_OPEN := 0.28
const EXIT_TRANSFER := 0.98
const EXIT_STAND := 1.26
const EXIT_LATCHED := 1.53

# The visible rounded speed often persists for several physics ticks.
var _hud_speed_kmh := -1
var _hud_speed_text := ""
@onready var _controls_label: Label = $HUD/Controls
@onready var _driving_label: Label = $HUD/Driving
@onready var _walker: Walker = $Walker
@onready var _car: SurveyCar = $SurveyCar


func _ready() -> void:
	var display_filter := DisplayFilter.new()
	display_filter.name = "StreetDisplayFilter"
	add_child(display_filter)
	$HUD.add_child(DisplaySettings.new(display_filter))
	if get_tree().has_meta("depot_shader_palette"):
		RenderingServer.frame_post_draw.connect(_release_street_shader_palette, CONNECT_ONE_SHOT)
	# Only Depot supplies conservative occluders. Keep Title/Training on
	# their original viewport settings and leave physics and light passes alone.
	_active_viewport = get_viewport()
	_previous_viewport_occlusion = _active_viewport.use_occlusion_culling
	_active_viewport.use_occlusion_culling = true
	_setup_light()
	_asphalt = _surface(Color("#474a49"), 0.37, 42)
	_concrete = _surface(Color("#969087"), 0.22, 33)
	_glass = _surface(Color("#303e3c"))
	_steel = _surface(Color("#454c49"))
	_trim = _surface(Color("#6d6255"))
	_paint = _surface(Color("#b4a476"))
	var asphalt := _uv_box(self, Vector3(0, -0.3, 0), Vector3(140, 0.6, 155), _asphalt, true, 42.0)
	asphalt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var center_x := (BLOCK_WEST_CURB + BLOCK_EAST_CURB) * 0.5
	var block_sidewalk := _uv_box(self, Vector3(center_x, 0.03, 0),
		Vector3(BLOCK_EAST_CURB - BLOCK_WEST_CURB, 0.06, 43), _concrete, false, 33.0)
	block_sidewalk.name = "BlockSidewalk"
	block_sidewalk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var west_x := (OUTER_WEST_FRONTAGE + OUTER_WEST_CURB) * 0.5
	var west_sidewalk := _uv_box(self, Vector3(west_x, 0.03, 0),
		Vector3(OUTER_WEST_CURB - OUTER_WEST_FRONTAGE, 0.06, 73), _concrete, false, 33.0)
	west_sidewalk.name = "WestOuterSidewalk"
	west_sidewalk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var outer_walks: Array[Transform3D] = [
		Transform3D(Basis.from_scale(Vector3(4, 0.06, 73)), Vector3(27.5, 0.03, 0)),
	]
	var lane_dashes: Array[Transform3D] = []
	for side in [-1, 1]:
		outer_walks.append(Transform3D(Basis.from_scale(Vector3(50, 0.06, 5)), Vector3(0, 0.03, side * 34)))
		for step in range(-4, 5):
			lane_dashes.append(Transform3D(Basis.from_scale(Vector3(0.11, 0.02, 2.7)), Vector3(side * 20, 0.01, step * 5)))
		for step in range(-3, 4):
			lane_dashes.append(Transform3D(Basis.from_scale(Vector3(2.7, 0.02, 0.11)), Vector3(step * 5, 0.01, side * 27)))
	_road_batch("OuterSidewalks", BoxMesh.new(), _concrete, outer_walks)
	_road_batch("RoadLaneMarkings", BoxMesh.new(), _paint, lane_dashes)
	_add_road_wear()
	_mark_intersections()
	_load_frontage_preset()
	_build_frontage()
	_frontage_preset.clear()
	_park_depot_pickup()
	_park_depot_wagon()
	_park_depot_van()
	_add_corner_signs()
	_populate_sidewalks()
	_add_resident_contacts()
	_start_traffic()
	_car.reuse_depot_lamp_finish()
	_add_vehicle_contact_shadows()
	_batch_street_lights()
	_grain_preset = PackedByteArray()
	_raw_grain = null
	_raw_grain_bytes = PackedByteArray()
	_grain_ramp = null
	# The new Street viewport can present before the deferred skin upload.
	# Send the initialized pose to the renderer now, without ticking the world,
	# waiting a frame, or synchronizing the whole render thread.
	if DisplayServer.get_name() != "headless":
		for rig: Skeleton3D in find_children("*", "Skeleton3D", true, false):
			rig.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
	if OS.get_cmdline_user_args().has("--boot-street-smoke"):
		if OS.get_cmdline_user_args().has("--verify-torso-bank"):
			var torso_source: Script = StreetHuman
			var torso_rows := StreetHuman.TorsoGeometryBank.boot_probe_rows()
			if (not OS.has_feature("template") or torso_source.has_source_code()
					or torso_rows != StreetHuman.TorsoGeometryBank.COUNT):
				push_error("Expected six baked torso rows in the source-less Linux package; got %d" % torso_rows)
				get_tree().quit(1)
				return
			print("GSA_OTA_TORSO_BANK_ACTIVE %d" % torso_rows)
			var painter_path: String = StreetHuman.Wardrobe.PAINTER_PATH
			if ResourceLoader.has_cached(painter_path) or not ResourceLoader.exists(painter_path, "Script"):
				push_error("Expected the procedural wardrobe painter in the Linux package, unused by stock Street")
				get_tree().quit(1)
				return
			print("GSA_OTA_WARDROBE_PAINTER_LAZY_PASS")
		if OS.get_cmdline_user_args().has("--verify-headwear-bank"):
			var headwear_source: Script = StreetHuman
			var counts := StreetHuman.HeadwearBank.boot_probe_counts()
			var expected := Vector3i(StreetHuman.HeadwearBank.SHELLS,
				StreetHuman.HeadwearBank.CAPS, StreetHuman.HeadwearBank.MAPS)
			if not OS.has_feature("template") or headwear_source.has_source_code() or counts != expected:
				push_error("Expected exact baked headwear in the source-less Linux package; got %s" % str(counts))
				get_tree().quit(1)
				return
			print("GSA_OTA_HEADWEAR_BANK_ACTIVE %d %d %d" % [counts.x, counts.y, counts.z])
		if OS.get_cmdline_user_args().has("--verify-parked-geometry-bank"):
			if (not OS.has_feature("template")
					or ResourceLoader.has_cached(ParkedFactory.PICKUP_AUTHOR)
					or ResourceLoader.has_cached(ParkedFactory.VAN_AUTHOR)
					or ResourceLoader.has_cached(ParkedFactory.Bank.PROCEDURAL_SOURCE)
					or ResourceLoader.has_cached("res://street/street_vehicle_builder.gd")
					or not ResourceLoader.exists(ParkedFactory.Bank.PROCEDURAL_SOURCE, "Script")
					or not ResourceLoader.exists("res://street/street_vehicle_builder.gd", "Script")
					or not ResourceLoader.exists(ParkedFactory.PICKUP_AUTHOR, "Script")
					or not ResourceLoader.exists(ParkedFactory.VAN_AUTHOR, "Script")
					or ParkedFactory._pickup_cache.is_empty() or ParkedFactory._van_cache.is_empty()):
				push_error("Expected baked parked geometry, with procedural author scripts available but unused")
				get_tree().quit(1)
				return
			print("GSA_OTA_PARKED_GEOMETRY_BANK_LAZY_PASS 2")
		if OS.get_cmdline_user_args().has("--verify-vehicle-atlas-lazy"):
			var painter_path := "res://street/street_traffic_atlas_painter.gd"
			if (not OS.has_feature("template") or ResourceLoader.has_cached(painter_path)
					or not ResourceLoader.exists(painter_path, "Script")):
				push_error("Expected vehicle atlas authoring script available but unloaded in stock Street")
				get_tree().quit(1)
				return
			print("GSA_OTA_VEHICLE_ATLAS_PACKAGED_LAZY_PASS")
		if OS.get_cmdline_user_args().has("--verify-grain-bank"):
			if not OS.has_feature("template") or _read_grain_preset(GRAIN_BANK_PATH).is_empty():
				push_error("Expected the exact street-grain bank in the Linux package")
				get_tree().quit(1)
				return
			print("GSA_OTA_STREET_GRAIN_BANK_ACTIVE 15")
		if OS.get_cmdline_user_args().has("--verify-radio-pack"):
			if not OS.has_feature("template") or not $StreetRadio.verify_packaged_tracks():
				push_error("Expected lazy original radio tracks in the source-less package")
				get_tree().quit(1)
				return
			print("GSA_OTA_PACKAGED_RADIO_ASSETS_PASS 3")
		if OS.get_cmdline_user_args().has("--measure-street-entry"):
			var tree := get_tree()
			var start_us: int = tree.get_meta("gsa_street_measure_start_us", -1)
			var open_us: int = tree.get_meta("gsa_street_measure_open_us", -1)
			var submit_us: int = tree.get_meta("gsa_street_measure_submit_us", -1)
			var ready_us := Time.get_ticks_usec()
			if start_us < 0 or open_us < start_us or submit_us < open_us or ready_us < submit_us:
				push_error("Invalid Street benchmark timestamps")
				tree.quit(1)
				return
			print("GSA_OTA_STREET_ENTRY_TIMING_US %d %d %d %d" % [
				open_us - start_us, submit_us - open_us, ready_us - submit_us, ready_us - start_us])
		print("GSA_OTA_STREET_READY")
		get_tree().quit()


func _add_resident_contacts() -> void:
	var residents: Array[Node3D] = []
	for resident in get_node("Pedestrians").get_children():
		residents.append(resident)
	var contacts := ResidentContacts.new()
	contacts.name = "ResidentShoeContacts"
	add_child(contacts)
	contacts.configure(residents)


func _add_vehicle_contact_shadows() -> void:
	var vehicles: Array[Node3D] = [_car, get_node("TrafficWest"), get_node("TrafficEast"),
		get_node("TrafficDockVan"), get_node("DepotServicePickup"),
		get_node("DepotParkedWagon"), get_node("DepotPanelVan")]
	var contact := ContactShadows.new()
	contact.name = "VehicleRoadContacts"
	add_child(contact)
	contact.configure(vehicles)


func _mark_intersections() -> void:
	var stripes: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		for end: float in [-1.0, 1.0]:
			var road_x := 20.0 * side
			var road_z := 27.0 * end
			for stripe in range(-4, 5):
				var offset := stripe * 0.93
				stripes.append(Transform3D(
					Basis.from_scale(Vector3(0.37, 0.009, 1.55)),
					Vector3(road_x + offset, 0.034, 23.4 * end)))
				stripes.append(Transform3D(
					Basis.from_scale(Vector3(1.55, 0.009, 0.37)),
					Vector3(16.8 * side, 0.034, road_z + offset)))
			stripes.append(Transform3D(
				Basis.from_scale(Vector3(3.75, 0.009, 0.18)),
				Vector3(road_x - 2.15 * end, 0.034, 21.6 * end)))
			stripes.append(Transform3D(
				Basis.from_scale(Vector3(0.18, 0.009, 3.75)),
				Vector3(15.0 * side, 0.034, road_z + 2.15 * side)))
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = BoxMesh.new()
	batch.instance_count = stripes.size()
	for index in stripes.size():
		batch.set_instance_transform(index, stripes[index])
	var markings := MultiMeshInstance3D.new()
	markings.name = "IntersectionMarkings"
	markings.multimesh = batch
	markings.material_override = _surface(Color("#aba897"), 0.39, 16, true)
	markings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(markings)


func _add_road_wear() -> void:
	# Art only. Real markings sit higher so lane, crossing and survey cues stay
	# readable. Keep the collision on the original slab and batch the overlays.
	var patches: Array[Transform3D] = []
	for repair: Vector4 in [
			Vector4(-23.1, 8.6, 2.9, 6.1), Vector4(-22.7, 12.0, 2.3, 1.5),
			Vector4(-17.9, -10.1, 2.45, 5.8), Vector4(-17.4, -13.1, 1.6, 1.1),
			Vector4(23.0, -4.5, 2.4, 8.2), Vector4(17.5, 12.4, 2.15, 4.1),
			Vector4(-4.7, -29.5, 8.0, 2.15), Vector4(8.5, 25.2, 6.2, 2.1)]:
		var yaw := deg_to_rad(2.5 if patches.size() % 2 == 0 else -2.0)
		# Tiny height ordering keeps adjoining repairs from sharing one depth.
		patches.append(Transform3D(Basis(Vector3.UP, yaw) *
			Basis.from_scale(Vector3(repair.z, 0.002, repair.w)),
			Vector3(repair.x, 0.005 + 0.001 * (patches.size() % 2), repair.y)))
	_road_batch("AsphaltRepairs", BoxMesh.new(), _surface(Color("#55554f"), 0.39, 37, true), patches)

	var rims: Array[Transform3D] = []
	var lids: Array[Transform3D] = []
	var slots: Array[Transform3D] = []
	for cover: Vector2 in [
			Vector2(-21.8, 11.5), Vector2(-18.6, -3.4), Vector2(-23.1, -17.0),
			Vector2(6.1, -28.9), Vector2(23.0, -7.6), Vector2(-2.1, 24.8)]:
		rims.append(Transform3D(Basis.from_scale(Vector3(0.9, 0.006, 0.9)),
			Vector3(cover.x, 0.012, cover.y)))
		lids.append(Transform3D(Basis.from_scale(Vector3(0.71, 0.006, 0.71)),
			Vector3(cover.x, 0.016, cover.y)))
		for offset: float in [-0.13, 0.0, 0.13]:
			slots.append(Transform3D(Basis.from_scale(Vector3(0.40, 0.002, 0.025)),
				Vector3(cover.x, 0.020, cover.y + offset)))
	var disk := CylinderMesh.new()
	disk.height = 1.0
	disk.radial_segments = 12
	disk.rings = 0
	var iron := _surface(Color("#363b39"))
	_road_batch("UtilityCoverRims", disk, iron, rims)
	_road_batch("UtilityCoverLids", disk, _surface(Color("#5e5a50"), 0.26, 15, true), lids)
	_road_batch("UtilityCoverSlots", BoxMesh.new(), iron, slots)


func _road_batch(batch_name: String, mesh: Mesh, material: Material,
		transforms: Array[Transform3D]) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	for index in transforms.size():
		batch.set_instance_transform(index, transforms[index])
	var detail := MultiMeshInstance3D.new()
	detail.name = batch_name
	detail.multimesh = batch
	detail.material_override = material
	detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(detail)


func _park_depot_pickup() -> void:
	# Leave both east through lanes and the adjoining footway free.
	var pickup := ParkedFactory.make_pickup()
	pickup.name = "DepotServicePickup"
	pickup.position = Vector3(16.56, 0.67, 10.8)
	pickup.rotation.y = PI
	add_child(pickup)


func _park_depot_wagon() -> void:
	# Keep the long-roof car out of the two-car traffic loop. The inner
	# east curb leaves space for the sidewalk and both through lanes.
	var wagon := StaticBody3D.new()
	wagon.name = "DepotParkedWagon"
	wagon.position = Vector3(16.62, 0.67, -7.2)
	wagon.rotation.y = PI
	var art := AmbientCar.VehicleArt.make_fleet_car(AmbientCar.VehicleArt.Style.WAGON, Color("#826f58"), true)
	art.name = "StationWagon"
	var finish := art.material_override.duplicate() as ShaderMaterial
	finish.set_shader_parameter(&"albedo_atlas", AmbientCar.VehicleArt.Glass.empty_cabin_atlas())
	art.material_override = finish
	art.set_instance_shader_parameter(&"wheel_basis", Vector2.RIGHT)
	art.set_instance_shader_parameter(&"parked_estate_rear", true)
	wagon.add_child(art)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.898, 1.432, 3.916)
	collider.position = Vector3(0.0, 0.046, 0.0)
	collider.shape = shape
	wagon.add_child(collider)
	add_child(wagon)


func _park_depot_van() -> void:
	var van := ParkedFactory.make_van()
	van.name = "DepotPanelVan"
	van.position = ParkedFactory.CURB_MARK
	van.rotation.y = PI
	add_child(van)


func _start_traffic() -> void:
	# One clockwise lane follows the outside of the block. Tangents round off
	# the corners so traffic turns into the next street instead of snapping.
	var route := Curve3D.new()
	_traffic_corner(route, Vector3(-22, 0, -22), Vector3.FORWARD)
	_traffic_corner(route, Vector3(-18, 0, -27), Vector3.RIGHT)
	_traffic_corner(route, Vector3(18, 0, -27), Vector3.RIGHT)
	_traffic_corner(route, Vector3(22, 0, -22), Vector3.BACK)
	_traffic_corner(route, Vector3(22, 0, 22), Vector3.BACK)
	_traffic_corner(route, Vector3(18, 0, 27), Vector3.LEFT)
	_traffic_corner(route, Vector3(-18, 0, 27), Vector3.LEFT)
	# Keep the clockwise traffic on its own side past the starting survey car.
	_traffic_corner(route, Vector3(-25.25, 0, 22.75), Vector3.FORWARD)
	_traffic_corner(route, Vector3(-25.25, 0, 11.2), Vector3.FORWARD)
	route.add_point(Vector3(-22, 0, 2.0), Vector3.BACK * 2.75, Vector3.FORWARD * 3.0)
	_traffic_corner(route, Vector3(-22, 0, -22), Vector3.FORWARD)
	_spawn_traffic("TrafficWest", route, 0.91, "#815c50", AmbientCar.VehicleArt.Style.HATCHBACK)
	_spawn_traffic("TrafficEast", route, 0.47, "#a58a4d", AmbientCar.VehicleArt.Style.SEDAN, true)
	_spawn_traffic("TrafficDockVan", route, 0.19, "#8a9986", AmbientCar.VehicleArt.Style.DELIVERY)


func _traffic_corner(route: Curve3D, where: Vector3, direction: Vector3) -> void:
	route.add_point(where, -direction * 2.6, direction * 2.6)


func _spawn_traffic(id: String, route: Curve3D, phase: float, paint: String, style: int, taxi := false) -> void:
	var car := AmbientCar.new()
	car.name = id
	car.route = route
	car.start_fraction = phase
	car.body_paint = paint
	car.body_style = style as AmbientCar.VehicleArt.Style
	car.taxi_finish = taxi
	car.show_survey_mount = false
	add_child(car)


func _populate_sidewalks() -> void:
	var walkers := Node3D.new()
	walkers.name = "Pedestrians"
	add_child(walkers)
	# Leave room for the whole arm swing, and turn before the lamp posts.
	_add_pedestrian(walkers, -14.27, 0.12, 1.24, "#795445", "#3a4340", "#ae8065", 17.1)
	_add_pedestrian(walkers, 27.0, 0.71, 1.35, "#536267", "#424247", "#825a4b")
	_add_pedestrian(walkers, -28.25, 0.28, 1.10, "#735049", "#424950", "#b28465")
	# The north edge has room to follow the curb past the apartments.
	var north_corner := PackedVector3Array([Vector3(14.55, 0.06, -20.65)])
	_add_pedestrian(walkers, 14.55, 0.12, 1.40, "#3a625d", "#343d3f", "#855942",
		19.0, north_corner, Vector3(8.5, 0.06, -20.65))
	_add_pedestrian(walkers, 26.20, 0.86, 1.19, "#585e53", "#a09278", "#b79471")


func _add_pedestrian(parent: Node3D, x: float, phase: float, pace: float,
		jacket: String, trousers: String, skin: String, extent := 19.0, bends := PackedVector3Array(),
		destination := Vector3.INF) -> void:
	var pedestrian := Pedestrian.new()
	pedestrian.start = Vector3(x, 0.06, extent)
	pedestrian.finish = Vector3(x, 0.06, -extent) if destination == Vector3.INF else destination
	pedestrian.waypoints = bends
	pedestrian.phase = phase
	pedestrian.pace = pace
	pedestrian.jacket = Color(jacket)
	pedestrian.trousers = Color(trousers)
	pedestrian.skin = Color(skin)
	pedestrian.variant = parent.get_child_count()
	pedestrian.attention_target = _walker
	parent.add_child(pedestrian)


func _exit_tree() -> void:
	if is_instance_valid(_active_viewport):
		_active_viewport.use_occlusion_culling = _previous_viewport_occlusion


func _build_frontage() -> void:
	_building(Vector3(-7.2, 0, 1), 13, 11, 13, -PI / 2, "#795f4f", "")
	_building(Vector3(-7.2, 0, 13.2), 11, 9, 13, -PI / 2, "#897858", "OFICINA")
	_building(Vector3(-7.2, 0, -13.6), 12, 13, 13, -PI / 2, "#6b7367", "")
	_building(Vector3(6.7, 0, 9), 18, 15, 12, PI / 2, "#686258", "DEPÓSITO")
	var flats := _building(Vector3(6.7, 0, -11), 15, 9, 12, PI / 2, "#8b7765", "")
	_east_quarter_flats(flats, 6.0)
	_building(Vector3(-36, 0, 14), 22, 10, 13, PI / 2, "#856451", "")
	_building(Vector3(-36, 0, -10), 20, 13, 13, PI / 2, "#7a7469", "MERCADO")
	_building(Vector3(36, 0, 12), 24, 11, 13, -PI / 2, "#666f67", "")
	_building(Vector3(36, 0, -13), 19, 14, 13, -PI / 2, "#746253", "")
	var pump_house := _building(Vector3(-11, 0, -42), 17, 13, 13, 0, "#69655e", "")
	_rooftop_water_tower(pump_house, 13.0)
	_building(Vector3(11, 0, -42), 19, 17, 13, 0, "#7a6b58", "")
	_building(Vector3(-10, 0, 42), 18, 10, 13, PI, "#7b7164", "")
	_building(Vector3(12, 0, 42), 18, 15, 13, PI, "#777765", "")


func _building(origin: Vector3, width: float, height: float, depth: float,
		yaw: float, color: String, sign: String) -> Node3D:
	var building := Node3D.new()
	building.position = origin
	building.rotation.y = yaw
	add_child(building)
	var wall := _surface(Color(color), 0.32, 29)
	var front := depth / 2.0
	_begin_building_batch()
	_box_batched(building, Vector3(0, height / 2, 0), Vector3(width, height, depth), wall, true, true, 29.0)
	# Stay entirely inside the closed opaque core. Facade windows, trim,
	# doors, adjacent gaps, and the survey scene never define occlusion.
	var core := BoxOccluder3D.new()
	core.size = Vector3(width, height, depth) - Vector3(0.20, 0.20, 0.20)
	var blocker := OccluderInstance3D.new()
	blocker.occluder = core
	blocker.position = Vector3(0, height / 2, 0)
	building.add_child(blocker)
	_box_batched(building, Vector3(0, height - 0.1, 0), Vector3(width + 0.35, 0.3, depth + 0.35), _trim, false, true)
	_box_batched(building, Vector3(0, 0.42, front), Vector3(width, 0.65, 0.14), _concrete, false, false, 33.0)
	var bays := int(width / 2.8)
	for floor_number in range(1, int(height / 2.65)):
		var level := 1.75 + floor_number * 2.65
		_box_batched(building, Vector3(0, level - 0.91, front), Vector3(width, 0.14, 0.23), _trim, false, false)
		for bay in bays:
			var x := -width / 2 + (float(bay) + 0.5) * width / bays
			_box_batched(building, Vector3(x, level, front + 0.06), Vector3(1.35, 1.63, 0.15), _trim, false, false)
			_box_batched(building, Vector3(x, level, front + 0.15), Vector3(1.13, 1.39, 0.06), _glass, false, false)
			_box_batched(building, Vector3(x, level, front + 0.19), Vector3(0.07, 1.39, 0.06), _trim, false, false)
	match sign:
		"MERCADO":
			building.name = "Mercado"
			_market_front(building, front)
		"OFICINA":
			building.name = "Oficina"
			_workshop_front(building, front)
		"DEPÓSITO":
			building.name = "DepotLoadingFront"
			_depot_loading_front(building, front, width)
		_:
			for x in [-width * 0.29, width * 0.29]:
				_box_batched(building, Vector3(x, 1.63, front + 0.07), Vector3(width * 0.34, 1.83, 0.13), _glass, false, false)
			_box_batched(building, Vector3(0, 1.36, front + 0.10), Vector3(1.25, 2.55, 0.22), _steel, false, false)
	_flush_building_batch(building)
	return building


func _east_quarter_flats(building: Node3D, face: float) -> void:
	building.name = "EastQuarterFlats"
	var render := _surface(Color("#8f8b7d"), 0.23, 18)
	var blind := _surface(Color("#55635c"))
	var sill := _surface(Color("#575754"))
	for level in [4.4, 7.05]:
		for bay in [-3.0, 3.0]:
			_box_batched(building, Vector3(bay, level - 0.81, face + 0.49),
				Vector3(2.33, 0.18, 1.04), render, false, false, 18.0)
			_box_batched(building, Vector3(bay, level - 0.26, face + 0.97),
				Vector3(2.34, 0.075, 0.065), _steel, false, false)
			for post in [-0.98, -0.49, 0.0, 0.49, 0.98]:
				_box_batched(building, Vector3(bay + post, level - 0.51, face + 0.97),
					Vector3(0.055, 0.49, 0.055), _steel, false, false)
			for side in [-1.0, 1.0]:
				_box_batched(building, Vector3(bay + side * 1.13, level - 0.27, face + 0.55),
					Vector3(0.065, 0.065, 0.84), _steel, false, false)
				_box_batched(building, Vector3(bay + side * 0.96, level, face + 0.14),
					Vector3(0.41, 1.53, 0.13), blind, false, false)
	_box_batched(building, Vector3(0, 2.91, face + 0.34), Vector3(2.28, 0.16, 0.78), sill, false, false)
	_shop_label(building, "VILA DO PÁTIO", Vector3(0, 2.6, face + 0.25), "#d3b888", 0.0039)


func _depot_loading_front(building: Node3D, face: float, width: float) -> void:
	# Wall-mounted only: show the service side without closing or resizing a lane.
	var vermilion := _surface(Color("#854f42"), 0.29, 18)
	var rail := _surface(Color("#4b4641"))
	var panel := _surface(Color("#675e51"), 0.20, 15)
	var cream := _surface(Color("#bca472"))
	_box_batched(building, Vector3(-2.7, 1.64, face + 0.075), Vector3(7.34, 3.27, 0.15), rail, false, false)
	_box_batched(building, Vector3(-2.7, 1.66, face + 0.158), Vector3(6.95, 3.1, 0.09), vermilion, false, false, 18.0)
	for y in [0.38, 0.78, 1.18, 1.58, 1.98, 2.38, 2.78]:
		_box_batched(building, Vector3(-2.7, y, face + 0.206), Vector3(6.87, 0.048, 0.03), rail, false, false)
	for x in [-6.27, 0.87]:
		for band in range(5):
			_box_batched(building, Vector3(x, 0.18 + band * 0.27, face + 0.175),
				Vector3(0.22, 0.16, 0.10), cream if band % 2 == 0 else rail, false, false)
	_box_batched(building, Vector3(-1.05, 3.57, face + 0.27), Vector3(10.6, 0.49, 0.58), rail, false, false)
	_shop_label(building, "DEPÓSITO   •   CARGA E DESCARGA",
		Vector3(-1.05, 3.57, face + 0.568), "#dfc58f", 0.007)
	_depot_loading_canopy(building, face, rail)
	_box_batched(building, Vector3(4.7, 1.28, face + 0.08), Vector3(1.40, 2.44, 0.16), panel, false, false, 15.0)
	_box_batched(building, Vector3(4.7, 1.86, face + 0.17), Vector3(0.91, 0.51, 0.05), _glass, false, false)
	_box_batched(building, Vector3(5.13, 1.02, face + 0.166), Vector3(0.14, 0.045, 0.045), cream, false, false)
	_shop_label(building, "PESSOAL", Vector3(4.7, 2.7, face + 0.045), "#d7c48f", 0.0045)

	# The depot's south flank faces the return corner, perpendicular to the bay.
	var south := Node3D.new()
	south.name = "SouthServiceWall"
	south.position.x = -width / 2.0
	south.rotation.y = -PI / 2.0
	building.add_child(south)
	var south_xform := Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(-width / 2.0, 0.0, 0.0))
	_box_xform(south_xform * Transform3D(Basis.IDENTITY, Vector3(0, 0.46, 0.065)), Vector3(11.8, 0.78, 0.13), _concrete, false, 33.0)
	for x in [-3.2, 0.0, 3.2]:
		_box_xform(south_xform * Transform3D(Basis.IDENTITY, Vector3(x, 2.9, 0.052)), Vector3(2.35, 0.75, 0.13), rail, false)
		_box_xform(south_xform * Transform3D(Basis.IDENTITY, Vector3(x, 2.9, 0.13)), Vector3(2.14, 0.55, 0.046), _glass, false)
		_box_xform(south_xform * Transform3D(Basis.IDENTITY, Vector3(x, 2.9, 0.16)), Vector3(0.065, 0.55, 0.035), rail, false)
	_box_xform(south_xform * Transform3D(Basis.IDENTITY, Vector3(-1.5, 4.05, 0.046)), Vector3(5.3, 0.63, 0.10), vermilion, false, 18.0)
	_shop_label(south, "DEPÓSITO 07", Vector3(-1.5, 4.05, 0.105), "#d9c597", 0.009)


func _depot_loading_canopy(building: Node3D, face: float, rail: Material) -> void:
	# A shallow loading roof shelters the shutter, not the adjoining crew door.
	# Keep all its parts above the walkway and independent of road collision.
	var base := Transform3D(Basis.IDENTITY, Vector3(-2.7, 4.18, face))
	var roof := _surface(Color("#62675d"), 0.31, 19)
	var lip := _surface(Color("#797765"), 0.20, 15)
	_box_xform(base * Transform3D(Basis(Vector3.RIGHT, 0.075), Vector3(0, 0.11, 0.86)), Vector3(8.22, 0.11, 1.70), roof, true, 19.0)
	_box_xform(base * Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 1.71)), Vector3(8.27, 0.21, 0.14), lip, true, 15.0)
	for x in [-3.75, -1.25, 1.25, 3.75]:
		_box_xform(base * Transform3D(Basis.IDENTITY, Vector3(x, 0.0, 0.87)), Vector3(0.09, 0.12, 1.66), rail, false)
		_box_xform(base * Transform3D(Basis.IDENTITY, Vector3(x, -0.30, 0.10)), Vector3(0.17, 0.60, 0.15), rail, false)
		_box_xform(base * Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(x, -0.29, 0.79)), Vector3(0.075, 0.075, 1.48), rail, false)


func _rooftop_water_tower(building: Node3D, roof_height: float) -> void:
	# An original silhouette at the north end of the route. Art only:
	# the existing building collision and MMS capture geometry stay unchanged.
	var tower := Node3D.new()
	tower.name = "DepotWaterTower"
	tower.position = Vector3(-3.0, roof_height, 2.5)
	building.add_child(tower)
	var base := Transform3D(Basis.IDENTITY, Vector3(-3.0, roof_height, 2.5))
	var rust := _surface(Color("#805144"), 0.36, 19)
	var roof := _surface(Color("#514948"), 0.24, 16)
	var frame := _surface(Color("#3a4140"))
	for x in [-1.40, 1.40]:
		for z in [-1.40, 1.40]:
			_box_xform(base * Transform3D(Basis.IDENTITY, Vector3(x, 0.12, z)), Vector3(0.60, 0.24, 0.60), _concrete, false, 33.0)
			_box_xform(base * Transform3D(Basis.IDENTITY, Vector3(x, 1.83, z)), Vector3(0.24, 3.34, 0.24), frame, true)
		_box_xform(base * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(45.0 if x > 0 else -45.0)), Vector3(x, 1.77, 0)), Vector3(0.16, 3.87, 0.17), frame, true)
	for z in [-1.40, 1.40]:
		_box_xform(base * Transform3D(Basis(Vector3.BACK, deg_to_rad(45.0 if z > 0 else -45.0)), Vector3(0, 1.77, z)), Vector3(0.16, 3.87, 0.17), frame, true)
	_box_xform(base * Transform3D(Basis.IDENTITY, Vector3(0, 3.42, 0)), Vector3(3.24, 0.24, 3.24), frame, true)
	_tank_section(tower, 3.64, 0.30, 2.10, 1.60, frame)
	_tank_section(tower, 5.13, 2.76, 2.10, 2.10, rust)
	for y in [4.11, 5.96]:
		_tank_section(tower, y, 0.13, 2.15, 2.15, frame)
	_tank_section(tower, 7.01, 1.00, 0.25, 2.24, roof)
	_tank_section(tower, 7.58, 0.18, 0.25, 0.25, frame)


func _tank_section(parent: Node3D, y: float, height: float,
		top: float, bottom: float, material: StandardMaterial3D) -> void:
	var geometry := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.height = height
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.radial_segments = 8
	mesh.rings = 0
	geometry.mesh = mesh
	geometry.material_override = material
	geometry.position.y = y
	parent.add_child(geometry)


func _market_front(parent: Node3D, face: float) -> void:
	# Hand-painted colors and small, flat display details read at street speed.
	var oxblood := _surface(Color("#79473f"), 0.18, 8)
	var linen := _surface(Color("#baaa82"), 0.10, 8)
	var mullion := _surface(Color("#b3a279"))
	var display := _surface(Color("#334240"))
	_box_batched(parent, Vector3(0, 1.38, face + 0.025), Vector3(9.80, 2.64, 0.05), oxblood, false, false, 8.0)
	for x in [-3.12, 3.12]:
		_box_batched(parent, Vector3(x, 1.67, face + 0.052), Vector3(2.91, 1.69, 0.04), mullion, false, false)
		_box_batched(parent, Vector3(x, 1.67, face + 0.077), Vector3(2.71, 1.49, 0.04), display, false, false)
		_box_batched(parent, Vector3(x, 1.18, face + 0.103), Vector3(2.71, 0.05, 0.018), mullion, false, false)
		_box_batched(parent, Vector3(x, 1.67, face + 0.101), Vector3(0.048, 1.49, 0.024), mullion, false, false)
		_shop_label(parent, "FRUTAS" if x < 0 else "SECOS", Vector3(x, 2.04, face + 0.105), "#d2bb7e", 0.0033)
	for x in [-0.64, 0.64]:
		_box_batched(parent, Vector3(x, 1.19, face + 0.063), Vector3(1.17, 2.38, 0.07), mullion, false, false)
		_box_batched(parent, Vector3(x, 1.48, face + 0.105), Vector3(0.98, 1.51, 0.01), display, false, false)
		_box_batched(parent, Vector3(x * 0.31, 1.06, face + 0.123), Vector3(0.06, 0.23, 0.03), _steel, false, false)
	for stripe in 13:
		var x := (float(stripe) - 6.0) * 0.75
		var mat := oxblood if stripe % 2 == 0 else linen
		_box_xform(Transform3D(Basis(Vector3.RIGHT, 0.23), Vector3(x, 2.74, face + 0.36)), Vector3(0.75, 0.09, 0.70), mat, true, 8.0)
		_box_batched(parent, Vector3(x, 2.59, face + 0.69), Vector3(0.75, 0.16, 0.06), mat, false, true, 8.0)
	_box_batched(parent, Vector3(0, 3.17, face + 0.09), Vector3(6.94, 0.71, 0.17), linen, false, false, 8.0)
	_shop_label(parent, "MERCADO", Vector3(0, 3.18, face + 0.183), "#472c27", 0.0105)


func _workshop_front(parent: Node3D, face: float) -> void:
	var petrol := _surface(Color("#415456"), 0.19, 12)
	var shutter := _surface(Color("#818479"), 0.15, 15)
	var dull_metal := _surface(Color("#a19b80"))
	_box_batched(parent, Vector3(0.52, 1.37, face + 0.056), Vector3(7.66, 2.62, 0.06), petrol, false, false, 12.0)
	_box_batched(parent, Vector3(-0.73, 1.37, face + 0.077), Vector3(4.74, 2.33, 0.07), shutter, false, false, 15.0)
	for rib in 11:
		var y := 0.27 + float(rib) * 0.20
		_box_batched(parent, Vector3(-0.73, y, face + 0.119), Vector3(4.63, 0.034, 0.014), petrol, false, false, 12.0)
	_box_batched(parent, Vector3(-0.73, 0.37, face + 0.129), Vector3(0.24, 0.06, 0.022), dull_metal, false, false)
	_box_batched(parent, Vector3(3.12, 1.29, face + 0.075), Vector3(1.22, 2.37, 0.09), _steel, false, false)
	_box_batched(parent, Vector3(3.12, 1.91, face + 0.128), Vector3(0.93, 0.53, 0.026), _glass, false, false)
	_shop_label(parent, "SERVIÇO", Vector3(3.12, 1.34, face + 0.133), "#dbc99a", 0.0028)
	_box_batched(parent, Vector3(-0.3, 3.17, face + 0.10), Vector3(6.95, 0.81, 0.17), petrol, false, false, 12.0)
	_shop_label(parent, "OFICINA", Vector3(-0.30, 3.30, face + 0.191), "#e0c78c", 0.0086)
	_shop_label(parent, "AUTO ELÉTRICA", Vector3(-0.30, 2.90, face + 0.191), "#c7b58f", 0.0039)


func _shop_label(parent: Node3D, words: String, at: Vector3, ink: String, scale_m: float) -> void:
	var label := Label3D.new()
	label.position = at
	label.text = words
	label.font_size = 72
	label.pixel_size = scale_m
	label.modulate = Color(ink)
	label.outline_size = 0
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(label)


func _add_corner_signs() -> void:
	# Put them well inside the two diagonal sidewalk corners. The plates
	# follow the respective street axes and remain readable from either side.
	var enamel := _surface(Color("#3d5c60"))
	var brackets := _surface(Color("#746f60"))
	_corner_sign(Vector3(-14.09, 0.06, -20.95), "R. DO MERCADO", "TRAVESSA NORTE", enamel, brackets)
	_corner_sign(Vector3(14.10, 0.06, 20.05), "R. DO DEPÓSITO", "TRAVESSA SUL", enamel, brackets)


func _corner_sign(at: Vector3, street: String, cross_street: String, enamel: Material,
		brackets: Material) -> void:
	var post := Node3D.new()
	post.position = at
	add_child(post)
	_box(post, Vector3(0, 1.40, 0), Vector3(0.075, 2.80, 0.075), brackets)
	_street_plate(post, Vector3(0, 2.59, 0), 0.0, cross_street, enamel)
	_street_plate(post, Vector3(0, 2.27, 0), PI / 2.0, street, enamel)


func _street_plate(post: Node3D, at: Vector3, yaw: float, words: String,
		enamel: Material) -> void:
	var plate := Node3D.new()
	plate.position = at
	plate.rotation.y = yaw
	post.add_child(plate)
	var box := _box(plate, Vector3.ZERO, Vector3(2.10, 0.29, 0.085), enamel)
	box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side in [-1.0, 1.0]:
		var face := Node3D.new()
		face.position.z = side * 0.048
		face.rotation.y = 0.0 if side > 0.0 else PI
		plate.add_child(face)
		_shop_label(face, words, Vector3.ZERO, "#f2e5ba", 0.0034)


func _batch_street_lights() -> void:
	# The six identical posts, brackets and housings are immutable art.
	# Use the original BoxMesh dimensions and translation-only instances;
	# preserve the two shadow-casting parts and the housing's no-shadow role.
	var posts: Array[Transform3D] = []
	var arms: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	for point in [Vector3(-14.40, 0, -19), Vector3(-14.40, 0, 18), Vector3(14, 0, 19),
			Vector3(14, 0, -18), Vector3(-27.7, 0, -4), Vector3(26, 0, 6)]:
		var reach := -signf(point.x)
		posts.append(Transform3D(Basis.IDENTITY, point + Vector3(0, 2.9, 0)))
		arms.append(Transform3D(Basis.IDENTITY, point + Vector3(-reach * 0.61, 5.64, 0)))
		heads.append(Transform3D(Basis.IDENTITY, point + Vector3(-reach * 1.23, 5.60, 0)))
	_lamp_batch("StreetLampPosts", Vector3(0.11, 5.5, 0.11), _steel, posts, true)
	_lamp_batch("StreetLampArms", Vector3(1.22, 0.11, 0.11), _steel, arms, true)
	_lamp_batch("StreetLampHeads", Vector3(0.4, 0.14, 0.24), _paint, heads, false)


func _lamp_batch(label: String, size: Vector3, material: Material,
		transforms: Array[Transform3D], shadow: bool) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	for index in transforms.size():
		batch.set_instance_transform(index, transforms[index])
	var detail := MultiMeshInstance3D.new()
	detail.name = label
	detail.multimesh = batch
	detail.material_override = material
	detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(detail)


func _physics_process(delta: float) -> void:
	_boarding_blocked_hint = maxf(0.0, _boarding_blocked_hint - delta)
	if _vehicle_toggle_requested:
		_vehicle_toggle_requested = false
		_change_vehicle()
	if _boarding_side >= 0:
		if _exiting_car:
			_step_car_exit(delta)
		else:
			_step_boarding(delta)
	var controls_text: String
	var driving_text: String
	if _car.occupied:
		controls_text = "São Datum  /  Depot Quarter\nWASD  Drive    Space  Brake    R  Rear view    Esc  Title"
		if _boarding_blocked_hint > 0.0:
			driving_text = "Both doors are blocked."
		else:
			var speed_kmh := roundi(absf(_car.speed) * 3.6)
			if speed_kmh != _hud_speed_kmh:
				_hud_speed_kmh = speed_kmh
				_hud_speed_text = "E  Exit at a stop   ·   %d km/h" % speed_kmh
			driving_text = _hud_speed_text
	else:
		controls_text = "São Datum  /  Depot Quarter\nWASD  Jog    Hold Shift  Walk    Esc  Title"
		if _boarding_side >= 0:
			driving_text = "Getting out…" if _exiting_car else "Getting in…"
		elif _boarding_blocked_hint > 0.0:
			driving_text = "Door blocked. Try the other side."
		else:
			driving_text = "E  Enter survey car" if _can_enter_car() else ""
	if _controls_label.text != controls_text:
		_controls_label.text = controls_text
	if _driving_label.text != driving_text:
		_driving_label.text = driving_text


# Physics queries are synchronous. Keep only the query descriptor on
# this Street instance; each call still asks the current physics space.
var _entry_ray: PhysicsRayQueryParameters3D
var _entry_walker_rid := RID()
var _entry_car_rid := RID()

func _can_enter_car() -> bool:
	if _walker.global_position.distance_squared_to(_car.global_position) >= 3.2 * 3.2:
		return false
	# Check reach at the door's height, ignoring only the player and target car.
	# A parked vehicle or a wall in between should block the same prompt and key.
	var from := _walker.global_position
	var to := _car.global_position + Vector3.UP * 0.26
	var walker_rid := _walker.get_rid()
	var car_rid := _car.get_rid()
	if _entry_ray == null:
		_entry_ray = PhysicsRayQueryParameters3D.create(from, to)
		_entry_walker_rid = walker_rid
		_entry_car_rid = car_rid
		_entry_ray.exclude = [walker_rid, car_rid]
	else:
		_entry_ray.from = from
		_entry_ray.to = to
	if _entry_walker_rid != walker_rid or _entry_car_rid != car_rid:
		_entry_walker_rid = walker_rid
		_entry_car_rid = car_rid
		_entry_ray.exclude = [walker_rid, car_rid]
	return get_world_3d().direct_space_state.intersect_ray(_entry_ray).is_empty()


# The survey's optional font worker uses this to retire abandoned attempts.
func is_entering_survey_car() -> bool:
	return _boarding_side >= 0 and not _exiting_car


func _change_vehicle() -> void:
	if _boarding_side >= 0:
		return
	if not _car.occupied:
		if _can_enter_car():
			var relative := _car.to_local(_walker.global_position)
			var side := 1 if relative.x >= 0.0 else 0
			if not _car.front_door_has_clearance(side):
				_boarding_blocked_hint = 1.6
				return
			_boarding_blocked_hint = 0.0
			_boarding_side = side
			_boarding_seconds = -1.0
			_boarding_walk_seconds = 0.0
			_walker.start_door_approach()
			boarding_started.emit()
		return
	if absf(_car.speed) >= 0.35:
		return
	for side in 2:
		if _start_car_exit(side):
			return
	_boarding_blocked_hint = 1.6


func _start_car_exit(side: int) -> bool:
	if not _car.front_door_has_clearance(side):
		return false
	var sign_side := 1.0 if side == 1 else -1.0
	var outside := _car.to_global(Vector3(sign_side * 1.22, 0.28, 0.48))
	var ray := PhysicsRayQueryParameters3D.create(outside, outside + Vector3.DOWN * 1.8,
		1, [_walker.get_rid(), _car.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return false
	outside.y = hit.position.y + 0.93
	if not _walker.can_stand_at(outside, _car.get_rid()):
		return false
	var actor := _walker._avatar
	_walker.global_position = outside
	actor.position = Vector3.DOWN * 0.90
	actor.scale = Vector3.ONE
	var toward := _car.front_door_handle(side) - outside
	actor.rotation = Vector3(0, atan2(-toward.x, -toward.z), 0)
	actor.jog(0.0, 0.0)
	_boarding_left = _board_shoe_anchor(0)
	_boarding_right = _board_shoe_anchor(1)
	actor.duck_toward_door(1.0, _boarding_left, _boarding_right)
	_boarding_source = actor.global_transform
	_boarding_pose_start = actor.entry_pose()
	_boarding_pose_finish = _car._driver.entry_pose()
	actor.global_transform = _car._driver.global_transform
	actor.apply_entry_pose(_boarding_pose_start, _boarding_pose_finish, 1.0)
	_car.speed = 0.0
	_car.occupied = false
	_walker.visible = true
	_boarding_blocked_hint = 0.0
	_exiting_car = true
	_boarding_side = side
	_boarding_seconds = 0.0
	return true


func _step_car_exit(delta: float) -> void:
	_boarding_seconds += delta
	var phase := _boarding_seconds
	var door := smoothstep(0.0, EXIT_OPEN, phase) * (1.0 - smoothstep(EXIT_STAND, EXIT_LATCHED, phase))
	_car.set_front_door_open(_boarding_side, door)
	if phase < EXIT_TRANSFER:
		_sample_cabin_transfer(1.0 - smoothstep(EXIT_OPEN, EXIT_TRANSFER, phase))
	else:
		var actor := _walker._avatar
		actor.global_transform = _boarding_source
		var crouch := 1.0 - smoothstep(EXIT_TRANSFER, EXIT_STAND, phase)
		actor.duck_toward_door(crouch, _boarding_left, _boarding_right)
		if phase > EXIT_STAND and phase < EXIT_LATCHED:
			var lean := smoothstep(EXIT_STAND, EXIT_STAND + 0.10, phase)
			lean *= 1.0 - smoothstep(EXIT_STAND + 0.17, EXIT_LATCHED, phase)
			actor.balance_clear_of_door(_boarding_side, lean)
		_walker.ease_exit_camera(delta)
		if phase >= EXIT_LATCHED:
			_car.set_front_door_open(_boarding_side, 0.0)
			_walker.set_riding(false)
			_boarding_side = -1
			_exiting_car = false
			_boarding_pose_start.clear()
			_boarding_pose_finish.clear()


func _step_boarding(delta: float) -> void:
	var side := _boarding_side
	var handle := _car.front_door_handle(side)
	if _boarding_seconds < 0.0:
		var sign_side := 1.0 if side == 1 else -1.0
		var goal := _car.to_global(Vector3(sign_side * 1.22, 0.281, 0.48))
		var reached := _walker.approach_door(goal, handle, delta)
		_boarding_walk_seconds += delta
		if reached < 0 or _boarding_walk_seconds > 2.0:
			_walker.stop_door_approach()
			_boarding_side = -1
			_boarding_blocked_hint = 1.6
		elif reached > 0:
			_boarding_seconds = 0.0
			_boarding_left = _board_shoe_anchor(0)
			_boarding_right = _board_shoe_anchor(1)
		return
	_boarding_seconds += delta
	var reach := smoothstep(0.0, 0.22, _boarding_seconds)
	var swing := smoothstep(0.22, 0.66, _boarding_seconds)
	var shut := smoothstep(BOARD_SEAT_COMPLETE, BOARD_LATCHED, _boarding_seconds)
	_car.set_front_door_open(side, swing * (1.0 - shut))
	if _boarding_seconds < 0.66:
		# Hold both shoe contacts during the reach. The hand releases as the
		# latch swings toward the body instead of pulling through the ribs.
		reach *= 1.0 - smoothstep(0.25, 0.37, _boarding_seconds)
		# Follow the swinging door with an away-side weight shift, not
		# with a hand still attached to its handle.
		var brace := smoothstep(0.30, 0.43, _boarding_seconds) * (1.0 - smoothstep(0.59, 0.66, _boarding_seconds))
		_walker._avatar.reach_car_handle(reach, handle, 1 - side, _boarding_left, _boarding_right, brace)
	elif _boarding_seconds < BOARD_DUCK_COMPLETE:
		var duck := smoothstep(0.66, BOARD_DUCK_COMPLETE, _boarding_seconds)
		_walker._avatar.duck_toward_door(duck, _boarding_left, _boarding_right)
	elif _boarding_seconds < BOARD_SEAT_COMPLETE:
		_move_into_seat()
	else:
		if not _walker._avatar.global_transform.is_equal_approx(_car._driver.global_transform):
			_walker._avatar.global_transform = _car._driver.global_transform
			_walker._avatar.apply_entry_pose(_boarding_pose_start, _boarding_pose_finish, 1.0)
		if _boarding_seconds >= BOARD_LATCHED:
			_car.set_front_door_open(side, 0.0)
			_car.occupied = true
			_walker.set_riding(true)
			_walker._avatar.position = Vector3.DOWN * 0.90
			_walker._avatar.scale = Vector3.ONE
			_boarding_pose_start.clear()
			_boarding_pose_finish.clear()
			_boarding_side = -1


func _board_shoe_anchor(side: int) -> Transform3D:
	var foot := _walker._avatar._ankles[side]
	var shoe: MeshInstance3D = foot.get_node("StreetShoe")
	var anchor := foot.global_transform
	var sole := INF
	for vertex in shoe.mesh.get_faces():
		sole = minf(sole, shoe.to_global(vertex).y)
	var center := Vector3(anchor.origin.x, sole, anchor.origin.z)
	var ray := PhysicsRayQueryParameters3D.create(center + Vector3.UP * 0.23,
		center + Vector3.DOWN * 0.23, 1, [_walker.get_rid(), _car.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var ground: float = hit.position.y if not hit.is_empty() else sole
	_boarding_ground[side] = ground - _car.global_position.y
	anchor.origin.y += ground - sole + 0.002
	return anchor


func _move_into_seat() -> void:
	var actor := _walker._avatar
	if _boarding_pose_start.is_empty():
		actor.duck_toward_door(1.0, _boarding_left, _boarding_right)
		_boarding_source = actor.global_transform
		_boarding_pose_start = actor.entry_pose()
		_boarding_pose_finish = _car._driver.entry_pose()
	_sample_cabin_transfer(smoothstep(BOARD_DUCK_COMPLETE, BOARD_SEAT_COMPLETE, _boarding_seconds))


func _sample_cabin_transfer(u: float) -> void:
	var actor := _walker._avatar
	actor.global_transform = _boarding_source.interpolate_with(_car._driver.global_transform, u)
	actor.apply_entry_pose(_boarding_pose_start, _boarding_pose_finish, u)
	var head := _car.to_local(actor._head_pivot.global_position)
	# During the transfer keep the head below the roof line before rising
	# back toward the live seated pose. Offset vanishes at both endpoints.
	# The exit stance is slightly taller than the moving entry stance.
	# Stay tucked until the cap reaches the outer door before standing.
	var dip_weight := smoothstep(0.01, 0.11, u) if _exiting_car else smoothstep(0.08, 0.25, u)
	var roof_dip := sin(PI * u) * (0.19 if _exiting_car else 0.13) * dip_weight
	actor.global_position.y -= roof_dip
	_raise_boarding_shoes(u)
	# Shift focus from the exterior stance toward the moving silhouette,
	# but leave the player's actual chase controller locked until seated.
	var camera: Camera3D = $Camera
	var focus := camera.global_position - camera.global_basis.z * 4.4
	focus = focus.lerp(_car.to_global(head), 0.08)
	camera.look_at(focus)


func _raise_boarding_shoes(progress: float) -> void:
	var actor := _walker._avatar
	for side in 2:
		var ankle := actor._ankles[side].global_transform
		var point := _car.to_local(ankle.origin)
		var floor_blend := 1.0 - smoothstep(1.00, 1.19, absf(point.x))
		var sill := 1.0 - smoothstep(0.07, 0.26, absf(absf(point.x) - 0.82))
		var pad := -0.132 + 0.030 * sill
		var height := lerpf(point.y, maxf(point.y, pad), floor_blend)
		var settle := smoothstep(0.94, 1.0, progress)
		height = lerpf(height, point.y, settle)
		var forward := lerpf(point.z, minf(point.z, 0.115), floor_blend)
		var front := -ankle.basis.z
		front.y = 0.0
		var flat := Basis.looking_at(front.normalized())
		ankle.basis = ankle.basis.orthonormalized().slerp(flat, floor_blend * (1.0 - settle))
		# Maintain clearance for the actual model (including the sole or
		# toe dipping as the foot rotates), not just the ankle joint.
		var shoe: MeshInstance3D = actor._ankles[side].get_node("StreetShoe")
		var shoe_basis := ankle.basis.scaled(Vector3.ONE * actor.global_basis.get_scale().x)
		var bounds := shoe.mesh.get_aabb()
		var lowest_corner := INF
		for corner in 8:
			lowest_corner = minf(lowest_corner, (shoe_basis * bounds.get_endpoint(corner)).y)
		var hard_floor := -0.229 if absf(point.x) < 0.89 else _boarding_ground[side]
		height = maxf(height, hard_floor - lowest_corner)
		if height <= point.y + 0.001 and is_equal_approx(forward, point.z):
			continue
		point.y = height
		point.z = forward
		ankle.origin = _car.to_global(point)
		actor.lift_boarding_boot(side, ankle)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode == KEY_E and event.pressed and not event.echo:
		_vehicle_toggle_requested = true
	elif event.is_action_pressed("ui_cancel"):
		_keep_street_shader_variants()
		get_tree().change_scene_to_file("res://Title.tscn")


func _release_street_shader_palette() -> void:
	var tree := get_tree()
	if tree != null and tree.has_meta("depot_shader_palette"):
		tree.remove_meta("depot_shader_palette")


func _keep_street_shader_variants() -> void:
	# Compatibility discards a generated StandardMaterial3D shader when its
	# last material goes away. Keep one existing reference for each Depot
	# finish family while the title is open, but do not use it to draw again.
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return
	var palette: Array[StandardMaterial3D] = []
	var candidates: Array[Material] = [_asphalt]
	for part: GeometryInstance3D in [
			get_node_or_null("AsphaltRepairs") as GeometryInstance3D,
			_walker.find_child("RightIris", true, false) as GeometryInstance3D,
			_walker.find_child("LipContour", true, false) as GeometryInstance3D,
			_car.get_node_or_null("SurveyWheelFenders") as GeometryInstance3D,
			_car.get_node_or_null("CabinPane1") as GeometryInstance3D,
			_car.get_node_or_null("SurveyBodyShell") as GeometryInstance3D]:
		if part != null:
			candidates.append(part.material_override)
	for candidate: Material in candidates:
		var material := candidate as StandardMaterial3D
		if material == null or material.next_pass != null or palette.has(material):
			continue
		var pixels := 0
		for slot: int in BaseMaterial3D.TEXTURE_MAX:
			var texture := material.get_texture(slot)
			if texture != null:
				pixels += texture.get_width() * texture.get_height()
		# Large future art assets may opt out; their lifecycle is independent.
		if pixels <= 4096:
			palette.append(material)
	get_tree().set_meta("depot_shader_palette", palette)


func _setup_light() -> void:
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#a1a8a0")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#aab5ae")
	environment.ambient_light_energy = 0.56
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_depth_begin = 23.0
	environment.fog_depth_end = 89.0
	environment.fog_density = 0.85
	environment.fog_light_color = Color("#a1a8a0")
	world_environment.environment = environment
	add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-29, -39, 0)
	sun.light_color = Color("#f3ddba")
	sun.light_energy = 0.92
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 55.0
	add_child(sun)

	# Two soft sky fills cover both legs of the sidewalk without adding shadows.
	# Offset their azimuths so a face still has shape rather than flat front light.
	var sky_fill := Node3D.new()
	sky_fill.name = "CastSkyBounce"
	add_child(sky_fill)
	for azimuth in [32.0, 212.0]:
		var bounce := DirectionalLight3D.new()
		bounce.rotation_degrees = Vector3(-36, azimuth, 0)
		bounce.light_color = Color("#dce4ef")
		bounce.light_energy = 0.14
		bounce.light_specular = 0.0
		bounce.shadow_enabled = false
		bounce.light_cull_mask = StreetHuman.SKY_BOUNCE_LAYER
		sky_fill.add_child(bounce)


func _surface(color: Color, grain: float = 0.0, scale: float = 1.0, triplanar: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.94
	if grain > 0.0:
		material.albedo_texture = _grain_texture(grain)
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		if triplanar:
			material.uv1_triplanar = true
			material.uv1_scale = Vector3.ONE / maxf(1.0, scale / 16.0)
	return material


func _grain_texture(grain: float) -> ImageTexture:
	var key := roundi(grain * 1000.0)
	if _grain_textures.has(key):
		return _grain_textures[key]
	var image := _grain_image(grain)
	var tex := ImageTexture.create_from_image(image)
	_grain_textures[key] = tex
	return tex


func _grain_image(grain: float) -> Image:
	if _grain_mip_bytes.has(grain):
		return Image.create_from_data(GRAIN_SIZE, GRAIN_SIZE, true, Image.FORMAT_RGB8, _grain_mip_bytes[grain])
	if _raw_grain == null:
		var index := GRAIN_STOCK.find(grain)
		if index >= 0:
			if not _grain_bank_attempted:
				_grain_bank_attempted = true
				_grain_preset = _read_grain_preset(GRAIN_BANK_PATH)
			if not _grain_preset.is_empty():
				var offset := index * GRAIN_CHAIN_SIZE
				var bytes := _grain_preset.slice(offset, offset + GRAIN_CHAIN_SIZE)
				_remember_grain(grain, bytes)
				return Image.create_from_data(GRAIN_SIZE, GRAIN_SIZE, true, Image.FORMAT_RGB8, bytes)
	if _raw_grain == null:
		var noise := FastNoiseLite.new()
		noise.seed = 149
		noise.frequency = 0.25
		_raw_grain = noise.get_seamless_image(GRAIN_SIZE, GRAIN_SIZE)
	var image: Image
	if _raw_grain.get_format() == Image.FORMAT_L8:
		if _grain_ramp == null:
			_raw_grain_bytes = _raw_grain.get_data()
			var ramp := PackedByteArray()
			ramp.resize(256)
			for i in 256:
				ramp[i] = i
			_grain_ramp = Image.create_from_data(256, 1, false, Image.FORMAT_L8, ramp)
		# Match the original Image.get/set_pixel conversions for every source tone.
		var palette := Image.create_empty(256, 1, false, Image.FORMAT_RGB8)
		for x in 256:
			var v := lerpf(1.0 - grain, 1.0, _grain_ramp.get_pixel(x, 0).r)
			palette.set_pixel(x, 0, Color(v, v, v))
		var colors := palette.get_data()
		var gray := PackedByteArray()
		gray.resize(_raw_grain_bytes.size())
		for i in gray.size():
			gray[i] = colors[3 * _raw_grain_bytes[i]]
		image = Image.create_from_data(GRAIN_SIZE, GRAIN_SIZE, false, Image.FORMAT_L8, gray)
		image.convert(Image.FORMAT_RGB8)
	else:
		image = Image.create_empty(GRAIN_SIZE, GRAIN_SIZE, false, Image.FORMAT_RGB8)
		for y in GRAIN_SIZE:
			for x in GRAIN_SIZE:
				var t := _raw_grain.get_pixel(x, y).r
				var v := lerpf(1.0 - grain, 1.0, t)
				image.set_pixel(x, y, Color(v, v, v))
	image.generate_mipmaps()
	_remember_grain(grain, image.get_data())
	return image


static func _remember_grain(grain: float, mip_chain: PackedByteArray) -> void:
	if _grain_mip_bytes.size() >= GRAIN_CACHE_LIMIT:
		_grain_mip_bytes.erase(_grain_mip_bytes.keys()[0])
	_grain_mip_bytes[grain] = mip_chain


static func _read_grain_preset(path: String) -> PackedByteArray:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != GRAIN_BANK_PACKED_SIZE:
		return PackedByteArray()
	var packed := file.get_buffer(GRAIN_BANK_PACKED_SIZE)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(packed)
	if digest.finish().hex_encode() != GRAIN_BANK_SHA256:
		return PackedByteArray()
	var raw := packed.decompress(GRAIN_BANK_RAW_SIZE, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != GRAIN_BANK_RAW_SIZE:
		return PackedByteArray()
	return raw


func _begin_building_batch() -> void:
	_batch_buckets.clear()
	_batch_active = true


func _box_xform(xform: Transform3D, size: Vector3, material: StandardMaterial3D,
		cast_shadow: bool = true, tex_scale: float = 1.0) -> void:
	var upper := xform.origin.y - size.y * 0.5 >= 1.84
	var key := "%d:%s:%s" % [material.get_instance_id(), cast_shadow, upper]
	if not _batch_buckets.has(key):
		_batch_buckets[key] = {"boxes": [], "mat": material, "shadow": cast_shadow}
	var boxes: Array = _batch_buckets[key]["boxes"]
	boxes.append([xform, size, 1.0 / maxf(1.0, tex_scale / 16.0)])


func _box_batched(parent: Node3D, center: Vector3, size: Vector3,
		material: StandardMaterial3D, solid: bool = false,
		cast_shadow: bool = true, tex_scale: float = 1.0) -> void:
	_box_xform(Transform3D(Basis.IDENTITY, center), size, material, cast_shadow, tex_scale)
	if solid:
		var body := StaticBody3D.new()
		body.position = center
		parent.add_child(body)
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		body.add_child(collision)


func _flush_building_batch(building: Node3D) -> void:
	_batch_active = false
	for key in _batch_buckets:
		var bucket: Dictionary = _batch_buckets[key]
		var geometry := MeshInstance3D.new()
		geometry.mesh = _frontage_mesh(bucket["boxes"])
		geometry.material_override = bucket["mat"]
		if not bucket["shadow"]:
			geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		building.add_child(geometry)
	_batch_buckets.clear()



func _load_frontage_preset() -> void:
	if _frontage_preset_attempted:
		return
	_frontage_preset_attempted = true
	var file := FileAccess.open(FRONTAGE_PRESET_PATH, FileAccess.READ)
	if file != null and file.get_length() <= FRONTAGE_SAMPLE_BYTES:
		_frontage_preset = _decode_frontage_preset(file.get_buffer(file.get_length()))


static func _frontage_payload_digest(payload: PackedByteArray) -> PackedByteArray:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(payload)
	return hash.finish()


static func _decode_frontage_preset(encoded: PackedByteArray) -> Dictionary:
	# Verify the small bundled payload before decompressing. If absent or
	# invalid, exact procedural generation remains the fallback.
	if encoded.size() <= FRONTAGE_PRESET_HEADER or encoded.size() > FRONTAGE_SAMPLE_BYTES:
		return {}
	if encoded.slice(0, 4).get_string_from_ascii() != "GSF1":
		return {}
	var raw_size := encoded.decode_u32(4)
	if raw_size == 0 or raw_size > FRONTAGE_SAMPLE_BYTES:
		return {}
	var payload := encoded.slice(FRONTAGE_PRESET_HEADER)
	if _frontage_payload_digest(payload) != encoded.slice(8, FRONTAGE_PRESET_HEADER):
		return {}
	var raw := payload.decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != raw_size:
		return {}
	var decoded: Variant = bytes_to_var(raw)
	if not decoded is Dictionary or decoded.size() > FRONTAGE_BATCH_LIMIT:
		return {}
	for boxes: Variant in decoded:
		var samples: Variant = decoded[boxes]
		if not boxes is Array or not samples is Array or samples.size() != Mesh.ARRAY_MAX:
			return {}
		if not samples[Mesh.ARRAY_VERTEX] is PackedVector3Array or not samples[Mesh.ARRAY_INDEX] is PackedInt32Array:
			return {}
	return decoded


func _frontage_mesh(boxes: Array) -> ArrayMesh:
	if _frontage_meshes.has(boxes):
		return _frontage_meshes[boxes]["mesh"]
	var arrays: Array = _frontage_preset[boxes] if _frontage_preset.has(boxes) else _indexed_frontage_boxes(boxes)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var bytes: int = (arrays[Mesh.ARRAY_VERTEX].size() + arrays[Mesh.ARRAY_NORMAL].size()) * 12 \
		+ arrays[Mesh.ARRAY_TEX_UV].size() * 8 + arrays[Mesh.ARRAY_INDEX].size() * 4
	if bytes > FRONTAGE_SAMPLE_BYTES:
		return mesh
	while _frontage_meshes.size() >= FRONTAGE_BATCH_LIMIT or _frontage_bytes + bytes > FRONTAGE_SAMPLE_BYTES:
		var oldest: Array = _frontage_meshes.keys()[0]
		_frontage_bytes -= _frontage_meshes[oldest]["bytes"]
		_frontage_meshes.erase(oldest)
	_frontage_meshes[boxes] = {"mesh": mesh, "bytes": bytes}
	_frontage_bytes += bytes
	return mesh


func _indexed_frontage_boxes(boxes: Array) -> Array:
	var used: Dictionary[Vector3, bool] = {}
	var points := PackedVector3Array()
	for box in boxes:
		var xf: Transform3D = box[0]
		var h: Vector3 = box[1] * 0.5
		if not h.is_finite() or not absf(xf.basis.determinant()) > 0.0001:
			return _reference_box_arrays(boxes)
		for corner in 8:
			var p := xf * Vector3(h.x if corner & 1 else -h.x,
				h.y if corner & 2 else -h.y, h.z if corner & 4 else -h.z)
			if not p.is_finite() or used.has(p):
				# Exact SurfaceTool welding for touching or degenerate boxes.
				return _reference_box_arrays(boxes)
			used[p] = true
			points.append(p)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	vertices.resize(boxes.size() * 24)
	normals.resize(vertices.size())
	uvs.resize(vertices.size())
	indices.resize(boxes.size() * 36)
	for box_id in boxes.size():
		var box: Array = boxes[box_id]
		var xf: Transform3D = box[0]
		var scale: float = box[2]
		for face_id in 6:
			var n: Vector3 = xf.basis * FRONTAGE_FACE_NORMALS[face_id]
			var side := absf(n.x) > 0.7
			var front := absf(n.z) > 0.7
			var verts := box_id * 24 + face_id * 4
			var tris := box_id * 36 + face_id * 6
			for corner in 4:
				var pos := points[box_id * 8 + FRONTAGE_FACE_CORNERS[face_id][corner]]
				vertices[verts + corner] = pos
				normals[verts + corner] = n
				uvs[verts + corner] = (Vector2(pos.z, pos.y) if side else (Vector2(pos.x, pos.y)
					if front else Vector2(pos.x, pos.z))) * scale
			indices[tris] = verts
			indices[tris + 1] = verts + 1
			indices[tris + 2] = verts + 2
			indices[tris + 3] = verts
			indices[tris + 4] = verts + 3
			indices[tris + 5] = verts + 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


func _reference_box_arrays(boxes: Array) -> Array:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for box in boxes:
		_append_box_surface(builder, box[0], box[1], box[2])
	builder.index()
	var arrays := builder.commit_to_arrays()
	return arrays


func _uv_box(parent: Node3D, center: Vector3, size: Vector3,
		material: StandardMaterial3D, solid: bool = false, tex_scale: float = 1.0) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box_surface(st, Transform3D.IDENTITY, size, 1.0 / maxf(1.0, tex_scale / 16.0))
	st.index()
	var geometry := MeshInstance3D.new()
	geometry.mesh = st.commit()
	geometry.material_override = material
	geometry.position = center
	parent.add_child(geometry)
	if solid:
		var body := StaticBody3D.new()
		body.position = center
		parent.add_child(body)
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		body.add_child(collision)
	return geometry


func _append_box_surface(st: SurfaceTool, xform: Transform3D, size: Vector3, uv_scale: float) -> void:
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
		var n: Vector3 = xform.basis * (face[4] as Vector3)
		st.set_normal(n)
		# Godot treats clockwise triangles as front-facing.
		for idx in [0, 2, 1, 0, 3, 2]:
			var p: Vector3 = xform * (face[idx] as Vector3)
			var uv := Vector2(p.x, p.z)
			if absf(n.x) > 0.7:
				uv = Vector2(p.z, p.y)
			elif absf(n.z) > 0.7:
				uv = Vector2(p.x, p.y)
			st.set_uv(uv * uv_scale)
			st.add_vertex(p)


func _box(parent: Node3D, center: Vector3, size: Vector3,
		material: StandardMaterial3D, solid: bool = false) -> MeshInstance3D:
	var geometry := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	geometry.mesh = mesh
	geometry.material_override = material
	geometry.position = center
	parent.add_child(geometry)
	if solid:
		var body := StaticBody3D.new()
		body.position = center
		parent.add_child(body)
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		body.add_child(collision)
	return geometry
