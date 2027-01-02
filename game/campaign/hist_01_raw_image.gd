extends RefCounted
## An immutable, volatile raw image and its acquisition metadata. Nothing here
## evaluates scientific quality, privacy, or eligibility for a story delivery.

const Frame := preload("res://science/map_frame.gd")
const Route := preload("res://campaign/hist_01_frontages.gd")
const IMAGE_SIZE := Vector2i(640, 360)
const FOV_Y_DEG := 57.0
const MOUNT_HEIGHT_M := 1.45
const PROFILE := "ota-hist01-pinhole-v1"
const PHOTO_SUPPORT := preload("res://campaign/hist_01_photo_support.gd")
const STATIC_SCHEMA := "gsa-ota-hist01-raw-image/2"
const ENVIRONMENT_SCHEMA := "gsa-ota-hist01-raw-image/3"

# At most three RGB8/RGBA8 encodings per live roll. Every capture still
# supplies its rendered pixels, own metadata and full logical byte charge.
class RecentEncoding:
	var _pixels := PackedByteArray()
	var _format := -1
	var _bytes := PackedByteArray()
	var _digest := ""
	var _prior_pixels := PackedByteArray()
	var _prior_format := -1
	var _prior_bytes := PackedByteArray()
	var _prior_digest := ""
	var _older_pixels := PackedByteArray()
	var _older_format := -1
	var _older_bytes := PackedByteArray()
	var _older_digest := ""


var _png := PackedByteArray()
var _metadata: Dictionary = {}


static func optics() -> Dictionary:
	var focal_px := IMAGE_SIZE.y * 0.5 / tan(deg_to_rad(FOV_Y_DEG * 0.5))
	return {"width": IMAGE_SIZE.x, "height": IMAGE_SIZE.y,
		"fx": focal_px, "fy": focal_px, "cx": IMAGE_SIZE.x * 0.5, "cy": IMAGE_SIZE.y * 0.5,
		"k1": 0.0, "k2": 0.0}


static func optical_pose(cart: Vector3, pitch_deg: float = 0.0, yaw_deg: float = 0.0) -> Transform3D:
	# Positive pitch lifts the north-facing -Z sightline. The camera is
	# adjusted by the player; its orientation never aims at feature truth.
	var aim := Basis.IDENTITY if pitch_deg == 0.0 else Basis(Vector3.RIGHT, deg_to_rad(pitch_deg))
	# Positive yaw turns east about Up; multiply outside pitch so tilt
	# remains relative to the aimed lens, without moving the optical center.
	if yaw_deg != 0.0:
		aim = Basis(Vector3.UP, deg_to_rad(-yaw_deg)) * aim
	return Transform3D(aim, cart + Vector3.UP * MOUNT_HEIGHT_M)


## An optical pose is a rigid, right-handed frame, not just finite numbers.
## Tolerance covers Godot's float32 rotation roundoff without accepting
## scale, shear or reflection. Never repair an observation's pose silently.
static func is_rigid_basis(basis: Basis) -> bool:
	if not basis.is_finite():
		return false
	const EPS := 1e-5
	var x := basis.x
	var y := basis.y
	var z := basis.z
	return absf(x.length_squared()-1.0) <= EPS and absf(y.length_squared()-1.0) <= EPS \
		and absf(z.length_squared()-1.0) <= EPS and absf(x.dot(y)) <= EPS \
		and absf(x.dot(z)) <= EPS and absf(y.dot(z)) <= EPS \
		and absf(basis.determinant()-1.0) <= EPS


static func enu_yaw_degrees(forward: Array) -> float:
	return rad_to_deg(atan2(forward[0], forward[1]))


static func pose_in_enu(transform: Transform3D) -> Dictionary:
	return {
		"origin_enu_m": Array(Frame.to_enu(transform.origin, PackedFloat64Array(Route.ORIGIN_ENU))),
		"right_enu": _enu_axis(transform.basis.x),
		"down_enu": _enu_axis(-transform.basis.y),
		"forward_enu": _enu_axis(-transform.basis.z),
	}


static func valid_photo_environment(environment: Variant) -> bool:
	return environment is Dictionary and environment.size() == 2 \
		and PHOTO_SUPPORT.valid_dynamic_blockers(environment.get("dynamic_blockers")) \
		and (environment.get("lens_obstruction_fraction") is float or environment.get("lens_obstruction_fraction") is int) \
		and is_finite(float(environment.lens_obstruction_fraction)) \
		and environment.lens_obstruction_fraction >= 0.0 and environment.lens_obstruction_fraction <= 1.0


static func lens_fraction(metadata: Dictionary) -> float:
	var environment: Variant = metadata.get("photo_environment")
	return float(environment.lens_obstruction_fraction) if valid_photo_environment(environment) else 0.0


