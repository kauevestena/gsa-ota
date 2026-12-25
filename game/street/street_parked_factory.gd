extends RefCounted
## Exact CPU surface banks for stock parked vehicles; keep authored
## fallbacks independent. Every scene still owns fresh render/collision nodes.
const Glass = preload("res://street/street_traffic_glass.gd")
const Bank = preload("res://street/parked_sample_bank.gd")
const PICKUP_FOOTPRINT := Vector3(1.88, 1.54, 4.12)
const VAN_FOOTPRINT := Vector3(1.90, 1.82, 3.92)
const CURB_MARK := Vector3(16.54, 0.67, -11.62)
const PICKUP_ATLAS_BANK := "res://street/parked_pickup_atlas.zst"
const PICKUP_ATLAS_BYTES := 65535
const PICKUP_ATLAS_PACKED_BYTES := 10271
const PICKUP_ATLAS_SOURCE := "d1d6627c1d7912c123785f94dbe1615c67ef9844d32e95c12ccebe396b162ae6"
const PICKUP_ATLAS_SAMPLE := "69d153477bb3c1a9cfbbe89c97fab0e266947cfc0b6f360cdc74dc888b14689d"

const PICKUP_AUTHOR := "res://street/street_service_pickup.gd"
const VAN_AUTHOR := "res://street/street_depot_panelvan.gd"
const PICKUP_BANK := "res://street/parked_pickup_samples.zst"
const VAN_BANK := "res://street/parked_panelvan_samples.zst"
const PICKUP_PRODUCER := "1e1b02e6938a441bca590c5b6cf2e997baf1810d0c2caab4ec68719d8a3ea732"
const VAN_PRODUCER := "b02e41c81727b90d249eea73835dcadd62d5ef1f5bd412ac3d9a5677c7b67800"
const PICKUP_PACKED_SHA := "0805c6bd18a2725e9f6f24e17046c48b1d1d0d1f75a734666481f7d8ea6d2d58"
const VAN_PACKED_SHA := "dd62297ae4d09af03472e64db73409fe01047902805fc18801c0f0953ebbc0af"

static var _pickup_vacant_atlas: ImageTexture
static var _pickup_cache: Array = []
static var _van_cache: Array = []

static func make_pickup() -> StaticBody3D:
	if _pickup_cache.is_empty() and Bank.source_matches(PICKUP_AUTHOR, PICKUP_PRODUCER):
		_pickup_cache = read_pickup()
	if _pickup_cache.is_empty():
		return load(PICKUP_AUTHOR).new().make_pickup()
	return build_pickup(_pickup_cache)

static func make_van() -> StaticBody3D:
	if _van_cache.is_empty() and Bank.source_matches(VAN_AUTHOR, VAN_PRODUCER):
		_van_cache = read_van()
	if _van_cache.is_empty():
		return load(VAN_AUTHOR).new().make_van()
	return build_van(_van_cache)

static func read_pickup(path := PICKUP_BANK) -> Array:
	return Bank.read(path, 140888, 22717, PICKUP_PACKED_SHA, 2679, 3054)

static func read_van(path := VAN_BANK) -> Array:
	return Bank.read(path, 152764, 20730, VAN_PACKED_SHA, 2528, 2778)

static func build_pickup(arrays: Array) -> StaticBody3D:
	var mesh := ArrayMesh.new()
	if DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# Match the parked van's Compatibility vertex stride without changing
		# the material inputs. The neutral UV2 lane is not read by this shader.
		arrays = arrays.duplicate()
		var unused_uv2 := PackedVector2Array()
		unused_uv2.resize(arrays[Mesh.ARRAY_VERTEX].size())
		arrays[Mesh.ARRAY_TEX_UV2] = unused_uv2
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var shell := MeshInstance3D.new()
	shell.mesh = mesh
	shell.name = "ServicePickupBody"
	var skin := StandardMaterial3D.new()
	skin.vertex_color_use_as_albedo = true
	skin.vertex_color_is_srgb = true
	skin.roughness = 0.85
	skin.albedo_texture = _vacant_pickup_glass()
	skin.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	shell.material_override = skin
	var pickup := StaticBody3D.new()
	pickup.add_child(shell)
	var footprint := BoxShape3D.new()
	footprint.size = PICKUP_FOOTPRINT
	var solid := CollisionShape3D.new()
	solid.shape = footprint
	solid.position.y = 0.112
	pickup.add_child(solid)
	return pickup


static func build_van(arrays: Array) -> StaticBody3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var shell := MeshInstance3D.new()
	shell.mesh = mesh
	shell.name = "PanelVanBody"
	var skin := StandardMaterial3D.new()
	skin.vertex_color_use_as_albedo = true
	skin.vertex_color_is_srgb = true
	skin.roughness = 0.79
	skin.albedo_texture = Glass.parked_panelvan_atlas()
	skin.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	shell.material_override = skin
	var van := StaticBody3D.new()
	van.add_child(shell)
	var shape := BoxShape3D.new()
	shape.size = VAN_FOOTPRINT
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = VAN_FOOTPRINT.y * 0.5 - 0.67
	van.add_child(collider)
	return van


