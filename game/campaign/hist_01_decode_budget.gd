extends RefCounted
## Shared two-worker image-budget gate. No image or result cache.

static func can_split() -> bool:
	if OS.has_feature("web") or OS.get_processor_count() < 2:
		return false
	if not OS.has_feature("linux"):
		return true
	# Godot reports system CPUs, which can exceed this Linux thread's
	# allowed CPUs. In that case two decoder tasks add work without overlap.
	var status := FileAccess.open("/proc/thread-self/status", FileAccess.READ)
	if status == null:
		return false
	return has_multiple_allowed_cpus(status.get_buffer(4096).get_string_from_ascii())


static func has_multiple_allowed_cpus(status: String) -> bool:
	var label := "Cpus_allowed_list:"
	for line in status.split("\n"):
		if not line.begins_with(label):
			continue
		var count := 0
		var previous := -1
		for span in line.trim_prefix(label).strip_edges().split(","):
			var ends := span.split("-")
			if ends.size() > 2 or not ends[0].is_valid_int() or not ends[-1].is_valid_int():
				return false
			var lo := int(ends[0])
			var hi := int(ends[-1])
			if lo <= previous or hi < lo:
				return false
			previous = hi
			count += mini(hi - lo, 1) + 1
		return count >= 2
	return false


