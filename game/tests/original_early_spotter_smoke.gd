extends SceneTree
const Spotter=preload("res://science/original_early_spotter.gd")
func _initialize()->void:_run.call_deferred()
func fail(s:String)->void:push_error(s);quit(1)
func _run()->void:
	var fixture=JSON.parse_string(FileAccess.get_file_as_string("res://science/original_early_spotter.json"))
	if fixture==null or fixture.source.original_revision!="1db0140b0797818020cda4c97115e67db3e03b2e":fail("Missing original trace");return
	for i in 4:
		var row:Array=Spotter.SOURCE[i]
		if row[0]!=fixture.spotters[i].id or row.slice(1,4)!=fixture.spotters[i].position_enu or row[4]!=fixture.spotters[i].banner:
			fail("Source position differs");return
	var count:=0
	for sequence in fixture.sequences:
		var s:=Spotter.new()
		for step in sequence.steps:
			var row=s.advance(step.dt_s,step.position_enu[0],step.position_enu[1],step.collecting,step.protected)
			var expected:Array=step.expected
			if not is_equal_approx(row.attention,expected[0]) or not is_equal_approx(row.cooldown,expected[1]) or [row.warning,row.active,row.warning_event,row.flyer_event]!=expected.slice(2):
				fail("Spotter trace differs "+str([row,expected]));return
			count+=1
	print("GSA_OTA_ORIGINAL_EARLY_SPOTTER_PASS ",count)
	quit()
