extends SceneTree
const C := preload("res://campaign/original_collectible_coordinates.gd")
const Frame := preload("res://science/map_frame.gd")

func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(C.PATH))
	assert(FileAccess.get_sha256(C.PATH) == C.SHA256)
	assert(data.source.original_revision == "bb4b6fc15fde66c893e6b1059a47b3425388e0f4")
	assert(data.frame.datum_id == C.DATUM and data.frame.origin_enu_m == C.ORIGIN)
	assert(data.landmarks.size() == 8 and data.projection_cards.size() == 6)
	var active := 0
	for row: Dictionary in data.landmarks:
		var ref := C.landmark(row.id)
		assert(matches(ref, row, row.id, 25))
		assert(ref.region == row.region and ref.geopedia_entry_id == row.geopedia_entry_id)
		assert(ref.available_in_original_mvp == row.available_in_original_mvp)
		if ref.available_in_original_mvp:
			active += 1
		ref.position_enu_m[0] = 0.0
		ref.local_east_up_south_m = Vector3.ZERO
		assert(matches(C.landmark(row.id), row, row.id, 25))
	assert(active == 2)
	for row: Dictionary in data.projection_cards:
		var ref := C.projection_card(row.id)
		assert(matches(ref, row, row.id, 0))
		assert(ref.geopedia_entry_id == row.geopedia_entry_id and ref.available_in_original_mvp == null)
	var ids := {}
	var eggs: Dictionary = data.golden_eggs
	assert(eggs.candidates.size() == 7 and eggs.rotation_witnesses.size() == 8)
	for day: Dictionary in eggs.rotation_witnesses:
		assert(day.slots.size() == 5)
		var used := {}
		for slot: Dictionary in day.slots:
			var ref := C.egg(int(day.day_index), int(slot.slot))
			assert(matches(ref, eggs.candidates[int(slot.candidate_index)], slot.id, 10))
			assert(ref.candidate_index == int(slot.candidate_index) and not used.has(ref.candidate_index))
			assert(not ids.has(ref.id) and ref.day_index == int(day.day_index) and ref.slot == int(slot.slot))
			used[ref.candidate_index] = true
			ids[ref.id] = true
	assert(ids.size() == 40)
	for slot in 5:
		var a := C.egg(0, slot)
		var b := C.egg(7, slot)
		assert(a.position_enu_m == b.position_enu_m and a.id != b.id)
	assert(C.landmark("unknown").is_empty() and C.projection_card("unknown").is_empty())
	for pair in [[-1,0],[0,-1],[0,5],[1.5,0],[1,0.5],[715827882,0],[INF,0],[0,INF],["3",2]]:
		assert(C.egg(pair[0],pair[1]).is_empty())
	print("GSA_OTA_ORIGINAL_COLLECTIBLE_COORDINATES_PASS 8 6 7 40")
	quit()

func matches(actual: Dictionary, expected: Dictionary, id: String, reward: int) -> bool:
	if actual.is_empty() or actual.id != id or actual.datum_id != C.DATUM or actual.reference_reward_coords != reward:
		return false
	var offset: Array = expected.offset_enu_m
	var local := Vector3(offset[0], offset[2], -offset[1])
	return actual.position_enu_m == PackedFloat64Array(expected.position_enu_m) 		and actual.local_east_up_south_m == local 		and Frame.to_enu(local, PackedFloat64Array(C.ORIGIN)) == actual.position_enu_m
