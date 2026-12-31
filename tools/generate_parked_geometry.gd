extends SceneTree
## Bake the exact CPU surface arrays emitted by the two original authors.
const Pickup = preload("res://street/street_service_pickup.gd")
const Van = preload("res://street/street_depot_panelvan.gd")
const Factory = preload("res://street/street_parked_factory.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args.size() > 3 or (args.size() == 3 and args[2] != "--verify-producer"):
		return _fail("Supply pickup and panel-van output paths, optionally --verify-producer")
	if args.size() == 3 and (not Factory.Bank.source_matches(Factory.PICKUP_AUTHOR, Factory.PICKUP_PRODUCER)
			or not Factory.Bank.source_matches(Factory.VAN_AUTHOR, Factory.VAN_PRODUCER)):
		return _fail("Parked producer fingerprint changed; regenerate and verify the exact geometry banks")
	var pickup := Pickup.new().make_pickup()
	var van := Van.new().make_van()
	var arrays := [Pickup._pickup_samples, Van._van_samples]
	pickup.free()
	van.free()
	for i in 2:
		var raw := var_to_bytes(arrays[i])
		var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
		var file := FileAccess.open(args[i], FileAccess.WRITE)
		if packed.is_empty() or file == null:
			return _fail("Cannot write parked sample bank")
		file.store_buffer(packed)
		file.close()
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		hash.update(packed)
		print("GSA_OTA_PARKED_GEOMETRY_PACKET ", JSON.stringify([
			i, raw.size(), packed.size(), arrays[i][Mesh.ARRAY_VERTEX].size(),
			arrays[i][Mesh.ARRAY_INDEX].size(), hash.finish().hex_encode()]))
	print("GSA_OTA_PARKED_GEOMETRY_GENERATED 2")
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