static func from_render(image: Image, captured_pose: Transform3D,
		intended_frontage: String, trigger_usec: int, capture_id: String, session_usec: int, recent: RecentEncoding = null, environment: Dictionary = {}) -> RefCounted:
	if image == null or image.is_empty() or image.get_size() != IMAGE_SIZE \
			or (not environment.is_empty() and not valid_photo_environment(environment)):
		return null
	var format := image.get_format()
	var can_reuse := recent != null and not image.has_mipmaps() and format in [Image.FORMAT_RGB8, Image.FORMAT_RGBA8]
	var pixels := image.get_data() if can_reuse else PackedByteArray()
	var bytes: PackedByteArray
	var hex: String
	var current_match := can_reuse and format == recent._format and pixels == recent._pixels
	var prior_match := not current_match and can_reuse and format == recent._prior_format \
		and pixels == recent._prior_pixels
	if current_match:
		bytes = recent._bytes
		hex = recent._digest
	elif prior_match:
		bytes = recent._prior_bytes
		hex = recent._prior_digest
	elif can_reuse and format == recent._older_format and pixels == recent._older_pixels:
		bytes = recent._older_bytes
		hex = recent._older_digest
	else:
		bytes = image.save_png_to_buffer()
		var digest := HashingContext.new()
		if bytes.is_empty() or digest.start(HashingContext.HASH_SHA256) != OK \
				or digest.update(bytes) != OK:
			return null
		hex = digest.finish().hex_encode()
	if can_reuse and not current_match:
		# Promote an older hit without duplicating it in the third slot.
		if not prior_match:
			recent._older_pixels = recent._prior_pixels
			recent._older_format = recent._prior_format
			recent._older_bytes = recent._prior_bytes
			recent._older_digest = recent._prior_digest
		recent._prior_pixels = recent._pixels
		recent._prior_format = recent._format
		recent._prior_bytes = recent._bytes
		recent._prior_digest = recent._digest
		recent._format = format
		recent._pixels = pixels
		recent._bytes = bytes
		recent._digest = hex
	var record := new()
	record._png = bytes
	record._metadata = {
		"schema": STATIC_SCHEMA if environment.is_empty() else ENVIRONMENT_SCHEMA,
		"capture_id": capture_id,
		"session_started_monotonic_usec": session_usec,
		"png_sha256": hex,
		"contract_id": "contract_hist_01",
		"camera_profile": PROFILE,
		"weather": "dry_day",
		"source": "simulation_scene_renderer",
		"intended_frontage": intended_frontage,
		"trigger_monotonic_usec": trigger_usec,
		"intrinsics_px": optics(),
		"pose": pose_in_enu(captured_pose),
		"pose_provenance": "ideal_simulation_mount_not_a_gnss_measurement",
		"qc_status": "not_evaluated",
		"privacy_status": "not_evaluated",
	}
	if not environment.is_empty():record._metadata["photo_environment"] = environment.duplicate(true)
	return record


func snapshot() -> Dictionary:
	return {"metadata": metadata(), "png": _png.duplicate()}


func metadata() -> Dictionary:
	return _metadata.duplicate(true)


func capture_id() -> String:
	return _metadata.capture_id


func png_size() -> int:
	return _png.size()

## Compare content only. Capture identity, pose and all acquisition metadata
## remain separate, even for an identical stationary retake.
func same_png(other: RefCounted) -> bool:
	return other != null and not _png.is_empty() \
		and _metadata.png_sha256 == other._metadata.png_sha256 and _png == other._png



func decoded_image(recent: RecentEncoding = null) -> Image:
	# Rehydrate an exact live-roll encoding from its bounded, immutable
	# source pixels. Identity is still the stored PNG plus digest, never
	# capture order or pose. Each returned Image is a separate resource.
	if recent != null:
		var digest: String = _metadata.png_sha256
		var cached: Image
		if recent._digest == digest and recent._bytes == _png:
			cached = _preview_from_source(recent._format, recent._pixels)
		elif recent._prior_digest == digest and recent._prior_bytes == _png:
			cached = _preview_from_source(recent._prior_format, recent._prior_pixels)
		elif recent._older_digest == digest and recent._older_bytes == _png:
			cached = _preview_from_source(recent._older_format, recent._older_pixels)
		if cached != null:
			return cached
	var image := Image.new()
	return image if image.load_png_from_buffer(_png) == OK else null


static func _preview_from_source(format: int, pixels: PackedByteArray) -> Image:
	var channels := 3 if format == Image.FORMAT_RGB8 else (4 if format == Image.FORMAT_RGBA8 else 0)
	if channels == 0 or pixels.size() != IMAGE_SIZE.x * IMAGE_SIZE.y * channels:
		return null
	return Image.create_from_data(IMAGE_SIZE.x, IMAGE_SIZE.y, false, format, pixels)


static func _enu_axis(v: Vector3) -> Array[float]:
	return [v.x, -v.z, v.y]