static func _vacant_pickup_glass() -> ImageTexture:
	if _pickup_vacant_atlas != null:
		return _pickup_vacant_atlas
	var old := Glass.atlas().get_image()
	var pixels := _read_pickup_atlas(old)
	if pixels.is_empty():
		pixels = _build_pickup_atlas_bytes(old)
	_pickup_vacant_atlas = ImageTexture.create_from_image(Image.create_from_data(
		Glass.ATLAS_SIZE, Glass.ATLAS_SIZE, true, Image.FORMAT_RGB8, pixels))
	return _pickup_vacant_atlas

static func _read_pickup_atlas(old: Image, path := PICKUP_ATLAS_BANK) -> PackedByteArray:
	# This is only a cache for the original art. Generate from the actual
	# shared atlas if a source revision or packed artifact does not match.
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != PICKUP_ATLAS_PACKED_BYTES \
			or _art_digest(old.get_data()) != PICKUP_ATLAS_SOURCE:
		return PackedByteArray()
	var pixels := file.get_buffer(PICKUP_ATLAS_PACKED_BYTES).decompress(PICKUP_ATLAS_BYTES, FileAccess.COMPRESSION_ZSTD)
	if pixels.size() != PICKUP_ATLAS_BYTES or _art_digest(pixels) != PICKUP_ATLAS_SAMPLE:
		return PackedByteArray()
	return pixels

static func _art_digest(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	return ctx.finish().hex_encode()

static func _build_pickup_atlas_bytes(old: Image) -> PackedByteArray:
	# Do not inherit the moving notchback handle treatment.
	old = Glass.without_sedan_grips(old)
	# The pickup alone uses a molded center-slider in the rear pane.
	# Keep the old tint around it, the adjacent side panes and the lower rims.
	var work := old.duplicate() as Image
	work.clear_mipmaps()
	for y in Glass.CELL_SIZE:
		for x in Glass.CELL_SIZE:
			var uv := (Vector2(x,y) + Vector2.ONE * 0.5) / Glass.CELL_SIZE
			work.set_pixel(x,y, Glass._color(Glass.Pane.FRONT, uv, true, true))
	# Two rubber channels frame the fixed center slider. Set the tone
	# on the existing pane so the cab remains one opaque mesh.
	for y in range(3, 29):
		var strength := smoothstep(2.0, 5.0, y) * (1.0 - smoothstep(25.0, 30.0, y))
		for rail in [41, 54]:
			for x in range(rail - 1, rail + 2):
				var base := work.get_pixel(x, y)
				var tint := Color("#293735") if x == rail else Color("#6d776b")
				var amount := 0.92 if x == rail else 0.61
				work.set_pixel(x, y, base.lerp(tint, strength * amount))
		var latch := work.get_pixel(48, y)
		if y == 19 or y == 20:
			for dx in range(-1, 3):
				work.set_pixel(48 + dx, y, latch.lerp(Color("#515e55"), 0.63))
	# Stamped fleet-steel rim with four broad recesses and an outer lip.
	# Only this parked vehicle uses the new rim tile.
	for y in range(68, 124):
		for x in range(4, 60):
			var point := (Vector2(x, y) + Vector2.ONE * 0.5) / Glass.ATLAS_SIZE
			work.set_pixel(x, y, _pickup_rim_stamp((point - Glass.RIM_ORIGIN) / Glass.RIM_UV_RADIUS))
	work.generate_mipmaps()
	var original := old.get_data()
	var layer := work.get_data()
	for mip in 4:
		var width := Glass.ATLAS_SIZE >> mip
		var size := Glass.CELL_SIZE >> mip
		var offset := old.get_mipmap_offset(mip)
		for y in size:
			# Leave an original texel before the rear pane at each level.
			for byte in (size - 1) * 3:
				var at := offset + y * width * 3 + byte
				original[at] = layer[at]
		# Copy just the rear pane interior as an independent patch with
		# an untouched gutter on each side and the old coarse atlas.
		for y in size:
			for byte in range((ceili(36.0 / (1 << mip))) * 3, (60 >> mip) * 3):
				var at := offset + y * width * 3 + byte
				original[at] = layer[at]
		# Preserve bytes outside the rim tile, including mixed coarse
		# levels and the neutral paint/door swatches.
		for y in range(ceili(68.0 / (1 << mip)), 124 >> mip):
			for byte in range((ceili(4.0 / (1 << mip))) * 3, (60 >> mip) * 3):
				var at := offset + y * width * 3 + byte
				original[at] = layer[at]
	return original

static func _pickup_rim_stamp(point: Vector2) -> Color:
	var radius := point.length()
	var lip := smoothstep(0.74, 0.86, radius) * (1.0 - smoothstep(0.92, 1.03, radius))
	var hub := 1.0 - smoothstep(0.25, 0.36, radius)
	var shade := 0.82 + 0.17 * lip - 0.21 * hub
	for i in 4:
		var vent := point.rotated(float(i) * TAU / 4.0 + 0.26) - Vector2(0, 0.57)
		var well := (vent / Vector2(0.23, 0.145)).length()
		shade -= 0.67 * (1.0 - smoothstep(0.73, 1.1, well))
	return Color(shade, shade, shade)


