extends SceneTree
## Rebuild with: godot --headless --path game --script res://tests/generate_pickup_atlas.gd
const Glass = preload("res://street/street_traffic_glass.gd")
const Pickup = preload("res://street/street_service_pickup.gd")
func _initialize() -> void:
	_generate.call_deferred()
func _generate() -> void:
	var shared := Glass.atlas().get_image()
	var raw := Pickup._build_pickup_atlas_bytes(shared)
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var file := FileAccess.open(Pickup.PICKUP_ATLAS_BANK, FileAccess.WRITE)
	if file == null or raw.size() != Pickup.PICKUP_ATLAS_BYTES:
		printerr("Unable to build the pickup atlas")
		quit(1)
		return
	file.store_buffer(packed)
	print("Pickup pack bytes: ", packed.size(), " source digest: ", Pickup._art_digest(shared.get_data()),
		" sample digest: ", Pickup._art_digest(raw))
	quit(0)
