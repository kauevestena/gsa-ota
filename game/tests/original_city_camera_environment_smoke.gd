extends SceneTree
const Model=preload("res://science/original_city_camera_environment.gd")
const Fixture=preload("res://science/original_city_camera_environment.json")

func _initialize() -> void:
	var d:Dictionary=Fixture.data
	if d.scope!="original_synthesis_reference_not_mission_gate" or d.source.original_revision!="babe171a62490d7e338d924fbfa574ca68148340" or d.source.city_blob!="5e888a02d18e9a2795c3b68ca8f1baaa5a8c238a" or d.cases.size()!=14:
		return _fail("Wrong original city lens reference")
	for row:Dictionary in d.cases:
		var before:=JSON.stringify(row)
		var result:=Model.evaluate(row)
		if result.size()!=row.expected.size():return _fail("Missing fields: "+row.id)
		for k:String in row.expected:
			var expected:Variant=row.expected[k]
			if not result.has(k) or ((absf(float(result[k])-float(expected))>1e-12) if expected is float or expected is int else result[k]!=expected):
				return _fail("Incorrect case: "+row.id+" "+k)
		if before!=JSON.stringify(row):return _fail("Input mutated")
	for bad:Dictionary in [{"speed_mps":INF},{"rain_intensity":-.1},{"persistent_obstruction_fraction":1.01},{"is_night":0},{"is_raining":"false"},{"speed_mps":NAN}]:
		var r={"is_night":true,"is_raining":true,"speed_mps":2.0,"rain_intensity":1.0,"persistent_obstruction_fraction":0.0}
		r.merge(bad,true)
		if not Model.evaluate(r).is_empty():return _fail("Invalid input accepted")
	if not Model.evaluate({}).is_empty():return _fail("Missing input accepted")
	print("GSA_OTA_ORIGINAL_CITY_CAMERA_ENVIRONMENT_PASS 14 7")
	quit()

func _fail(reason:String) -> void:
	push_error(reason)
	quit(1)
