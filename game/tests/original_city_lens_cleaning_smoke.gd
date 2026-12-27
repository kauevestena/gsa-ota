extends SceneTree
const Model=preload("res://science/original_city_lens_cleaning.gd")
const Fixture=preload("res://science/original_city_lens_cleaning.json")

func _initialize()->void:
	var d:Dictionary=Fixture.data
	if d.scope!="original_received_events_reference_not_mission_gate" or d.source.original_revision!="babe171a62490d7e338d924fbfa574ca68148340" or d.source.faction_blob!="551cbdace6f920fadc0134a7934fe31a035120d7" or d.sequences.size()!=4:
		return _fail("Incorrect reference")
	var count:=0
	for seq:Dictionary in d.sequences:
		var before:=JSON.stringify(seq)
		var result:=Model.sequence(seq)
		if result.size()!=seq.steps.size():return _fail("Missing step")
		for i in result.size():
			var row:Array=result[i]
			var e:Array=seq.steps[i].expected
			if row.size()!=4 or absf(float(row[0])-float(e[0]))>1e-12 or absf(float(row[1])-float(e[1]))>1e-12 or row[2]!=e[2] or row[3]!=e[3]:
				return _fail("Unexpected city cleaning step: "+seq.id+" "+str(i))
			count+=1
		if before!=JSON.stringify(seq):return _fail("Reference input changed")
	var r:Dictionary=d.tracker_round_trip
	var saved:=Model.tracker_snapshot(r.initial_obstruction,r.elapsed_before_export_s)
	var back:=Model.restore_tracker(saved)
	if saved.size()!=1 or not back.has("obstruction") or back.obstruction!=r.obstruction_after_import or back.cleaning_seconds!=r.elapsed_after_import_s:
		return _fail("Snapshot wrongly persisted cleaning progress")
	for step:Dictionary in [{"operation":"splatter","event":"unknown"},{"operation":"tick","dt_s":-1,"speed_mps":0.0,"held":true,"warning":false},{"operation":"tick","dt_s":1,"speed_mps":INF,"held":true,"warning":false},{"operation":"tick","dt_s":1,"speed_mps":0,"held":0,"warning":false},{"operation":"tick","dt_s":1,"speed_mps":0,"held":true,"warning":"false"},{"operation":"wrong"}]:
		if not Model.sequence({"initial_obstruction":.45,"steps":[step]}).is_empty():return _fail("Invalid input accepted")
	if count!=23 or not Model.sequence({"initial_obstruction":1.01,"steps":[]}).is_empty() or not Model.restore_tracker({"lens_obstruction":-1}).is_empty():return _fail("Invalid structure")
	print("GSA_OTA_ORIGINAL_CITY_LENS_CLEANING_PASS 4 23 1")
	quit()

func _fail(reason:String)->void:
	push_error(reason);quit(1)
