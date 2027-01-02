extends SceneTree
const Pigeon=preload("res://science/original_pigeon_proximity.gd")
func _initialize()->void:_run.call_deferred()
func _run()->void:
	var trace:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://science/original_pigeon_proximity.json"))
	var count:=0
	for row in trace.cases:
		var model:=Pigeon.new()
		model.dwell_s=row.before[0];model.cooldown_s=row.before[1]
		var obstruction:float=row.before[2];var cleaning:float=row.before[3]
		var event:String="" if row.event==null else row.event
		var result:=model.advance(row.dt_s,row.pos[0],row.pos[1],event,row.visible,row.calm,row.smoke)
		if result.splash:obstruction=minf(1.0,obstruction+.16);cleaning=0
		if result.splash!=row.trigger or result.flock!=row.flock:
			push_error("Pigeon trigger/position differs "+row.id);quit(1);return
		var actual:Array=[model.dwell_s,model.cooldown_s,obstruction,cleaning]
		for i in actual.size():
			if absf(actual[i]-row.after[i])>1e-9:
				push_error("Pigeon state differs "+row.id+" "+str(actual));quit(1);return
		count+=1
	if count!=12:push_error("Trace missing");quit(1);return
	print("GSA_OTA_ORIGINAL_PIGEON_PROXIMITY_PASS ",count)
	quit.call_deferred()
