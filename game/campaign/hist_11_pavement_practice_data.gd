extends RefCounted
## Expands the authored prepared Office witness; no live or protected uploads.


static func rows(fixture: Dictionary, scenario: Dictionary) -> Dictionary:
	var sector: Dictionary = fixture.sector
	var template: Dictionary = fixture.station_template
	var witness: Dictionary = fixture.noisy_station
	var lidar := []
	var cameras := []
	for index in int(sector.section_count):
		var offsets: Array = template.wide_only_north_offsets_m if float(index) in scenario.wide_only else template.north_offsets_m
		for x in template.east_offsets_m.size():
			for y in offsets.size():
				var noise: float = witness.checker_amplitude_m * (1.0 if (x + y) % 2 == 0 else -1.0) \
					if index == int(witness.index) else 0.0
				lidar.append({"chainage_m": index + template.east_offsets_m[x], "offset_m": offsets[y],
					"up_m": sector.base_up_m + offsets[y] * sector.crossfall + noise, "synthetic_rain": false})
		if float(index) not in scenario.camera_absent:
			cameras.append({"chainage_m": index + template.camera_offset_m, "strip_index": 0,
				"occluded": float(index) in scenario.occluded, "lens_obstruction": 0.3 if float(index) in scenario.lens_blocked else 0.0,
				"rut_mm": witness.camera_rut_mm if index == int(witness.index) else 0.0})
	return {"lidar": lidar, "cameras": cameras}
