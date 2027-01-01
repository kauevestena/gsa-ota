extends Node3D
## Original low-poly street character. Geometry is in metres, with -Z forward.
## Tapered cross-sections retain a PS2-era silhouette without cube limbs.

const Wardrobe = preload("res://street/street_wardrobe.gd")
const Footwear = preload("res://street/street_footwear.gd")
const FaceSkinProbe = preload("res://street/face_skin_probe.gd")
const Face = preload("res://street/street_face.gd")
const Ear = preload("res://street/street_ear.gd")
const HeadwearBank = preload("res://street/street_headwear_bank.gd")
const MOUTH_FIT_BOTTOM := 0.012
const MOUTH_FIT_TOP := 0.045
const DOCK_STUBBLE_POINTS := [Vector3(-0.021, 0.036, 0), Vector3(-0.008, 0.039, 0),
	Vector3(0.008, 0.039, 0), Vector3(0.021, 0.035, 0)]
const DOCK_STUBBLE_WIDTH := 0.006
const DOCK_STUBBLE_OFFSET := 0.0011
const TorsoGeometryBank = preload("res://street/street_torso_bank.gd")
# Keep the ordinary visibility layer as well as the street sky-bounce layer.
const SKY_BOUNCE_LAYER := 1 << 1
# Six original adult casting profiles. (Overall width, face length, jaw
# width, nose projection); these are deliberately independent of skin tone.
const HEADS := [
	Vector4(1.00, 1.00, 1.00, 1.00),
	Vector4(1.02, 0.95, 1.13, 1.06),
	Vector4(0.95, 1.05, 0.94, 0.92),
	Vector4(1.05, 0.98, 1.17, 1.12),
	Vector4(0.95, 1.07, 0.92, 1.08),
	Vector4(0.98, 1.01, 0.81, 0.86),
]

# Shoulder span, waist, hip width, and chest depth, independent of face or color.
# These are mesh dimensions only: no collider, stride length, or speed changes.
const BODY_PROFILES := [
	Vector4(1.07, 0.96, 1.00, 1.03), Vector4(1.12, 1.12, 1.07, 1.14),
	Vector4(0.88, 0.85, 0.94, 0.92), Vector4(1.26, 1.19, 1.13, 1.21),
	Vector4(0.98, 0.88, 0.89, 0.95), Vector4(0.94, 1.02, 1.15, 1.08),
]

# Per resident: forward lean, chest twist, left and right arm swing.
# Keep the work jacket's existing measured narrow-sidewalk envelope.
const WALK_STYLES := [
	Vector4(0.000, 1.00, 1.00, 1.00), # Work jacket: relaxed.
	Vector4(0.070, 0.64, 0.32, 0.98), # Commuter: one arm near the strap.
	Vector4(0.037, 1.28, 1.25, 1.25), # Dock worker: broad counter-swing.
	Vector4(0.099, 0.91, 1.10, 1.18), # Track jacket: inclined, bent elbows.
	Vector4(-0.026, 0.72, 0.73, 0.84), # Quilted vest: upright, small swing.
]
const WALK_WEIGHT_SHIFT := [0.92, 0.76, 1.16, 0.98, 0.70]
const WALK_HIP_TURN := [0.070, 0.086, 0.118, 0.102, 0.059]
const ROUTE_WALK_CYCLE_METRES := [1.070, 1.075, 1.000, 1.105, 1.085]
# (Swing lift metres, toe roll radians, bias of the swing peak.) Keep
# distinct resident swing styles while sharing the same stance geometry.
const RESIDENT_SWING := [
	Vector3(0.091, 0.105, -0.16), Vector3(0.100, 0.125, 0.13),
	Vector3(0.123, 0.156, 0.04), Vector3(0.113, 0.142, 0.11),
	Vector3(0.102, 0.121, -0.08),
]
const WALK_ELBOW_BIAS := [
	Vector2.ZERO, Vector2(0.34, 0.012), Vector2(0.028, 0.034),
	Vector2(0.17, 0.19), Vector2(0.065, 0.056),
]

const THIGH := 0.424
const SHIN := 0.385
const SOLE_HEIGHT := 0.068
const HIP_HEIGHT := 0.884
const STANCE_FRACTION := 0.55
const ROUTE_ENDPOINT_PHASE := (STANCE_FRACTION - 0.5) * 0.5
const ROUTE_SHORT_CYCLES := 0.65
const ROUTE_END_RATIO := 0.86
const JOG_CYCLE_METRES := 2.36
const JOG_STANCE := 0.31
const UPPER_ARM := 0.266
const DOCK_TEE_CUFF := -0.190
const WHEEL_PALM := Vector3(0.0, -0.276, -0.018)
const COMMUTER_STRAP_REACH := Vector3(-0.016, 1.234, -0.158)

# Only raw indexed headwear data is retained, never RIDs, node state, poses
# or material instances. The caps have two fixed authorship variants.
const HAIR_SHELL_LIMIT := 4
static var _cap_surface_samples: Dictionary[StringName, Array] = {}
static var _hair_shell_samples: Dictionary = {}
static var _close_crop_points := PackedVector3Array()
static var _hair_maps: Dictionary[int, ImageTexture] = {}

var jacket := Color("#59624f")
var trousers := Color("#3a454c")
var skin := Color("#a67f61")
var hair := Color("#392f2b")
var variant := 0
var surveyor := false
# Only the playable Street walker uses the independent distal hand pose.
var player_jog_hands := false
const JOG_KNUCKLE_Y := -0.555
const JOG_FINGER_BONE := 3
var _jog_finger_weight := 0.0
var outfit_id := ""
var face_id := -1
var headwear_id := ""
var _blink_clock := 0.0
var _blink_closure := 0.0
var _eye_marks: Array[MeshInstance3D] = []
var _irises: Array[MeshInstance3D] = []
var _iris_meshes: Array[ArrayMesh] = []
var _eye_step := 0
const EYE_STEPS := 2
const BROW_STEPS := 3
# Retain only CPU surface arrays for the authored blink and brow ribbons.
# Each actor and each pose still gets its own rendering resource.
const FACE_STROKE_LIMIT := 6
static var _face_strokes: Array[Dictionary] = []
# Keep exact bind surfaces only; per-actor mesh and pose state are still fresh.
const BROW_STROKE_BANK_PATH := "res://street/brow_strokes.zst"
const BROW_STROKE_BANK_RAW_SIZE := 202872
const BROW_STROKE_BANK_PACKED_SIZE := 25809
const BROW_STROKE_BANK_SHA256 := "862a55465a023e037a81c6b17c74c825435f953cceb6e78f447da01200a77c71"
static var _brow_bank_checked := false
static var _brow_stroke_bank: Array = []
# Retain the fitted bind surfaces, never a skeleton or a rendered pose.
const NECK_SURFACE_LIMIT := 8
static var _neck_surfaces: Array[Dictionary] = []
const SMILE_STEPS := 3
# Original fitted lip attributes are reusable, but each head owns its
# actual meshes. The current cast uses 21 distinct neutral/smile ribbons.
const LIP_SAMPLE_LIMIT := 32
static var _lip_samples: Dictionary = {}
const LIP_BANK_PATH := "res://street/lip_poses.zst"
const LIP_BANK_RAW_SIZE := 77748
const LIP_BANK_PACKED_SIZE := 23445
const LIP_BANK_SHA256 := "9d5a059c66bebc03c38974733644f3428095a5540b4a8f77444d6f51d6c316d5"
static var _lip_bank_checked := false
static var _lip_bank: Dictionary = {}
const LID_SAMPLE_LIMIT := 16
const IRIS_SAMPLE_LIMIT := 80
static var _lid_samples: Dictionary = {}
static var _iris_samples: Dictionary = {}
## Preserve the original fit and clips, not render resources or pose state.
const EYE_BANK_PATH := "res://street/eye_samples.zst"
const EYE_BANK_VERSION := "GSA_STREET_EYE_BANK_V2"
const EYE_BANK_RAW_SIZE := 216736
const EYE_BANK_SIZE := 33954
const EYE_BANK_SHA := "727518ca43b2c455328382c62fa79096a4f9ed4d9cda1049cc9293588011c679"
static var _eye_bank_checked := false
static var _eye_bank: Array = []
const ARM_SAMPLE_LIMIT := 12
static var _sleeve_samples: Dictionary = {}
static var _forearm_samples: Dictionary = {}
## Exact CPU surface data only; each actor creates its own skin and mesh.
const ARM_BANK_PATH := "res://street/arm_samples.zst"
const ARM_BANK_RAW_SIZE := 202212
const ARM_BANK_PACKED_SIZE := 15349
const ARM_BANK_SHA256 := "1e11859bba55f8c5a89b1849c64d5e666b22bf407dd31a913b7ccbfb3f0ce8a0"
const ARM_BANK_SLEEVES := [Vector4i(0, 0, 0, 0), Vector4i(1, 0, 0, 0),
	Vector4i(0, 1, 0, 0), Vector4i(0, 0, 1, 0), Vector4i(0, 0, 1, 1)]
const ARM_BANK_FOREARMS := [[false, false, -1.0], [false, false, 1.0],
	[true, false, -1.0], [true, false, 1.0], [false, true, -1.0], [false, true, 1.0]]
static var _arm_bank_checked := false
static var _arm_bank: Array = []
static var _arm_bank_remaining := 0

static var _digit_samples: Dictionary[float, Array] = {}
const TROUSER_SAMPLE_LIMIT := 16
static var _trouser_samples: Dictionary = {}
const TROUSER_BANK_PATH := "res://street/trouser_samples.zst"
const TROUSER_BANK_RAW_SIZE := 78548
const TROUSER_BANK_PACKED_SIZE := 7833
const TROUSER_BANK_SHA256 := "b5b6673b8e571e3bcf8b18fc206fc9d67d704ca43c232bf6f9321b8b212c98d6"
# Two survey surfaces followed by the five unmirrored resident cuts.
const TROUSER_BANK_DRAPE := [0.0, 0.0, 0.0, 1.0, 0.0, 0.52]
static var _trouser_bank_checked := false
static var _trouser_bank: Array = []
static var _trouser_bank_remaining := 0
const RIGID_FORM_SAMPLE_LIMIT := 12
static var _rigid_form_samples: Dictionary = {}
const TORSO_SAMPLE_LIMIT := 12
static var _torso_samples: Dictionary = {}
const GLANCE_BROW_LIFT := [0.0, 0.0042, 0.0060, 0.0050, 0.0037, 0.0048]
var _brows: Array[MeshInstance3D] = []
var _brow_meshes: Array[ArrayMesh] = []
var _brow_steps := PackedInt32Array([0, 0])
var _lips: MeshInstance3D
var _lip_poses: Array[ArrayMesh] = []
var _smile_step := 0
const IRIS_TRAVEL := 0.004
const EYE_YAW_LIMIT := deg_to_rad(27.0)
var _closed_lids: Array[MeshInstance3D] = []
var _eye_line_y := 0.086
const BLINK_SPACING := [4.25, 5.10, 4.63, 5.47, 3.86, 4.92]
# Keep the original initial blink and average cadence. Later closures
# alternate short and long pauses per resident, avoiding a metronome beat.
const RESIDENT_BLINK_PHASES := [
	[1.00, 1.79, 3.06], [1.00, 2.22, 3.15], [1.00, 1.72, 2.91],
	[1.00, 2.17, 2.92], [0.91, 1.85, 3.19], [1.00, 2.14, 3.07],
]
const FIRST_BLINK := [0.84, 1.78, 2.46, 3.09, 0.48, 1.18]

var _body := Node3D.new()
var _head_pivot: Node3D
var _hair_tail: Node3D
var _tail_step := Vector2.ZERO
var _tail_previous_yaw := 0.0
var _tail_heading_ready := false
var _neck_rig: Skeleton3D
var _neck_angles := Vector3.ZERO
var _waist_rig: Skeleton3D
var _leg_rig := Node3D.new()
var _ankles: Array[Node3D] = []
var _display_heel_side := -1
var _display_heel_lift := 0.0
var _shoes: Array[MeshInstance3D] = []
var _display_heel_pants := Quaternion.IDENTITY
var _display_heel_cuff := Quaternion.IDENTITY
var _cut_display: Array[bool] = [false, false]
var _cut_saved_leg: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _cut_saved_pants: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _cut_saved_cuff: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _hips: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _trouser_rigs: Array[Skeleton3D] = []
var _shoulders: Array[Node3D] = []
var _arm_rigs: Array[Skeleton3D] = []
var _wall_roll := Vector2.ZERO
var _wall_original := Vector2.ZERO
var _wall_body_position := Vector3.ZERO
var _wall_body_rotation := Vector3.ZERO
var _wall_body_active := false
var _curve_arm_side := -1
var _curve_arm_neutral := Quaternion.IDENTITY
var _curve_elbow_neutral := Quaternion.IDENTITY
var _shoulder_rest: Array[Transform3D] = []
# The authored rest transforms are captured once at construction.
var _shoulder_home_angles: Array[Vector3] = []
var _arms_reaching := false
var _easy_arm_displayed := false
var _easy_arm_shoulder := Vector3.ZERO
var _easy_arm_elbow := Quaternion.IDENTITY
var _field_display_active := false
var _field_display_shoulder := Transform3D.IDENTITY
var _field_display_angles := Vector3.ZERO
var _field_display_scale := Vector3.ONE
var _field_display_elbow := Quaternion.IDENTITY
var _field_display_head := Vector3.ZERO


var applied_glance_chest := 0.0


var _dock_pail: MeshInstance3D


