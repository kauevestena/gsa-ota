extends SceneTree
const Mud=preload("res://science/original_mud_puddles.gd")
func _initialize()->void:_run.call_deferred()
func _run()->void:
	var trace:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://science/original_mud_puddles.json"))
	assert(trace.puddles_enu==Mud.SOURCE)
	var count:=0
	for sequence in trace.sequences:
		var model:=Mud.new()
		model.cooldown=sequence.initial[0]
		var obstruction:float=sequence.initial[1]
		var cleaning:float=sequence.initial[2]
		for row in sequence.steps:
			var event:=model.advance(row.dt_s,row.position_enu[0],row.position_enu[1],row.mode,row.speed_mps,row.raining)
			if event.splash:obstruction=minf(1.0,obstruction+.28);cleaning=0.0
			if absf(model.cooldown-row.expected[0])>1e-8 or absf(obstruction-row.expected[1])>1e-8 or absf(cleaning-row.expected[2])>1e-8 or event.splash!=row.expected[3]:
				push_error("Mud source trace differs "+str(row));quit(1);return
			count+=1
	if count!=11:push_error("Trace count");quit(1);return
	print("GSA_OTA_ORIGINAL_MUD_PUDDLES_PASS ",count)
	quit.call_deferred()