func _ready() -> void:
	add_child(_body)
	add_child(_leg_rig)
	var top_style := variant % Wardrobe.LOOKS.size()
	outfit_id = "survey vest" if surveyor else Wardrobe.LOOKS[top_style]
	var cloth_tone := Wardrobe.cloth_tone(jacket, top_style, surveyor)
	var cloth := _material(cloth_tone)
	var track := not surveyor and top_style == 3
	var workwear := not surveyor and top_style == 2
	if surveyor:
		cloth.albedo_color = Color.WHITE
		cloth.albedo_texture = Wardrobe.field_sleeve_texture(cloth_tone)
		cloth.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	elif track or workwear:
		cloth.albedo_color = Color.WHITE
		cloth.albedo_texture = Wardrobe.track_sleeve_texture(cloth_tone) if track else Wardrobe.dock_sleeve_texture(cloth_tone)
		cloth.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	elif not surveyor and top_style == 0:
		cloth.albedo_color = Color.WHITE
		cloth.albedo_texture = Wardrobe.coat_sleeve_texture(cloth_tone)
		cloth.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	elif not surveyor and top_style == 1:
		cloth.vertex_color_use_as_albedo = true
		cloth.vertex_color_is_srgb = true
	elif not surveyor and top_style == 4:
		cloth.albedo_color = Color.WHITE
		cloth.albedo_texture = Wardrobe.quilt_sleeve_texture(cloth_tone)
		cloth.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var top := _material(Color.WHITE)
	top.resource_name = outfit_id
	top.albedo_texture = Wardrobe.texture(cloth_tone, top_style, surveyor)
	top.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var pants := _material(trousers)
	var leg_cloth := _material(Color.WHITE)
	leg_cloth.resource_name = "survey cargo" if surveyor else Wardrobe.TROUSER_LOOKS[top_style]
	leg_cloth.albedo_texture = Wardrobe.trouser_texture(trousers, top_style, surveyor,
		skin if track else Color.TRANSPARENT)
	leg_cloth.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	leg_cloth.texture_repeat = true
	var shoe_style := 0 if surveyor else top_style + 1
	var shoes := _material(Color.WHITE)
	shoes.vertex_color_use_as_albedo = true
	shoes.vertex_color_is_srgb = true
	shoes.resource_name = Footwear.LABELS[shoe_style]
	var complexion := _material(skin)
	var hair_mat := _material(hair)
	var collar := _material(cloth_tone.lightened(0.052))
	var profile: Vector4 = BODY_PROFILES[0 if surveyor else variant % 5 + 1]
	# Heavy workwear drapes clear of the hips without changing the body rig.
	var drape := 1.0 if workwear else 0.0
	# A straight chino break is looser than the commuter slacks, lighter than dock canvas.
	var leg_drape := 0.52 if not surveyor and top_style == 4 else drape
	var shoulder_lift := 0.021 * (profile.x - 1.0)
	_waist_rig = _joint_rig(_body, "ClothingRig", "Chest", "Pelvis", 0.0)
	var torso_rings: Array[Vector4] = [
		Vector4(0.891, 0.138 * profile.z + 0.040 * drape, 0.088 * profile.w + 0.029 * drape, 0.012),
		Vector4(0.904, 0.158 * profile.z + 0.026 * drape, 0.107 * profile.w + 0.019 * drape, 0.013),
		Vector4(0.932, 0.160 * profile.z + 0.019 * drape, 0.109 * profile.w + 0.016 * drape, 0.011),
		Vector4(0.975, 0.155 * lerpf(profile.z, profile.y, 0.54) + 0.014 * drape, 0.104 * profile.w + 0.012 * drape, 0.008),
		Vector4(1.035, 0.157 * profile.y + 0.009 * drape, 0.103 * profile.w + 0.007 * drape, 0.006),
		Vector4(1.160, 0.164 * lerpf(profile.y, profile.x, 0.43), 0.110 * profile.w, -0.005),
		Vector4(1.317, 0.185 * profile.x, 0.119 * profile.w, -0.008),
		Vector4(1.363, 0.191 * profile.x, 0.111 * profile.w, -0.004),
		# Keep breadth over the sleeve before rolling into the trapezius and collar.
		Vector4(1.416 + shoulder_lift, 0.177 * profile.x, 0.096 * profile.w, 0.005),
		Vector4(1.443 + shoulder_lift, 0.151 * profile.x, 0.081 * profile.w, 0.010),
		Vector4(1.461 + shoulder_lift * 0.5, 0.113 * profile.x, 0.072 * profile.w, 0.008),
		Vector4(1.480, 0.075, 0.065, 0.003)]
	var torso_weights := PackedFloat32Array([1.0, 1.0, 0.86, 0.48, 0.12, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	if surveyor:
		_insert_vest_rows(torso_rings, torso_weights)
	elif top_style == 4:
		torso_weights = _shape_quilt_panels(torso_rings, torso_weights)
	elif track:
		_shape_track_shell(torso_rings)
	elif workwear:
		_shape_dock_tee(torso_rings)
	var coat := not surveyor and top_style == 0
	var atlas_rows := PackedFloat32Array()
	if coat:
		# Retain the collar, pocket and hem UVs while extending the fabric.
		for ring in torso_rings:
			atlas_rows.append(ring.x)
		_shape_chore_coat(torso_rings)
	var relief := _vest_relief if surveyor else (_work_collar_relief if coat else Callable())
	if not surveyor and top_style == 1:
		relief = _commuter_hood_relief
	var torso := _torso_form(top, torso_rings, torso_weights, relief, atlas_rows, top_style)
	var lower_bound := 0.748 if coat else 0.82
	_attach_cloth(torso, _waist_rig, "StreetTorso",
		AABB(Vector3(-0.28, lower_bound, -0.22), Vector3(0.56, 1.52 - lower_bound, 0.44)))
	if not surveyor and top_style == 1:
		_commuter_satchel()
	var hips := _form(_leg_rig, Vector3.ZERO, [
		Vector4(0.857, 0.127 * profile.z, 0.082 * profile.w, 0.009),
		Vector4(0.902, 0.148 * profile.z, 0.097 * profile.w, 0.013),
		Vector4(0.945, 0.141 * profile.z, 0.090 * profile.w, 0.009),
		Vector4(0.954, 0.121 * profile.z, 0.071 * profile.w, 0.006)], pants, 12)
	hips.name = "StreetWaist"
	_head(hair_mat)
	_neckline(collar, complexion, profile.x)

	for side: float in [-1.0, 1.0]:
		# Sleeves attach inside the shoulder contour at every breadth.
		var shoulder := _pivot(_body, Vector3(side * 0.167 * profile.x, 1.357, -0.001))
		shoulder.rotation.z = side * lerpf(0.137, 0.100, inverse_lerp(0.88, 1.26, profile.x))
		shoulder.scale = Vector3(lerpf(0.94, 1.09, inverse_lerp(0.88, 1.26, profile.x)),
			1.0, lerpf(0.97, 1.07, inverse_lerp(0.92, 1.21, profile.w)))
		_shoulder_rest.append(shoulder.transform)
		_shoulder_home_angles.append(_shoulder_rest[-1].basis.orthonormalized().get_euler())
		_arm_rigs.append(_clothed_arm(shoulder, cloth, complexion, side, track))
		var hip := _pivot(_leg_rig, Vector3(side * 0.083 * profile.z, HIP_HEIGHT, 0.006))
		_trouser_rigs.append(_trouser_leg(hip, leg_cloth, side < 0.0, Footwear.CUTS[shoe_style].z, leg_drape))
		var knee := _pivot(hip, Vector3(0, -THIGH, 0))
		var ankle := _pivot(knee, Vector3(0, -SHIN, 0))
		var shoe := MeshInstance3D.new()
		shoe.name = "StreetShoe"
		shoe.mesh = Footwear.mesh(shoe_style, side, SOLE_HEIGHT)
		shoe.material_override = shoes
		ankle.add_child(shoe)
		_shoes.append(shoe)
		_hips.append(hip)
		_knees.append(knee)
		_ankles.append(ankle)
		_shoulders.append(shoulder)
	if not surveyor and outfit_id == "dock worker":
		_dock_pail = _make_dock_pail()
		add_child(_dock_pail)
		_update_dock_pail()
	for piece: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		piece.layers |= SKY_BOUNCE_LAYER
		if piece.get_meta("painted_on_skin", false) or \
				(piece.get_parent() == _head_pivot and piece.name != "FaceSkin"):
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_blink_clock += delta
	_pose_eyelids(_blink_at(_blink_clock))
	if _hair_tail != null:
		_update_hair_tail(delta)
	if _dock_pail != null:
		_update_dock_pail()



func _update_dock_pail() -> void:
	# Bone-local palm point. The original right hand stays free to yield;
	# a hinged handle lets the pail hang upright while the left arm swings.
	var hand := _arm_rigs[0]
	var grip := hand.to_global(hand.get_bone_pose(1) * Vector3(0.006, -0.286, -0.017))
	var facing := global_basis.orthonormalized()
	var yaw := Basis(Vector3.UP, atan2(facing.z.x, facing.z.z))
	_dock_pail.global_transform = Transform3D(yaw.scaled(Vector3.ONE * scale.x), grip)


func _make_dock_pail() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := Vector3(-0.016, -0.145, 0.0)
	var color := Color("#58716b")
	var lid := Color("#9cae99")
	var rim := Color("#3f514d")
	_pail_box(st, base, Vector3(0.096, 0.126, 0.170), color)
	_pail_box(st, Vector3(-0.016, -0.081, 0.0), Vector3(0.105, 0.014, 0.177), lid)
	_pail_box(st, Vector3(-0.016, -0.204, 0.0), Vector3(0.099, 0.009, 0.172), rim)
	for tip in [-0.037, 0.037]:
		_pail_box(st, Vector3(0.0, -0.040, tip), Vector3(0.012, 0.072, 0.013), rim)
	_pail_box(st, Vector3(0.0, -0.004, 0.0), Vector3(0.014, 0.013, 0.076), Color("#514f41"))
	st.index()
	var part := MeshInstance3D.new()
	part.name = "DockLunchPail"
	part.mesh = st.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.79
	part.material_override = material
	return part


func _pail_box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var half := size * 0.5
	for axis in range(3):
		var a := (axis + 1) % 3
		var b := (axis + 2) % 3
		for side in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var pts: Array[Vector3] = []
			for uv in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p := center
				p[axis] += side * half[axis]
				p[a] += uv.x * half[a]
				p[b] += uv.y * half[b]
				pts.append(p)
			var ids := [0, 2, 1, 0, 3, 2] if side > 0.0 else [0, 1, 2, 0, 2, 3]
			for k in ids:
				st.set_normal(n)
				st.set_color(color)
				st.add_vertex(pts[k])


func _update_hair_tail(delta: float) -> void:
	var forward := _head_pivot.global_basis.z
	var yaw := atan2(forward.x, forward.z)
	var turn_speed := 0.0
	if _tail_heading_ready and delta > 0.001:
		turn_speed = angle_difference(_tail_previous_yaw, yaw) / delta
	_tail_previous_yaw = yaw
	_tail_heading_ready = true
	var pitch := _tail_step.x
	var roll := clampf(_tail_step.y - turn_speed * 0.045, -0.24, 0.24)
	# Ease the free length without translating the tie (or swinging into
	# the neck). The crown and band stay rigidly attached to the head.
	var damping := 1.0 - exp(-11.0 * delta)
	_hair_tail.rotation.x = lerpf(_hair_tail.rotation.x, pitch, damping)
	_hair_tail.rotation.z = lerpf(_hair_tail.rotation.z, roll, damping)



func _blink_at(seconds: float) -> float:
	var spacing: float = BLINK_SPACING[face_id]
	var offset: float = seconds - FIRST_BLINK[face_id]
	var pulse := fposmod(offset, spacing)
	if not surveyor and offset >= 0.0:
		var phase := fposmod(offset, 4.0 * spacing)
		var shape: Array = RESIDENT_BLINK_PHASES[face_id]
		var late: float = shape[2] * spacing
		var middle: float = shape[1] * spacing
		var first: float = shape[0] * spacing
		if phase >= late:
			pulse = phase - late
		elif phase >= middle:
			pulse = phase - middle
		elif phase >= first:
			pulse = phase - first
		else:
			pulse = phase
	if pulse < 0.066:
		return smoothstep(0.0, 0.066, pulse)
	if pulse <= 0.082:
		return 1.0
	return 1.0 - smoothstep(0.082, 0.198, pulse)


func _pose_eyelids(closure: float) -> void:
	if is_equal_approx(closure, _blink_closure):
		return
	_blink_closure = closure
	# Collapse the fitted paint toward the lower lid, then reveal a dark
	# skin crease at full closure. Keep the cheek, brows and gaze unchanged.
	var aperture := lerpf(1.0, 0.12, closure)
	var pivot := _eye_line_y - 0.0015
	for mark in _eye_marks:
		mark.scale.y = aperture
		mark.position.y = pivot * (1.0 - aperture)
		mark.visible = closure < 0.92
	for lid in _closed_lids:
		lid.visible = closure >= 0.92


func _clothed_arm(shoulder: Node3D, cloth: Material, complexion: Material, side: float, track: bool) -> Skeleton3D:
	var rig := _joint_rig(shoulder, "SleeveRig", "UpperArm", "Forearm", UPPER_ARM)
	rig.add_bone("ShoulderSeam")
	if player_jog_hands:
		rig.add_bone("FingerCurl")
		rig.set_bone_parent(JOG_FINGER_BONE, 1)
		rig.set_bone_rest(JOG_FINGER_BONE,
			Transform3D(Basis.IDENTITY, Vector3(0.0, JOG_KNUCKLE_Y + UPPER_ARM, 0.0)))
		rig.reset_bone_pose(JOG_FINGER_BONE)
	var short := not surveyor and variant == 2
	# A working coat has one sleeve pushed back away from the palm.
	var rolled := surveyor or variant == 4 or (outfit_id == "work jacket" and side < 0.0)

	var sleeve_key := Vector4i(int(short), int(rolled), int(track), int(track and side < 0.0))
	if not _sleeve_samples.has(sleeve_key):
		var samples := _take_arm_bank(0, ARM_BANK_SLEEVES.find(sleeve_key))
		if samples.is_empty():
			samples = _sleeve_arrays(short, rolled, track, track and side < 0.0)
		_keep_arm_samples(_sleeve_samples, sleeve_key, samples)
	var sleeve_arrays: Array = _sleeve_samples[sleeve_key]
	if not surveyor and outfit_id == "crossbody commuter":
		if _commuter_sleeve_cache.is_empty():
			_commuter_sleeve_cache = _commuter_sleeve_pigment(sleeve_arrays)
		sleeve_arrays = _commuter_sleeve_cache
	if surveyor and rolled and not short and not track:
		if not _field_shoulder_cache.has(side):
			_field_shoulder_cache[side] = _field_shoulder_join(sleeve_arrays, side)
		sleeve_arrays = _field_shoulder_cache[side]
	var sleeve := _sampled_cloth_form(shoulder, cloth, sleeve_arrays)
	_attach_cloth(sleeve, rig, "Sleeve", AABB(Vector3(-0.13, -0.62, -0.40), Vector3(0.26, 0.78, 0.57)))
	var skin_key := [short, rolled, side]
	if not _forearm_samples.has(skin_key):
		var samples := _take_arm_bank(1, ARM_BANK_FOREARMS.find(skin_key))
		if samples.is_empty():
			samples = _forearm_arrays(short, rolled, side)
		_keep_arm_samples(_forearm_samples, skin_key, samples)
	var skin_samples: Array = _forearm_samples[skin_key]
	if player_jog_hands:
		skin_samples = _jog_finger_weights(skin_samples)
	var skin_material := complexion
	if not surveyor and outfit_id == "dock worker":
		skin_samples = _dock_glove_samples(skin_samples, side)
		var glove_skin := complexion.duplicate() as StandardMaterial3D
		glove_skin.vertex_color_use_as_albedo = true
		glove_skin.vertex_color_is_srgb = true
		skin_material = glove_skin
	elif not surveyor and outfit_id == "work jacket":
		# Bare-hand diffuse shading on the older work-coat resident.
		if not _work_hand_cache.has(skin_key):
			_work_hand_cache[skin_key] = _work_hand_pigment(skin_samples, side)
		skin_samples = _work_hand_cache[skin_key]
		var hand_skin := complexion.duplicate() as StandardMaterial3D
		hand_skin.vertex_color_use_as_albedo = true
		hand_skin.vertex_color_is_srgb = true
		skin_material = hand_skin
	elif not surveyor and outfit_id == "crossbody commuter":
		if not _commuter_hand_cache.has(skin_key):
			_commuter_hand_cache[skin_key] = _commuter_relaxed_hand(_commuter_hand_pigment(skin_samples, side), side)
		skin_samples = _commuter_hand_cache[skin_key]
		var hand_skin := complexion.duplicate() as StandardMaterial3D
		hand_skin.vertex_color_use_as_albedo = true
		hand_skin.vertex_color_is_srgb = true
		skin_material = hand_skin
	elif not surveyor and outfit_id == "quilted vest":
		# The relaxed resident curls her distal fingers slightly toward the
		# palm. No joint or wrist posture changes; the stock bank remains exact.
		if not _quilt_hand_cache.has(skin_key):
			_quilt_hand_cache[skin_key] = _quilt_relaxed_hand(skin_samples, side)
		skin_samples = _quilt_hand_cache[skin_key]
	elif track:
		if not _track_hand_cache.has(skin_key):
			_track_hand_cache[skin_key] = _track_relaxed_hand(_track_hand_pigment(skin_samples, side), side)
		skin_samples = _track_hand_cache[skin_key]
		var hand_skin := complexion.duplicate() as StandardMaterial3D
		hand_skin.vertex_color_use_as_albedo = true
		hand_skin.vertex_color_is_srgb = true
		skin_material = hand_skin
	var skin_mesh := _sampled_cloth_form(shoulder, skin_material, skin_samples)
	_attach_cloth(skin_mesh, rig, "ForearmAndHand", AABB(Vector3(-0.08, -0.64, -0.49), Vector3(0.16, 0.74, 0.59)))
	return rig


# The surveyor's vest sits over the field shirt. Extend only the inboard
# proximal sleeve cap under that vest opening so it reads as connected
# fabric, not an exposed circular arm joint. The outward silhouette,
# cuff, skin, skinning influences, original triangles and UVs stay fixed.
static var _field_shoulder_cache: Dictionary = {}
static func _field_shoulder_join(stock: Array, side: float) -> Array:
	var result := stock.duplicate()
	var vertices: PackedVector3Array = stock[Mesh.ARRAY_VERTEX].duplicate()
	var normals: PackedVector3Array = stock[Mesh.ARRAY_NORMAL].duplicate()
	for i in vertices.size():
		var p := vertices[i]
		var t := clampf((p.y + 0.13) / 0.17, 0.0, 1.0)
		var q := clampf(-side * p.x / 0.052, 0.0, 1.0)
		if t <= 0.0 or q <= 0.0:
			continue
		var y_weight := t*t*(3.0-2.0*t)
		var inward := q*q*(3.0-2.0*q)
		var shift := 0.024 * y_weight * inward
		if shift <= 0.0000001:
			continue
		p.x -= side * shift
		vertices[i] = p
		# Analytic inverse-transpose of the local smooth shear.
		var xx := 1.0 + 0.024 * y_weight * 6.0*q*(1.0-q)/0.052
		var xy := -side*0.024*6.0*t*(1.0-t)*inward/0.17
		var n := normals[i]
		n.x /= xx
		n.y -= xy*n.x
		normals[i] = n.normalized()
	result[Mesh.ARRAY_VERTEX] = vertices
	result[Mesh.ARRAY_NORMAL] = normals
	return result


# The commuter's light shell gathers near the elbow and ends at a
# ribbed cuff. Paint only the old sleeve vertices, not its skinned contour.
static var _commuter_sleeve_cache: Array = []
static func _commuter_sleeve_pigment(stock: Array) -> Array:
	var result := stock.duplicate()
	var vertices: PackedVector3Array = stock[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = stock[Mesh.ARRAY_NORMAL]
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	for i in vertices.size():
		var y := vertices[i].y
		var cuff := smoothstep(0.393, 0.448, -y)
		var fold := (1.0 - smoothstep(0.015, 0.066, absf(y + 0.291))) * smoothstep(-0.20, 0.70, normals[i].z)
		var color := Color.WHITE.lerp(Color("#a8aaa2"), cuff * 0.68)
		color = color.lerp(Color("#c8cac5"), fold * 0.53)
		colors[i] = color
	result[Mesh.ARRAY_COLOR] = colors
	return result


# The dock worker has worn, fingerless canvas grips. Only diffuse pigment
# changes on the existing hand surface. Keep the wrist, distal fingertips,
# hand shapes, arm weights, material count and baked forearm arrays intact.
static func _dock_glove_samples(stock: Array, side: float) -> Array:
	var result := stock.duplicate()
	var vertices: PackedVector3Array = stock[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = stock[Mesh.ARRAY_NORMAL]
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	for i in vertices.size():
		var reach := -vertices[i].y
		var amount := smoothstep(0.474, 0.505, reach) * (1.0 - smoothstep(0.553, 0.576, reach))
		var back := smoothstep(-0.25, 0.65, normals[i].x * side)
		var canvas := Color("#66665f").lerp(Color("#93918a"), back)
		colors[i] = Color.WHITE.lerp(canvas, amount)
	result[Mesh.ARRAY_COLOR] = colors
	return result


# Preserve the neutral wrist and finger ends while making the older
# resident's bare knuckles and palm fold visibly less waxy. Reuse the
# existing per-skin-key forearm topology, UVs, weights, and source bank.
static var _work_hand_cache: Dictionary = {}
static func _work_hand_pigment(stock: Array, side: float) -> Array:
	var result := stock.duplicate()
	var vertices: PackedVector3Array = stock[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = stock[Mesh.ARRAY_NORMAL]
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	for i in vertices.size():
		var reach := -vertices[i].y
		var palm := smoothstep(0.47,0.505,reach) * (1.0-smoothstep(0.569,0.600,reach))
		var crease := (1.0-smoothstep(0.014,0.042,absf(reach-0.545))) * smoothstep(-0.45,0.55,-normals[i].x*side)
		var knuckle := (1.0-smoothstep(0.013,0.038,absf(reach-0.562))) * smoothstep(-0.12,0.72,normals[i].x*side)
		var tone := Color.WHITE.lerp(Color("#c5aaa2"), palm*0.46)
		colors[i] = tone.lerp(Color("#ac8e85"),crease*0.32+knuckle*0.20)
	result[Mesh.ARRAY_COLOR] = colors
	return result


# Track resident: retain the original sleeve/hand silhouette and skin
# weights. Warm mottling on the palm and a thin knuckle fold make the
# exposed digits less uniform while keeping wrist and fingertips clean.
static var _track_hand_cache: Dictionary = {}
static func _track_hand_pigment(stock: Array, side: float) -> Array:
	var result := stock.duplicate()
	var vertices: PackedVector3Array = stock[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = stock[Mesh.ARRAY_NORMAL]
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	for i in vertices.size():
		var reach := -vertices[i].y
		var palm := smoothstep(0.48, 0.506, reach) * (1.0 - smoothstep(0.572, 0.601, reach))
		var medial := smoothstep(-0.30, 0.65, -normals[i].x * side)
		var crease := (1.0 - smoothstep(0.012, 0.037, absf(reach - 0.540))) * medial
		var knuckle := (1.0 - smoothstep(0.013, 0.032, absf(reach - 0.565))) * smoothstep(-0.15, 0.75, normals[i].x * side)
		var tone := Color.WHITE.lerp(Color("#d7bfb0"), palm * 0.52)
		colors[i] = tone.lerp(Color("#b08e80"), crease * 0.36 + knuckle * 0.22)
	result[Mesh.ARRAY_COLOR] = colors
	return result


# Relax the track-jacket resident's individual distal digits inward. The
# thumb-side gain stays smaller than the outer fingers, avoiding a rigid
# cupped mitten. Keep the proximal palm, original pigments and influences.
static func _track_relaxed_hand(stock: Array, side: float) -> Array:
	var result := stock.duplicate()
	var vertices: PackedVector3Array = stock[Mesh.ARRAY_VERTEX].duplicate()
	var normals: PackedVector3Array = stock[Mesh.ARRAY_NORMAL].duplicate()
	for i in vertices.size():
		var p := vertices[i]
		var t := clampf((-p.y - 0.535) / 0.087, 0.0, 1.0)
		if t <= 0.0:
			continue
		var z := clampf((p.z + 0.055) / 0.070, 0.0, 1.0)
		var flex := t*t*(3.0-2.0*t)
		var gain := 0.5+0.5*z*z*(3.0-2.0*z)
		p.x -= side*0.016*flex*gain
		vertices[i] = p
		var dx_dy := side*0.016*6.0*t*(1.0-t)*gain/0.087
		var dx_dz := -side*0.016*flex*3.0*z*(1.0-z)/0.070
		var n := normals[i]
		n.y -= dx_dy*n.x
		n.z -= dx_dz*n.x
		normals[i] = n.normalized()
	result[Mesh.ARRAY_VERTEX] = vertices
	result[Mesh.ARRAY_NORMAL] = normals
	return result


# The commuter's bare hands have soft palmar shading and a small
# dorsal knuckle crease. No change to wrist, nail ends or the satchel pose.
static var _commuter_hand_cache: Dictionary = {}
static func _commuter_hand_pigment(stock: Array, side: float) -> Array:
	var result := stock.duplicate()
	var vertices: PackedVector3Array = stock[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = stock[Mesh.ARRAY_NORMAL]
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	for i in vertices.size():
		var reach := -vertices[i].y
		var palm := smoothstep(0.478, 0.504, reach) * (1.0 - smoothstep(0.574, 0.601, reach))
		var medial := smoothstep(-0.35, 0.60, -normals[i].x * side)
		var crease := (1.0 - smoothstep(0.011, 0.036, absf(reach - 0.538))) * medial
		var knuckle := (1.0 - smoothstep(0.014, 0.034, absf(reach - 0.564))) * smoothstep(-0.20, 0.72, normals[i].x * side)
		var tone := Color.WHITE.lerp(Color("#d6b7af"), palm * 0.48)
		colors[i] = tone.lerp(Color("#a98988"), crease * 0.32 + knuckle * 0.24)
	result[Mesh.ARRAY_COLOR] = colors
	return result


# A crossbody resident has a lightly curved free hand and a more
# relaxed satchel-side hand. The smooth distal shear preserves wrist,
# proximal palm, original weights and all indices; no pose or joint
# change. The analytical inverse-transpose keeps the new skin normals.
static func _commuter_relaxed_hand(stock: Array, side: float) -> Array:
	var result := stock.duplicate()
	var vertices: PackedVector3Array = stock[Mesh.ARRAY_VERTEX].duplicate()
	var normals: PackedVector3Array = stock[Mesh.ARRAY_NORMAL].duplicate()
	var amplitude := 0.018 if side < 0.0 else 0.012
	for i in vertices.size():
		var p := vertices[i]
		var t := clampf((-p.y - 0.535) / 0.087, 0.0, 1.0)
		if t <= 0.0:
			continue
		var z := clampf((p.z + 0.055) / 0.070, 0.0, 1.0)
		var flex := t*t*(3.0-2.0*t)
		var gain := 0.42+0.58*z*z*(3.0-2.0*z)
		p.x -= side*amplitude*flex*gain
		vertices[i] = p
		var dx_dy := side*amplitude*6.0*t*(1.0-t)*gain/0.087
		var dx_dz := -side*amplitude*flex*3.48*z*(1.0-z)/0.070
		var n := normals[i]
		n.y -= dx_dy*n.x
		n.z -= dx_dz*n.x
		normals[i] = n.normalized()
	result[Mesh.ARRAY_VERTEX] = vertices
	result[Mesh.ARRAY_NORMAL] = normals
	return result


# Smooth distal flexion on the quilted resident alone. The small shear
# has an analytical inverse-transpose normal; wrist and proximal palm
# remain the original bank geometry and every influence/UV is untouched.
static var _quilt_hand_cache: Dictionary = {}
static func _quilt_relaxed_hand(stock: Array, side: float) -> Array:
	var result := stock.duplicate()
	var vertices: PackedVector3Array = stock[Mesh.ARRAY_VERTEX].duplicate()
	var normals: PackedVector3Array = stock[Mesh.ARRAY_NORMAL].duplicate()
	for i in vertices.size():
		var t := clampf((-vertices[i].y-.535)/.087,0.0,1.0)
		if t <= 0.0:continue
		vertices[i].x -= side * .014 * t*t*(3.0-2.0*t)
		var derivative := side * .014 * 6.0*t*(1.0-t)/.087
		var n := normals[i]
		n.y -= derivative*n.x
		normals[i] = n.normalized()
	result[Mesh.ARRAY_VERTEX] = vertices
	result[Mesh.ARRAY_NORMAL] = normals
	return result


# Copy only two influence channels. The palm, sleeve, rest geometry,
# indices, normals, UVs and the shared forearm bank remain unchanged.
func _jog_finger_weights(stock: Array) -> Array:
	var result := stock.duplicate()
	var bones: PackedInt32Array = stock[Mesh.ARRAY_BONES].duplicate()
	var weights: PackedFloat32Array = stock[Mesh.ARRAY_WEIGHTS].duplicate()
	var vertices: PackedVector3Array = stock[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		var weight := smoothstep(-JOG_KNUCKLE_Y, 0.606, -vertices[i].y)
		if weight <= 0.0:
			continue
		var at := i * 4
		if bones[at + 1] != 1 or weights[at + 1] != 1.0:
			continue
		bones[at + 2] = JOG_FINGER_BONE
		# Godot packs these channels into 16-bit weights. Complement in
		# that integer domain so the neutral pose keeps unit total weight.
		var quantized := clampi(roundi(weight * 65535.0), 1, 65535)
		weights[at + 1] = (65535.0 - float(quantized) + 0.2) / 65535.0
		weights[at + 2] = minf(1.0, (float(quantized) + 0.2) / 65535.0)
	result[Mesh.ARRAY_BONES] = bones
	result[Mesh.ARRAY_WEIGHTS] = weights
	return result


func set_jog_fingers(amount: float) -> void:
	if not player_jog_hands or is_equal_approx(amount, _jog_finger_weight):
		return
	_jog_finger_weight = amount
	for side in 2:
		var bend := (1.0 if side == 0 else -1.0) * 0.48 * amount
		_arm_rigs[side].set_bone_pose_rotation(JOG_FINGER_BONE, Quaternion(Vector3.BACK, bend))


static func _read_arm_bank(path: String) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != ARM_BANK_PACKED_SIZE:
		return []
	var packed := file.get_buffer(ARM_BANK_PACKED_SIZE)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(packed)
	if digest.finish().hex_encode() != ARM_BANK_SHA256:
		return []
	var raw := packed.decompress(ARM_BANK_RAW_SIZE, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != ARM_BANK_RAW_SIZE:
		return []
	var packet: Variant = bytes_to_var(raw) # Data only; no object deserialization.
	if not (packet is Array and packet.size() == 2 and packet[0] is Array and packet[0].size() == ARM_BANK_SLEEVES.size()
			and packet[1] is Array and packet[1].size() == ARM_BANK_FOREARMS.size()):
		return []
	for group in packet:
		for arrays in group:
			if not (arrays is Array and arrays.size() == Mesh.ARRAY_MAX
					and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array
					and arrays[Mesh.ARRAY_INDEX] is PackedInt32Array):
				return []
	return packet


static func _take_arm_bank(group: int, slot: int) -> Array:
	var count := ARM_BANK_SLEEVES.size() if group == 0 else ARM_BANK_FOREARMS.size()
	if group < 0 or group > 1 or slot < 0 or slot >= count:
		return []
	if not _arm_bank_checked:
		_arm_bank_checked = true
		_arm_bank = _read_arm_bank(ARM_BANK_PATH)
		if not _arm_bank.is_empty():
			_arm_bank_remaining = ARM_BANK_SLEEVES.size() + ARM_BANK_FOREARMS.size()
	if _arm_bank.is_empty():
		return []
	var arrays: Array = _arm_bank[group][slot]
	if not arrays.is_empty():
		_arm_bank[group][slot] = []
		_arm_bank_remaining -= 1
		if _arm_bank_remaining == 0:
			_arm_bank.clear()
	return arrays


static func _keep_arm_samples(cache: Dictionary, key: Variant, arrays: Array) -> void:
	# Cache only generated attributes. Every resident still gets a fresh
	# mesh, material instance, Skin, and pose rig, in the original order.
	if cache.size() >= ARM_SAMPLE_LIMIT:
		cache.erase(cache.keys()[0])
	cache[key] = arrays


func _sampled_cloth_form(parent: Node3D, material: Material, arrays: Array) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.position = Vector3.ZERO
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	part.mesh = mesh
	part.material_override = material
	parent.add_child(part)
	return part


func _arm_cuff(short: bool, rolled: bool) -> Vector4:
	var cuff := Vector4(-0.341, 0.045, 0.044, -0.006) if rolled else Vector4(-0.457, 0.037, 0.039, -0.009)
	if short:
		cuff = Vector4(DOCK_TEE_CUFF, 0.057, 0.058, 0.003)
	return cuff


func _sleeve_arrays(short: bool, rolled: bool, track: bool, mirror: bool) -> Array:
	var cuff := _arm_cuff(short, rolled)
	var sleeve_rings: Array[Vector4] = [cuff,
		Vector4(cuff.x + 0.016, cuff.y + 0.003, cuff.z + 0.003, cuff.w)]
	var sleeve_weights := PackedFloat32Array([0.0, 0.0] if short else [1.0, 1.0])
	if not short:
		if not rolled:
			sleeve_rings.append(Vector4(-0.376, 0.046, 0.045, -0.004))
			sleeve_weights.append(1.0)
		sleeve_rings.append_array([
			Vector4(-0.317, 0.048, 0.050, -0.001), Vector4(-0.291, 0.050, 0.053, 0.002),
			Vector4(-0.266, 0.052, 0.055, 0.003), Vector4(-0.239, 0.054, 0.057, 0.003),
			Vector4(-0.212, 0.057, 0.059, 0.003)])
		sleeve_weights.append_array([1.0, 0.82, 0.50, 0.18, 0.0])
	sleeve_rings.append_array([
		Vector4(-0.160, 0.061, 0.063, 0.003), Vector4(-0.074, 0.065, 0.067, 0.005),
		Vector4(-0.033, 0.069, 0.072, 0.006), Vector4(0.012, 0.063, 0.065, 0.007),
		Vector4(0.040, 0.050, 0.054, 0.008), Vector4(0.055, 0.033, 0.040, 0.009)])
	sleeve_weights.append_array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	if track:
		# Let the nylon balloon just above the ribbed cuff. The cuff,
		# pinned shoulder rim and existing elbow weights do not move.
		sleeve_rings[1] += Vector4(0.0, 0.006, 0.006, 0.0)
		sleeve_rings[2] += Vector4(0.0, 0.015, 0.014, 0.0)
		sleeve_rings[3] += Vector4(0.0, 0.011, 0.010, 0.0)
		sleeve_rings[4] += Vector4(0.0, 0.006, 0.006, 0.0)
	var seam_weights := PackedFloat32Array()
	seam_weights.resize(sleeve_rings.size())
	for i in 4:
		seam_weights[sleeve_rings.size() - 4 + i] = [0.18, 0.53, 0.84, 1.0][i]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Keep the rounded fabric lit continuously across the elbow and shoulder.
	# Wrap the same outer-seam pattern onto both arms, not the inside of one.
	_append_profiles(surface, sleeve_rings, 8, sleeve_weights, 2,
		Vector3.ZERO, 0.0, seam_weights, mirror, true)
	surface.index()
	return surface.commit_to_arrays()


func _forearm_arrays(short: bool, rolled: bool, side: float) -> Array:
	var cuff := _arm_cuff(short, rolled)
	var skin_rings: Array[Vector4] = [
		Vector4(-0.555, 0.016, 0.032, -0.017), Vector4(-0.539, 0.019, 0.034, -0.018),
		Vector4(-0.519, 0.020, 0.033, -0.017), Vector4(-0.498, 0.024, 0.027, -0.014),
		Vector4(-0.473, 0.030, 0.034, -0.012)]
	var skin_weights := PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 1.0])
	if rolled or short:
		skin_rings.append(Vector4(-0.406, 0.037, 0.040, -0.007))
		skin_weights.append(1.0)
	if short:
		# The elbow crease moves onto bare skin; preserve the same three
		# bend-weight rings and carry the garment seam on the upper arm.
		skin_rings.append_array([
			Vector4(-0.317, 0.041, 0.046, -0.001), Vector4(-0.291, 0.043, 0.046, 0.002),
			Vector4(-UPPER_ARM, 0.043, 0.046, 0.003), Vector4(-0.239, 0.048, 0.050, 0.003),
			Vector4(-0.212, 0.053, 0.055, 0.003)])
		skin_weights.append_array([1.0, 0.82, 0.50, 0.18, 0.0])
	skin_rings.append(cuff)
	skin_weights.append(0.0 if short else 1.0)
	var skin_surface := SurfaceTool.new()
	skin_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_profiles(skin_surface, skin_rings, 8, skin_weights, 1,
		Vector3.ZERO, 0.0, PackedFloat32Array(), false, true)
	if absf(side) != 1.0:
		# Non-production parameters keep the original all-at-once weld.
		_hand_digits(skin_surface, side)
		skin_surface.index()
		return skin_surface.commit_to_arrays()
	skin_surface.index()
	var arm := skin_surface.commit_to_arrays()
	if not _digit_samples.has(side):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_hand_digits(tool, side)
		tool.index()
		# Only the two authored handed forms reach the cache.
		_digit_samples[side] = tool.commit_to_arrays()
	var digits := _digit_samples[side]
	var offset: int = arm[Mesh.ARRAY_VERTEX].size()
	# No digit vertex shares the forearm's full position/normal/UV/skin
	# tuple. The indexed material surface keeps the same vertex order.
	for attribute in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
		var joined: Variant = arm[attribute]
		joined.append_array(digits[attribute])
		arm[attribute] = joined
	# Offset a copy: subsequent sleeve variants reuse the original local indices.
	var refs: PackedInt32Array = digits[Mesh.ARRAY_INDEX].duplicate()
	for i in refs.size():
		refs[i] += offset
	var indices: PackedInt32Array = arm[Mesh.ARRAY_INDEX]
	indices.append_array(refs)
	arm[Mesh.ARRAY_INDEX] = indices
	return arm


func _hand_digits(surface: SurfaceTool, side: float) -> void:
	# The palm faces in toward the thigh. Four staggered fingers curl inward;
	# the offset thumb makes each hand read as handed, not a symmetric mitten.
	var finger_starts := [-0.042, -0.025, -0.008, 0.008]
	var finger_tips := [-0.610, -0.622, -0.615, -0.597]
	var radius := [0.0085, 0.0091, 0.0086, 0.0071]
	var weights := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
	for i in 4:
		var tip: float = finger_tips[i]
		var width: float = radius[i]
		_append_profiles(surface, [
			Vector4(tip, width * 0.53, width * 0.56, -0.001),
			Vector4(tip + 0.009, width * 0.84, width * 0.86, -0.001),
			Vector4(lerpf(tip, -0.534, 0.57), width * 1.03, width, 0.0),
			Vector4(-0.532, width * 1.23, width * 1.15, 0.0)], 6, weights, 1,
			Vector3(0.0, 0.0, finger_starts[i]), -side * 0.012)
	_append_profiles(surface, [
		Vector4(-0.576, 0.006, 0.006, -0.015), Vector4(-0.563, 0.009, 0.009, -0.011),
		Vector4(-0.538, 0.010, 0.010, -0.004), Vector4(-0.514, 0.009, 0.009, 0.006)],
		6, weights, 1, Vector3(-side * 0.010, 0, -0.049), -side * 0.010)


func _joint_rig(joint: Node3D, name_tag: String, upper: String, lower: String, length: float) -> Skeleton3D:
	var rig := Skeleton3D.new()
	rig.name = name_tag
	rig.add_bone(upper)
	rig.add_bone(lower)
	rig.set_bone_parent(1, 0)
	rig.set_bone_rest(1, Transform3D(Basis.IDENTITY, Vector3.DOWN * length))
	rig.reset_bone_poses()
	joint.add_child(rig)
	return rig


func _attach_cloth(piece: MeshInstance3D, rig: Skeleton3D, name_tag: String, bounds: AABB) -> void:
	piece.name = name_tag
	piece.skin = rig.create_skin_from_rest_transforms()
	piece.skeleton = piece.get_path_to(rig)
	piece.custom_aabb = bounds


func _bend_elbow(side: int, angle: float) -> void:
	_arm_rigs[side].set_bone_pose_rotation(1, Quaternion(Vector3.RIGHT, angle))
	_fit_shoulder(side)


func _fit_shoulder(side: int) -> void:
	# Pin the top of the sleeve to the jacket instead of turning the whole
	# shoulder cap with the reaching arm. Elbow and hand skin are independent.
	var fit := _shoulders[side].transform.affine_inverse() * _shoulder_rest[side]
	var rig := _arm_rigs[side]
	rig.set_bone_pose_position(2, fit.origin)
	rig.set_bone_pose_rotation(2, fit.basis.orthonormalized().get_rotation_quaternion())
	rig.set_bone_pose_scale(2, fit.basis.get_scale())


func clear_wall_arm() -> void:
	for side in 2:
		if _wall_roll[side] != 0.0:
			_shoulders[side].rotation.z = _wall_original[side]
			_fit_shoulder(side)
	_wall_roll = Vector2.ZERO
	if _wall_body_active:
		# Restore the pose components directly. Decomposing a saved basis
		# into Euler angles and scale can leave a tiny scale drift after contact.
		_body.rotation = _wall_body_rotation
		_body.position = _wall_body_position
		_fit_waist()
		_wall_body_active = false


func tuck_wall_arm(amount: Vector2) -> void:
	# Lean around the existing waist and tuck the wall-side sleeve.
	# No shoe target, CharacterBody or camera depends on this presentation pose.
	var lean := (amount.y - amount.x) * 0.15
	if absf(lean) > 0.001:
		_wall_body_position = _body.position
		_wall_body_rotation = _body.rotation
		_wall_body_active = true
		var hip := Vector3.UP * HIP_HEIGHT
		var stable_hip := _body.basis * hip
		_body.rotation.z += lean
		_body.position += stable_hip - _body.basis * hip
		_fit_waist()
	for side in 2:
		if amount[side] <= 0.0:
			continue
		_wall_original[side] = _shoulders[side].rotation.z
		var inward := 1.0 if side == 0 else -1.0
		_wall_roll[side] = 0.065 * inward * amount[side]
		_shoulders[side].rotation.z += _wall_roll[side]
		_fit_shoulder(side)


func _torso_form(material: Material, rings: Array[Vector4], weights: PackedFloat32Array,
		relief: Callable, atlas_rows: PackedFloat32Array, style: int) -> MeshInstance3D:
	# Survey role and top style identify the authored relief function. The
	# exact ring coordinates, weights and atlas rows determine the rest.
	var key := [surveyor, style, rings, weights, atlas_rows]
	if not _torso_samples.has(key):
		var arrays: Array = []
		if not relief.is_valid() or (relief.get_object() == self and relief.get_bound_arguments_count() == 0):
			var method := relief.get_method() if relief.is_valid() else &""
			arrays = TorsoGeometryBank.take(key, method, get_script(), Wardrobe.FIELD_POCKETS,
				_torso_samples.size(), TORSO_SAMPLE_LIMIT)
		if arrays.is_empty():
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_profiles(surface, rings, 12, weights, 3, Vector3.ZERO, 0.0, PackedFloat32Array(),
				false, true, relief, atlas_rows)
			surface.index()
			arrays = surface.commit_to_arrays()
		if _torso_samples.size() >= TORSO_SAMPLE_LIMIT:
			_torso_samples.erase(_torso_samples.keys()[0])
		_torso_samples[key] = arrays
	return _sampled_cloth_form(_body, material, _torso_samples[key])


func _trouser_leg(hip: Node3D, pants: Material, mirror: bool, collar: float, drape: float) -> Skeleton3D:
	# One continuous garment, with three transition rings around the knee.
	# Share normals across the loft so bends and the boot break do not shade as bands.
	# Keep the ankle and existing foot contacts under the gameplay rig.
	var rig := _joint_rig(hip, "TrouserRig", "UpperLeg", "LowerLeg", THIGH)
	rig.add_bone("AnkleCuff")
	rig.set_bone_parent(2, 1)
	rig.set_bone_rest(2, Transform3D(Basis.IDENTITY, Vector3.DOWN * SHIN))
	rig.reset_bone_poses()
	# Mirror and the cargo relief change both the coordinates and the mapped
	# face. Materials/rigs still stay local to the actor.
	var key := [surveyor, mirror, collar, drape]
	if not _trouser_samples.has(key):
		if mirror and not surveyor:
			var plain_key := [false, false, collar, drape]
			if not _trouser_samples.has(plain_key):
				_keep_trouser_samples(plain_key, _authored_trouser_arrays(false, collar, drape))
			var paired := _mirror_plain_trouser_samples(_trouser_samples[plain_key])
			_keep_trouser_samples(key, _trouser_arrays(true, collar, drape) if paired.is_empty() else paired)
		else:
			_keep_trouser_samples(key, _authored_trouser_arrays(mirror, collar, drape))
	var leg := _sampled_cloth_form(hip, pants, _trouser_samples[key])
	_attach_cloth(leg, rig, "TrouserCloth", AABB(Vector3(-0.11, -0.84, -0.15), Vector3(0.22, 0.95, 0.69)))
	return rig


func _authored_trouser_arrays(mirror: bool, collar: float, drape: float) -> Array:
	var slot := -1
	if surveyor:
		if collar == Footwear.CUTS[0].z and drape == 0.0:
			slot = int(mirror)
	elif not mirror:
		for style in range(1, TROUSER_BANK_DRAPE.size()):
			if collar == Footwear.CUTS[style].z and drape == TROUSER_BANK_DRAPE[style]:
				slot = style + 1
				break
	if slot >= 0:
		if not _trouser_bank_checked:
			_trouser_bank_checked = true
			_trouser_bank = _read_trouser_bank(TROUSER_BANK_PATH)
			_trouser_bank_remaining = _trouser_bank.size()
		if not _trouser_bank.is_empty():
			var arrays: Array = _trouser_bank[slot]
			if not arrays.is_empty():
				_trouser_bank[slot] = []
				_trouser_bank_remaining -= 1
				if _trouser_bank_remaining == 0:
					_trouser_bank.clear()
				return arrays
	return _trouser_arrays(mirror, collar, drape)


static func _read_trouser_bank(path: String) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != TROUSER_BANK_PACKED_SIZE:
		return []
	var packed := file.get_buffer(TROUSER_BANK_PACKED_SIZE)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(packed)
	if digest.finish().hex_encode() != TROUSER_BANK_SHA256:
		return []
	var raw := packed.decompress(TROUSER_BANK_RAW_SIZE, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != TROUSER_BANK_RAW_SIZE:
		return []
	var packet: Variant = bytes_to_var(raw) # Data only; no object deserialization.
	if not (packet is Array and packet.size() == TROUSER_BANK_DRAPE.size() + 1):
		return []
	for arrays in packet:
		if not (arrays is Array and arrays.size() == Mesh.ARRAY_MAX
				and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array
				and arrays[Mesh.ARRAY_INDEX] is PackedInt32Array):
			return []
	return packet


func _keep_trouser_samples(key: Array, arrays: Array) -> void:
	if _trouser_samples.size() >= TROUSER_SAMPLE_LIMIT:
		_trouser_samples.erase(_trouser_samples.keys()[0])
	_trouser_samples[key] = arrays


func _mirror_plain_trouser_samples(plain: Array) -> Array:
	var uv: PackedVector2Array = plain[Mesh.ARRAY_TEX_UV].duplicate()
	var normals: PackedVector3Array = plain[Mesh.ARRAY_NORMAL]
	# The 13 eight-sided rings use nine angular slots each, then
	# nine separate vertices per cap. Slot U values are exact eighths.
	const SHELL_VERTICES := 13 * 9
	if uv.size() != SHELL_VERTICES + 18 or normals.size() != uv.size():
		return []
	for i in uv.size():
		var axial := normals[i] == Vector3.UP or normals[i] == Vector3.DOWN
		if i >= SHELL_VERTICES:
			if not axial or uv[i].x != 0.5:
				return []
		else:
			var spoke := uv[i].x * 8.0
			if axial or spoke < 0.0 or spoke > 8.0 or spoke != roundf(spoke):
				return []
			uv[i].x = 0.5 - uv[i].x
	var result := plain.duplicate()
	result[Mesh.ARRAY_TEX_UV] = uv
	return result


func _trouser_arrays(mirror: bool, collar: float, drape: float, dock_canvas := true) -> Array:
	var hem := -THIGH - SHIN + collar - 0.012
	var relief := _field_cargo_relief.bind(-1.0 if mirror else 1.0) if surveyor else Callable()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dock := dock_canvas and not surveyor and collar == Footwear.CUTS[3].z and drape == 1.0
	# Canvas hangs off the calf and broad thigh, then tapers into the existing
	# knee and ankle folds. Do not change rig joints, hem, or the other styles.
	var cloth := 1.0 if dock else 0.0
	_append_profiles(surface, [
		Vector4(hem, 0.035, 0.041, -0.006),
		Vector4(hem + 0.016, 0.046 + 0.022 * drape, 0.052 + 0.014 * drape, -0.006),
		Vector4(hem + 0.047, 0.051 + 0.019 * drape, 0.055 + 0.012 * drape, 0.001 - 0.010 * drape),
		Vector4(-0.635, 0.056 + 0.012 * drape + 0.008 * cloth, 0.061 + 0.006 * drape + 0.012 * cloth, 0.014 + 0.004 * cloth),
		Vector4(-0.499, 0.062 + 0.005 * cloth, 0.064 + 0.006 * cloth, 0.009 + 0.003 * cloth), Vector4(-0.453, 0.064, 0.067, 0.001),
		Vector4(-0.424, 0.066, 0.069, -0.006), Vector4(-0.390, 0.066, 0.068, -0.009),
		Vector4(-0.346, 0.067, 0.070, -0.007), Vector4(-0.253, 0.071 + 0.006 * cloth, 0.076 + 0.010 * cloth, -0.004 + 0.004 * cloth),
		Vector4(-0.061, 0.075, 0.075, 0.003), Vector4(-0.016, 0.064, 0.068, 0.004),
		Vector4(0.032, 0.050, 0.055, 0.004)],
		8, PackedFloat32Array([0.0, 0.32, 0.80, 1.0, 1.0, 0.83, 0.50, 0.17, 0.0, 0.0, 0.0, 0.0, 0.0]),
		3, Vector3.ZERO, 0.0, PackedFloat32Array([1.0, 0.68, 0.20, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]),
		mirror, true, relief)
	surface.index()
	return surface.commit_to_arrays()


func _field_cargo_relief(point: Vector3, angle: float, _bounds: Vector2, outside: float) -> Vector3:
	# Raise the existing printed pocket over the outside thigh only.
	# Taper back into the original cloth before the hip and knee rings.
	var fold := smoothstep(-0.374, -0.275, point.y) * (1.0 - smoothstep(-0.221, -0.116, point.y))
	var width := smoothstep(0.37, 0.95, outside * cos(angle))
	point.x += outside * (0.020 * fold * width)
	return point


# Add samples only above the weighted hem; the pockets and their soft
# transitions stay on the existing skinned torso.
func _insert_vest_rows(rings: Array[Vector4], weights: PackedFloat32Array) -> void:
	for pixel: float in Wardrobe.FIELD_POCKET_ROWS:
		var y := lerpf(rings[-1].x, rings[0].x, pixel / 96.0)
		for row in range(1, rings.size()):
			if not (y > rings[row - 1].x and y < rings[row].x):
				continue
			var u := inverse_lerp(rings[row - 1].x, rings[row].x, y)
			var weight := lerpf(weights[row - 1], weights[row], u)
			rings.insert(row, rings[row - 1].lerp(rings[row], u))
			weights.insert(row, weight)
			break


func _vest_relief(point: Vector3, angle: float, bounds: Vector2) -> Vector3:
	var pixel := Vector2(fposmod(angle / TAU, 1.0) * 96.0,
		inverse_lerp(bounds.y, bounds.x, point.y) * 96.0)
	# The back yoke hangs from the shoulder seam, clear of the neck opening
	# and the lower pocket. Turn the old rear ring into cloth relief.
	var back := 1.0 - smoothstep(0.0, 15.0, absf(pixel.x - 24.0))
	var shoulder := smoothstep(7.0, 17.0, pixel.y) * (1.0 - smoothstep(23.0, 34.0, pixel.y))
	point.z += sin(angle) * 0.014 * back * shoulder
	for pocket: Vector4 in Wardrobe.FIELD_POCKETS:
		var side := 1.0 - smoothstep(0.0, pocket.y, absf(pixel.x - pocket.x))
		var down := smoothstep(pocket.z, pocket.z + 4.0, pixel.y) * (1.0 - smoothstep(pocket.w - 4.0, pocket.w, pixel.y))
		point.z += sin(angle) * (0.011 if pocket.x == 24.0 else 0.017) * side * down
	# Canvas pulls down slightly at one hip and gathers on the other.
	# Stay below the pocket and away from the neckline and side joins.
	var lower := smoothstep(62.0, 88.0, pixel.y)
	var hang := smoothstep(11.0, 20.0, pixel.x) * (1.0 - smoothstep(21.0, 32.0, pixel.x))
	var gather := smoothstep(22.0, 29.0, pixel.x) * (1.0 - smoothstep(30.0, 42.0, pixel.x))
	point.y += lower * (0.008 * gather - 0.023 * hang)
	point.z += lower * sin(angle) * (0.013 * hang - 0.006 * gather)
	return point


# Turn the jacket folds out from the separate tee, retaining the sleeve,
# neck ring and lower fastening. The original ring and vertex counts stay the same.
func _work_collar_relief(point: Vector3, angle: float, bounds: Vector2, draped_hem := true) -> Vector3:
	var x := absf(fposmod(angle / TAU, 1.0) * 96.0 - 72.0)
	var y := inverse_lerp(bounds.y, bounds.x, point.y) * 96.0
	var height := smoothstep(6.0, 20.0, y) * (1.0 - smoothstep(25.0, 53.0, y))
	var opening := 1.0 - smoothstep(0.0, 8.0, x)
	var fold := smoothstep(0.0, 8.0, x) * (1.0 - smoothstep(8.0, 16.0, x))
	point.z += (0.020 * opening - 0.014 * fold) * height
	# Heavy canvas lifts away from the rear of the thighs rather than
	# reading as a straight cylinder. Only the fully pelvis-weighted
	# lower two rings flare; front fastening and upper collar stay put.
	if draped_hem:
		var rear := smoothstep(0.24, 0.90, sin(angle))
		var lower := 1.0 - smoothstep(0.817, 0.887, point.y)
		var asymmetry := 0.85 + 0.15 * cos(angle)
		point.z += 0.026 * rear * lower * asymmetry
		point.x += 0.010 * cos(angle) * rear * lower
	return point


func _commuter_hood_relief(point: Vector3, angle: float, _bounds: Vector2) -> Vector3:
	# Rest the folded hood against the back instead of growing a rigid collar.
	# The neckline, front and sleeve seams stay on their original rings.
	var rear := smoothstep(0.66, 0.94, sin(angle))
	var drape := smoothstep(1.319, 1.410, point.y) * (1.0 - smoothstep(1.423, 1.467, point.y))
	point.z += 0.043 * rear * drape
	# The rain shell's dropped back hem hangs below the zipper line on
	# the fully pelvis-weighted rings. Blend into the side and keep the
	# satchel and zipper-front cloth in their previous places.
	var tail := smoothstep(0.05, 0.89, sin(angle)) * (1.0 - smoothstep(0.904, 0.930, point.y))
	point.y -= 0.053 * tail
	point.z += 0.033 * tail
	return point


# Canvas hangs below the waist instead of ending at the same height as
# the zipped shell and elastic windbreaker. Keep pelvis skinning and open collar.
func _shape_chore_coat(rings: Array[Vector4]) -> void:
	rings[0] += Vector4(-0.086, 0.023, 0.034, -0.006)
	rings[1] += Vector4(-0.071, 0.013, 0.025, -0.004)
	rings[2] += Vector4(-0.044, 0.015, 0.025, -0.003)
	rings[3] += Vector4(-0.018, 0.011, 0.015, -0.001)


# The dock tee hangs away from the abdomen, then tapers back into the yoke.
# Preserve the loose hem, shoulder joins, weights, and polygon count.
func _shape_dock_tee(rings: Array[Vector4]) -> void:
	rings[2] += Vector4(0.0, 0.003, 0.011, -0.005)
	rings[3] += Vector4(0.0, 0.006, 0.021, -0.011)
	rings[4] += Vector4(0.0, 0.011, 0.025, -0.015)
	rings[5] += Vector4(0.0, 0.006, 0.016, -0.009)


# A windbreaker hangs from the yoke, then blouses into the elastic hem.
# Shape the existing rings; keep their heights, skin weights and count.
func _shape_track_shell(rings: Array[Vector4]) -> void:
	rings[2] += Vector4(0.0, 0.018, 0.012, 0.0)
	rings[3] += Vector4(0.0, 0.032, 0.024, 0.0)
	rings[4] += Vector4(0.0, 0.037, 0.028, 0.0)
	rings[5] += Vector4(0.0, 0.018, 0.010, 0.0)
	# Round over the sleeve before closing at the same neck opening.
	rings[7] += Vector4(0.0, 0.008, 0.002, 0.0)
	rings[8] += Vector4(0.0, 0.012, 0.005, 0.0)
	rings[9] += Vector4(0.0, 0.010, 0.004, 0.0)
	rings[10] += Vector4(0.0, 0.004, 0.001, 0.0)


# Align the stitched pixels with valleys in one skinned garment. The
# padding tapers away before the arms, collar, and weighted hem.
func _shape_quilt_panels(rings: Array[Vector4], weights: PackedFloat32Array) -> PackedFloat32Array:
	var original: Array[Vector4] = rings.duplicate()
	var steps := PackedFloat32Array()
	for i in Wardrobe.QUILT_BAFFLES.size():
		var edge: float = Wardrobe.QUILT_BAFFLES[i]
		steps.append(lerpf(rings[-1].x, rings[0].x, edge / 96.0))
		if i + 1 < Wardrobe.QUILT_BAFFLES.size():
			var center := (edge + float(Wardrobe.QUILT_BAFFLES[i + 1])) * 0.5
			steps.append(lerpf(rings[-1].x, rings[0].x, center / 96.0))
	for row in original:
		steps.append(row.x)
	steps.sort()
	rings.clear()
	var blended := PackedFloat32Array()
	var segment := 0
	for y in steps:
		if not rings.is_empty() and is_equal_approx(y, rings[-1].x):
			continue
		while segment + 1 < original.size() - 1 and y > original[segment + 1].x:
			segment += 1
		var u := clampf(inverse_lerp(original[segment].x, original[segment + 1].x, y), 0.0, 1.0)
		var row := original[segment].lerp(original[segment + 1], u)
		var pixel := inverse_lerp(original[-1].x, original[0].x, y) * 96.0
		for band in Wardrobe.QUILT_BAFFLES.size() - 1:
			var lower: float = Wardrobe.QUILT_BAFFLES[band]
			var upper: float = Wardrobe.QUILT_BAFFLES[band + 1]
			if pixel < upper or pixel > lower:
				continue
			var padding := pow(sin(PI * inverse_lerp(lower, upper, pixel)), 2.0)
			# Keep the deepest centre bands away from crimped sleeve seams.
			padding *= 0.74 if band == 0 or band == 3 else 1.0
			row.y += 0.008 * padding
			row.z += 0.014 * padding
			break
		rings.append(row)
		blended.append(lerpf(weights[segment], weights[segment + 1], u))
	return blended


# A soft canvas bag follows the same waist rig as the jacket. Only
# the back padding nests into the cloth, leaving the rounded lip readable.
# The commuter bag has fixed bind-space geometry and vertex colors.
# Keep just its CPU arrays. Each scene still owns its mesh, skin and material.
static var _satchel_surface: Array = []
static var _satchel_clasp_texture: ImageTexture


func _commuter_satchel() -> void:
	if _satchel_surface.is_empty():
		_satchel_surface = _commuter_satchel_arrays()
	var canvas := _material(Color.WHITE)
	canvas.vertex_color_use_as_albedo = true
	canvas.vertex_color_is_srgb = true
	if _satchel_clasp_texture == null:
		_satchel_clasp_texture = ImageTexture.create_from_image(_satchel_clasp_image())
	canvas.albedo_texture = _satchel_clasp_texture
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _satchel_surface)
	var bag := MeshInstance3D.new()
	bag.mesh = mesh
	bag.material_override = canvas
	_body.add_child(bag)
	_attach_cloth(bag, _waist_rig, "StreetSatchel", AABB(Vector3(-0.08, 0.84, -0.23), Vector3(0.30, 0.31, 0.19)))


# White is neutral on the existing vertex-colored canvas. A dark stitched
# keeper and a warm metal clasp are painted in the existing wrapped surface.
# No new geometry, draw calls, materials or gameplay state.
static func _satchel_clasp_image() -> Image:
	var image := Image.create(64,64,false,Image.FORMAT_RGB8)
	image.fill(Color.WHITE)
	for y in range(10,44):
		for x in range(43,54):
			var distance := absf(float(x)-48.0)
			var taper := smoothstep(9.0,14.0,float(y))*(1.0-smoothstep(40.0,44.0,float(y)))
			var blend := (1.0-smoothstep(3.0,5.5,distance))*taper
			var leather := Color("#956e59") if distance<3.0 else Color("#775b4f")
			image.set_pixel(x,y,Color.WHITE.lerp(leather,blend))
	# A recessed dark backing with three warm metal edges and a dark center.
	for y in range(28,37):
		for x in range(44,53):
			var edge := x in [44,52] or y in [28,36]
			var rim := x in [45,51] or y in [29,35]
			var tint := Color("#574b40") if edge else (Color("#dfc79d") if rim else Color("#9c8467"))
			if x in [48,49] and y in range(31,35):
				tint = Color("#5d4b3f")
			image.set_pixel(x,y,tint)
	image.generate_mipmaps()
	return image

func _commuter_satchel_arrays(flap_crease := true, clasp_uv := true) -> Array:
	var rings: Array[Vector4] = [
		Vector4(0.914, 0.041, 0.011, -0.009),
		Vector4(0.928, 0.064, 0.020, -0.018),
		Vector4(0.982, 0.073, 0.025, -0.020),
		Vector4(1.021, 0.073, 0.022, -0.016),
		Vector4(1.027, 0.077, 0.026, -0.018),
		Vector4(1.076, 0.065, 0.024, -0.011),
		Vector4(1.088, 0.050, 0.015, -0.006),
	]
	# Let the filled canvas bow out under the turned edge.
	rings[1].y += 0.008
	rings[2].y += 0.010
	rings[3].y += 0.010
	rings[4].y += 0.009
	var bone_blend := [0.76, 0.69, 0.44, 0.20, 0.17, 0.09, 0.08]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Worn canvas has a lighter turned edge, not a glossy pouch.
	var color := Color("#79614d")
	var faces := [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1),
		Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]
	# Each ordered ring/column sample recurs in neighboring triangles.
	# Reuse its exact point, pigment and UV; keep emission order and weld.
	var points := PackedVector3Array()
	var tones := PackedColorArray()
	var uvs := PackedVector2Array()
	var weights: Array[PackedFloat32Array] = []
	for layer in rings.size():
		weights.append(PackedFloat32Array([1.0 - bone_blend[layer] - 0.0, bone_blend[layer], 0.0, 0.0]))
		for column in 11:
			var angle := TAU * float(column) / 10.0
			var rim: float = 0.055 if layer == 4 else 0.0
			var lift := 0.05 * maxf(-sin(angle), 0.0)
			var tone := color.lightened(rim + lift)
			var face := maxf(-sin(angle), 0.0)
			var flap: float = [0.0, 0.0, 0.0, 0.02, 1.0, 0.98, 0.64][layer]
			# Baked folded canvas: an umber gusset on the two side walls,
			# a light turned edge on the flap, and a soft shadow below it.
			var gusset := pow(absf(cos(angle)), 2.0) * (0.85 - 0.55 * flap)
			tone = tone.lerp(Color("#4f4438"), gusset * 0.69)
			var turned := Color("#d0b192") if layer == 4 else Color("#b59675")
			tone = tone.lerp(turned, flap * face)
			# A central settling fold breaks up the flat flap. The
			# original bright rolled edge and side gussets stay intact.
			if flap_crease and layer == 5 and face > 0.55:
				var crease := smoothstep(0.55, 0.95, face)
				tone = tone.lerp(Color("#715943"), 0.46 * crease)
			tones.append(tone.darkened(0.21 if layer in [0, 3] else 0.0))
			points.append(_satchel_point(rings[layer], angle, layer))
			if clasp_uv:
				uvs.append(Vector2(float(column)/10.0,1.0-inverse_lerp(0.914,1.088,rings[layer].x)))
	surface.set_bones(PackedInt32Array([0, 1, 0, 0]))
	for row in rings.size() - 1:
		for side in 10:
			for corner: Vector2i in faces:
				var layer := row + corner.x
				var sample := layer * 11 + side + corner.y
				surface.set_color(tones[sample])
				if clasp_uv:
					surface.set_uv(uvs[sample])
				surface.set_weights(weights[layer])
				surface.add_vertex(points[sample])
	for row in [0, rings.size() - 1]:
		var ring := rings[row]
		for side in 10:
			var angles := [float(side), float(side + 1)]
			if row == 0:
				angles.reverse()
			surface.set_color(color.darkened(0.18) if row == 0 else color.lightened(0.04))
			if clasp_uv:
				surface.set_uv(Vector2(0.25,0.0))
			surface.set_weights(weights[row])
			surface.add_vertex(Vector3(0.066 - 0.32 * ring.w, ring.x, -0.081 + 0.948 * ring.w))
			for corner in angles:
				surface.set_color(color.darkened(0.18) if row == 0 else color.lightened(0.04))
				if clasp_uv:
					surface.set_uv(Vector2(0.25,0.0))
				surface.set_weights(weights[row])
				surface.add_vertex(points[row * 11 + int(corner)])
	surface.generate_normals()
	surface.index()
	return surface.commit_to_arrays()


func _satchel_point(ring: Vector4, theta: float, row: int) -> Vector3:
	var c := cos(theta)
	var s := sin(theta)
	# The inboard canvas gusset carries the load. Keep the original folded
	# edge, back wall, and the top where the cross-body strap takes weight.
	var swell: float = [0.017, 0.043, 0.058, 0.056, 0.048, 0.025, 0.0][row]
	var front_bias := smoothstep(-0.18, 0.38, -s)
	var across := signf(c) * pow(absf(c), 0.63) * ring.y * 0.90
	across -= swell * maxf(0.0, -c) * front_bias
	var outward := signf(s) * pow(absf(s), 0.80) * ring.z + ring.w
	return Vector3(0.066 + across * 0.948 - outward * 0.32, ring.x,
		-0.081 + across * 0.32 + outward * 0.948)


# The hem follows the pelvis without dragging along the shoes or the jacket's
# shoulders. Sway is distributed across the fabric instead of at a rigid seam.
func _fit_waist() -> void:
	var pelvis := _body.transform.affine_inverse() * _leg_rig.transform
	_waist_rig.set_bone_pose_position(1, pelvis.origin)
	_waist_rig.set_bone_pose_rotation(1, pelvis.basis.get_rotation_quaternion())


func _bend_knee(side: int, angle: float) -> void:
	_knees[side].rotation.x = angle
	_trouser_rigs[side].set_bone_pose_rotation(1, Quaternion(Vector3.RIGHT, angle))


func _fit_ankle(side: int) -> void:
	_trouser_rigs[side].set_bone_pose_rotation(2, _ankles[side].basis.get_rotation_quaternion())


func stride(phase: float, amount: float, leg_swing: float) -> void:
	_tail_step = Vector2.ZERO
	_swing_upper_body(phase, amount)
	_leg_rig.transform = _body.transform
	_fit_waist()
	for side in 2:
		var step := sin(phase + PI * side)
		_hips[side].rotation.x = step * amount * leg_swing
		_bend_knee(side, -maxf(0.0, step) * 0.31 * amount)
		_ankles[side].rotation.x = 0.0
		_fit_ankle(side)


# Cycle phase, route cycle count and nominal local cycle length. A
# route ends in the same double-support phase in which it starts.
var _gait_cached_length := NAN
var _gait_cached_scale := NAN
var _gait_cached_variant := -1
var _gait_nominal := 0.0
var _gait_route_metres := 0.0
var _gait_cycles := 0.0
var _gait_middle := 0.0
var _gait_start_metres := 0.0
var _gait_short := true


func route_gait(distance: float, route_length: float) -> Vector3:
	var scale_x := scale.x
	var travel := distance / scale_x
	# Route length, stature and variant stay fixed during ordinary
	# walking and the yield look-ahead. Cache only their exact scalar
	# terms, never the changing phase or a rounded Vector3.
	if _gait_cached_length != route_length or _gait_cached_scale != scale_x or _gait_cached_variant != variant:
		_gait_cached_length = route_length
		_gait_cached_scale = scale_x
		_gait_cached_variant = variant
		_gait_nominal = 0.90 + float(variant % 5) * 0.025
		if route_length > 0.0:
			_gait_nominal = ROUTE_WALK_CYCLE_METRES[variant % ROUTE_WALK_CYCLE_METRES.size()]
		_gait_route_metres = route_length / scale_x
		_gait_short = _gait_route_metres <= _gait_nominal * 3.0
		if not _gait_short:
			var end_discount := ROUTE_SHORT_CYCLES * (1.0 - ROUTE_END_RATIO)
			_gait_cycles = roundf(_gait_route_metres / _gait_nominal + 2.0 * end_discount)
			_gait_middle = _gait_route_metres / (_gait_cycles - 2.0 * end_discount)
			_gait_start_metres = ROUTE_SHORT_CYCLES * _gait_middle * ROUTE_END_RATIO
	if _gait_short:
		return Vector3(travel / _gait_nominal, 0.0, _gait_nominal)
	var cycle := (travel - _gait_start_metres) / _gait_middle + ROUTE_SHORT_CYCLES
	if travel < _gait_start_metres:
		cycle = _route_end_cycle(maxf(0.0, travel) / _gait_middle)
	elif travel > _gait_route_metres - _gait_start_metres:
		cycle = _gait_cycles - _route_end_cycle(maxf(0.0, _gait_route_metres - travel) / _gait_middle)
	return Vector3(cycle + ROUTE_ENDPOINT_PHASE, _gait_cycles, _gait_middle)


func walk(distance: float, amount: float, route_length := 0.0, strap_pause := 0.0, display_arms := -1.0, display_rise := -1.0) -> void:
	# Two footfalls per cycle. During stance, the foot moves back in local
	# coordinates by exactly the distance the person moves forward in world space.
	var stride_length := 0.90 + float(variant % 5) * 0.025
	var route := route_gait(distance, route_length)
	var cycle := route.x
	if _hair_tail != null:
		_tail_step = Vector2(-0.072 * (1.0 + cos(2.0 * TAU * cycle)), 0.17 * sin(TAU * cycle)) * amount
	# Counter-swing peaks at a footfall, not as the weight passes over the shoe.
	_swing_upper_body(TAU * (cycle + 0.5 - STANCE_FRACTION * 0.5), amount, true, true, display_arms)
	# As the weight passes over each shoe, let the chest follow it across
	# the waist. The shoulders counter-twist between those loaded moments.
	# Tilt about the waist rather than sliding the pelvis or the feet.
	var carriage: float = WALK_WEIGHT_SHIFT[variant % WALK_WEIGHT_SHIFT.size()]
	var transfer := cos(TAU * (cycle - STANCE_FRACTION * 0.5))
	_body.rotation.z = (0.008 + 0.047 * carriage * transfer) * amount
	_body.rotation.y *= 1.42
	var dip_per_weight := 0.060 - 0.009 * cos(TAU * (2.0 * cycle - STANCE_FRACTION))
	var dip := dip_per_weight * amount
	if not surveyor and outfit_id == "quilted vest" and route.y > 0.0:
		# Rise over one loaded leg rather than staying in the same crouch.
		# Keep both the two-foot transfer and the route-end pose untouched.
		var step := fposmod(cycle, 0.5)
		var over_one_shoe := smoothstep(0.08, 0.22, step) * (1.0 - smoothstep(0.33, 0.47, step))
		var from_endpoint := minf(cycle - ROUTE_ENDPOINT_PHASE, route.y + ROUTE_ENDPOINT_PHASE - cycle)
		var full_stride := smoothstep(0.65, 1.30, from_endpoint) * smoothstep(0.70, 0.99, amount)
		dip -= 0.026 * over_one_shoe * full_stride
	var waist := Vector3.UP * HIP_HEIGHT
	# The chest rises with the release instead of snapping above the pelvis.
	# Keep the original leg drop; the waist skin stays anchored to it below.
	var visible_dip := dip if display_rise < 0.0 else dip_per_weight * display_rise
	_body.position = Vector3.DOWN * visible_dip + waist - _body.basis * waist
	_leg_rig.position.y = -dip
	if not surveyor and (variant == 0 or variant == 1 or variant == 3 or variant == 4):
		_leg_rig.position.z = 0.0
	# Counterpose the hips at footfall, then solve each leg back onto its
	# original shoe target so load transfer cannot yaw or drag the soles.
	var hip_turn: float = WALK_HIP_TURN[variant % WALK_HIP_TURN.size()]
	_leg_rig.rotation = Vector3(0.0, sin(TAU * (cycle + 0.5 - STANCE_FRACTION * 0.5)) *
		hip_turn * smoothstep(0.15, 0.65, amount), 0.0)
	var counterpose := absf(_leg_rig.rotation.y) > 0.000001
	var route_shoes := route.y > 0.0 and _route_walk_shoes(cycle, distance / scale.x, route.y, route.z)
	if not route_shoes and not _walk_shoes(cycle, stride_length, amount, counterpose):
		# Keep the original targets even if a future style cannot reach
		# both of them with its hips turned.
		_leg_rig.rotation.y = 0.0
		_walk_shoes(cycle, stride_length, amount, false)
	_fit_waist()
	if not surveyor and variant % Wardrobe.LOOKS.size() == 1:
		# Keep the strap hand near the chest while the other arm swings.
		# Aim in chest space so the grip follows the torso, not the camera.
		var walk_grip := smoothstep(0.38, 0.91, amount)
		var grip_weight := lerpf(walk_grip, maxf(walk_grip, 0.92), strap_pause)
		if grip_weight > 0.001:
			var palm := _body.to_local(wheel_palm_position(0))
			var target := palm.lerp(COMMUTER_STRAP_REACH, grip_weight)
			target.z -= 0.04 * sin(PI * grip_weight)
			# Keep the palm on its authored path. At low speed, aim the
			# elbow in the usual swing plane before easing it outward
			# into the full strap grip; no extra pose is carried over.
			var rig := _arm_rigs[0]
			var swing_elbow := _body.to_local(rig.to_global(rig.get_bone_pose(1).origin))
			var elbow_room := maxf(smoothstep(0.38, 0.71, amount), strap_pause * 0.79)
			_reach_arm(0, _body.to_global(target), swing_elbow, elbow_room)
			_arms_reaching = true


# Keep contacts in route-distance space, shrinking just the setup and
# settle steps. At each stationary endpoint both full soles share the
# turning rig's original anchor positions.
func _route_end_distance(cycle: float) -> float:
	var discount := 1.0 - ROUTE_END_RATIO
	return cycle * (1.0 - 2.0 * discount + discount * cycle / ROUTE_SHORT_CYCLES)


# Invert the endpoint distance curve, matching phase speed where the
# shorter step blends into the ordinary middle of the route.
func _route_end_cycle(distance: float) -> float:
	var discount := 1.0 - ROUTE_END_RATIO
	var slope := 1.0 - 2.0 * discount
	return 2.0 * distance / (slope + sqrt(slope * slope + 4.0 * discount * distance / ROUTE_SHORT_CYCLES))


func _route_stance_anchor(touch: float, cycles: float, middle: float) -> float:
	if touch <= 0.0:
		return 0.0
	var end_discount := ROUTE_SHORT_CYCLES * (1.0 - ROUTE_END_RATIO)
	var length := middle * (cycles - 2.0 * end_discount)
	if touch + STANCE_FRACTION >= cycles:
		return length
	var center := touch + STANCE_FRACTION * 0.5
	if center < ROUTE_SHORT_CYCLES:
		return _route_end_distance(center) * middle
	if center > cycles - ROUTE_SHORT_CYCLES:
		return length - _route_end_distance(cycles - center) * middle
	return (center - end_discount) * middle


func _route_walk_shoes(cycle: float, travel: float, cycles: float, middle: float) -> bool:
	var left := _route_shoe_target(0, cycle, travel, cycles, middle)
	var right := _route_shoe_target(1, cycle, travel, cycles, middle)
	if not surveyor and (variant == 0 or variant == 1 or variant == 3 or variant == 4):
		var shift := _route_endpoint_shift(left, right, cycle, cycles)
		if not is_zero_approx(shift):
			# Balance between the existing targets before the short turnaround
			# steps run out of leg reach. Neither target follows the pelvis.
			_leg_rig.position.z = shift
			var drop := maxf(jog_support_drop(0, left), jog_support_drop(1, right))
			if drop <= 0.09:
				_leg_rig.position.y -= drop
				if hold_jog_shoe(0, left) and hold_jog_shoe(1, right):
					_body.position += Vector3(0.0, -drop, shift * 0.38)
					return true
				_leg_rig.position.y += drop
			# Unusual routes can still use the unchanged solver and fallback.
			_leg_rig.position.z = 0.0
	var extra_drop := maxf(jog_support_drop(0, left), jog_support_drop(1, right))
	if not surveyor and variant == 2:
		extra_drop = _dock_endpoint_support(extra_drop, cycle, cycles)
	if extra_drop > 0.09:
		return false
	_body.position.y -= extra_drop
	_leg_rig.position.y -= extra_drop
	return hold_jog_shoe(0, left) and hold_jog_shoe(1, right)


func _route_endpoint_shift(left: Transform3D, right: Transform3D, cycle: float, cycles: float) -> float:
	var edge := minf(cycle - ROUTE_ENDPOINT_PHASE, cycles + ROUTE_ENDPOINT_PHASE - cycle)
	var weight := smoothstep(0.17, 0.41, edge) * (1.0 - smoothstep(0.70, 1.02, edge))
	if weight <= 0.0:
		return 0.0
	var left_z := to_local(left.origin).z - _hips[0].position.z
	var right_z := to_local(right.origin).z - _hips[1].position.z
	# Smoothly limit fore-aft pelvis sway to 100 mm in the unscaled rig.
	return 0.10 * tanh((left_z + right_z) / 0.20) * weight


func _dock_endpoint_support(required: float, cycle: float, cycles: float) -> float:
	# Let the dock worker settle before the short turnaround step demands
	# its full reach. Keep the original sole targets and never use less
	# drop than the leg solver needs at this phase.
	var route_phase := cycle - ROUTE_ENDPOINT_PHASE
	var edge := minf(route_phase, cycles - route_phase)
	var authored := 0.055 * smoothstep(0.22, 0.49, edge) * (1.0 - smoothstep(0.57, 0.84, edge))
	var softness := 0.022 * smoothstep(0.0, 0.02, authored)
	if softness <= 0.00001 or required >= 0.09:
		return required
	var blend := maxf(0.0, softness - absf(required - authored))
	return minf(0.09, maxf(required, authored) + blend * blend / (4.0 * softness))


# An exact touchdown persists across many gait frames. Keep only the
# two anchor distances for each shoe; changing route length or phase
# invalidates the corresponding scalar input, not the animated pose.
var _route_anchor_cycles := NAN
var _route_anchor_middle := NAN
var _route_anchor_touch: Array[float] = [NAN, NAN]
var _route_anchor_start: Array[float] = [0.0, 0.0]
var _route_anchor_end: Array[float] = [0.0, 0.0]


func _route_shoe_target(side: int, cycle: float, travel: float, cycles: float, middle: float) -> Transform3D:
	var phase := fposmod(cycle + 0.5 * side, 1.0)
	var touchdown := cycle - phase - ROUTE_ENDPOINT_PHASE
	if cycles != _route_anchor_cycles or middle != _route_anchor_middle:
		_route_anchor_cycles = cycles
		_route_anchor_middle = middle
		_route_anchor_touch[0] = NAN
		_route_anchor_touch[1] = NAN
	if touchdown != _route_anchor_touch[side]:
		_route_anchor_touch[side] = touchdown
		_route_anchor_start[side] = _route_stance_anchor(touchdown, cycles, middle)
		_route_anchor_end[side] = _route_stance_anchor(touchdown + 1.0, cycles, middle)
	var step_start := _route_anchor_start[side]
	var track := step_start
	var lift := 0.0
	var roll := 0.0
	if phase > STANCE_FRACTION:
		var step_end := _route_anchor_end[side]
		var swing := inverse_lerp(STANCE_FRACTION, 1.0, phase)
		track = lerpf(step_start, step_end, smoothstep(0.0, 1.0, swing))
		var length_ratio := minf(absf(step_end - step_start) / middle, 1.0)
		var profile: Vector3 = RESIDENT_SWING[variant % RESIDENT_SWING.size()]
		var arc := sin(PI * swing)
		# Preserve exact planted targets and zero-height transition endpoints.
		lift = profile.x * length_ratio * arc * arc * (1.0 + profile.z * cos(PI * swing))
		# Forward is -Z: trail the toe after release, then raise it as
		# the foot reaches ahead. Both ends retain the flat planted pose.
		roll = -1.30 * profile.y * length_ratio * sin(TAU * swing) * arc
	var hip := _hips[side].position
	var target := Transform3D(Basis(Vector3.RIGHT, roll), Vector3(hip.x, SOLE_HEIGHT + lift, hip.z + travel - track))
	return global_transform * target


func _walk_shoes(cycle: float, stride_length: float, amount: float, counterpose: bool) -> bool:
	for side in 2:
		var foot_phase := fposmod(cycle + 0.5 * side, 1.0)
		var stance_edge := stride_length * STANCE_FRACTION * 0.5
		var foot_z := stride_length * (foot_phase - STANCE_FRACTION * 0.5)
		var lift := 0.0
		var roll := 0.0
		if foot_phase > STANCE_FRACTION:
			var swing := inverse_lerp(STANCE_FRACTION, 1.0, foot_phase)
			# Cancel route translation as in stance, then ease the actual
			# forward travel of the raised shoe. The world-space ankle
			# starts and finishes swing at the planted foot's zero speed.
			foot_z = stance_edge + stride_length * ((1.0 - STANCE_FRACTION) * swing -
				smoothstep(0.0, 1.0, swing))
			lift = 0.105 * pow(sin(PI * swing), 2.0)
			roll = 0.13 * sin(TAU * swing) * sin(PI * swing)
		var height := lift * amount + SOLE_HEIGHT + 0.007 * (1.0 - amount)
		var angle := roll * amount
		var back := foot_z * amount
		if not counterpose:
			_place_foot(side, back, height, angle)
			continue
		var hip := _hips[side].position
		var target := Transform3D(Basis(Vector3.RIGHT, angle), Vector3(hip.x, height, hip.z + back))
		if not hold_jog_shoe(side, global_transform * target):
			return false
	return true


func reach_car_handle(amount: float, target: Vector3, hand: int, left: Transform3D, right: Transform3D,
		brace := 0.0) -> bool:
	amount = clampf(amount, 0.0, 1.0)
	_swing_upper_body(0.0, 0.0)
	_leg_rig.transform = Transform3D.IDENTITY
	var drop := maxf(jog_support_drop(0, left), jog_support_drop(1, right))
	if not is_finite(drop):
		return false
	drop = maxf(drop + 0.005, 0.13 * amount)
	_leg_rig.position.y = -drop
	_body.position.y = -drop
	var hip := Vector3.UP * HIP_HEIGHT
	_body.rotation.x = -0.33 * amount + 0.11 * brace
	_body.position += hip - _body.basis * hip
	_head_pivot.rotation.x = 0.20 * amount - 0.07 * brace
	_head_pivot.rotation.y = 0.0
	_fit_neck()
	_fit_waist()
	var neutral := wheel_palm_position(hand)
	_reach_arm(hand, neutral.lerp(target, amount))
	if brace > 0.0:
		var free := 1 - hand
		_shoulders[free].rotation.x -= 0.32 * brace
		_shoulders[free].rotation.z += (-0.13 if free == 0 else 0.13) * brace
		_bend_elbow(free, 0.10 + 0.13 * brace)
	_arms_reaching = true
	var left_ok := hold_jog_shoe(0, left)
	var right_ok := hold_jog_shoe(1, right)
	return left_ok and right_ok


func duck_toward_door(amount: float, left: Transform3D, right: Transform3D) -> bool:
	_swing_upper_body(0.0, 0.0)
	_leg_rig.transform = Transform3D.IDENTITY
	var support := maxf(jog_support_drop(0, left), jog_support_drop(1, right))
	if not is_finite(support):
		return false
	var drop := maxf(support + 0.005, 0.235 * amount)
	_leg_rig.position.y = -drop
	_body.position.y = -drop
	var hips := Vector3.UP * HIP_HEIGHT
	_body.rotation.x = -0.87 * amount
	_body.position += hips - _body.basis * hips
	_head_pivot.rotation = Vector3(0.28 * amount, 0.0, 0.0)
	_fit_neck()
	for side in 2:
		_shoulders[side].rotation.x -= 0.39 * amount
		_bend_elbow(side, 0.10 + 0.60 * amount)
	_fit_waist()
	var left_ok := hold_jog_shoe(0, left)
	var right_ok := hold_jog_shoe(1, right)
	return left_ok and right_ok


# Keep the two planted boots while the upper body settles away from the
# closing door. The hands follow the retreat rather than reaching for it.
func balance_clear_of_door(door_side: int, amount: float) -> void:
	var hips := Vector3.UP * HIP_HEIGHT
	var before := _body.basis * hips
	var roll := (0.045 if door_side == 0 else -0.045) * amount
	_body.rotation.x += 0.14 * amount
	_body.rotation.z += roll
	_body.position += before - _body.basis * hips
	_head_pivot.rotation.x -= 0.09 * amount
	_head_pivot.rotation.z -= roll * 0.45
	_fit_neck()
	for side in 2:
		_shoulders[side].rotation.x -= 0.09 * amount
		_fit_shoulder(side)
	_fit_waist()


func entry_pose() -> Array[Transform3D]:
	var pose: Array[Transform3D] = []
	for joint in _entry_joints():
		pose.append(joint.transform)
	for rig in _arm_rigs:
		pose.append(rig.get_bone_pose(1))
	return pose


func apply_entry_pose(from: Array[Transform3D], to: Array[Transform3D], weight: float) -> void:
	var joints := _entry_joints()
	for i in joints.size():
		joints[i].transform = from[i].interpolate_with(to[i], weight)
	for side in 2:
		var elbow := joints.size() + side
		_arm_rigs[side].set_bone_pose(1, from[elbow].interpolate_with(to[elbow], weight))
		_trouser_rigs[side].set_bone_pose_rotation(1, _knees[side].basis.get_rotation_quaternion())
		_fit_ankle(side)
		_fit_shoulder(side)
	_fit_neck()
	_fit_waist()
	_arms_reaching = true


func _entry_joints() -> Array[Node3D]:
	var joints: Array[Node3D] = [_body, _leg_rig, _head_pivot]
	for side in 2:
		joints.append_array([_shoulders[side], _hips[side], _knees[side], _ankles[side]])
	return joints


func lift_boarding_boot(side: int, pose: Transform3D) -> bool:
	# A bent two-bone leg can take a sideways step over a sill. The normal
	# grounded gait uses a tighter lateral joint envelope.
	var delta := _leg_rig.to_local(pose.origin) - _hips[side].position
	var reach := delta.length()
	if reach < 0.09 or reach > THIGH + SHIN - 0.002:
		return false
	var axis := delta / reach
	var bias := Vector3.FORWARD.slide(axis)
	if bias.length_squared() < 0.01:
		bias = Vector3.UP.slide(axis)
	var along := (THIGH * THIGH - SHIN * SHIN + reach * reach) / (2.0 * reach)
	var upper_link := axis * along + bias.normalized() * sqrt(maxf(0.0, THIGH * THIGH - along * along))
	var upper := upper_link.normalized()
	var lower := (delta - upper_link).normalized()
	var right := lower.cross(upper).normalized()
	var up := -upper
	_hips[side].basis = Basis(right, up, right.cross(up)).orthonormalized()
	_bend_knee(side, -acos(clampf(upper.dot(lower), -1.0, 1.0)))
	_ankles[side].basis = _knees[side].global_basis.orthonormalized().inverse() * pose.basis.orthonormalized()
	_fit_ankle(side)
	return true


func seated_at_wheel(steer: float, left_grip: Vector3, right_grip: Vector3,
		roll := 0.0, capture_glance := 0.0, reverse_glance := 0.0, fit_legs := true) -> void:
	# Every seated limb is posed again below. Only the neutral torso
	# setup and pelvis transform are needed before that final pose.
	_tail_step = Vector2.ZERO
	_swing_upper_body(0.0, 0.0, false, false)
	_leg_rig.transform = _body.transform
	if _arms_reaching:
		for side in 2:
			_shoulders[side].position = _shoulder_rest[side].origin
	var steer_amount := clampf(steer, -1.0, 1.0)
	_body.rotation.x = -0.065
	# Pivot at the seat instead of the character origin. Leave the thighs
	# and shoes fixed, and solve both palm contacts after shifting the chest.
	var seat := Vector3.UP * HIP_HEIGHT
	var neutral_seat := _body.basis * seat
	# Leave the reaching arm enough room at full left steering lock.
	var reverse_twist := 1.0 - 0.58 * smoothstep(0.14, 0.87, maxf(steer_amount, 0.0))
	_body.rotation = Vector3(_body.rotation.x, -0.13 * reverse_glance * reverse_twist, roll)
	_body.position = neutral_seat - _body.basis * seat
	_fit_waist()
	_head_pivot.rotation = Vector3(0.04 - 0.16 * capture_glance + 0.035 * reverse_glance,
		lerpf(steer_amount * 0.12, -0.80, reverse_glance), -0.34 * roll)
	_fit_neck()
	for side in 2:
		# A built-in driver never leaves the seat; its hips, knees and
		# ankles keep this local pose while torso, hands and head move.
		if fit_legs:
			_hips[side].rotation.x = 1.42
			_bend_knee(side, -1.38)
			_ankles[side].rotation.x = -0.04
			_fit_ankle(side)
		_reach_arm(side, left_grip if side == 0 else right_grip)
	_arms_reaching = true


func _reach_arm(side: int, target: Vector3, swing_elbow := Vector3.INF, settle := 1.0) -> void:
	# Fit the existing two-bone arm to the palm contact, with elbows
	# biased down and slightly out. This solve moves visuals only.
	var shoulder := _shoulders[side]
	var delta := _body.to_local(target) - shoulder.position
	var palm_length := WHEEL_PALM.length()
	var reach := clampf(delta.length(), 0.05, UPPER_ARM + palm_length - 0.003)
	var forward := delta.normalized()
	var sign_side := -1.0 if side == 0 else 1.0
	var pole := Vector3(sign_side * 0.36, -0.92, 0.24).slide(forward).normalized()
	if settle < 1.0 and swing_elbow.is_finite():
		var swing_pole := (swing_elbow - shoulder.position).slide(forward)
		if swing_pole.length_squared() > 0.000001:
			pole = swing_pole.normalized().slerp(pole, settle).normalized()
	var along := (reach * reach + UPPER_ARM * UPPER_ARM - palm_length * palm_length) / (2.0 * reach)
	var elbow := forward * along + pole * sqrt(maxf(0.0, UPPER_ARM * UPPER_ARM - along * along))
	var upper := elbow.normalized()
	var forearm := (forward * reach - elbow).normalized()
	var axis := upper.cross(forearm).normalized()
	var up := -upper
	shoulder.basis = Basis(axis, up, axis.cross(up)).orthonormalized()
	var bend := acos(clampf(upper.dot(forearm), -1.0, 1.0))
	_bend_elbow(side, bend - atan2(-WHEEL_PALM.z, -WHEEL_PALM.y))


func wheel_palm_position(side: int) -> Vector3:
	var rig := _arm_rigs[side]
	return rig.to_global(rig.get_bone_pose(1) * WHEEL_PALM)


func jog(distance: float, amount: float, turn_dip := 0.0, cut_arms := -1.0) -> void:
	clear_jog_heel()
	var cycle := distance / (JOG_CYCLE_METRES * scale.x)
	var arm_phase := TAU * (cycle + 0.5 - JOG_STANCE * 0.5)
	_swing_upper_body(arm_phase, amount)
	var half_cycle := fposmod(cycle, 0.5)
	# Drop over the leading shoe at contact, rise during suspension.
	var dip := 0.101 - 0.052 * sin(PI * half_cycle / JOG_STANCE)
	if half_cycle > JOG_STANCE:
		dip = 0.101 - 0.067 * sin(PI * inverse_lerp(JOG_STANCE, 0.5, half_cycle))
	dip = dip * amount + turn_dip
	_body.position.y = -dip
	_leg_rig.position.y = -dip
	_leg_rig.rotation = Vector3.ZERO
	var spine := Vector3(0, 0.95, 0)
	var before := _body.basis * spine
	_body.rotation.x = -0.11 * amount
	if surveyor:
		# Positive roll takes the chest over the left shoe in mid-support;
		# the next half-cycle mirrors it. Keep the same waist pivot and feet.
		_body.rotation.z -= cos(arm_phase - 0.50) * 0.058 * smoothstep(0.42, 0.96, amount)
	_body.position += before - _body.basis * spine
	_fit_waist()
	var edge := JOG_CYCLE_METRES * JOG_STANCE * 0.5
	for side in 2:
		var phase := fposmod(cycle + 0.5 * side, 1.0)
		var back := JOG_CYCLE_METRES * (phase - JOG_STANCE * 0.5)
		var lift := 0.0
		var roll := 0.0
		if phase > JOG_STANCE:
			var swing := inverse_lerp(JOG_STANCE, 1.0, phase)
			back = lerpf(edge, -edge, smoothstep(0.0, 1.0, swing))
			lift = 0.24 * pow(sin(PI * swing), 2.0)
			roll = 0.25 * sin(TAU * swing) * sin(PI * swing)
		_place_foot(side, back * amount, lift * amount + SOLE_HEIGHT + 0.007 * (1.0 - amount), roll * amount)
		var arm := sin(arm_phase + PI * side)
		var visible_arms := amount
		if surveyor and cut_arms >= 0.0:
			visible_arms = cut_arms
			_shoulders[side].rotation.x = -(0.28 + 0.23) * arm * visible_arms
		else:
			_shoulders[side].rotation.x -= 0.23 * arm * amount
		# Let the free forearm follow the player's shoulder by a fraction
		# of the stride, easing through neutral instead of locking in step.
		var elbow := smoothstep(0.0, 1.0, -sin(arm_phase + PI * side - 0.39)) if surveyor else maxf(0.0, -arm)
		_bend_elbow(side, lerpf(0.10, 0.46 + 0.24 * elbow, visible_arms))


# Rotate the upper body about the original waist anchor. The draw pose
# does not move the stitched pelvis rig, ankle targets or player camera.
func display_jog_stop_load(weight: float, braking_axis: Vector3) -> void:
	if not surveyor or weight <= 0.0:
		return
	var anchor := Vector3.UP * HIP_HEIGHT
	var before := _body.basis * anchor
	var pitch := 0.102 * weight
	var local_axis := global_basis.inverse() * braking_axis
	_body.basis = _body.basis.rotated(local_axis.normalized(), -pitch)
	_body.position += before - _body.basis * anchor
	_head_pivot.rotation.x += 0.61 * pitch
	_fit_waist()
	_fit_neck()


# Give only the airborne shoe an earlier tuck, with the same toe-off and apex.
func show_jog_heel(cycle: float, stance: float, amount: float) -> void:
	if not surveyor or amount <= 0.001:
		return
	for side in 2:
		var phase := fposmod(cycle + 0.5 * side, 1.0)
		var swing := inverse_lerp(stance, 1.0, phase)
		if swing <= 0.07 or swing >= 0.50:
			continue
		var recovery := inverse_lerp(0.07, 0.50, swing)
		var earlier := swing + 0.116 * pow(sin(PI * recovery), 2.0)
		var lift := 0.24 * (pow(sin(PI * earlier), 2.0) - pow(sin(PI * swing), 2.0))
		show_jog_heel_lift(side, lift * amount)


func show_jog_heel_lift(side: int, lift: float) -> void:
	var target := _ankles[side].global_transform
	var height := to_local(target.origin).y - SOLE_HEIGHT
	lift = minf(lift * smoothstep(0.025, 0.055, height), 0.24 - height)
	if lift <= 0.00001:
		return
	# Pose just the cloth skin and boot mesh. The hip, knee, ankle and all
	# contact-facing transforms retain the untouched nominal jog.
	target.origin += global_basis.y * lift
	var offset := _leg_rig.to_local(target.origin) - _hips[side].position
	var reach := offset.length()
	if reach > THIGH + SHIN - 0.001 or offset.y >= 0.0:
		return
	var lateral := atan2(offset.x, -offset.y)
	if absf(lateral) > 0.48:
		return
	var down := Vector2(offset.x, offset.y).length()
	var bend := acos(clampf((reach * reach - THIGH * THIGH - SHIN * SHIN) /
		(2.0 * THIGH * SHIN), -1.0, 1.0))
	var pitch := atan2(-offset.z, down) + atan2(SHIN * sin(bend), THIGH + SHIN * cos(bend))
	var hip := Basis(Vector3.BACK, lateral) * Basis(Vector3.RIGHT, pitch)
	var knee_world := _leg_rig.global_basis * hip * Basis(Vector3.RIGHT, -bend)
	var rig := _trouser_rigs[side]
	_display_heel_side = side
	_display_heel_lift = lift
	_display_heel_pants = rig.get_bone_pose_rotation(1)
	_display_heel_cuff = rig.get_bone_pose_rotation(2)
	rig.set_bone_pose_rotation(0, (_hips[side].basis.inverse() * hip).get_rotation_quaternion())
	rig.set_bone_pose_rotation(1, Quaternion(Vector3.RIGHT, -bend))
	var cuff := knee_world.orthonormalized().inverse() * target.basis.orthonormalized()
	rig.set_bone_pose_rotation(2, cuff.get_rotation_quaternion())
	_shoes[side].position = _ankles[side].to_local(target.origin)


# Clear the display pose before another animation takes over the cloth.
# A purely rendered ankle/cloth correction after the final contact solve.
# The physical ankle, leg pivots and plant cache stay at the nominal pose.
var _cut_saved_shoe: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]


func show_cut_air_shoe(side: int, target_local: Vector3) -> bool:
	var ankle := _ankles[side]
	var target := ankle.global_transform
	target.origin = to_global(target_local)
	return _show_cut_display_pose(side, target, false)


func show_cut_releasing_shoe(side: int, pose: Transform3D, lateral_limit := 0.35) -> bool:
	return _show_cut_display_pose(side, pose, true, lateral_limit)


func _show_cut_display_pose(side: int, target: Transform3D, orient_shoe: bool, lateral_limit := 0.35) -> bool:
	var ankle := _ankles[side]
	var off := _leg_rig.to_local(target.origin) - _hips[side].position
	var reach := off.length()
	if reach > THIGH + SHIN - 0.002 or off.y >= 0.0:
		return false
	var lateral := atan2(off.x, -off.y)
	if absf(lateral) > lateral_limit:
		return false
	var down := Vector2(off.x, off.y).length()
	var bend := acos(clampf((reach * reach - THIGH * THIGH - SHIN * SHIN) /
		(2.0 * THIGH * SHIN), -1.0, 1.0))
	var pitch := atan2(-off.z, down) + atan2(SHIN * sin(bend), THIGH + SHIN * cos(bend))
	var hip := Basis(Vector3.BACK, lateral) * Basis(Vector3.RIGHT, pitch)
	var knee_world := _leg_rig.global_basis * hip * Basis(Vector3.RIGHT, -bend)
	var rig := _trouser_rigs[side]
	_cut_display[side] = true
	_cut_saved_shoe[side] = _shoes[side].transform
	_cut_saved_leg[side] = rig.get_bone_pose(0)
	_cut_saved_pants[side] = rig.get_bone_pose_rotation(1)
	_cut_saved_cuff[side] = rig.get_bone_pose_rotation(2)
	rig.set_bone_pose_rotation(0, (_hips[side].basis.inverse() * hip).get_rotation_quaternion())
	rig.set_bone_pose_rotation(1, Quaternion(Vector3.RIGHT, -bend))
	rig.set_bone_pose_rotation(2, (knee_world.orthonormalized().inverse() *
		target.basis.orthonormalized()).get_rotation_quaternion())
	if orient_shoe:
		_shoes[side].global_transform = target
	else:
		_shoes[side].position = ankle.to_local(target.origin)
	return true


func clear_cut_air_shoes() -> void:
	for side in 2:
		if not _cut_display[side]:
			continue
		var rig := _trouser_rigs[side]
		rig.set_bone_pose(0, _cut_saved_leg[side])
		rig.set_bone_pose_rotation(1, _cut_saved_pants[side])
		rig.set_bone_pose_rotation(2, _cut_saved_cuff[side])
		_shoes[side].transform = _cut_saved_shoe[side]
		_cut_display[side] = false


func clear_jog_heel() -> void:
	var side := _display_heel_side
	if side < 0:
		return
	var rig := _trouser_rigs[side]
	rig.set_bone_pose_rotation(0, Quaternion.IDENTITY)
	rig.set_bone_pose_rotation(1, _display_heel_pants)
	rig.set_bone_pose_rotation(2, _display_heel_cuff)
	_shoes[side].position = Vector3.ZERO
	_display_heel_side = -1
	_display_heel_lift = 0.0


func _place_foot(side: int, back: float, height: float, roll: float) -> void:
	var down := HIP_HEIGHT + _leg_rig.position.y - height
	var bend := acos(clampf((down * down + back * back - THIGH * THIGH - SHIN * SHIN) /
		(2.0 * THIGH * SHIN), -1.0, 1.0))
	var hip := atan2(-back, down) + atan2(SHIN * sin(bend), THIGH + SHIN * cos(bend))
	_hips[side].rotation = Vector3(hip, 0, 0)
	_bend_knee(side, -bend)
	_ankles[side].rotation = Vector3(bend - hip + roll, 0, 0)
	_fit_ankle(side)


# Upper envelope of the reach constraints. A plain max switches slope
# when the other leg starts limiting reach. The short blend rounds that
# corner without ever asking either leg to reach farther.
func _turn_drop_max(a: float, b: float, width: float) -> float:
	var larger := maxf(a, b)
	if width <= 0.0 or is_inf(larger):
		return larger
	var overlap := maxf(0.0, width - absf(a - b))
	return larger + overlap * overlap / (4.0 * width)


func turn_steps(phase: float, left: Transform3D, right: Transform3D, support: int, load: float,
		curved := false) -> void:
	_tail_step = Vector2.ZERO
	var turn_weight := sin(PI * phase)
	_swing_upper_body(0.0, 0.0)
	_leg_rig.transform = Transform3D.IDENTITY
	var width := 0.030 * turn_weight * turn_weight if curved else 0.0
	var drop := _turn_drop_max(jog_support_drop(0, left), jog_support_drop(1, right), width)
	drop = _turn_drop_max(drop, 0.026 * turn_weight, width)
	_leg_rig.position.y = -drop
	_body.position.y = -drop
	# Bring the chest over the planted shoe and let the other arm trail.
	# This overlay is zero at each two-foot handover. Keep all ankle and
	# pelvis targets independent from the chest, as in the ordinary walk.
	var contact := to_local((left if support == 0 else right).origin)
	var lean_x := clampf(contact.x / 0.10, -1.0, 1.0)
	var lean_z := clampf(contact.z / 0.10, -1.0, 1.0)
	var waist := Vector3(0.0, HIP_HEIGHT, 0.0)
	_body.rotation = Vector3(0.076 * lean_z * load, -0.105 * turn_weight * turn_weight, -0.076 * lean_x * load)
	_body.position += waist - _body.basis * waist
	_body.position += Vector3(lean_x, 0.0, lean_z) * (0.016 * load)
	var elbow_rest := 0.10 + float(variant % 3 - 1) * 0.035
	for side in 2:
		var planted := side == support
		_shoulders[side].rotation.x = (-0.19 if planted else 0.15) * load
		if not surveyor and outfit_id == "dock worker" and not planted:
			# Open the unloaded arm for balance at mid-pivot, then return
			# it before the next sole takes the weight.
			var balance := turn_weight * turn_weight * load
			_shoulders[side].rotation.z += (-0.17 if side == 0 else 0.17) * balance
			_shoulders[side].rotation.y += (-0.37 if side == 0 else 0.37) * balance
		_bend_elbow(side, elbow_rest + (0.27 if planted else 0.085) * load)
	_fit_waist()
	hold_jog_shoe(0, left)
	hold_jog_shoe(1, right)


# Momentary upper-body anticipation on an ordinary turnaround. The
# two-foot handover, local gaze, route frame and support solver stay fixed.
func display_quilted_turn_lead(phase: float, direction: float) -> void:
	if phase <= 0.0 or phase >= 1.0 or is_zero_approx(direction):
		return
	var lead := 0.23 * sin(TAU * phase) * sin(PI * phase) * direction
	var waist := Vector3.UP * HIP_HEIGHT
	var before := _body.basis * waist
	_body.rotation.y += lead
	_body.position += before - _body.basis * waist
	_fit_waist()


# The dock worker's shoulders trail the initial step then catch up.
# Counter the chest rotation at the neck to keep the chosen gaze; the
# route, pelvis, soles and optional visitor acknowledgment stay put.
func display_dock_turn_weight(phase: float, direction: float, gaze: float) -> void:
	var roll_in := -0.25 * sin(TAU * phase) * sin(PI * phase) * direction
	var waist := Vector3.UP * HIP_HEIGHT
	var before := _body.basis * waist
	_body.rotation.y += roll_in
	_body.position += before - _body.basis * waist
	_head_pivot.rotation.y = gaze - applied_glance_chest - roll_in
	_fit_waist()
	_fit_neck()


# The older work-jacket resident briefly catches the turn with a bent
# right elbow instead of swinging a straight sleeve around the shoulders.
# The walking rig resets that shoulder's yaw and roll on each fresh sample.
func display_work_jacket_turn_release(phase: float, direction: float, freedom: float) -> void:
	var ease := smoothstep(0.12, 0.38, phase) * (1.0 - smoothstep(0.62, 0.92, phase)) * freedom
	if ease <= 0.0001:
		return
	var side := 1
	var shoulder: Node3D = _shoulders[side]
	var elbow := _arm_rigs[side].get_bone_pose_rotation(1).get_euler().x
	shoulder.rotation.x -= 0.11 * ease
	shoulder.rotation.y += 0.18 * ease * direction
	shoulder.rotation.z = lerpf(shoulder.rotation.z, 0.07, ease)
	_bend_elbow(side, elbow + 0.44 * ease)


func jog_support_drop(side: int, pose: Transform3D) -> float:
	var offset := _leg_rig.to_local(pose.origin) - _hips[side].position
	var budget := THIGH + SHIN - 0.004
	var available_height := budget * budget - offset.x * offset.x - offset.z * offset.z
	if available_height < 0.0:
		return INF
	return maxf(0.0, -offset.y - sqrt(available_height))


func hold_jog_shoe(side: int, pose: Transform3D) -> bool:
	var offset := _leg_rig.to_local(pose.origin) - _hips[side].position
	var lateral := atan2(offset.x, -offset.y)
	var reach := offset.length()
	if reach > THIGH + SHIN - 0.001 or absf(lateral) > 0.48 or offset.y >= 0.0:
		return false
	var down := Vector2(offset.x, offset.y).length()
	var bend := acos(clampf((reach * reach - THIGH * THIGH - SHIN * SHIN) /
		(2.0 * THIGH * SHIN), -1.0, 1.0))
	var hip := atan2(-offset.z, down) + atan2(SHIN * sin(bend), THIGH + SHIN * cos(bend))
	_hips[side].basis = Basis(Vector3.BACK, lateral) * Basis(Vector3.RIGHT, hip)
	_bend_knee(side, -bend)
	# Counter the leg rotations so the shoe keeps its original world yaw too.
	_ankles[side].basis = _knees[side].global_basis.orthonormalized().inverse() * pose.basis.orthonormalized()
	_fit_ankle(side)
	return true


func _swing_upper_body(phase: float, amount: float, walking := false, swing_arms := true, display_arms := -1.0) -> void:
	var step_offset := 0.0 if surveyor else float(variant % 3 - 1) * 0.035
	var profile := Vector4(0.0, 1.0, 1.0, 1.0)
	var elbow_bias := Vector2.ZERO
	if walking and not surveyor:
		profile = WALK_STYLES[variant % WALK_STYLES.size()]
		elbow_bias = WALK_ELBOW_BIAS[variant % WALK_ELBOW_BIAS.size()]
	# Exact same final Euler angles; apply once before fitting the sleeves.
	var phase_sine := sin(phase)
	_body.position = Vector3(0.0, (0.005 + 0.018 * absf(phase_sine)) * amount, 0.0)
	_body.rotation = Vector3(-profile.x * amount, -phase_sine * 0.044 * profile.y * amount,
		(0.012 + step_offset + phase_sine * 0.024) * amount)
	if not swing_arms:
		return
	# Reaching for the wheel writes the full shoulder basis. Restore the
	# authored roll and scale before returning to a phase-only arm swing.
	if _arms_reaching:
		for side in 2:
			_shoulders[side].transform = _shoulder_rest[side]
		_arms_reaching = false
	var visible_strength := display_arms if display_arms >= 0.0 and walking and surveyor else amount
	for side in 2:
		var step := sin(phase + PI * side)
		var arm_gain := profile.z if side == 0 else profile.w
		var shoulder_angles := _shoulders[side].rotation
		shoulder_angles.x = -step * (0.28 + step_offset) * visible_strength * arm_gain
		if not surveyor and ((outfit_id == "work jacket" and side == 1) or
				(outfit_id == "quilted vest" and side == 0)):
			# These waiting poses turn the shoulder outside the swing plane.
			# Remove the last frame’s turn before applying the next overlay.
			var home := _shoulder_home_angles[side]
			shoulder_angles.y = home.y
			shoulder_angles.z = home.z
		if walking and not surveyor and outfit_id == "work jacket" and side == 1:
			# The coat settles as the trailing elbow falls closer to the
			# hip, then opens again as the hand returns. This is carriage,
			# not a change to the gait, stride length or stance.
			var home := _shoulder_home_angles[side]
			var trail := smoothstep(0.02, 0.89, step) * smoothstep(0.44, 0.94, amount)
			shoulder_angles.z = home.z - 0.073 * trail
			shoulder_angles.y = home.y + 0.062 * trail
		if not surveyor and outfit_id == "track jacket":
			# Let the forward hand follow a shallow outward arc rather
			# than swinging in one vertical plane. Ease in after it
			# passes the hip so the trailing sleeve and rest pose stay put.
			var home := _shoulder_home_angles[side]
			var forward_swing := smoothstep(0.12, 0.82, -step) * smoothstep(0.48, 0.94, amount) if walking else 0.0
			shoulder_angles.z = home.z + (-0.057 if side == 0 else 0.057) * forward_swing
		if not surveyor and variant % WALK_STYLES.size() == 2:
			# The dock worker's broad arm swing passes outside the hip
			# on its way forward, then eases back toward the body.
			var outside := 0.081 * smoothstep(0.06, 0.82, -step) * amount if walking else 0.0
			var home := _shoulder_home_angles[side]
			# Start each sample at the authored yaw, including both handovers.
			shoulder_angles.y = home.y
			shoulder_angles.z = home.z + (-outside if side == 0 else outside)
		var flex := maxf(0.0, -step)
		if walking and surveyor:
			# A free elbow continues forward just after its shoulder
			# reverses, then eases open without changing the shoulder arc.
			flex = smoothstep(0.02, 0.94, -sin(phase + PI * side - 0.42)) * 1.29
		if walking and not surveyor:
			var style := variant % WALK_STYLES.size()
			if style == 0:
				# The work-jacket resident lets the forearm follow the
				# shoulder through the reversal instead of snapping straight.
				# Fade from the existing stop pose with the walking blend.
				var lag := 0.35 if side == 0 else 0.53
				var relaxed := 1.30 * smoothstep(-0.20, 0.91, -sin(phase + PI * side - lag))
				flex = lerpf(flex, relaxed, smoothstep(0.40, 0.90, amount))
			if style == 2 or style == 3:
				# The hand follows the shoulder rather than hinging at
				# exactly the same instant. Ease through the straight arm.
				var delay := 0.29 if style == 2 else 0.20
				flex = smoothstep(0.0, 1.0, -sin(phase + PI * side - delay))
		_shoulders[side].rotation = shoulder_angles
		_bend_elbow(side, 0.10 + step_offset + (flex * 0.17 * arm_gain + elbow_bias[side]) * visible_strength)


# Apply over a freshly sampled gait pose. The pelvis and legs don't move
# with this overlay, so a stationary character's soles stay on the ground.
func rest(seconds: float, strength: float, pitch_overlay := 0.0, roll_overlay := 0.0) -> void:
	var weight := smoothstep(0.0, 1.0, strength)
	var offset := float(face_id) * 1.17
	var shift := sin(seconds * TAU / (6.4 + float(face_id % 3) * 0.55) + 0.64 + offset)
	var breath := sin(seconds * TAU / 3.7 + offset * 0.5)
	_head_pivot.rotation.x = (0.012 * breath + pitch_overlay) * weight
	_head_pivot.rotation.z = (0.014 * shift + roll_overlay) * weight
	_fit_neck()
	if weight <= 0.0001:
		return
	var pivot := Vector3(0, 0.95, 0)
	var before := _body.basis * pivot
	_body.rotation.y += 0.028 * shift * weight
	_body.rotation.z -= 0.037 * shift * weight
	_body.position += before - _body.basis * pivot
	_body.position += Vector3(0.010 * shift, 0.005 * breath, -0.003 * breath) * weight
	_fit_waist()
	for side in 2:
		var opposite := -1.0 if side == 0 else 1.0
		_shoulders[side].rotation.x += (0.018 * breath + 0.038 * shift * opposite) * weight
		if surveyor and side == 1:
			# Let the unloaded wrist settle naturally rather than mirroring
			# the other hand. Leave the legs, head, and gait arc untouched.
			_shoulders[side].rotation.x -= 0.065 * weight
			var elbow := _arm_rigs[side].get_bone_pose_rotation(1).get_euler().x
			_bend_elbow(side, elbow + (0.19 + 0.027 * breath) * weight)
		else:
			_fit_shoulder(side)


# The player calls this only in the settled field idle, after recovery.
# Keep the physical stance and fitted waist fixed; move the chest and
# let the head compensate for the small change in carriage.
func show_surveyor_settled_lean(weight: float) -> void:
	if not surveyor or weight <= 0.0001:
		return
	var pivot := Vector3(0.0, 0.95, 0.0)
	var before := _body.basis * pivot
	var lean := 0.082 * weight
	_body.rotation.z += lean
	_body.position += before - _body.basis * pivot
	_head_pivot.rotation.z -= 0.80 * lean
	_fit_waist()
	_fit_neck()


# A quiet one-sided release over the freshly sampled walking pose.
# Do not change feet, hips, interaction targets or the right arm.
func show_surveyor_easy_arm(weight: float) -> void:
	if not surveyor or weight <= 0.0001:
		return
	clear_surveyor_easy_arm()
	_easy_arm_displayed = true
	_easy_arm_shoulder = _shoulders[0].rotation
	_easy_arm_elbow = _arm_rigs[0].get_bone_pose_rotation(1)
	_shoulders[0].rotation.z -= 0.065 * weight
	# A slightly rearward upper arm balances elbow flex; the wrist
	# stays beside the jacket instead of reaching out into space.
	_shoulders[0].rotation.x -= 0.055 * weight
	_bend_elbow(0, _easy_arm_elbow.get_euler().x + 0.30 * weight)


func clear_surveyor_easy_arm() -> void:
	if not _easy_arm_displayed:
		return
	_shoulders[0].rotation = _easy_arm_shoulder
	_arm_rigs[0].set_bone_pose_rotation(1, _easy_arm_elbow)
	_fit_shoulder(0)
	_easy_arm_displayed = false


# Late, reversible presentation of checking the hem of the survey vest.
# The normal pose remains authoritative for feet, reaching and boarding.
func show_field_vest_check(weight: float, adjust_cap := false) -> void:
	if not surveyor or weight <= 0.0001:
		return
	var shoulder := _shoulders[1]
	var rig := _arm_rigs[1]
	_field_display_active = true
	_field_display_shoulder = shoulder.transform
	_field_display_angles = shoulder.rotation
	_field_display_scale = shoulder.scale
	_field_display_elbow = rig.get_bone_pose_rotation(1)
	_field_display_head = _head_pivot.rotation
	# Keep the hand on the near side of the khaki canvas. No new prop and
	# no reaching from the opposite shoulder across the body.
	var target := _head_pivot.to_global(Vector3(0.122, 0.125, -0.116)) if adjust_cap \
		else _body.to_global(Vector3(0.108, 1.012, -0.148))
	_reach_arm(1, target)
	shoulder.transform = _field_display_shoulder.interpolate_with(shoulder.transform, weight)
	rig.set_bone_pose_rotation(1, _field_display_elbow.slerp(rig.get_bone_pose_rotation(1), weight))
	_fit_shoulder(1)
	_head_pivot.rotation.x -= (0.035 if adjust_cap else 0.15) * weight
	_head_pivot.rotation.y -= (0.025 if adjust_cap else 0.10) * weight
	_fit_neck()


func clear_field_vest_check() -> void:
	if not _field_display_active:
		return
	_shoulders[1].scale = _field_display_scale
	_shoulders[1].rotation = _field_display_angles
	_arm_rigs[1].set_bone_pose_rotation(1, _field_display_elbow)
	_head_pivot.rotation = _field_display_head
	_fit_shoulder(1)
	_fit_neck()
	_field_display_active = false


func level_relaxed_head(weight: float) -> void:
	if not surveyor or weight <= 0.0001:
		return
	# Keep a little natural sway instead of locking the head to world up.
	# The current head yaw and eye lead stay with the player's gaze.
	_head_pivot.rotation.z -= _body.rotation.z * 0.67 * weight
	_fit_neck()


func balance_walking_head(amount: float) -> void:
	# Keep walking gaze readable over body sway. The commuter keeps
	# looking ahead while one shoulder is carried into the strap.
	# Do not alter yaw, eyes or the idle nod.
	var style := variant % WALK_STYLES.size()
	if surveyor:
		return
	if style == 4:
		# Let the quilted vest rise over the support step without rolling
		# the head with the shoulders. Leave pitch, eyes and turn yaw alone.
		var steady := smoothstep(0.57, 0.95, amount)
		if steady > 0.0:
			_head_pivot.rotation.z -= _body.rotation.z * 0.72 * steady
			_fit_neck()
		return
	var weight := smoothstep(0.28, 0.92, amount)
	if weight <= 0.0:
		return
	if style == 1:
		_head_pivot.rotation.x -= 0.67 * weight * _body.rotation.x
		_head_pivot.rotation.z -= 0.59 * weight * _body.rotation.z
	else:
		_head_pivot.rotation.x -= (0.61 if style == 3 else 0.42) * weight * _body.rotation.x
		_head_pivot.rotation.z -= (0.69 if style == 0 else (0.72 if style == 3 else 0.58)) * weight * _body.rotation.z
	_fit_neck()


# At a queued sidewalk stop, bring the chest over the back foot rather
# than keeping a symmetrical walking pose. No hip or shoe transform moves.
func trailing_foot_side() -> float:
	return 1.0 if to_local(_ankles[1].global_position).z > to_local(_ankles[0].global_position).z else -1.0


func settle_wait(load: float, rear: float) -> void:
	var waist := Vector3.UP * HIP_HEIGHT
	var target := smoothstep(0.0, 1.0, load)
	var before := _body.basis * waist
	_body.rotation.z -= rear * 0.073 * target
	_body.position += before - _body.basis * waist + Vector3(0.020 * rear, 0.0, 0.017) * target
	# Keep the gaze level as the weight settles back.
	_head_pivot.rotation.z += rear * 0.039 * target
	_fit_waist()
	_fit_neck()
	if not surveyor and outfit_id == "work jacket":
		# Let the coat-side hand settle close to the pocket, without
		# lifting the elbow into the acknowledgment. Layer over the
		# freshly sampled arm swing so release has no carried pose.
		var rest_weight := smoothstep(0.30, 0.97, load)
		_shoulders[1].rotation.x -= 0.10 * rest_weight
		# Keep the elbow outside the coat. Turn the forearm in only
		# after the hand has moved forward; reverse that order on release.
		_shoulders[1].rotation.z += 0.09 * rest_weight
		_shoulders[1].rotation.y += 0.50 * smoothstep(0.56, 0.97, load)
		var elbow := _arm_rigs[1].get_bone_pose_rotation(1).get_euler().x
		_bend_elbow(1, elbow + 0.91 * rest_weight)
	elif not surveyor and outfit_id == "dock worker":
		# A lower loose hand gathers under its own elbow during a pause;
		# the other hand can still acknowledge the visitor independently.
		var weight := smoothstep(0.22, 0.92, load)
		if weight > 0.0001:
			var palm := _body.to_local(wheel_palm_position(0))
			var rig := _arm_rigs[0]
			var elbow := _body.to_local(rig.to_global(rig.get_bone_pose(1).origin))
			var free_goal := palm + Vector3(-0.032, 0.031, -0.096) * weight
			_reach_arm(0, _body.to_global(free_goal), elbow, 0.22 * weight)
	elif not surveyor and outfit_id == "quilted vest":
		# A relaxed hand on the outside of the waist. Set the elbow out
		# before drawing the hand inward, and unwind in the opposite order.
		var weight := smoothstep(0.24, 0.98, load)
		var prior_shoulder := _shoulders[0].rotation
		_shoulders[0].rotation = prior_shoulder + Vector3(-0.611 * weight,
			-0.262 * smoothstep(0.40, 0.98, load), -0.349 * weight)
		var elbow := _arm_rigs[0].get_bone_pose_rotation(1).get_euler().x
		_bend_elbow(0, elbow + 1.309 * weight)
	elif not surveyor and outfit_id == "track jacket":
		# The runner gathers both arms loosely in front while planted.
		# Let the free hip's arm lead the counterbalance, not both hands
		# snapping to the same pose. The original soles and body stay put.
		var weight := smoothstep(0.22, 0.97, load)
		for side in 2:
			var sign_side := -1.0 if side == 0 else 1.0
			var leading := 1.0 if not is_equal_approx(sign_side, rear) else 0.0
			_shoulders[side].rotation.x += lerpf(0.08, 0.15, leading) * weight
			var elbow := _arm_rigs[side].get_bone_pose_rotation(1).get_euler().x
			_bend_elbow(side, elbow + lerpf(0.25, 0.52, leading) * weight)


# Bank the track jacket into a moving curb arc without turning the route
# frame, pelvis, planted shoes or the eyes' authored look-ahead.
func display_track_corner_bank(amount: float) -> void:
	if surveyor or outfit_id != "track jacket" or absf(amount) < 0.0001:
		return
	var waist := Vector3.UP * HIP_HEIGHT
	var before := _body.basis * waist
	var roll := 0.16 * amount
	_body.rotation.z += roll
	_body.position += before - _body.basis * waist
	_head_pivot.rotation.z -= 0.79 * roll
	_fit_waist()
	_fit_neck()


func clear_curved_walk_arm() -> void:
	if _curve_arm_side < 0:
		return
	var side := _curve_arm_side
	_arm_rigs[side].set_bone_pose_rotation(0, _curve_arm_neutral)
	_arm_rigs[side].set_bone_pose_rotation(1, _curve_elbow_neutral)
	_curve_arm_side = -1


func show_curved_walk_arm(amount: float, outside: int) -> void:
	if surveyor or outfit_id != "track jacket" or amount <= 0.0:
		return
	_curve_arm_side = outside
	var rig := _arm_rigs[outside]
	_curve_arm_neutral = rig.get_bone_pose_rotation(0)
	_curve_elbow_neutral = rig.get_bone_pose_rotation(1)
	# Balance with a closer upper arm and a slightly flexed elbow.
	# The separate fitted shoulder cap and planted gait stay in place.
	var swing := Quaternion(Vector3.BACK, (-0.215 if outside == 0 else 0.215) * amount)
	rig.set_bone_pose_rotation(0, swing * _curve_arm_neutral)
	var bend := _curve_elbow_neutral.get_euler().x + 0.15 * amount
	rig.set_bone_pose_rotation(1, Quaternion(Vector3.RIGHT, bend))


# A brief chest-height signal from the commuter's free hand. The
# crossbody hand, hips, feet and sight target keep their existing pose.
func acknowledge_commuter_space(amount: float) -> void:
	if surveyor or outfit_id != "crossbody commuter" or amount <= 0.04:
		return
	var lift := inverse_lerp(0.04, 1.0, amount)
	var ease := lerpf(lift, smoothstep(0.0, 1.0, lift), 0.45)
	var palm := _body.to_local(wheel_palm_position(1))
	var finish := Vector3(0.300, 1.280, -0.215)
	var target := palm.lerp(finish, ease)
	target.x += 0.028 * sin(PI * ease)
	var rig := _arm_rigs[1]
	var elbow := _body.to_local(rig.to_global(rig.get_bone_pose(1).origin))
	_reach_arm(1, _body.to_global(target), elbow, smoothstep(0.14, 0.80, ease))
	_arms_reaching = true


# A quiet acknowledgment while stopped: lift the free arm only as far
# as the waist, then relax it before resuming the corner walk.
func acknowledge_track_wait(amount: float) -> void:
	if surveyor or outfit_id != "track jacket" or amount <= 0.04:
		return
	var weight := smoothstep(0.04, 1.0, amount)
	_curve_arm_side = 1
	var rig := _arm_rigs[1]
	_curve_arm_neutral = rig.get_bone_pose_rotation(0)
	_curve_elbow_neutral = rig.get_bone_pose_rotation(1)
	var outward := Quaternion(Vector3.BACK, 0.14 * weight)
	var lift := Quaternion(Vector3.RIGHT, 0.17 * weight)
	rig.set_bone_pose_rotation(0, lift * outward * _curve_arm_neutral)
	var elbow := _curve_elbow_neutral.get_euler().x + 0.52 * weight
	rig.set_bone_pose_rotation(1, Quaternion(Vector3.RIGHT, elbow))


func offer_sidewalk_space(amount: float) -> void:
	if surveyor or outfit_id != "dock worker" or amount <= 0.04:
		return
	# A low, open-sided offer of space, not a wave. The elbow eases a
	# little away from the ribs so the hand clears the hip as it lifts.
	# Layer on the current rest pose; leave the opposite arm and feet alone.
	var ease := smoothstep(0.04, 1.0, amount)
	var shoulder := _shoulders[1]
	shoulder.rotation.x += 0.17 * ease
	shoulder.rotation.z += 0.13 * ease
	var elbow := _arm_rigs[1].get_bone_pose_rotation(1).get_euler().x
	_bend_elbow(1, elbow + 0.82 * ease)


# Applied after the underlying gait pose, around the waist. Head aim is
# expressed in the route frame, so the local neck takes up less yaw.
func turn_chest_for_glance(twist: float, head_yaw: float) -> void:
	if is_zero_approx(twist) and is_zero_approx(applied_glance_chest):
		return
	applied_glance_chest = twist
	if not is_zero_approx(twist):
		var waist := Vector3.UP * HIP_HEIGHT
		var before := _body.basis * waist
		_body.rotation.y += twist
		_body.position += before - _body.basis * waist
		_fit_waist()
	_head_pivot.rotation.y = head_yaw - twist
	_fit_neck()


func look_sideways(yaw: float, eye_yaw := 0.0, notice := 0.0) -> void:
	_head_pivot.rotation.y = yaw
	_fit_neck()
	# Positive local yaw looks toward -X. Shift both irises in the same
	# direction within the existing eye paint, without rotating the eyelids.
	var bias := clampf(-eye_yaw / EYE_YAW_LIMIT, -1.0, 1.0)
	var step := roundi(bias * EYE_STEPS)
	if step != _eye_step:
		_eye_step = step
		for side in 2:
			_irises[side].mesh = _iris_meshes[side * (2 * EYE_STEPS + 1) + step + EYE_STEPS]
	if surveyor:
		return
	# A brief asymmetric brow lift accompanies noticing someone, not the
	# whole head turn. Swap only cached, individually fitted paint poses.
	# In the common neutral-expression state, both cached brow meshes
	# already match the exact zero strength. A release still resets them.
	if notice == 0.0 and is_finite(bias) and _brow_steps[0] == 0 and _brow_steps[1] == 0:
		return
	var notice_weight := clampf(notice, 0.0, 1.0)
	for side in 2:
		var strength := notice_weight * (0.72 + 0.28 * bias * float(2 * side - 1))
		var raised := roundi(strength * BROW_STEPS)
		if raised != _brow_steps[side]:
			_brow_steps[side] = raised
			_brows[side].mesh = _brow_meshes[side * (BROW_STEPS + 1) + raised]


func _neckline(collar: Material, complexion: Material, breadth: float) -> void:
	var width := lerpf(0.91, 1.12, inverse_lerp(0.88, 1.26, breadth))
	var head_profile: Vector4 = HEADS[face_id]
	var head_size := Vector3(head_profile.x, head_profile.y, 1.0)
	var face_mesh: MeshInstance3D = _head_pivot.get_node("FaceSkin")
	var rim := Face.neck_rim(face_mesh.mesh)
	var planes := _neck_join_surfaces(width, _head_pivot.position, head_size, rim)
	var collar_arrays: Array = planes[0]
	if not surveyor and face_id == 1 and collar is StandardMaterial3D:
		collar_arrays = _older_collar_finish(planes[0], collar.albedo_color)
		collar.albedo_color = Color.WHITE
		collar.vertex_color_use_as_albedo = true
		collar.vertex_color_is_srgb = true
	var neckline := _sampled_cloth_form(_body, collar, collar_arrays)
	neckline.name = "StreetCollar"
	_neck_rig = _joint_rig(_body, "NeckRig", "CollarAnchor", "HeadJoin", 0.0)
	var neck_material := complexion
	var neck_arrays: Array = planes[1]
	if not surveyor and face_id == 4 and complexion is StandardMaterial3D:
		# Subtle throat and lateral tendon pigment on the existing flexible
		# neck. Keep the upper rim at the exact face complexion and do not
		# mutate either the common geometry cache or the arm material.
		var skin_color: Color = complexion.albedo_color
		neck_arrays = _track_neck_pigment(planes[1], skin_color)
		# FaceSkin already uses the same white, sRGB vertex-pigment
		# finish. Reuse it without changing the face or creating an extra
		# render material; the arms still use their original complexion.
		neck_material = face_mesh.material_override
	elif not surveyor and face_id == 1 and complexion is StandardMaterial3D:
		# The older resident has softer lateral neck folds and deeper
		# collar shade. Reuse the face finish; keep the jaw seam exact.
		neck_arrays = _older_neck_pigment(planes[1], complexion.albedo_color)
		neck_material = face_mesh.material_override
	var neck := _sampled_cloth_form(_body, neck_material, neck_arrays)
	_attach_cloth(neck, _neck_rig, "StreetNeck", AABB(Vector3(-0.09, 1.40, -0.09), Vector3(0.18, 0.24, 0.18)))


func _older_collar_finish(stock: Array, cloth: Color) -> Array:
	# The work jacket has an open front collar rather than a rigid
	# horizontal tube. A small front dip leaves the rear and lower seam
	# untouched; darker inner fabric and a narrow satin edge define it.
	var arrays := stock.duplicate()
	var points: PackedVector3Array = stock[Mesh.ARRAY_VERTEX].duplicate()
	var colors := PackedColorArray()
	colors.resize(points.size())
	for i in points.size():
		var point := points[i]
		var rise := smoothstep(1.445, 1.493, point.y)
		var front := smoothstep(.015,.044,-point.z)
		points[i].y -= .009 * rise * front
		var shade := cloth.darkened(.16*rise*(.4+.6*front))
		var lip := smoothstep(1.475,1.493,point.y)
		colors[i] = shade.lightened(.10*lip)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	return arrays


func _track_neck_pigment(stock: Array, skin_color: Color) -> Array:
	# Same ordered six corners per neck quad as _neck_bind_arrays. Paint
	# once per distinct vertex; the face join ring (level 5) stays exact.
	var arrays := stock.duplicate()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var colors := PackedColorArray()
	colors.resize(arrays[Mesh.ARRAY_VERTEX].size())
	var shade_by_level: Array[float] = [0.12, 0.16, 0.14, 0.09, 0.04, 0.0]
	var corners: Array[Vector2i] = [Vector2i(0,0), Vector2i(1,0), Vector2i(1,1),
		Vector2i(0,0), Vector2i(1,1), Vector2i(0,1)]
	for row in 5:
		for side in Face.SEGMENTS:
			for j in corners.size():
				var step := (side + corners[j].x) % Face.SEGMENTS
				var level := row + corners[j].y
				var angle := TAU * step / Face.SEGMENTS
				var lateral := absf(cos(angle))
				var shadow: float = shade_by_level[level] * (0.60 + 0.40 * lateral)
				var tint := skin_color.darkened(shadow)
				colors[indices[(row * Face.SEGMENTS + side) * 6 + j]] = tint
	arrays[Mesh.ARRAY_COLOR] = colors
	return arrays


func _older_neck_pigment(stock: Array, skin_color: Color) -> Array:
	# Match existing mesh indices. The last ring joins the exact face
	# complexion, and no position, normal, influences or UVs are changed.
	var arrays := stock.duplicate()
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var colors := PackedColorArray()
	colors.resize(arrays[Mesh.ARRAY_VERTEX].size())
	var shade_by_level: Array[float] = [.16,.21,.17,.11,.045,0.0]
	var corners: Array[Vector2i] = [Vector2i(0,0),Vector2i(1,0),Vector2i(1,1),
		Vector2i(0,0),Vector2i(1,1),Vector2i(0,1)]
	for row in 5:
		for side in Face.SEGMENTS:
			for j in corners.size():
				var step := (side+corners[j].x)%Face.SEGMENTS
				var level := row+corners[j].y
				var angle := TAU*step/Face.SEGMENTS
				# A softly lit throat, with lateral folds at the two sides.
				var side_fold := absf(cos(angle))
				var shade: float = shade_by_level[level]*(.55+.45*side_fold)
				colors[ids[(row*Face.SEGMENTS+side)*6+j]]=skin_color.darkened(shade)
	arrays[Mesh.ARRAY_COLOR]=colors
	return arrays


func _neck_join_surfaces(width: float, pivot: Vector3, head_size: Vector3,
		rim: Array[PackedVector3Array]) -> Array:
	for prior in _neck_surfaces:
		if (prior.width == width and prior.pivot == pivot and prior.size == head_size
				and prior.rim == rim):
			return prior.arrays
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var collar_rings: Array[Vector4] = [
		Vector4(1.414, 0.076 * width, 0.066, 0.002),
		Vector4(1.466, 0.067 * width, 0.058, 0.003),
		Vector4(1.481, 0.060 * width, 0.052, 0.002),
		Vector4(1.493, 0.054 * width, 0.047, 0.001)]
	_append_profiles(surface, collar_rings, 10, PackedFloat32Array(), 3)
	surface.index()
	var arrays := [surface.commit_to_arrays(), _neck_bind_arrays(width, pivot, head_size, rim)]
	if _neck_surfaces.size() >= NECK_SURFACE_LIMIT:
		_neck_surfaces.pop_front()
	_neck_surfaces.append({"width": width, "pivot": pivot, "size": head_size, "rim": rim, "arrays": arrays})
	return arrays


func _neck_bind_arrays(width: float, pivot: Vector3, head_size: Vector3,
		rim: Array[PackedVector3Array]) -> Array:
	var rings: Array[Vector4] = [
		Vector4(1.443, 0.058 * width, 0.047, 0.003),
		Vector4(1.472, 0.053 * width, 0.046, 0.005),
		Vector4(1.493, 0.039 * width, 0.038, 0.000),
	]
	var normal_basis := Basis.from_scale(head_size).inverse().transposed()
	var top := 5
	var neck_points := PackedVector3Array()
	var rim_normals := PackedVector3Array()
	for i in Face.SEGMENTS:
		var theta := TAU * i / Face.SEGMENTS
		for ring in rings:
			neck_points.append(_vertex(ring, theta))
		var join := pivot + rim[0][i] * head_size
		var collar_tip := neck_points[-1]
		neck_points.append(collar_tip.lerp(join, 0.34))
		neck_points.append(collar_tip.lerp(join, 0.70))
		neck_points.append(join)
		rim_normals.append((normal_basis * rim[1][i]).normalized())
	var skin_weights := PackedFloat32Array([0.0, 0.0, 0.0, 0.29, 0.71, 1.0])
	# Adjacent triangles need the same normal for a given vertex. Compute
	# that normal once, then reproduce the original weighted corners.
	var stride := top + 1
	var normals := PackedVector3Array()
	normals.resize(neck_points.size())
	for step in Face.SEGMENTS:
		var prev := ((step + Face.SEGMENTS - 1) % Face.SEGMENTS) * stride
		var next := ((step + 1) % Face.SEGMENTS) * stride
		var start := step * stride
		for level in top:
			var i := start + level
			var slope := neck_points[i + 1] - neck_points[i - (1 if level > 0 else 0)]
			var n := slope.cross(neck_points[next + level] - neck_points[prev + level]).normalized()
			if level >= 3:
				n = n.slerp(rim_normals[step], 0.28 if level == 3 else 0.62).normalized()
			normals[i] = n
		normals[start + top] = rim_normals[step]
	var corners := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1),
		Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]
	var corner_indices := PackedInt32Array()
	corner_indices.resize(neck_points.size())
	corner_indices.fill(-1)
	var mesh_points := PackedVector3Array()
	var mesh_normals := PackedVector3Array()
	var mesh_bones := PackedInt32Array()
	var mesh_weights := PackedFloat32Array()
	var mesh_indices := PackedInt32Array()
	var bones := PackedInt32Array([0, 1, 0, 0])
	var weights: Array[PackedFloat32Array] = []
	for lower: float in skin_weights:
		weights.append(PackedFloat32Array([1.0 - lower, lower, 0.0, 0.0]))
	# Match the original SurfaceTool.index order: assign each distinct
	# step/level corner when it first appears in the triangle stream.
	for row in top:
		for side in Face.SEGMENTS:
			for corner: Vector2i in corners:
				var step := (side + corner.x) % Face.SEGMENTS
				var level := row + corner.y
				var i := step * stride + level
				if corner_indices[i] < 0:
					corner_indices[i] = mesh_points.size()
					mesh_points.append(neck_points[i])
					mesh_normals.append(normals[i])
					mesh_bones.append_array(bones)
					mesh_weights.append_array(weights[level])
				mesh_indices.append(corner_indices[i])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = mesh_points
	arrays[Mesh.ARRAY_NORMAL] = mesh_normals
	arrays[Mesh.ARRAY_BONES] = mesh_bones
	arrays[Mesh.ARRAY_WEIGHTS] = mesh_weights
	arrays[Mesh.ARRAY_INDEX] = mesh_indices
	return arrays


func _fit_neck() -> void:
	# Transfer the head's turn through the neck without taking the collar
	# or its chest attachment with it. The head's scale is cast-specific
	# mesh sizing, not joint movement.
	var angles := _head_pivot.rotation
	if angles.is_equal_approx(_neck_angles):
		return
	_neck_angles = angles
	var pivot := _head_pivot.position
	var rotation := Basis.from_euler(angles)
	_neck_rig.set_bone_pose_position(1, pivot - rotation * pivot)
	_neck_rig.set_bone_pose_rotation(1, rotation.get_rotation_quaternion())


func _head(hair_mat: Material) -> void:
	face_id = 0 if surveyor else variant % 5 + 1
	var profile: Vector4 = HEADS[face_id]
	var head := _pivot(_body, Vector3(0, 1.535, 0))
	head.name = "CharacterHead"
	_head_pivot = head
	head.scale = Vector3(profile.x, profile.y, 1.0)
	var facial_paint := _material(Color.WHITE)
	facial_paint.vertex_color_use_as_albedo = true
	facial_paint.vertex_color_is_srgb = true
	var face := MeshInstance3D.new()
	face.name = "FaceSkin"
	var cell := Face.mesh_and_probe_triangles(profile.z, profile.w, face_id, skin)
	face.mesh = cell[0]
	face.material_override = facial_paint
	head.add_child(face)
	var face_triangles: PackedVector3Array = cell[1]
	# The authored contours already carry their exact fitted vertices.
	# Construct a full index only when a stock asset misses or custom art
	# actually calls the procedural fitter.
	var fitted_face: Array[FaceSkinProbe] = []
	var probe_for_face := func() -> FaceSkinProbe:
		if fitted_face.is_empty():
			fitted_face.append(FaceSkinProbe.new(face_triangles, true, face_id))
		return fitted_face[0]
	var fitted_mouth: Array[FaceSkinProbe] = []
	var probe_for_mouth := func() -> FaceSkinProbe:
		if fitted_mouth.is_empty():
			fitted_mouth.append(FaceSkinProbe.new(_face_fit_patch(face_triangles, MOUTH_FIT_BOTTOM, MOUTH_FIT_TOP), true))
		return fitted_mouth[0]
	if surveyor:
		var nape := MeshInstance3D.new()
		nape.name = "FieldNape"
		nape.mesh = Face.field_nape(face_triangles, hair, skin)
		nape.material_override = facial_paint
		head.add_child(nape)
	_haircut(head, hair_mat, face_triangles)
	var iris := _material(hair.darkened(0.40))
	var brow := _material(hair.lerp(skin, 0.16))
	var brow_lift: float = [0.001, 0.0, 0.004, -0.002, 0.0, 0.005][face_id]
	var eye_spacing: float = [0.033, 0.035, 0.034, 0.035, 0.036, 0.032][face_id]
	# Both original ear shells share rigid head-local space and skin paint.
	# One surface keeps their exact relief and colors without another draw.
	var strokes := _fitted_strokes(face_triangles, null, eye_spacing, brow_lift, probe_for_face)
	var ears := MeshInstance3D.new()
	ears.name = "EarShellPair"
	ears.mesh = Ear.mesh_pair(face_id, skin)
	ears.material_override = facial_paint
	head.add_child(ears)
	var prepared_eyes := _take_eye_bank(face_triangles, eye_spacing, 0.086 + brow_lift * 0.3)
	for side: float in [-1.0, 1.0]:
		var y := 0.086 + brow_lift * 0.3
		var prepared: Array = [] if prepared_eyes.is_empty() else prepared_eyes[0 if side < 0.0 else 1]
		if not prepared.is_empty() and prepared[0] != side:
			prepared = []
		_eye_line_y = y
		var aperture := MeshInstance3D.new()
		aperture.name = "LeftLidContour" if side < 0.0 else "RightLidContour"
		aperture.mesh = _eyelid_contour(side, eye_spacing, y, null, null if prepared.is_empty() else prepared[1], probe_for_face)
		aperture.material_override = facial_paint
		aperture.set_meta("painted_on_skin", true)
		head.add_child(aperture)
		_eye_marks.append(aperture)
		var lid_triangles := aperture.mesh.get_faces()
		# Clip reuse additionally depends on the exact rendered lid facets.
		if not prepared.is_empty() and prepared[2].to_byte_array() != lid_triangles.to_byte_array():
			prepared = []
		var iris_mark := MeshInstance3D.new()
		iris_mark.name = "LeftIris" if side < 0.0 else "RightIris"
		iris_mark.material_override = iris
		iris_mark.set_meta("painted_on_skin", true)
		# Fit each painted iris pose to the actual cheek and socket mesh once.
		# Runtime swaps only these tiny cached meshes, even during a blink.
		for step in range(-EYE_STEPS, EYE_STEPS + 1):
			var x := side * eye_spacing + float(step) * IRIS_TRAVEL / EYE_STEPS
			var at := Vector2(x, y + 0.00015)
			var sample: Variant = null
			if not prepared.is_empty():
				var pose: Array = prepared[3][step + EYE_STEPS]
				if pose[0] == at:
					sample = pose[1]
			var iris_mesh := _round_iris(at, lid_triangles, sample)
			_iris_meshes.append(iris_mesh)
			if step == 0:
				iris_mark.mesh = iris_mesh
		head.add_child(iris_mark)
		_irises.append(iris_mark)
		_eye_marks.append(iris_mark)
		var index := 0 if side < 0.0 else 1
		var shapes: Array = strokes[index]
		var lid := _attach_fitted_face_line(head, _stroke_mesh(shapes[0]), brow, not face_triangles.is_empty())
		lid.visible = false
		_closed_lids.append(lid)
		var brow_mark := _attach_fitted_face_line(head, _stroke_mesh(shapes[1]), brow, not face_triangles.is_empty())
		brow_mark.name = "LeftBrow" if side < 0.0 else "RightBrow"
		_brows.append(brow_mark)
		if not surveyor:
			_brow_meshes.append(brow_mark.mesh)
			for brow_step in range(1, BROW_STEPS + 1):
				_brow_meshes.append(_stroke_mesh(shapes[1 + brow_step]))

	_lips = MeshInstance3D.new()
	_lips.name = "LipContour"
	_lips.mesh = _lip_contour(null, 0.0, probe_for_face)
	_lips.material_override = facial_paint
	_lips.set_meta("painted_on_skin", true)
	head.add_child(_lips)
	if not surveyor:
		_lip_poses.append(_lips.mesh)
		# Fitted stock or cached poses do not need a temporary probe. Reuse
		# the same patch for every procedural fallback for this head.
		for step in range(1, SMILE_STEPS + 1):
			_lip_poses.append(_lip_contour(null, float(step) / SMILE_STEPS, probe_for_mouth))
	if face_id == 2:
		_glasses(head, face_triangles)
	elif face_id == 3:
		var stubble := _material(skin.lerp(hair, 0.45))
		_face_line(head, PackedVector3Array(DOCK_STUBBLE_POINTS), DOCK_STUBBLE_WIDTH,
			stubble, probe_for_mouth.call(), DOCK_STUBBLE_OFFSET)


func set_wait_smile(amount: float) -> void:
	# Acknowledgment uses fitted cached poses of the original lip surface.
	# There is never an extra mouth or per-frame mesh reconstruction.
	if _lip_poses.is_empty():
		return
	var step := roundi(clampf(amount, 0.0, 1.0) * SMILE_STEPS)
	if step != _smile_step:
		_smile_step = step
		_lips.mesh = _lip_poses[step]


func _fitted_strokes(triangles: PackedVector3Array, face_probe: FaceSkinProbe,
		eye_spacing: float, brow_lift: float, fitted_probe: Callable = Callable()) -> Array:
	for entry in _face_strokes:
		if (entry.face == face_id and entry.surveyor == surveyor and entry.spacing == eye_spacing
				and entry.lift == brow_lift and entry.triangles == triangles):
			return entry.arrays
	var result := _bank_brow_strokes(triangles, eye_spacing, brow_lift)
	if result.is_empty():
		if face_probe == null and fitted_probe.is_valid():
			face_probe = fitted_probe.call() as FaceSkinProbe
		result = _compute_strokes(triangles, face_probe, eye_spacing, brow_lift)
	if _face_strokes.size() >= FACE_STROKE_LIMIT:
		_face_strokes.pop_front()
	_face_strokes.append({"face": face_id, "surveyor": surveyor, "spacing": eye_spacing,
		"lift": brow_lift, "triangles": triangles, "arrays": result})
	return result



static func _read_brow_stroke_bank(path: String) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != BROW_STROKE_BANK_PACKED_SIZE:
		return []
	var packed := file.get_buffer(BROW_STROKE_BANK_PACKED_SIZE)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(packed)
	if digest.finish().hex_encode() != BROW_STROKE_BANK_SHA256:
		return []
	var raw := packed.decompress(BROW_STROKE_BANK_RAW_SIZE, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != BROW_STROKE_BANK_RAW_SIZE:
		return []
	var packet: Variant = bytes_to_var(raw) # Data only; no object deserialization.
	if not (packet is Array and packet.size() == HEADS.size()):
		return []
	for id in packet.size():
		var item: Variant = packet[id]
		if not (item is Array and item.size() == 6 and item[0] is int and item[0] == id
				and item[1] is bool and item[1] == (id == 0) and item[2] is float
				and item[3] is float and item[4] is PackedVector3Array and item[5] is Array
				and item[4].size() == Face.SEGMENTS * (13 * 6 + 3) and item[5].size() == 2):
			return []
		for side in item[5]:
			if not (side is Array and side.size() == (2 if id == 0 else 2 + BROW_STEPS)):
				return []
			for mesh_arrays in side:
				if not (mesh_arrays is Array and mesh_arrays.size() == Mesh.ARRAY_MAX
						and mesh_arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array
						and mesh_arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array
						and mesh_arrays[Mesh.ARRAY_NORMAL].size() == mesh_arrays[Mesh.ARRAY_VERTEX].size()
						and mesh_arrays[Mesh.ARRAY_VERTEX].size() > 0
						and mesh_arrays[Mesh.ARRAY_VERTEX].size() % 6 == 0):
					return []
	return packet


func _bank_brow_strokes(triangles: PackedVector3Array, spacing: float, lift: float) -> Array:
	if not _brow_bank_checked:
		_brow_bank_checked = true
		_brow_stroke_bank = _read_brow_stroke_bank(BROW_STROKE_BANK_PATH)
	for index in _brow_stroke_bank.size():
		var item: Array = _brow_stroke_bank[index]
		if (item[0] == face_id and item[1] == surveyor and item[2] == spacing
				and item[3] == lift and item[4] == triangles):
			var shapes: Array = item[5]
			_brow_stroke_bank.remove_at(index)
			return shapes
	return []


func _compute_strokes(triangles: PackedVector3Array, face_probe: FaceSkinProbe,
		eye_spacing: float, brow_lift: float) -> Array:
	var brow_probe := FaceSkinProbe.new(_brow_fit_patch(triangles), true) if not surveyor else null
	var result := []
	for side: float in [-1.0, 1.0]:
		var y := 0.086 + brow_lift * 0.3
		var lid := _face_line_arrays(PackedVector3Array([
			Vector3(side * (eye_spacing - 0.009), y - 0.001, 0),
			Vector3(side * eye_spacing, y - 0.003, 0),
			Vector3(side * (eye_spacing + 0.010), y - 0.0015, 0)]), 0.0025, face_probe, 0.0012)
		var brow_path := PackedVector3Array([
			Vector3(side * (eye_spacing - 0.012), y + 0.014 + brow_lift, 0),
			Vector3(side * eye_spacing, y + 0.018, 0),
			Vector3(side * (eye_spacing + 0.014), y + 0.015, 0)])
		var shapes := [lid, _face_line_arrays(brow_path, 0.004, face_probe, 0.0011)]
		if not surveyor:
			for brow_step in range(1, BROW_STEPS + 1):
				var raised_path := brow_path.duplicate()
				var height: float = GLANCE_BROW_LIFT[face_id] * float(brow_step) / BROW_STEPS
				for point in raised_path.size():
					raised_path[point] += Vector3.UP * height
				shapes.append(_face_line_arrays(raised_path, 0.004, brow_probe, 0.0011))
		result.append(shapes)
	return result


func _brow_fit_patch(triangles: PackedVector3Array) -> PackedVector3Array:
	return _face_fit_patch(triangles, 0.090, 0.123)


func _face_fit_patch(triangles: PackedVector3Array, low: float, high: float) -> PackedVector3Array:
	# Retain front triangles in the sampled band and their original order.
	var patch := PackedVector3Array()
	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		if maxf(a.y, maxf(b.y, c.y)) < low or minf(a.y, minf(b.y, c.y)) > high:
			continue
		if minf(a.z, minf(b.z, c.z)) >= 0.0:
			continue
		patch.append(a)
		patch.append(b)
		patch.append(c)
	return patch


func _haircut(head: Node3D, paint: Material, scalp: PackedVector3Array) -> void:
	var crown := Node3D.new()
	crown.name = "Headwear"
	head.add_child(crown)
	HeadwearBank.prepare(get_script(), Face, _hair_shell_samples.size(),
		_cap_surface_samples.size(), _hair_maps.size())
	headwear_id = ["field cap", "silver side sweep", "tight curls", "knit cap", "close crop", "ponytail"][face_id]
	match face_id:
		0:
			_field_cap(crown)
		1:
			_hair_shell(crown, [
				Vector4(0.095, 0.084, 0.092, 0.002), Vector4(0.161, 0.088, 0.094, 0.005),
				Vector4(0.202, 0.073, 0.085, 0.000), Vector4(0.224, 0.046, 0.050, -0.010),
				Vector4(0.231, 0.006, 0.009, -0.013)], _material(Color("#7e807b")), 1, 14)
		2:
			_hair_shell(crown, [
				Vector4(0.105, 0.080, 0.087, 0.004), Vector4(0.156, 0.082, 0.085, 0.005),
				Vector4(0.192, 0.077, 0.079, 0.008), Vector4(0.219, 0.053, 0.057, 0.007),
				Vector4(0.235, 0.029, 0.033, 0.006), Vector4(0.246, 0.005, 0.006, 0.006)],
				paint, 2, 24)
		3:
			_dock_knit_cap(crown)
		4:
			_hair_shell(crown, [
				Vector4(0.113, 0, 0, 0), Vector4(0.165, 0, 0, 0),
				Vector4(0.204, 0, 0, 0), Vector4(0.212, 0, 0, 0),
				Vector4(0.217, 0, 0, 0.016)],
				paint, 3, 14, scalp)
		5:
			_hair_shell(crown, [
				Vector4(0.087, 0.084, 0.092, 0.004), Vector4(0.166, 0.087, 0.093, 0.008),
				Vector4(0.215, 0.058, 0.071, 0.013), Vector4(0.232, 0.006, 0.009, 0.014)],
				paint, 4, 14)
			_form(crown, Vector3(0.005, 0, 0.079), [
				Vector4(0.038, 0.015, 0.016, 0.005), Vector4(0.063, 0.022, 0.023, 0.006),
				Vector4(0.092, 0.023, 0.023, 0.002), Vector4(0.106, 0.012, 0.013, -0.002)],
				_material(Color("#a0644d")), 8)
			var tie := Vector3(0.005, 0.092, 0.101)
			_hair_tail = _pivot(crown, tie)
			_hair_tail.name = "PonytailSwing"
			_form(_hair_tail, Vector3(0.005, 0, 0.103) - tie, [
				Vector4(-0.095, 0.006, 0.009, 0.009), Vector4(-0.065, 0.016, 0.019, 0.019),
				Vector4(-0.009, 0.024, 0.030, 0.026), Vector4(0.052, 0.025, 0.034, 0.010),
				Vector4(0.099, 0.021, 0.023, -0.008)], paint, 10, PackedFloat32Array(), 3, false, Callable(), PackedFloat32Array(), true)


# The tied locks share the same original rigid profile, joints and shadows.
# A soft longitudinal pigment variation, rather than extra protruding strips,
# lets the tail read as gathered strands from the ordinary rear camera.
func _tied_hair_paint(arrays: Array) -> Array:
	arrays = arrays.duplicate()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors := PackedColorArray()
	colors.resize(points.size())
	for i in points.size():
		var point := points[i]
		var normal := normals[i]
		var theta := atan2(normal.z, normal.x)
		# The very top and tip stay integrated with the old silhouette. Let
		# neighboring strands drift slightly as the lock bends downwards.
		var taper := smoothstep(-0.095, -0.062, point.y) * (1.0 - smoothstep(0.052, 0.099, point.y))
		var strand := 0.5 + 0.5 * cos(3.0 * theta + 3.0 * point.y)
		var strength := 0.16 * taper * strand * smoothstep(0.12, 0.76, Vector2(normal.x, normal.z).length())
		colors[i] = Color(1.0 - strength, 1.0 - strength * 1.06, 1.0 - strength * 1.12, 1.0)
	arrays[Mesh.ARRAY_COLOR] = colors
	return arrays


func _dock_knit_cap(parent: Node3D) -> void:
	if not _cap_surface_samples.has(&"knit"):
		var arrays := HeadwearBank.cap(&"knit", _cap_surface_samples.size())
		_cap_surface_samples[&"knit"] = _dock_knit_arrays() if arrays.is_empty() else arrays
	_attach_cached_cap(parent, _cap_surface_samples[&"knit"], "FoldedKnitCap")


func _attach_cached_cap(parent: Node3D, arrays: Array, label: String) -> void:
	var cloth := _material(Color.WHITE)
	cloth.vertex_color_use_as_albedo = true
	cloth.vertex_color_is_srgb = true
	var cap := _sampled_cloth_form(parent, cloth, arrays)
	cap.name = label


func _dock_knit_arrays(matte_cuff := true, rounded_cuff := true) -> Array:
	# Let the cuff roll into a soft crown. One continuous shaded shell
	# redistributes the same 216 triangles toward the wider cuff.
	# Use fewer angular samples near the small top rather than adding geometry.
	var rings: Array[Vector4] = [
		Vector4(0.121, 0.081, 0.091, 0.001),
		Vector4(0.127, 0.088, 0.098, 0.002),
		Vector4(0.143, 0.093, 0.101, 0.004),
		Vector4(0.157, 0.092, 0.098, 0.004),
		Vector4(0.162, 0.087, 0.096, 0.006),
		Vector4(0.179, 0.086, 0.092, 0.011),
		Vector4(0.201, 0.073, 0.080, 0.021),
		Vector4(0.224, 0.048, 0.056, 0.028),
		Vector4(0.240, 0.007, 0.009, 0.030)]
	var tones := PackedColorArray([Color("#454955"), Color("#707583"), Color("#8b8d96"),
		Color("#686d7b"), Color("#403f4b"), Color("#555361"), Color("#605e6d"),
		Color("#64636f"), Color("#615f6b")])
	if matte_cuff:
		# A low-contrast folded cuff reads as knit rather than a shiny band.
		tones[1] = Color("#51637d")
		tones[2] = Color("#6e8f9a")
		tones[3] = Color("#526276")
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Sum of ring sides stays 108, hence a closed stitched shell has the
	# original 216 triangles. The three widest cuff rings receive 16 sides.
	var sides := [12,16,16,16,12,12,12,8,4] if rounded_cuff else [12,12,12,12,12,12,12,12,12]
	for row in rings.size() - 1:
		var lower: int = sides[row]
		var upper: int = sides[row + 1]
		var i := 0
		var j := 0
		while i < lower or j < upper:
			var order := (i + 1) * upper - (j + 1) * lower
			# Advance the next angular boundary of either ring. At a
			# shared boundary emit the original two triangles.
			var corners: Array[Vector2i] = []
			if j == upper or (i < lower and order < 0):
				corners.assign([Vector2i(row,i),Vector2i(row,i+1),Vector2i(row+1,j)])
				i += 1
			elif i == lower or order > 0:
				corners.assign([Vector2i(row,i),Vector2i(row+1,j+1),Vector2i(row+1,j)])
				j += 1
			else:
				corners.assign([Vector2i(row,i),Vector2i(row,i+1),Vector2i(row+1,j+1),
					Vector2i(row,i),Vector2i(row+1,j+1),Vector2i(row+1,j)])
				i += 1
				j += 1
			for corner in corners:
				_emit_knit_cap_point(builder,rings,tones,corner.x,TAU * corner.y / float(sides[corner.x]))
	for row in [0, rings.size() - 1]:
		for slice: int in sides[row]:
			var a: float = TAU * slice / float(sides[row])
			var b: float = TAU * (slice + 1) / float(sides[row])
			var center := _knit_cap_point(Vector4(rings[row].x, 0, 0, rings[row].w), 0.0, row)
			_cap_triangle(builder, center,
				_knit_cap_point(rings[row], a, row), _knit_cap_point(rings[row], b, row),
				Vector3.DOWN if row == 0 else Vector3.UP, tones[row])
	builder.index()
	return builder.commit_to_arrays()


func _emit_knit_cap_point(builder: SurfaceTool, rings: Array[Vector4], tones: PackedColorArray,
		row: int, angle: float) -> void:
	var before := maxi(0, row - 1)
	var after := mini(rings.size() - 1, row + 1)
	var at := _knit_cap_point(rings[row], angle, row)
	var rise := (at - _knit_cap_point(rings[before], angle, before)).normalized() + \
		(_knit_cap_point(rings[after], angle, after) - at).normalized()
	var sweep := _knit_cap_point(rings[row], angle + 0.003, row) - \
		_knit_cap_point(rings[row], angle - 0.003, row)
	var yarn := 0.025 * (0.5 + 0.5 * cos(6.0 * angle))
	builder.set_normal(rise.cross(sweep).normalized())
	builder.set_color(tones[row].lightened(yarn))
	builder.add_vertex(at)


func _knit_cap_point(ring: Vector4, angle: float, row: int) -> Vector3:
	var point := _vertex(ring, angle)
	# The cuff rises over the eyes and dips toward the nape.
	var rise := -0.0058 * sin(angle) * (1.0 - smoothstep(2.0, 7.0, float(row)))
	point.y += rise
	point.x += -0.009 * smoothstep(4.0, 8.0, float(row))
	return point


# One low-resolution cloth mesh: softly rounded crown, curved visor, and
# a nape adjuster. All points are head-local, including the sewn bill root.
func _field_cap(parent: Node3D) -> void:
	if not _cap_surface_samples.has(&"field"):
		var arrays := HeadwearBank.cap(&"field", _cap_surface_samples.size())
		_cap_surface_samples[&"field"] = _field_cap_arrays() if arrays.is_empty() else arrays
	_attach_cached_cap(parent, _cap_surface_samples[&"field"], "PanelFieldCap")


func _field_cap_arrays(washed_crown := true, visor_wear := true) -> Array:
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profiles: Array[Vector4] = [
		Vector4(0.138, 0.079, 0.091, 0.003),
		Vector4(0.164, 0.083, 0.093, 0.003),
		Vector4(0.200, 0.073, 0.080, 0.011),
		Vector4(0.223, 0.044, 0.049, 0.013),
		Vector4(0.230, 0.004, 0.007, 0.012),
	]
	var panels: Array[Color] = [Color("#475246"), Color("#505a4b"), Color("#495447"), Color("#444e43"),
		Color("#4d594a"), Color("#536052")]
	for row in range(profiles.size() - 1):
		for slice in 12:
			var corners := [Vector2i(row, slice), Vector2i(row, slice + 1),
				Vector2i(row + 1, slice + 1), Vector2i(row + 1, slice)]
			var points := PackedVector3Array()
			var normals := PackedVector3Array()
			for corner: Vector2i in corners:
				var angle := TAU * corner.y / 12.0
				points.append(_cap_panel_point(profiles[corner.x], angle, corner.x))
				var before := maxi(0, corner.x - 1)
				var after := mini(profiles.size() - 1, corner.x + 1)
				var rise := _cap_panel_point(profiles[after], angle, after) - _cap_panel_point(profiles[before], angle, before)
				var sweep := _cap_panel_point(profiles[corner.x], angle + 0.003, corner.x) - _cap_panel_point(profiles[corner.x], angle - 0.003, corner.x)
				normals.append(rise.cross(sweep).normalized())
			var panel := panels[slice >> 1]
			for vertex in [0, 1, 2, 0, 2, 3]:
				shell.set_normal(normals[vertex])
				var cloth := panel.darkened(0.17) if row == 0 and vertex <= 1 else panel
				if washed_crown and corners[vertex].x > 0:
					# The crown fades from the sewn band into washed canvas.
					# Preserve differences between panels, but not hard blocks of shine.
					var wear := [0.0, 0.22, 0.38, 0.51, 0.58][corners[vertex].x] as float
					cloth = cloth.lerp(Color("#646858"), wear)
				shell.set_color(cloth)
				shell.add_vertex(points[vertex])
	for slice in 12:
		var angle := TAU * slice / 12.0
		var next := TAU * (slice + 1) / 12.0
		_cap_triangle(shell, Vector3(0, 0.231, 0.012), _cap_panel_point(profiles[4], angle, 4),
			_cap_panel_point(profiles[4], next, 4), Vector3.UP, Color("#596454"))
	# Garment backing stays open where it rests against the scalp.
	var inset := Vector3(0.0, 0.145, 0.089)
	_cap_quad(shell, inset + Vector3(-0.043, 0.0, -0.001), inset + Vector3(0.040, 0.0, -0.001),
		inset + Vector3(0.041, 0.009, 0.002), inset + Vector3(-0.042, 0.009, 0.002), Vector3.BACK, Color("#646552"))
	var buckle := inset + Vector3(0.014, -0.001, 0.004)
	_cap_quad(shell, buckle + Vector3(-0.006, 0, 0), buckle + Vector3(0.006, 0, 0),
		buckle + Vector3(0.006, 0.011, 0), buckle + Vector3(-0.006, 0.011, 0), Vector3.BACK, Color("#877d61"))
	# The root is broad, sits into the crown and doesn't float during a
	# crouch. The farther lip bows up at the middle and retreats at the tips.
	for slice in 6:
		var x := slice / 3.0 - 1.0
		var next := (slice + 1) / 3.0 - 1.0
		var a := _cap_visor_point(x, false)
		var b := _cap_visor_point(next, false)
		var c := _cap_visor_point(next, true)
		var d := _cap_visor_point(x, true)
		var down := Vector3.DOWN * 0.004
		if visor_wear:
			# Cloth sheltered at the root is darker than the sun-worn bill.
			# Soft edge shading at the curved corners retains the seam.
			var tones := PackedColorArray([_visor_tint(x, false), _visor_tint(next, false),
				_visor_tint(next, true), _visor_tint(x, true)])
			_cap_tinted_triangle(shell, [a,b,c], [tones[0],tones[1],tones[2]], Vector3.UP)
			_cap_tinted_triangle(shell, [a,c,d], [tones[0],tones[2],tones[3]], Vector3.UP)
		else:
			_cap_quad(shell, a, b, c, d, Vector3.UP, Color("#65705d"))
		_cap_quad(shell, a + down, b + down, c + down, d + down, Vector3.DOWN, Color("#3c463d"))
		_cap_quad(shell, d, c, c + down, d + down, Vector3.FORWARD, Color("#85836a"))
		if slice == 0:
			_cap_quad(shell, a, d, d + down, a + down, Vector3.LEFT, Color("#5c6554"))
		elif slice == 5:
			_cap_quad(shell, b, c, c + down, b + down, Vector3.RIGHT, Color("#5c6554"))
	shell.index()
	return shell.commit_to_arrays()


func _cap_panel_point(ring: Vector4, angle: float, row: int) -> Vector3:
	var point := _vertex(ring, angle)
	# A bit of crown rises behind the ear to make room for the nape strap.
	point.y += 0.027 * pow(maxf(0.0, sin(angle)), 8.0) * maxf(0.0, 1.0 - row * 0.5)
	return point


func _cap_visor_point(x: float, lip: bool) -> Vector3:
	if lip:
		return Vector3(x * 0.076, 0.149 - 0.021 * x * x, -0.178 + 0.061 * x * x)
	return Vector3(x * 0.071, 0.154 - 0.013 * x * x, -0.083 + 0.062 * x * x)


func _visor_tint(x: float, lip: bool) -> Color:
	var center := 1.0 - smoothstep(0.45, 1.0, absf(x))
	var canvas := Color("#65705d")
	return canvas.lerp(Color("#79806b"), 0.48 + center * 0.29) if lip \
		else canvas.lerp(Color("#505a4b"), 0.52 - center * 0.15)


func _cap_tinted_triangle(tool: SurfaceTool, points: Array[Vector3],
		tints: Array[Color], facing: Vector3) -> void:
	var normal := (points[2] - points[0]).cross(points[1] - points[0]).normalized()
	var forward := normal.dot(facing) > 0.0
	for i in ([0, 1, 2] if forward else [0, 2, 1]):
		tool.set_normal(normal if forward else -normal)
		tool.set_color(tints[i])
		tool.add_vertex(points[i])


func _cap_triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		facing: Vector3, paint: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var corners := [a, b, c] if normal.dot(facing) > 0.0 else [a, c, b]
	for corner: Vector3 in corners:
		tool.set_normal(normal if normal.dot(facing) > 0.0 else -normal)
		tool.set_color(paint)
		tool.add_vertex(corner)


func _cap_quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		facing: Vector3, paint: Color) -> void:
	_cap_triangle(tool, a, b, c, facing, paint)
	_cap_triangle(tool, a, c, d, facing, paint)


func _hair_shell(parent: Node3D, rings: Array[Vector4], paint: Material, style: int, sides: int, scalp := PackedVector3Array()) -> void:
	var key := [style, sides, rings, scalp]
	if not _hair_shell_samples.has(key):
		if _hair_shell_samples.size() >= HAIR_SHELL_LIMIT:
			_hair_shell_samples.erase(_hair_shell_samples.keys()[0])
		var baked := HeadwearBank.shell(key, _hair_shell_samples.size(), _close_crop_points)
		if baked.is_empty():
			_hair_shell_samples[key] = _hair_shell_arrays(rings, style, sides, scalp)
		else:
			_hair_shell_samples[key] = baked[0]
			if style == 3 and _close_crop_points.is_empty():
				_close_crop_points = baked[1]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _hair_shell_samples[key])
	var piece := MeshInstance3D.new()
	piece.name = "HairShell"
	piece.mesh = mesh
	var painted := paint.duplicate() as StandardMaterial3D
	painted.albedo_texture = _hair_map(style)
	painted.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	painted.albedo_color = painted.albedo_color.lightened(0.055)
	piece.material_override = painted
	parent.add_child(piece)


func _hair_shell_arrays(rings: Array[Vector4], style: int, sides: int, scalp: PackedVector3Array, natural_part := true) -> Array:
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := rings.size() - 1
	var scalp_bands: Dictionary[int, PackedVector3Array] = {}
	if style == 3:
		scalp_bands = Face.horizontal_bands(scalp)
	var vertices := _close_crop_points if style == 3 else PackedVector3Array()
	if vertices.is_empty():
		for row in rings.size():
			for side in sides:
				var theta := TAU * side / sides
				vertices.append(_crop_vertex(rings[row].x, theta, row, scalp_bands) if style == 3 else
					_hair_vertex(rings[row], theta, row, style, natural_part))
		# This cut is only used on face profile 4; the head node applies its
		# size/pose after the mesh. Don't ray-fit it again for the render cast.
		if style == 3:
			_close_crop_points = vertices
	for row in last:
		for side in sides:
			var left := float(side) / sides
			var right := float(side + 1) / sides
			var lower := float(row) / last
			var upper := float(row + 1) / last
			var next := (side + 1) % sides
			var p := vertices[row * sides + side]
			var q := vertices[row * sides + next]
			var r := vertices[(row + 1) * sides + next]
			var u := vertices[(row + 1) * sides + side]
			_hair_triangle(shape, p, q, r, Vector2(left, lower), Vector2(right, lower), Vector2(right, upper))
			_hair_triangle(shape, p, r, u, Vector2(left, lower), Vector2(right, upper), Vector2(left, upper))
	# Return the open hairline into the head so profile views have no floating edge.
	for side in sides:
		var left := float(side) / sides
		var right := float(side + 1) / sides
		var p := vertices[side]
		var q := vertices[(side + 1) % sides]
		var inside_p := Vector3(0.88 * p.x, p.y - 0.003, p.z * 0.88)
		var inside_q := Vector3(0.88 * q.x, q.y - 0.003, q.z * 0.88)
		_hair_triangle(shape, q, p, inside_p, Vector2(right, 0), Vector2(left, 0), Vector2(left, 0))
		_hair_triangle(shape, q, inside_p, inside_q, Vector2(right, 0), Vector2(left, 0), Vector2(right, 0))
	var tip := Vector3(-0.025 if style == 1 else 0.0, rings[last].x + (0.013 if style == 1 else 0.001), rings[last].w)
	for side in sides:
		var left := float(side) / sides
		var right := float(side + 1) / sides
		var p := vertices[last * sides + side]
		var q := vertices[last * sides + (side + 1) % sides]
		_hair_triangle(shape, tip, p, q, Vector2((left + right) * 0.5, 1), Vector2(left, 1), Vector2(right, 1))
	shape.generate_normals()
	shape.index()
	return shape.commit_to_arrays()


func _hair_triangle(shape: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, uv_a: Vector2, uv_b: Vector2, uv_c: Vector2) -> void:
	shape.set_uv(Vector2(uv_a.x, (0.5 + 31.0 * uv_a.y) / 32.0))
	shape.add_vertex(a)
	shape.set_uv(Vector2(uv_b.x, (0.5 + 31.0 * uv_b.y) / 32.0))
	shape.add_vertex(b)
	shape.set_uv(Vector2(uv_c.x, (0.5 + 31.0 * uv_c.y) / 32.0))
	shape.add_vertex(c)


static func _hair_map(style: int) -> ImageTexture:
	if _hair_maps.has(style):
		return _hair_maps[style]
	var baked := HeadwearBank.hair_map(style, _hair_maps.size())
	if baked != null:
		var texture := ImageTexture.create_from_image(baked)
		_hair_maps[style] = texture
		return texture
	var paint := _paint_hair_map(style)
	var texture := ImageTexture.create_from_image(paint)
	_hair_maps[style] = texture
	return texture


static func _paint_hair_map(style: int, close_crop_finish := true, curl_finish := true, gathered_finish := true, silver_finish := true) -> Image:
	# Original directional paint, one 64×32 shared map per cut. Integer
	# angular frequencies wrap; the tiny crown tip fades to a single tone.
	var paint := Image.create_empty(64, 32, false, Image.FORMAT_RGB8)
	for y in paint.get_height():
		var v := float(y) / (paint.get_height() - 1)
		var fade := 1.0 - smoothstep(0.74, 1.0, v)
		for x in paint.get_width():
			var theta := TAU * (float(x) + 0.5) / paint.get_width()
			var grain := 0.0
			match style:
				1: # Broad locks swept toward the part.
					var swept := theta + 1.20 * v * v + 0.12 * sin(2.0 * theta)
					grain = 0.090 * cos(7.0 * swept) + 0.055 * cos(13.0 * swept - 0.5)
					# Keep the silver swept crown, with a short darker root
					# fade behind the ears instead of a uniform lower edge.
					var nape := smoothstep(0.17, 0.86, sin(theta))
					grain -= 0.19 * nape * (1.0 - smoothstep(0.05, 0.30, v))
				2: # Quiet highlights on curl clusters, darker into the roots.
					grain = 0.050 * sin(9.0 * theta + 13.0 * v) * cos(7.0 * theta - 17.0 * v) \
						+ 0.048 * cos(8.0 * theta + 4.0 * v) + 0.024 * sin(23.0 * theta - 8.0 * v)
					grain += 0.063 * smoothstep(0.10, 0.48, v) * cos(6.0 * theta + 1.6 * v)
				3: # Crop fades toward skin at the temples and nape.
					grain = 0.046 * cos(17.0 * theta + 6.0 * v) * sin(29.0 * v - 7.0 * theta) 						+ 0.082 * (1.0 - smoothstep(0.0, 0.34, v))
				4: # Gathered toward the tie at the back.
					var gathered := theta + (0.45 - 0.38 * v) * sin(theta - PI * 0.5)
					grain = 0.076 * cos(9.0 * gathered - 3.0 * v) 						+ 0.037 * cos(16.0 * gathered + 1.0)
			var silver_accent := 0.0
			if style == 1 and silver_finish:
				# Broader silver locks crest along the existing swept part.
				# The nape remains darker and the crown tip is unchanged.
				var flow := theta + 1.20 * v * v + 0.12 * sin(2.0 * theta)
				var lock := cos(7.0 * flow + 0.24 * sin(2.0 * v))
				var ridge := smoothstep(0.15, 0.91, lock)
				var groove := smoothstep(0.28, 0.91, -lock)
				var middle := smoothstep(0.04, 0.28, v) * (1.0 - smoothstep(0.64, 0.92, v))
				silver_accent = middle * (0.090 * ridge - 0.070 * groove + 0.023 * cos(21.0 * flow))
			if style == 2 and curl_finish:
				# Small curl valleys and lifted crowns read as grouped
				# locks, not a uniform cap. Keep the original curl shell.
				var curl := cos(8.0 * theta + 2.9 * v + 0.25 * sin(12.0 * v))
				var valley := smoothstep(0.21, 0.96, -curl)
				var crest := smoothstep(0.25, 0.92, curl)
				var root := 1.0 - smoothstep(0.08, 0.40, v)
				grain += 0.09 * crest * smoothstep(0.12, 0.50, v)
				grain -= 0.105 * valley * (0.55 + 0.45 * root) + 0.055 * root
			if style == 4 and gathered_finish:
				# Broad combed locks converge toward the existing rear tie.
				# Separate the gathered crown from the rigid cap impression
				# without adding strips, changing its silhouette or moving the tie.
				var rear := smoothstep(0.12, 0.92, sin(theta))
				var gathered := theta + (0.57 - 0.44 * v) * sin(theta - PI * 0.5)
				var lock := cos(7.0 * gathered - 3.1 * v + 0.35 * sin(2.0 * theta))
				var rise := smoothstep(0.10, 0.90, lock)
				var groove := smoothstep(0.24, 0.96, -lock)
				var band := smoothstep(0.03, 0.22, v) * (1.0 - smoothstep(0.55, 0.90, v))
				grain += band * (0.108 * rise - 0.068 * groove)
				grain -= 0.085 * rear * (1.0 - smoothstep(0.04, 0.27, v))
			if style == 3 and close_crop_finish:
				# Keep the exact fitted hairline and silhouette. A soft
				# clipper fade at the temples/nape contrasts the short,
				# slightly darker crown instead of reading as one cap.
				var temple := smoothstep(0.22,0.92,absf(cos(theta)))
				var nape := smoothstep(0.15,0.92,sin(theta))
				var lower := 1.0 - smoothstep(0.06,0.46,v)
				var crown := smoothstep(0.30,0.68,v)
				grain += lower * (0.15 * temple + 0.065 * nape)
				grain -= crown * 0.075
				grain += 0.045 * sin(12.0*theta + 14.0*v) * smoothstep(0.12,0.50,v)
			var value := 0.82 + fade * (grain + 0.032 * cos(2.0 * theta - 3.0 * v) + 0.022 * cos(31.0 * theta + 9.0 * v))
			if style == 1 and silver_finish:
				# Retain the original deep roots and lights; the new accent
				# is bounded to the street's natural grayscale contrast.
				value = clampf(value + fade * silver_accent, minf(value, 0.625), maxf(value, 0.995))
			paint.set_pixel(x, y, Color(value, value, value))
	paint.generate_mipmaps()
	return paint


func _crop_vertex(height: float, theta: float, row: int, scalp_bands: Dictionary[int, PackedVector3Array]) -> Vector3:
	var across := Vector3(cos(theta), 0.0, sin(theta))
	var y := height
	if row == 0:
		# A shallow temple recession but a lower hairline at the back.
		y += 0.028 * maxf(-across.z, 0.0) - 0.014 * maxf(across.z, 0.0)
		y += 0.014 * pow(absf(across.x), 4.0)
	var center := Vector3(0, minf(y, 0.214), 0.013)
	var ray_origin := center + across * 0.20
	var fitted := center
	var scalp := Face.at_height(scalp_bands, ray_origin.y)
	for j in range(0, scalp.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(ray_origin, -across, scalp[j], scalp[j + 1], scalp[j + 2])
		if hit is Vector3 and across.dot(hit - fitted) > 0.0:
			fitted = hit
	var loft: float = [0.0070, 0.0052, 0.0056, 0.0040, 0.0030][row]
	fitted += across * loft
	fitted.y = y
	return fitted


func _hair_vertex(ring: Vector4, theta: float, row: int, style: int, natural_part := true) -> Vector3:
	var point := _vertex(ring, theta)
	if row == 0:
		var front := maxf(0.0, -sin(theta))
		var back := maxf(0.0, sin(theta))
		point.y += front * 0.044 - back * (0.031 if style == 4 else 0.013)
		if style == 4 and natural_part:
			# An asymmetric, gently swept hairline rather than a ruler-straight
			# helmet edge. The existing tied crown, ears and knot remain fixed.
			var offset := front * (0.016 * cos(theta) - 0.010 * front + 0.008 * absf(cos(theta)))
			point.y += offset
			# Keep the curled edge above the forehead where the sweep dips.
			point.z -= 0.006 * maxf(-offset, 0.0) / 0.018 * front

	if style == 1:
		# Sweep a lower crown over the receded temples. Keep the nape
		# down so the shape still reads as hair in the rear camera.
		if row == 0:
			var temple := maxf(0.0, -sin(theta)) * smoothstep(0.15, 0.80, absf(cos(theta)))
			point.y += 0.041 * temple
			# Keep the center of the nape low and taper up behind
			# the ears. Do not move the scalp or the temple line.
			var rear_slope := smoothstep(0.08, 0.47, sin(theta)) * (1.0 - smoothstep(0.65, 0.99, sin(theta)))
			point.y += 0.024 * rear_slope
		point.x -= minf(0.025, row * 0.008)
		point.y += 0.009 * sin(theta + 0.55) if row > 0 and row < 4 else 0.0
		point.z -= 0.013 * maxf(0.0, -sin(theta)) if row == 2 else 0.0
		# A soft, one-sided wave around the part, distinct from the
		# shorn and knit silhouettes. Leave the fitted hairline alone.
		var side_sweep := pow(maxf(0.0, -cos(theta + 0.20)), 2.2)
		if row == 2:
			point.x -= 0.012 * side_sweep
			point.y += 0.027 * side_sweep
		elif row == 3:
			point.x -= 0.014 * side_sweep
			point.y += 0.023 * side_sweep
		elif row == 4:
			point.y += 0.012
	elif style == 2:
		var front := maxf(0.0, -sin(theta))
		var curl_angle := theta + 0.09 * sin(2.0 * theta + 0.4) + 0.045 * row
		if row == 0:
			var fringe := absf(cos(3.0 * curl_angle))
			point.y += 0.010 * front - (0.006 + 0.020 * fringe * fringe) * front
			point.z -= 0.005 * fringe * front
		elif row < 5:
			# Stagger the tight sides and the shorter, rounder crown.
			# Deep grooves terminate above the fringe and below the tip.
			var row_phase: float = [0.0, -0.10, -0.22, 0.12, 0.21][row]
			var lobe := clampf(0.50 + 0.50 * cos(6.0 * (curl_angle + row_phase)), 0.0, 1.0)
			var growth := 0.90 + 0.10 * sin(2.0 * theta + 0.65 * row)
			var rise: float = [0.0, 0.002, 0.012, 0.021, 0.017][row]
			var depth: float = [0.0, 0.005, 0.022, 0.023, 0.013][row]
			var outward := depth * (lobe * growth - 0.20)
			point += Vector3(cos(theta) * outward, rise * (lobe - 0.26), sin(theta) * outward)

	elif style == 4 and row > 0:
		# Hair pulls toward the knot rather than following the skull
		# as a symmetric cap. Keep the fitted hairline and knot still.
		var back := maxf(0.0, sin(theta))
		var side := cos(theta)
		var crown_lift: float = [0.0, 0.004, 0.011, 0.003][row]
		var gather: float = [0.0, 0.006, 0.014, 0.002][row]
		point.y += crown_lift * (0.42 + 0.58 * back)
		point.z += gather * (0.50 + 0.50 * back)
		point.x += 0.004 * (1.0 - side * side) * sin(theta + 0.7)

	return point


# Stock temples wrap an immutable head-local shape, not a pose. Cache the
# two CPU surfaces as a pair without retaining any scene mesh or material.
static var _temple_sample_shape := PackedVector3Array()
static var _temple_samples: Array[Array] = []


func _glasses(head: Node3D, skin_triangles: PackedVector3Array) -> void:
	var frames := _material(Color("#332e2b"))
	var temples := _fitted_temples(skin_triangles)
	for side: float in [-1.0, 1.0]:
		var rim := PackedVector3Array()
		for i in 9:
			var angle := TAU * float(i) / 8.0
			var x := side * 0.034 + cos(angle) * 0.022
			rim.append(Vector3(x, 0.088 + sin(angle) * 0.014, -0.099 + absf(x) * 0.19))
		_face_line(head, rim, 0.004, frames)
		var temple := MeshInstance3D.new()
		temple.name = "GlassesTempleLeft" if side < 0.0 else "GlassesTempleRight"
		temple.mesh = _stroke_mesh(temples[0 if side < 0.0 else 1])
		temple.material_override = frames
		head.add_child(temple)
	_face_line(head, PackedVector3Array([
		Vector3(-0.013, 0.092, -0.097), Vector3(0, 0.097, -0.100),
		Vector3(0.013, 0.092, -0.097)]), 0.0038, frames)
	# One clear, low-opacity lens surface, slightly inside the existing rims.
	# This preserves eye animation and the opaque frame and avoids a second
	# depth-writing or shadow-casting surface in front of the face.
	var clear := MeshInstance3D.new()
	clear.name = "CommuterGlassesLenses"
	clear.mesh = _commuter_glasses_lenses()
	var glass := StandardMaterial3D.new()
	glass.vertex_color_use_as_albedo = true
	glass.vertex_color_is_srgb = true
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	clear.material_override = glass
	clear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.add_child(clear)


func _commuter_glasses_lenses() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var center := Vector3(side * 0.034, 0.088, -0.099 + 0.034 * 0.19 + 0.001)
		var edge := PackedVector3Array()
		for i in 8:
			var angle := TAU * float(i) / 8.0
			var x := side * 0.034 + cos(angle) * 0.0195
			edge.append(Vector3(x, 0.088 + sin(angle) * 0.0118, -0.099 + absf(x) * 0.19 + 0.001))
		for i in 8:
			for point: Vector3 in [center, edge[i], edge[(i + 1) % 8]]:
				var upper := clampf((point.y - 0.088) / 0.0118, -1.0, 1.0)
				var alpha := lerpf(0.035, 0.16, (upper + 1.0) * 0.5)
				surface.set_color(Color(0.68, 0.81, 0.86, alpha))
				surface.set_normal(Vector3.FORWARD)
				surface.add_vertex(point)
	return surface.commit()


func _fitted_temples(skin_triangles: PackedVector3Array) -> Array[Array]:
	if not _temple_samples.is_empty() and _temple_sample_shape == skin_triangles:
		return _temple_samples
	var bands := _temple_bands(skin_triangles)
	var pair: Array[Array] = [_glasses_arm_samples(-1.0, bands), _glasses_arm_samples(1.0, bands)]
	if skin_triangles.size() <= Face.SEGMENTS * (13 * 6 + 3):
		_temple_sample_shape = skin_triangles
		_temple_samples = pair
	return pair


const TEMPLE_HINGE_Y := 0.088
const TEMPLE_END_Y := 0.084


func _temple_bands(skin_triangles: PackedVector3Array) -> Dictionary[int, PackedVector3Array]:
	# Temple rays have heights interpolated between these fixed endpoints.
	# Retain only the relevant original 8 mm bands, with the same half-mm
	# triangle guard and original triangle order. Other scalp users keep
	# their full original band builder.
	const HEIGHT := 0.008
	const GUARD := 0.0005
	var first := floori((minf(TEMPLE_HINGE_Y,TEMPLE_END_Y)-0.000001) / HEIGHT)
	var last := floori((maxf(TEMPLE_HINGE_Y,TEMPLE_END_Y)+0.000001) / HEIGHT)
	var bands: Dictionary[int, PackedVector3Array] = {}
	for i in range(0,skin_triangles.size(),3):
		var a := skin_triangles[i]
		var b := skin_triangles[i+1]
		var c := skin_triangles[i+2]
		var lower := maxi(first,floori((minf(a.y,minf(b.y,c.y))-GUARD)/HEIGHT))
		var upper := mini(last,floori((maxf(a.y,maxf(b.y,c.y))+GUARD)/HEIGHT))
		for row in range(lower,upper+1):
			var strip: PackedVector3Array = bands.get(row,PackedVector3Array())
			strip.append(a)
			strip.append(b)
			strip.append(c)
			bands[row] = strip
	return bands


func _glasses_arm_samples(side: float, bands: Dictionary[int, PackedVector3Array]) -> Array:
	var hinge := Vector3(side * 0.056, TEMPLE_HINGE_Y, -0.099 + 0.056 * 0.19)
	var path := PackedVector3Array([hinge])
	# The old straight arm met the ear at both ends but ran under the
	# curved temples in between. Wrap around the skull before turning in.
	for z: float in [-0.077, -0.065, -0.053, -0.041, -0.029, -0.017, -0.006, 0.003]:
		var fraction := inverse_lerp(hinge.z, 0.008, z)
		var y := lerpf(hinge.y, TEMPLE_END_Y, fraction)
		var x := lerpf(absf(hinge.x), 0.077, fraction)
		var origin := Vector3(side * 0.25, y, z)
		var strip := Face.at_height(bands, origin.y)
		for i in range(0, strip.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(origin, -side * Vector3.RIGHT,
				strip[i], strip[i + 1], strip[i + 2])
			if hit != null:
				x = maxf(x, side * hit.x + 0.0032)
		path.append(Vector3(side * x, y, z))
	path.append(Vector3(side * 0.077, 0.081, 0.008))
	var profiles: Array[PackedVector3Array] = []
	for i in path.size():
		var before := path[maxi(0, i - 1)]
		var after := path[mini(path.size() - 1, i + 1)]
		var along := (after - before).normalized()
		var right := Vector3.UP.cross(along).normalized()
		var up := along.cross(right)
		var ring := PackedVector3Array()
		for j in 6:
			var theta := TAU * float(j) / 6.0
			ring.append(path[i] + right * (0.00125 * cos(theta)) + up * (0.00205 * sin(theta)))
		profiles.append(ring)
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in profiles.size() - 1:
		for j in 6:
			var k := (j + 1) % 6
			for point: Vector2i in [Vector2i(row, j), Vector2i(row + 1, k), Vector2i(row, k),
					Vector2i(row, j), Vector2i(row + 1, j), Vector2i(row + 1, k)]:
				builder.add_vertex(profiles[point.x][point.y])
	# Small caps at the hinge and behind the lobe share the rod profile.
	for i in [0, profiles.size() - 1]:
		for j in 6:
			var k := (j + 1) % 6
			builder.add_vertex(path[i])
			builder.add_vertex(profiles[i][j if i == 0 else k])
			builder.add_vertex(profiles[i][k if i == 0 else j])
	builder.generate_normals()
	builder.index()
	return builder.commit_to_arrays()


static func _read_lip_bank(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != LIP_BANK_PACKED_SIZE:
		return {}
	var packed := file.get_buffer(LIP_BANK_PACKED_SIZE)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(packed)
	if digest.finish().hex_encode() != LIP_BANK_SHA256:
		return {}
	var raw := packed.decompress(LIP_BANK_RAW_SIZE, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != LIP_BANK_RAW_SIZE:
		return {}
	var packet: Variant = bytes_to_var(raw) # Data only.
	if not (packet is Dictionary and packet.size() == 1 + (HEADS.size() - 1) * (SMILE_STEPS + 1)):
		return {}
	for key in packet:
		if not (key is Array and key.size() == 4 and key[0] is int and key[1] is Vector4
				and key[2] is Color and key[3] is float):
			return {}
		var id: int = key[0]
		if id < 0 or id >= HEADS.size() or key[1] != HEADS[id]:
			return {}
		var step := roundi(key[3] * SMILE_STEPS)
		if step < 0 or step > SMILE_STEPS or (id == 0 and step != 0) or float(step) / SMILE_STEPS != key[3]:
			return {}
		var arrays: Variant = packet[key]
		if not (arrays is Array and arrays.size() == Mesh.ARRAY_MAX
				and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array
				and arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array
				and arrays[Mesh.ARRAY_COLOR] is PackedColorArray
				and arrays[Mesh.ARRAY_INDEX] is PackedInt32Array):
			return {}
		var count: int = arrays[Mesh.ARRAY_VERTEX].size()
		if (count == 0 or arrays[Mesh.ARRAY_NORMAL].size() != count
				or arrays[Mesh.ARRAY_COLOR].size() != count or arrays[Mesh.ARRAY_INDEX].size() != 270):
			return {}
	return packet


func _lip_contour(probe: FaceSkinProbe, smile := 0.0, fitted_probe: Callable = Callable()) -> ArrayMesh:
	# Face id and immutable HEADS preset identify the exact source shape;
	# include the full skin palette and requested pose, not a rounded key.
	var key := [face_id, HEADS[face_id], skin, smile]
	if not _lip_samples.has(key):
		if not _lip_bank_checked:
			_lip_bank_checked = true
			_lip_bank = _read_lip_bank(LIP_BANK_PATH)
		var samples: Array
		if _lip_bank.has(key):
			samples = _lip_bank[key]
			# Consume only the exact palette/shape/pose key. The regular
			# bounded cache owns the samples thereafter; meshes stay fresh.
			_lip_bank.erase(key)
		else:
			if probe == null and fitted_probe.is_valid():
				probe = fitted_probe.call() as FaceSkinProbe
			samples = _lip_sample_arrays(probe, smile)
		if _lip_samples.size() >= LIP_SAMPLE_LIMIT:
			_lip_samples.erase(_lip_samples.keys()[0])
		_lip_samples[key] = samples
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _lip_samples[key])
	return mesh


func _lip_sample_arrays(probe: FaceSkinProbe, smile: float, natural_survey_mouth := true, mature_older_mouth := true) -> Array:
	var width: float = [0.017, 0.020, 0.015, 0.021, 0.018, 0.016][face_id]
	var corner_rise: float = [0.0025, 0.000, 0.0035, -0.0015, 0.001, 0.006][face_id]
	var upper: float = [0.0037, 0.0029, 0.0046, 0.0031, 0.0038, 0.0042][face_id]
	var lower: float = [0.0047, 0.0042, 0.0056, 0.0048, 0.0039, 0.0053][face_id]
	# The narrow original surveyor ribbon was 34 mm across. A 44 mm
	# closed mouth gives the adult face a more legible outline without
	# adding surfaces, opening the lips or changing the smile animation.
	var profile_zero := face_id == 0 and natural_survey_mouth
	if profile_zero:
		width = 0.022
		upper = 0.0045
		lower = 0.0054
	# The older resident has a broader relaxed mouth with a restrained
	# thinner upper lip. Keep the existing smile displacement and fitting.
	var profile_older := face_id == 1 and mature_older_mouth
	if profile_older:
		width = 0.0214
		upper = 0.0033
		lower = 0.0048
	var lower_tint := skin.lerp(Color("#bd7d73"), 0.31 if profile_zero else (0.32 if profile_older else 0.26))
	var crease := skin.darkened((0.31 if profile_older else 0.27) + 0.18 * smile).lerp(Color("#75453f"), 0.20)
	var upper_tint := skin.lerp(Color("#ad665e"), 0.27 if profile_zero else (0.26 if profile_older else 0.22)).darkened(0.12)
	var colors: Array[Color] = [skin, lower_tint, crease, crease, upper_tint, skin]
	var columns: Array[PackedVector3Array] = []
	for column in 11:
		var u := (float(column) - 5.0) / 5.0
		var taper := pow(maxf(0.0, 1.0 - u * u), 0.80)
		var bias := 1.0 - 2.0 * float(face_id % 2)
		var amused := smile * (0.0018 + pow(absf(u), 1.6) * (0.0075 + 0.0016 * u * bias))
		var center := 0.022 + corner_rise * u * u + 0.00055 * u + amused
		# Slight paired peaks form the upper lip; a fuller lower edge fades
		# into the chin. The closed mouth keeps a narrow crease between them.
		var bow := 0.64 + 0.36 * exp(-pow((absf(u) - 0.27) / 0.20, 2.0))
		var top := center + upper * taper * bow
		var bottom := center - lower * taper
		var rows := PackedVector3Array()
		var x := width * (1.0 + smile * 0.135) * u
		if taper == 0.0:
			rows.resize(colors.size())
			rows.fill(probe.sample(Vector3(x, center, 0.0), 0.00145))
		else:
			for y: float in [bottom, lerpf(bottom, center, 0.48), center - (0.00055 + 0.00065 * smile) * taper,
					center + (0.00033 + 0.00054 * smile) * taper, lerpf(top, center, 0.46), top]:
				rows.append(probe.sample(Vector3(x, y, 0.0), 0.00145))
		columns.append(rows)
	return _ribbon_samples(columns, colors, false, true).commit_to_arrays()


static func _read_eye_bank(path: String) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != EYE_BANK_SIZE:
		return []
	var packed := file.get_buffer(EYE_BANK_SIZE)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(packed)
	if digest.finish().hex_encode() != EYE_BANK_SHA:
		return []
	var raw := packed.decompress(EYE_BANK_RAW_SIZE, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != EYE_BANK_RAW_SIZE:
		return []
	var packet: Variant = bytes_to_var(raw) # Data only; no object deserialization.
	if not (packet is Array and packet.size() == 3 and packet[0] == EYE_BANK_VERSION
			and packet[1] == [EYE_STEPS, IRIS_TRAVEL]
			and packet[2] is Array and packet[2].size() == 6):
		return []
	return packet[2]


func _take_eye_bank(triangles: PackedVector3Array, spacing: float, y: float) -> Array:
	if face_id < 0 or face_id >= 6:
		return []
	if not _eye_bank_checked:
		_eye_bank_checked = true
		if _lid_samples.is_empty() and _iris_samples.is_empty():
			_eye_bank = _read_eye_bank(EYE_BANK_PATH)
	if _eye_bank.is_empty():
		return []
	# Keep pending data within the original cache capacities even after
	# custom inputs, rather than holding or evicting additional poses.
	if (_lid_samples.size() + (_eye_bank.size() + 1) * 2 > LID_SAMPLE_LIMIT or
			_iris_samples.size() + (_eye_bank.size() + 1) * 2 * (2 * EYE_STEPS + 1) > IRIS_SAMPLE_LIMIT):
		_eye_bank.clear()
	for i in _eye_bank.size():
		var row: Array = _eye_bank[i]
		if row[0] != face_id:
			continue
		if row[1] != skin or row[2] != spacing or row[3] != y:
			return []
		_eye_bank.remove_at(i)
		if row[4].to_byte_array() == triangles.to_byte_array():
			return row[5]
		return []
	return []


func _eyelid_contour(side: float, center_x: float, y: float, probe: FaceSkinProbe, prepared: Variant = null,
		fitted_probe: Callable = Callable()) -> ArrayMesh:
	var key := [face_id, HEADS[face_id], skin, side, center_x, y]
	if not _lid_samples.has(key):
		var arrays: Array
		if prepared == null or prepared.is_empty():
			if probe == null and fitted_probe.is_valid():
				probe = fitted_probe.call() as FaceSkinProbe
			arrays = _eyelid_sample_arrays(side, center_x, y, probe)
		else:
			arrays = prepared
		if _lid_samples.size() >= LID_SAMPLE_LIMIT:
			_lid_samples.erase(_lid_samples.keys()[0])
		_lid_samples[key] = arrays
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _lid_samples[key])
	return mesh


func _eyelid_sample_arrays(side: float, center_x: float, y: float, probe: FaceSkinProbe, dock_lid_finish := true) -> Array:
	# Profile follows the skin, with separate warm lower and shaded upper
	# margins in the same surface. A pointed aperture avoids a white bar.
	var radius_x: float = [0.0106, 0.0101, 0.0103, 0.0105, 0.0098, 0.0108][face_id]
	var lid_lift: float = [0.0037, 0.00355, 0.0039, 0.00355, 0.0037, 0.0040][face_id]
	var colors: Array[Color] = [skin.lerp(Color("#bd8c76"), 0.40),
		skin.lerp(Color("#e4d4b8"), 0.44), skin.lerp(Color("#e4d4b8"), 0.53),
		skin.lerp(Color("#594941"), 0.58)]
	if dock_lid_finish and face_id == 3:
		# Depth at the dock worker's natural eye aperture: a warm lower rim,
		# slightly brighter lower sclera and the upper lid's soft shade.
		# No white bar, pupil enlargement or new facial geometry.
		colors = [skin.lerp(Color("#ab7567"), 0.44),
			skin.lerp(Color("#e7d9c4"), 0.66),
			skin.lerp(Color("#d4c1ac"), 0.50),
			skin.lerp(Color("#544139"), 0.68)]
	var columns: Array[PackedVector3Array] = []
	for column in 7:
		var u := (float(column) - 3.0) / 3.0
		var x := side * (center_x + radius_x * u)
		var corner := y + 0.00085 * u
		var taper := pow(maxf(0.0, 1.0 - u * u), 0.79)
		var lower := corner - 0.0032 * taper
		var upper := corner + lid_lift * taper
		var samples := PackedVector3Array()
		for at_y: float in [lower - 0.00105 * taper, lower, upper, upper + 0.00155 * taper]:
			samples.append(probe.sample(Vector3(x, at_y, 0.0), 0.0012))
		columns.append(samples)
	return _ribbon_samples(columns, colors, side < 0.0, false).commit_to_arrays()


func _ribbon_samples(columns: Array[PackedVector3Array], colors: Array[Color],
		mirrored: bool, follow_surface: bool) -> SurfaceTool:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var normals := PackedVector3Array()
	var stride := colors.size()
	if follow_surface:
		normals.resize(columns.size() * stride)
		normals.fill(Vector3.FORWARD)
		for x in range(1, columns.size() - 1):
			var rise := columns[x][stride - 1] - columns[x][0]
			for y in stride:
				var across := columns[x + 1][y] - columns[x - 1][y]
				normals[x * stride + y] = rise.cross(across).normalized()
	for column in columns.size() - 1:
		for row in colors.size() - 1:
			var a := Vector2i(column, row)
			var b := Vector2i(column + 1, row)
			var c := Vector2i(column + 1, row + 1)
			var d := Vector2i(column, row + 1)
			# The first and last columns share one tip. Skip degenerate halves.
			var face: Array[Vector2i] = []
			if column > 0:
				face.append_array([a, c, d])
			if column < columns.size() - 2:
				face.append_array([a, b, c])
			if mirrored:
				face.reverse()
			for index in face:
				builder.set_normal(normals[index.x * stride + index.y] if follow_surface else Vector3.FORWARD)
				builder.set_color(colors[index.y])
				builder.add_vertex(columns[index.x][index.y])
	builder.index()
	return builder


func _round_iris(at: Vector2, lid_triangles: PackedVector3Array, prepared: Variant = null) -> ArrayMesh:
	# The precise projected facets and center determine the clipped pupil.
	# Do not retain ArrayMeshes: every actor still constructs its own poses.
	var key := [at, lid_triangles]
	if not _iris_samples.has(key):
		var arrays: Array = _round_iris_sample_arrays(at, lid_triangles) if prepared == null or prepared.is_empty() else prepared
		if _iris_samples.size() >= IRIS_SAMPLE_LIMIT:
			_iris_samples.erase(_iris_samples.keys()[0])
		_iris_samples[key] = arrays
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _iris_samples[key])
	return mesh


func _round_iris_sample_arrays(at: Vector2, lid_triangles: PackedVector3Array, human_iris := true) -> Array:
	# Clip the pupil to each lid facet and reuse that facet's exact depth.
	# Independently fitting it to the skin below makes the two meshes cross
	# at grazing angles, breaking one round mark into scattered pixels.
	var pupil := PackedVector2Array()
	# Clip with finer projected units to keep rounded contour edges
	# within the fitted sclera even at extreme gaze.
	var units := 100000.0 if human_iris else 1000.0
	for i in 8:
		var angle := TAU * float(i) / 8.0
		# A human iris occupies much more of the aperture than the old
		# dot-like pupil. Clip its visible portion to the inner lid band.
		var radius := Vector2(0.00375, 0.0032) if human_iris else Vector2(0.0024, 0.00212)
		pupil.append((at + radius * Vector2(cos(angle), sin(angle))) * units)
	var sclera := [1,5,6,11,12,17,18,23,24,28]
	if human_iris and lid_triangles.size() == 90:
		var boundary := PackedVector2Array()
		for t in sclera:
			for j in 3:
				var p := lid_triangles[t*3+j]
				boundary.append(Vector2(p.x,p.y)*units)
		var hull := Geometry2D.convex_hull(boundary)
		var inset := Geometry2D.offset_polygon(hull,-0.00015*units)
		if not inset.is_empty():
			var patches := Geometry2D.intersect_polygons(pupil,inset[0])
			if not patches.is_empty():
				pupil=patches[0]
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(0, lid_triangles.size(), 3):
		# Authored 7-column/4-row ribbon has 30 triangles. Only the
		# central strip is sclera; the adjacent strips are skin.
		# Other callers' custom triangle sets retain the generic clip.
		if human_iris and lid_triangles.size() == 90 and not (index / 3) in sclera:
			continue
		var a := lid_triangles[index]
		var b := lid_triangles[index + 1]
		var c := lid_triangles[index + 2]
		var origin := Vector2(a.x, a.y) * units
		var ab := Vector2(b.x - a.x, b.y - a.y) * units
		var ac := Vector2(c.x - a.x, c.y - a.y) * units
		var area := ab.cross(ac)
		if area <= 0.00001:
			continue
		var facet := PackedVector2Array([origin, origin + ab, origin + ac])
		for patch in Geometry2D.intersect_polygons(pupil, facet):
			for j in range(1, patch.size() - 1):
				var edge_a: Vector2 = patch[j] - patch[0]
				var edge_b: Vector2 = patch[j + 1] - patch[0]
				var winding := edge_a.cross(edge_b)
				if absf(winding) <= 0.00001:
					continue
				for k: int in ([0, j, j + 1] if winding > 0.0 else [0, j + 1, j]):
					var point: Vector2 = patch[k]
					var offset := point - origin
					var z := a.z + (b.z - a.z) * offset.cross(ac) / area + (c.z - a.z) * ab.cross(offset) / area
					builder.set_normal(Vector3.FORWARD)
					builder.add_vertex(Vector3(point.x / units, point.y / units, z - 0.00038))
	builder.index()
	return builder.commit_to_arrays()


func _face_line(parent: Node3D, path: PackedVector3Array, width: float, material: Material,
		probe: FaceSkinProbe = null, offset := 0.0) -> MeshInstance3D:
	return _attach_face_line(parent, _face_line_mesh(path, width, probe, offset), material, probe)


func _attach_face_line(parent: Node3D, mesh: ArrayMesh, material: Material,
		probe: FaceSkinProbe) -> MeshInstance3D:
	return _attach_fitted_face_line(parent, mesh, material, probe != null and not probe.is_empty())


func _attach_fitted_face_line(parent: Node3D, mesh: ArrayMesh, material: Material,
		fitted: bool) -> MeshInstance3D:
	var mark := MeshInstance3D.new()
	mark.mesh = mesh
	mark.material_override = material
	if fitted:
		mark.set_meta("painted_on_skin", true)
	parent.add_child(mark)
	return mark


func _face_line_mesh(path: PackedVector3Array, width: float,
		probe: FaceSkinProbe, offset: float) -> ArrayMesh:
	return _face_line_builder(path, width, probe, offset).commit()


func _stroke_mesh(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _face_line_arrays(path: PackedVector3Array, width: float,
		probe: FaceSkinProbe, offset: float) -> Array:
	return _face_line_builder(path, width, probe, offset).commit_to_arrays()


func _face_line_builder(path: PackedVector3Array, width: float,
		probe: FaceSkinProbe, offset: float) -> SurfaceTool:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fit := probe != null and not probe.is_empty()
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var across := Vector3(-(b - a).y, (b - a).x, 0).normalized() * width * 0.5
		var sections := maxi(1, ceili(a.distance_to(b) / 0.004)) if fit else 1
		var left := a.lerp(b, 0.0)
		var left_low := left - across
		var left_high := left + across
		if fit:
			left_low = probe.sample(left_low, offset)
			left_high = probe.sample(left_high, offset)
		for section in sections:
			var right := a.lerp(b, float(section + 1) / sections)
			var right_low := right - across
			var right_high := right + across
			if fit:
				right_low = probe.sample(right_low, offset)
				right_high = probe.sample(right_high, offset)
			# Keep the original winding and duplicate vertices. Only the pure
			# skin projection for shared corners is reused within a segment.
			for point: Vector3 in [left_low, right_low, right_high, left_low, right_high, left_high]:
				builder.set_normal(Vector3.FORWARD)
				builder.add_vertex(point)
			left_low = right_low
			left_high = right_high
	return builder


func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	parent.add_child(pivot)
	return pivot


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	return material


# Each ring is (height, half-width, half-depth, fore/aft offset).
func _form(parent: Node3D, offset: Vector3, rings: Array[Vector4],
		material: Material, sides := 9, skin_weights := PackedFloat32Array(), caps := 3, smooth_profile := false,
		relief := Callable(), atlas_rows := PackedFloat32Array(), tied_hair_paint := false) -> MeshInstance3D:
	# The waist and ponytail forms have only authored profile inputs.
	# Keep shaped or skinned alternatives on the regular construction path.
	if not skin_weights.is_empty() or relief.is_valid() or not atlas_rows.is_empty():
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_profiles(surface, rings, sides, skin_weights, caps, Vector3.ZERO, 0.0, PackedFloat32Array(),
			false, smooth_profile, relief, atlas_rows)
		return _finish_form(surface, parent, offset, material)
	var key := [rings.duplicate(), sides, caps, smooth_profile]
	if not _rigid_form_samples.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_profiles(surface, rings, sides, skin_weights, caps, Vector3.ZERO, 0.0, PackedFloat32Array(),
			false, smooth_profile)
		surface.index()
		if _rigid_form_samples.size() >= RIGID_FORM_SAMPLE_LIMIT:
			_rigid_form_samples.erase(_rigid_form_samples.keys()[0])
		_rigid_form_samples[key] = surface.commit_to_arrays()
	var part := MeshInstance3D.new()
	part.position = offset
	var mesh := ArrayMesh.new()
	var arrays: Array = _rigid_form_samples[key]
	if tied_hair_paint:
		arrays = _tied_hair_paint(arrays)
		var paint := material.duplicate() as StandardMaterial3D
		paint.vertex_color_use_as_albedo = true
		paint.vertex_color_is_srgb = true
		material = paint
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	part.mesh = mesh
	part.material_override = material
	parent.add_child(part)
	return part


func _append_profiles(surface: SurfaceTool, rings: Array[Vector4], sides: int, skin_weights: PackedFloat32Array,
		caps: int, offset := Vector3.ZERO, curl := 0.0, seam := PackedFloat32Array(),
		mirror_uv := false, smooth_profile := false, relief := Callable(),
		atlas_rows := PackedFloat32Array()) -> void:
	var sculpt := relief.is_valid()
	var bounds := Vector2(rings[0].x, rings[-1].x)
	if not atlas_rows.is_empty():
		bounds = Vector2(atlas_rows[0], atlas_rows[-1])
	# A ring/angle sample feeds adjacent quads and neighboring normals.
	# Keep both seam endpoints. Curl changes only visible positions;
	# the original contour-normal slope remains centered and uncurled.
	var angular_slots := sides + 1
	var contour := PackedVector3Array()
	var normal_points := PackedVector3Array()
	var smooth_normals := PackedVector3Array()
	var uv_u := PackedFloat64Array()
	var uv_v := PackedFloat64Array()
	var angles := PackedFloat64Array()
	contour.resize(rings.size() * angular_slots)
	if smooth_profile:
		normal_points.resize(contour.size())
		smooth_normals.resize(contour.size())
	angles.resize(angular_slots)
	uv_u.resize(angular_slots)
	uv_v.resize(rings.size())
	for step in angular_slots:
		var angle := TAU * step / sides
		angles[step] = angle
		var u := angle / TAU
		uv_u[step] = 0.5 - u if mirror_uv else u
	var minimum := rings[0].x
	var maximum := rings[-1].x
	for row in rings.size():
		var ring := rings[row]
		var atlas_y := ring.x if atlas_rows.is_empty() else atlas_rows[row]
		uv_v[row] = 1.0 - inverse_lerp(bounds.x, bounds.y, atlas_y)
		var center := Vector3.ZERO
		if curl != 0.0:
			center = Vector3.RIGHT * curl * pow(1.0 - inverse_lerp(minimum, maximum, ring.x), 2.0)
		for step in angular_slots:
			var angle := angles[step]
			var point := _vertex(ring, angle)
			var index := row * angular_slots + step
			var normal_point := point
			if sculpt and smooth_profile:
				normal_point = relief.call(point, angle, bounds)
			if smooth_profile:
				normal_points[index] = normal_point
			if sculpt:
				contour[index] = normal_point if smooth_profile and curl == 0.0 else relief.call(point + center, angle, bounds)
			else:
				contour[index] = point + center
	if smooth_profile and rings.size() > 1:
		for row in rings.size():
			var ring := rings[row]
			var previous := maxi(0, row - 1) * angular_slots
			var current := row * angular_slots
			var next := mini(rings.size() - 1, row + 1) * angular_slots
			for step in angular_slots:
				var angle := angles[step]
				var point := normal_points[current + step]
				var before := normal_points[previous + step]
				var after := normal_points[next + step]
				var around := Vector3(-ring.y * sin(angle), 0.0, ring.z * cos(angle))
				if sculpt:
					var right: Vector3 = relief.call(_vertex(ring, angle + 0.018), angle + 0.018, bounds)
					var left: Vector3 = relief.call(_vertex(ring, angle - 0.018), angle - 0.018, bounds)
					around = right - left
				var slope := (point - before).normalized() + (after - point).normalized()
				smooth_normals[current + step] = slope.cross(around).normalized()
	# Each ring's vertices (including its cap) have the same exact skin
	# inputs. Build the packed attributes once per ring, not per vertex.
	var skinned := not skin_weights.is_empty()
	var ring_bones: Array[PackedInt32Array] = []
	var ring_weights: Array[PackedFloat32Array] = []
	if skinned:
		ring_bones.resize(rings.size())
		ring_weights.resize(rings.size())
		for ring_index in rings.size():
			var lower := skin_weights[ring_index]
			var cuff := seam[ring_index] if not seam.is_empty() else 0.0
			ring_bones[ring_index] = PackedInt32Array([0, 1, 2 if cuff > 0.0 else 0, 0])
			ring_weights[ring_index] = PackedFloat32Array([1.0 - lower - cuff, lower, cuff, 0.0])
	for row in rings.size() - 1:
		var lower := rings[row]
		var upper := rings[row + 1]
		var bottom := row * angular_slots
		var top := bottom + angular_slots
		for side in sides:
			var lower_a := contour[bottom + side]
			var lower_b := contour[bottom + side + 1]
			var upper_a := contour[top + side]
			var upper_b := contour[top + side + 1]
			var vertices := [lower_a, lower_b, upper_b, lower_a, upper_b, upper_a]
			for i in 6:
				var step := side if i in [0, 3, 5] else side + 1
				var ring_index := row if i in [0, 1, 3] else row + 1
				if smooth_profile:
					surface.set_normal(smooth_normals[ring_index * angular_slots + step])
				else:
					var angle := angles[step]
					var ring := lower if ring_index == row else upper
					var radial := Vector3(cos(angle) / ring.y, 0, sin(angle) / ring.z).normalized()
					var incline := ((upper_a - lower_a) if step == side else (upper_b - lower_b)).normalized()
					surface.set_normal(radial.slide(incline).normalized())
				surface.set_uv(Vector2(uv_u[step], uv_v[ring_index]))
				if skinned:
					surface.set_bones(ring_bones[ring_index])
					surface.set_weights(ring_weights[ring_index])
				surface.add_vertex(vertices[i] + offset)
	# Flat soles/caps, with separate normals from the shaded contour.
	for end: int in [0, rings.size() - 1]:
		if (caps & (1 if end == 0 else 2)) == 0:
			continue
		var ring := rings[end]
		var normal := Vector3.DOWN if end == 0 else Vector3.UP
		for side in sides:
			var a := TAU * side / sides
			var b := TAU * (side + 1) / sides
			var points := [Vector3(0, ring.x, ring.w), _vertex(ring, a), _vertex(ring, b)]
			var cap_normal := normal
			if end == 0:
				if sculpt:
					# Keep the underside joined to the posed hem when
					# cloth relief changes the shape of the lower ring.
					var edge_a: Vector3 = relief.call(points[1], a, bounds)
					var edge_b: Vector3 = relief.call(points[2], b, bounds)
					if edge_a != points[1] or edge_b != points[2]:
						var center: Vector3 = points[0]
						cap_normal = (edge_a - center).cross(edge_b - center).normalized()
						points[1] = edge_a
						points[2] = edge_b
				points.reverse()
			for point in points:
				surface.set_normal(cap_normal)
				surface.set_uv(Vector2(0.50, 0.95 if end == 0 else 0.05))
				if skinned:
					surface.set_bones(ring_bones[end])
					surface.set_weights(ring_weights[end])
				var cap_center := Vector3.RIGHT * curl if end == 0 else Vector3.ZERO
				surface.add_vertex(point + offset + cap_center)


func _finish_form(surface: SurfaceTool, parent: Node3D, offset: Vector3, material: Material) -> MeshInstance3D:
	surface.index()
	var part := MeshInstance3D.new()
	part.position = offset
	part.mesh = surface.commit()
	part.material_override = material
	parent.add_child(part)
	return part


func _limb_weights(surface: SurfaceTool, lower: float, seam := 0.0) -> void:
	surface.set_bones(PackedInt32Array([0, 1, 2 if seam > 0.0 else 0, 0]))
	surface.set_weights(PackedFloat32Array([1.0 - lower - seam, lower, seam, 0.0]))


func _vertex(ring: Vector4, angle: float) -> Vector3:
	return Vector3(ring.y * cos(angle), ring.x, ring.w + ring.z * sin(angle))
